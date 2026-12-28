load("//buck:commands.bzl", "COMMANDS")
load("@buckmod//:defs.bzl", "git", "module", "toolchain")

manifest = module(
    "buck2-cpp-starter",
    commands = COMMANDS,
    platform = ["prelude", "toolchains"],
    deps = {
        "rules_cppm": git(
            "https://github.com/buckmod/rules_cppm.git",
            commit = "04aeaea17804faf4158f281f97c3f06ca5e260bd",
        ),
    },
    dev_deps = {
        "cpp_devtools": git(
            "https://github.com/buckmod/cpp_devtools.git",
            commit = "6a4f869d57ef13a065a7b16d7f3796a98dc0837b",
        ),
    },
    toolchains = [
        toolchain("rules_cpp_toolchain", git(
            "https://github.com/buckmod/rules_cpp_toolchain.git",
            commit = "bc82449c43dedf40e2b56970d905406952a5d216",
        )),
    ],
)
