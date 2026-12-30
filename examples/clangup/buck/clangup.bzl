"""Build a target runtime with the host compiler before configuring C++ actions."""

load("@prelude//cxx/modules:toolchain.bzl", "toolchain_root")
load("@cxx_rules//toolchains:runtime.bzl", "cxx_runtime")
load(":config.bzl", "platform_constraints")
load(":inputs.bzl", "sdk_inputs")
load(":releases.bzl", "clangup", "declare_sdk", "native_triple")
load(":pins.json", pins = "value")
load(":system.bzl", system_inputs = "compiler_inputs")

_BUILD = """
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
src=$1
if [[ -f $src ]]; then
    mkdir "$work/src"
    tar -xf "$src" -C "$work/src"
    src=$work/src
fi
export CLANGUP_PREFIX=$(realpath "$2")
export CLANGUP_JOBS=$6
unset CLANGUP_SOURCE
bash "$src/build-linux.sh" "$3" "$4" "$5" "$work/build" "${@:7}" >"$work/build.log" 2>&1 || {
    tail -80 "$work/build.log" >&2
    exit 1
}
lib=$5/lib/$3
manifest=$("$CLANGUP_PREFIX/bin/clang++" --target="$3" --sysroot="$4" -stdlib=libc++ -B"$lib" -print-library-module-manifest-path)
if ! [[ "$manifest" -ef "$lib/libc++.modules.json" ]]; then
    echo "Clang selected $manifest instead of $lib/libc++.modules.json" >&2
    exit 1
fi
"""

def _build_impl(ctx):
    a = ctx.attrs
    src = a.src or a.local_src
    if not src or not a.triple or not a.sysroot:
        fail("Building libc++ requires runtime_sources, target_triple and sysroot in the project SDK")
    if a.seed and not a.triple.endswith("-linux-gnu"):
        fail("MSan requires a glibc sysroot")
    if a.jobs < 1:
        fail("runtime_jobs must be positive")
    out = ctx.actions.declare_output("runtime", dir = True)
    cmd = cmd_args(
        "/bin/bash", "-c", _BUILD, "build-runtime",
        src, toolchain_root(a.prefix, a.distribution), a.triple,
        a.sysroot, out.as_output(), str(a.jobs),
    )
    if a.seed:
        cmd.add("--msan", a.seed, a.linkage)
    # A worker image supplies CMake, Ninja and the other host programs.
    ctx.actions.run(
        cmd,
        category = "llvm_runtime",
        local_only = not a.environment,
        allow_cache_upload = bool(a.environment),
        env = {"CPP_RUNTIME_ENVIRONMENT": a.environment},
    )
    return [DefaultInfo(default_output = out)]

_build = rule(
    impl = _build_impl,
    attrs = {
        "prefix": attrs.option(attrs.string(), default = None),
        "distribution": attrs.option(attrs.exec_dep(), default = None),
        "src": attrs.option(attrs.source(allow_directory = True), default = None),
        "local_src": attrs.option(attrs.string(), default = None),
        "triple": attrs.string(),
        "sysroot": attrs.option(attrs.arg(), default = None),
        "environment": attrs.string(),
        "linkage": attrs.enum(["static", "shared"], default = "static"),
        "jobs": attrs.int(),
        "seed": attrs.option(attrs.arg(), default = None),
    },
)

def sdk_path(value):
    if not value or value.startswith("/"):
        return value
    if not value.startswith(":") and "//" not in value:
        fail("Expected an absolute path or a Buck2 label, got " + value)
    return "$(location {})".format(value)

def _paths(root, triple, sysroot, linkage):
    lib = root + "/lib/" + triple
    # Prelude queries the manifest with the compile flags, before linking.
    driver = ["-B" + lib]
    if sysroot:
        driver.append("--gcc-toolchain=" + sysroot + "/usr")
    includes = ["-nostdinc++", "-isystem" + root + "/include/" + triple + "/c++/v1", "-isystem" + root + "/include/c++/v1"]
    link = ["-L" + lib, "-resource-dir=" + root + "/resource"]
    if linkage == "static":
        link.extend(["-static-libgcc", "-static-libstdc++"])
        if triple.endswith("-musl"):
            link.append("-static")
    else:
        link.append("-Wl,-rpath-link," + lib)
    return struct(compile = driver + ["-isystem" + root + "/include"], cxx = includes, link = driver + link)

def target_flags(triple, sysroot):
    return (["--target=" + triple] if triple else []) + (["--sysroot=" + sysroot] if sysroot else [])

def _profile(triple, root, linkage, cpu = ""):
    path = sdk_path(root)
    return struct(
        triple = triple,
        root = path or None,
        linkage = linkage,
        cpu = cpu,
        flags = target_flags(triple, path) + (["-march=" + cpu] if cpu else []),
        compatible = platform_constraints(triple) if "-linux-" in triple else [],
    )

def _field(select_sdk, rows, key):
    if not select_sdk:
        return getattr(rows["local"], key)
    return select_sdk({k: getattr(v, key) for k, v in rows.items()})

def compiler_inputs(settings, sdk, **options):
    """Turn published or locally staged components into compiler and runtime inputs."""
    if settings.compiler != "clang":
        if sdk:
            fail("Pinned SDKs require Clang")
        return system_inputs(settings, {}, **options)
    selection = clangup(pins = pins, **sdk) if sdk else None
    return selected_inputs(settings, selection, **options)

