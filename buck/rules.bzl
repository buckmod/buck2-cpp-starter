"""Connect the root project's development dependencies to its toolchains cell."""

load("@cxx_rules//:clangup.bzl", "clangup", "declare_sdk")
load("@cxx_rules//config:defs.bzl", _constraints = "cpp_constraints")
load("@cxx_rules//platforms:defs.bzl", _platform = "remote_platform")
load("@cxx_rules//toolchains:defs.bzl", _toolchains = "cpp_toolchains")
load(":config.bzl", "compiler")
load(":pins.json", pins = "value")
load(":sdk.bzl", "SDK")

remote_platform = _platform
_COMPILER = compiler()

def _policy(key, default):
    value = read_root_config("cxx", key)
    if value == None:
        return default
    if value not in ["true", "false"]:
        fail("Expected a boolean for [cxx] " + key)
    return value == "true"

def cpp_constraints():
    _constraints(compiler = _COMPILER, targets = SDK.get("targets", {}))

def cpp_toolchains(**kwargs):
    selection = clangup(pins = pins, **SDK) if SDK else None
    options = declare_sdk(selection)
    if options and ("prefix" in kwargs or any([k in kwargs for k in options])):
        fail("Choose the SDK or explicit compiler inputs")
    settings = options | kwargs
    if "prefix" not in settings and "distribution" not in settings:
        key = "llvm_prefix" if _COMPILER == "clang" else "gcc_prefix"
        settings["prefix"] = read_root_config("cxx", key, "/usr")
    if _COMPILER == "clang":
        settings.setdefault("portable_bmi", _policy("portable_bmi", False))
        settings.setdefault("unwind_dir", read_root_config("cxx", "libunwind_dir", ""))
    settings.setdefault("allow_cache_upload", _policy("allow_cache_upload", None))
    _toolchains(
        compiler = _COMPILER,
        host_sdk = read_root_config("cxx", "host_sdk"),
        targets = selection.targets if selection else {},
        **settings
    )
