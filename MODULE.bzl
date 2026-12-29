load("@buckmod//:defs.bzl", "git", "module", "toolchain")

manifest = module(
    "buck2-cpp-starter",
    platform = ["prelude", "toolchains"],
    deps = {
        "rules_cppm": git(
            "https://github.com/buckmod/rules_cppm.git",
            commit = "99a9030ab06b0ecfdd9a5570ea40f8f23b3efee3",
            package = "buckmod/rules_cppm",
        ),
    },
    dev_deps = {
        "cpp_devtools": git(
            "https://github.com/buckmod/cpp_devtools.git",
            commit = "5c6595aaa5cf3c745846f5bc95b869222341665c",
            package = "buckmod/cpp_devtools",
        ),
    },
    toolchains = [
        toolchain("buckmod/rules_cpp_toolchain", git(
            "https://github.com/buckmod/rules_cpp_toolchain.git",
            commit = "f5b92f3ed9c3f73540cf42bc67313718a6a6ab34",
        )),
    ],
)
