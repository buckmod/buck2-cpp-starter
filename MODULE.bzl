load("@buckmod//:defs.bzl", "git", "module", "toolchain")

manifest = module(
    "buck2-cpp-starter",
    platform = ["prelude", "toolchains"],
    deps = {
        "rules_cppm": git(
            "https://github.com/buckmod/rules_cppm.git",
            commit = "d7de4697473ae9c4c8e79b917979eec7c02a3d6e",
        ),
    },
    dev_deps = {
        "cpp_devtools": git(
            "https://github.com/buckmod/cpp_devtools.git",
            commit = "07ef34c14e1fde63b23dc1f025a7c8937172caeb",
        ),
    },
    toolchains = [
        toolchain("rules_cpp_toolchain", git(
            "https://github.com/buckmod/rules_cpp_toolchain.git",
            commit = "06a3b191b4a4cacfa1be1e08fe952c66c21a988b",
        )),
    ],
)
