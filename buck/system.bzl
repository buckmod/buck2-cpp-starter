"""Use an installed compiler or an explicit Buck2 distribution."""

def compiler_inputs(settings, sdk, **options):
    if sdk:
        fail("Select a project SDK adapter in buck/rules.bzl before configuring an SDK")
    if "prefix" not in options and "distribution" not in options:
        key = "llvm_prefix" if settings.compiler == "clang" else "gcc_prefix"
        options["prefix"] = read_root_config("cxx", key, "/usr")
    return options
