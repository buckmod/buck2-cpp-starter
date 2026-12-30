"""Compose the root project's C++ toolchains and build policy."""

load("@cxx_rules//config:defs.bzl", "declare_constraints", "project_settings")
load("@cxx_rules//platforms:defs.bzl", _platform = "remote_platform")
load("@cxx_rules//toolchains:clang.bzl", "clang_toolchain")
load("@cxx_rules//toolchains:common.bzl", "project_options")
load("@cxx_rules//toolchains:gcc.bzl", "gcc_toolchain")
load("@prelude//cxx/modules:toolchain.bzl", "module_toolchain")
load(":config.bzl", "CONFIG", "compiler", "declare_sdk_platforms")
load(":sdk.bzl", "SDK")
load(":system.bzl", "compiler_inputs")

remote_platform = _platform
_COMPILER = compiler()
_CLANG = _COMPILER == "clang"
_SETTINGS = project_settings(
    _COMPILER,
    package = CONFIG,
    application_axes = {"non_cascading": ["off", "on"]} if _CLANG else {},
)

def _policy(key, default):
    value = read_root_config("cxx", key)
    if value == None:
        return default
    if value not in ["true", "false"]:
        fail("Expected a boolean for [cxx] " + key)
    return value == "true"

def cpp_constraints():
    targets = SDK.get("targets", {})
    declare_constraints(_SETTINGS)
    declare_sdk_platforms(targets)
    native.configuration_alias(
        name = "default",
        actual = ":sdk-" + list(targets)[0] if targets else "prelude//platforms:default",
        visibility = ["PUBLIC"],
    )

def cpp_toolchains(**kwargs):
    inputs = compiler_inputs(_SETTINGS, SDK, **kwargs)
    options = project_options(_SETTINGS, standard = "23") | inputs
    options.setdefault("allow_cache_upload", _policy("allow_cache_upload", None))
    if _CLANG:
        options.setdefault("portable_bmi", _policy("portable_bmi", False))
        options.setdefault("unwind_dir", read_root_config("cxx", "libunwind_dir", ""))
        clang_toolchain(_SETTINGS, **options)
    else:
        gcc_toolchain(_SETTINGS, **options)
    module_toolchain(
        name = "modules",
        prefix = options.get("prefix"),
        distribution = options.get("distribution"),
        experimental_non_cascading = _SETTINGS.select("non_cascading", {"on": True}, False) if _CLANG else False,
        visibility = ["PUBLIC"],
    )
