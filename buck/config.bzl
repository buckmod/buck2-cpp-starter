"""Workspace presets. Loading this file from another workspace needs only Prelude."""

load(
    "@prelude//cfg/modifier:cfg_constructor.bzl",
    "cfg_constructor_post_constraint_analysis",
    "cfg_constructor_pre_constraint_analysis",
)
load(
    "@prelude//cfg/modifier:common.bzl",
    "MODIFIER_METADATA_KEY",
    "get_tagged_modifiers",
    "resolve_alias",
    "tagged_modifiers_to_json",
)
load("@prelude//cfg/modifier:types.bzl", "ModifierPackageLocation")

CONFIG = "toolchains//config:"

def compiler():
    return read_root_config("cxx", "compiler", "clang")

def platform_constraints(triple):
    arch = triple.split("-")[0]
    cpu = "arm64" if arch == "aarch64" else arch
    return ["prelude//cpu/constraints:cpu[" + cpu + "]", "prelude//os/constraints:os[linux]"]

def declare_sdk_platforms(targets):
    """Give each SDK a named platform with matching CPU and OS constraints."""
    if targets:
        native.constraint(name = "sdk", default = "_exec", values = ["_exec"] + list(targets), visibility = ["PUBLIC"])
        for name, profile in targets.items():
            native.platform(
                name = "sdk-" + name,
                constraint_values = [":sdk[" + name + "]"] + platform_constraints(profile.triple),
                visibility = ["PUBLIC"],
            )

def _expand(entries, presets):
    return [label for entry in entries for label in resolve_alias(entry, presets)]

def _aliases(aliases, targets):
    """Return default modifiers and optional project presets for a configuration constructor."""
    config = CONFIG
    defaults = {
        "opt": config + "optimization[speed]",
        "size": config + "optimization[size]",
        "no_opt": config + "optimization[none]",
        "symbols": config + "debug_info[full]",
        "no_symbols": config + "debug_info[none]",
        "assertions": config + "assertions[on]",
        "no_assertions": config + "assertions[off]",
        "asan": config + "sanitizer[address]",
        "lsan": config + "sanitizer[leak]",
        "tsan": config + "sanitizer[thread]",
        "ubsan": config + "ubsan[on]",
        "no_ubsan": config + "ubsan[off]",
        "no_sanitize": [config + "sanitizer[none]", config + "ubsan[off]"],
        "exceptions": config + "exceptions[on]",
        "no_exceptions": config + "exceptions[off]",
        "rtti": config + "rtti[on]",
        "no_rtti": config + "rtti[off]",
        "full_lto": config + "lto[full]",
        "no_lto": config + "lto[none]",
        "coverage": config + "coverage[on]",
        "no_coverage": config + "coverage[off]",
    }
    family = compiler()
    if family == "clang":
        defaults.update(_clang_aliases(config))
    elif family != "gcc":
        fail("Expected [cxx] compiler = clang or gcc, got " + family)
    shorthand = struct(**defaults)
    clang = family == "clang"
    presets = {
        "debug": ["no_opt", "symbols", "assertions", "no_lto"] + (["hardening_debug"] if clang else []),
        "release": ["opt", "no_symbols", "no_assertions"] + (["hardening_fast", "thin_lto"] if clang else ["full_lto"]),
        "fastbuild": ["no_opt", "no_symbols", "assertions", "no_lto"] + (["hardening_debug"] if clang else []),
    }
    defaults.update({name: _expand(entries, shorthand) for name, entries in presets.items()})
    for name, profile in targets.items():
        if name in defaults or name in aliases:
            fail("SDK target conflicts with modifier alias: " + name)
        defaults[name] = [config + "sdk[" + name + "]"] + platform_constraints(profile.triple)

    # Overrides can extend a built-in preset. New aliases see the replacements
    # regardless of the order in which the project declares them.
    builtins = struct(**defaults)
    overrides = {k: _expand(v, builtins) for k, v in aliases.items() if k in defaults}
    presets = struct(**(defaults | overrides))
    custom = {k: _expand(v, presets) for k, v in aliases.items() if k not in defaults}
    return struct(**(defaults | overrides | custom))

def cpp_config(*, targets = {}, aliases = {}, defaults = []):
    """Register a modifier constructor only in the consuming workspace."""
    # Buck2 also evaluates the PACKAGE of a library loaded as a source cell.
    # Only the workspace root can register a configuration constructor.
    if get_cell_name() != get_root_cell_name() or get_base_path():
        return
    presets = _aliases(aliases, targets)
    if defaults:
        # Package modifiers must contain fully qualified labels. Tag them at
        # the root so child packages and command-line modifiers can override them.
        modifiers = _expand(defaults, presets)
        location = ModifierPackageLocation(package_path = get_cell_name() + "//PACKAGE")
        groups = get_tagged_modifiers(modifiers, {}, location)
        set_modifiers([tagged_modifiers_to_json(group) for group in groups])

    native.set_cfg_constructor(
        stage0 = cfg_constructor_pre_constraint_analysis,
        stage1 = cfg_constructor_post_constraint_analysis,
        key = MODIFIER_METADATA_KEY,
        aliases = presets,
        extra_data = struct(),
    )

def _clang_aliases(config):
    aliases = {
        "hardening_none": config + "hardening[none]",
        "hardening_fast": config + "hardening[fast]",
        "hardening_extensive": config + "hardening[extensive]",
        "hardening_debug": config + "hardening[debug]",
        "thin_lto": config + "lto[thin]",
        "experimental_non_cascading": config + "non_cascading[on]",
        "cascading": config + "non_cascading[off]",
        "stdlib_driver": config + "stdlib[driver]",
        "libcxx": config + "stdlib[libc++]",
        "system_ld": config + "linker[system]",
        "compiler_rt": config + "rtlib[compiler-rt]",
        "libunwind": config + "unwindlib[libunwind]",
    }
    if host_info().os.is_macos:
        return aliases
    return aliases | {
        "build_runtime": config + "runtime[source]",
        "msan": config + "sanitizer[memory]",
        "llvm_runtime": [
            config + "stdlib[libc++]",
            config + "linker[lld]",
            config + "rtlib[compiler-rt]",
            config + "unwindlib[auto]",
        ],
        "system_runtime": [
            config + "stdlib[libstdc++]",
            config + "linker[system]",
            config + "rtlib[libgcc]",
            config + "unwindlib[libgcc]",
        ],
        "split_dwarf": config + "debug_info[split]",
        "libstdcxx": config + "stdlib[libstdc++]",
        "lld": config + "linker[lld]",
        "rt_libgcc": config + "rtlib[libgcc]",
        "unwind_libgcc": config + "unwindlib[libgcc]",
    }
