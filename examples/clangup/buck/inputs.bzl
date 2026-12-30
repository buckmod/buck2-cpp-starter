"""Select target SDK inputs while sharing archive extraction on the execution platform."""

load(":releases.bzl", "native_triple")

def _sdk_selector(settings, targets, host_sdk):
    """Map a configured target to an SDK and unconfigured execution tools to the host."""
    if not targets:
        return None
    candidates = [k for k, t in targets.items() if t.triple == native_triple()]
    if host_sdk != None and host_sdk not in candidates:
        fail("Expected a host SDK matching " + native_triple() + ", got " + host_sdk)
    host = host_sdk or (candidates[0] if len(candidates) == 1 else None)

    def choose(values):
        fallback = values[host] if host else select_fail(
            "C++ execution requires one host SDK for " + native_triple() +
            ". Choose host_sdk when multiple profiles match.",
        )
        return select({settings.package + "sdk[" + k + "]": v for k, v in values.items()} | {"DEFAULT": fallback})

    return choose

def sdk_inputs(settings, targets, host_sdk, runtime_prefix, sysroot, runtime_sources):
    choose = _sdk_selector(settings, targets, host_sdk)
    if targets:
        if host_info().os.is_macos:
            fail("SDK profiles require Clang on Linux")
        for key, sdk in targets.items():
            if getattr(sdk, "linkage", "static") not in ["static", "shared"]:
                fail(key + ": linkage must be static or shared")
            if not sdk.runtime and (not sdk.sysroot or not runtime_sources):
                fail(key + ": a source runtime requires a sysroot and runtime_sources")
            if not sdk.sysroot and sdk.triple != native_triple():
                fail(key + ": cross-compilation requires a sysroot")
        _input(name = "sdk_runtime", archive = choose({k: t.runtime for k, t in targets.items()}))
        _input(name = "sdk_sysroot", archive = choose({k: t.sysroot for k, t in targets.items()}))
        runtime_prefix = ":sdk_runtime"
    else:
        runtime_prefix = _archive("sdk_runtime", runtime_prefix)
        sysroot = _archive("sdk_sysroot", sysroot)
    return struct(
        select = choose,
        runtime = runtime_prefix,
        sysroot = sysroot,
        sources = _archive("sdk_sources", runtime_sources),
    )

def _archive(name, value):
    if type(value) == "string" and (value.startswith(":") or "//" in value):
        _input(name = name, archive = value)
        return ":" + name
    return value

def _input_impl(ctx):
    if not ctx.attrs.archive:
        fail("The selected SDK has no archive for " + ctx.label.name)
    return [ctx.attrs.archive[DefaultInfo]]

# Select the artifact in the target configuration, then unpack the immutable
# archive once on the execution platform, independent of application flags.
_input = rule(impl = _input_impl, attrs = {"archive": attrs.option(attrs.exec_dep(), default = None)})