def selected_inputs(settings, selection, **options):
    """Wire a selected SDK into the project toolchain."""
    archives = declare_sdk(selection)
    if archives and ("prefix" in options or any([k in options for k in archives])):
        fail("Choose the SDK or explicit compiler inputs")
    options = system_inputs(settings, {}, **(archives | options))
    targets = selection.targets if selection else {}
    if not targets and not any([k in options for k in ["sysroot", "target_triple", "runtime_prefix", "runtime_sources", "runtime_environment"]]):
        return options
    if not host_info().os.is_linux:
        fail("Split LLVM runtimes require Linux")
    if targets and any([k in options for k in ["sysroot", "target_triple", "runtime_prefix", "runtime_linkage"]]):
        fail("SDK profiles already specify the target, sysroot and runtime")
    prefix = options.get("prefix")
    distribution = options.get("distribution")
    triple = options.pop("target_triple", "")
    linkage = options.pop("runtime_linkage", "static")
    environment = options.pop("runtime_environment", "")
    jobs = options.pop("runtime_jobs", 4)
    inputs = sdk_inputs(
        settings, targets, read_root_config("cxx", "host_sdk"),
        options.pop("runtime_prefix", None), options.pop("sysroot", None), options.pop("runtime_sources", None),
    )
    if inputs.runtime and not targets and not triple and not inputs.sysroot:
        triple = native_triple()
    select_sdk = inputs.select
    sysroot = inputs.sysroot
    prebuilt = inputs.runtime
    sources = inputs.sources
    if linkage not in ["static", "shared"]:
        fail("runtime_linkage must be static or shared")
    if not targets and prebuilt and not sysroot and triple != native_triple():
        fail("A cross runtime requires target_triple and sysroot")
    if environment and (not distribution or (not sysroot and not targets) or not sources or
                        any([path.startswith("/") for path in [sysroot, sources, prebuilt] if path])):
        fail("runtime_environment requires artifact inputs for distribution, sysroot, runtime_sources and any runtime_prefix")

    profiles = {k: _profile(t.triple, ":sdk_sysroot" if t.sysroot else None, getattr(t, "linkage", "static"), getattr(t, "cpu", "")) for k, t in targets.items()}
    if not profiles:
        profiles = {"local": _profile(triple, sysroot, linkage)}

    prebuilt = sdk_path(prebuilt)
    local_src = sources if sources and sources.startswith("/") else None
    args = dict(
        prefix = prefix,
        distribution = distribution,
        src = None if local_src else sources,
        local_src = local_src,
        triple = _field(select_sdk, profiles, "triple"),
        sysroot = _field(select_sdk, profiles, "root"),
        environment = environment,
        jobs = jobs,
    )
    _build(name = "build_base", **args)
    seed = prebuilt or "$(location :build_base)"
    if targets:
        seed = select_sdk({k: prebuilt if t.runtime else "$(location :build_base)" for k, t in targets.items()})
    _build(name = "build_msan", linkage = _field(select_sdk, profiles, "linkage"), seed = seed, **args)

    def variant(name, root, files = None, instrumentation = "none"):
        paths = {k: _paths(root, p.triple, p.root, p.linkage) for k, p in profiles.items()}
        cxx_runtime(
            name = name,
            files = files,
            instrumentation = instrumentation,
            compile_flags = _field(select_sdk, paths, "compile"),
            cxx_flags = _field(select_sdk, paths, "cxx"),
            link_flags = _field(select_sdk, paths, "link"),
        )

    variant("base_libcxx", "$(location :build_base)", ":build_base")
    variant("msan_libcxx", "$(location :build_msan)", ":build_msan", "memory")
    if prebuilt:
        variant("prebuilt_libcxx", prebuilt)

    def normal(binary, source):
        value = binary if prebuilt else source
        if targets:
            value = select_sdk({k: binary if t.runtime else source for k, t in targets.items()})
        return value

    cfg = settings.package
    required = [cfg + "stdlib[libc++]", cfg + "linker[lld]", cfg + "rtlib[compiler-rt]"]
    required += settings.select("unwindlib", {"auto": []}, [cfg + "unwindlib[libunwind]"])
    return options | dict(
        target_flags = _field(select_sdk, profiles, "flags"),
        target_compatible_with = _field(select_sdk, profiles, "compatible") + required,
        auto_unwindlib = "libunwind",
        unwind_dir = "",
        runtime = normal(":prebuilt_libcxx", ":base_libcxx"),
        source_runtime = ":base_libcxx",
        msan_runtime = ":msan_libcxx",
        runtime_drop_axes = list(settings.axes),
        runtime_info = {
            "abi": select_sdk({k: json.encode(getattr(t, "abi", None)) for k, t in targets.items()}) if targets else "",
            "profile": select_sdk({k: k for k in targets}) if targets else "",
            "triple": _field(select_sdk, profiles, "triple"),
            "cpu_isa": _field(select_sdk, profiles, "cpu"),
            "linkage": _field(select_sdk, profiles, "linkage"),
            "strategy": normal("prebuilt", "source"),
            "seed": settings.select("sanitizer", {"memory": seed}, ""),
        },
    )
