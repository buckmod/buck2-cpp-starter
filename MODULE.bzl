load("@buckmod//:defs.bzl", "git", "module", "toolchain")

manifest = module(
    "buck2-cpp-starter",
    platform = ["prelude", "toolchains"],
    deps = {
        "rules_cppm": git(
            "https://github.com/buckmod/rules_cppm.git",
            commit = "a9dcb6ca08fa2ec6b1412d84f5974d95f1c7a105",
        ),
    },
    dev_deps = {
        "cpp_devtools": git(
            "https://github.com/buckmod/cpp_devtools.git",
            commit = "2d264fa3c8d2f5e2adb8a445af1aa6037b8b869b",
        ),
    },
    toolchains = [
        toolchain("rules_cpp_toolchain", git(
            "https://github.com/buckmod/rules_cpp_toolchain.git",
            commit = "dc055b10f10ff69c47b6f836a0005b7b653ed0a2",
        )),
    ],
)
