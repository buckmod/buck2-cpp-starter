load("@buckmod//:defs.bzl", "git", "module", "toolchain")

manifest = module(
    "buck2-cpp-starter",
    platform = ["prelude", "toolchains"],
    deps = {
        "rules_cppm": git(
            "https://github.com/buckmod/rules_cppm.git",
            commit = "9a2c8f1f9cc1f98f2b325a542513b5f73e2907a8",
        ),
    },
    dev_deps = {
        "cpp_devtools": git(
            "https://github.com/buckmod/cpp_devtools.git",
            commit = "511b449f6378084e2f8d160f097f5749b20d80c1",
        ),
    },
    toolchains = [
        toolchain("rules_cpp_toolchain", git(
            "https://github.com/buckmod/rules_cpp_toolchain.git",
            commit = "90265b486e3929e8712f52f2a7e2c692b2145310",
        )),
    ],
)
