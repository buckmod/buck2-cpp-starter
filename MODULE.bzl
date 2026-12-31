module(
    "buck2-cpp-starter",
    dev_deps = {
        "cpp_devtools": git(
            "https://github.com/buckmod/cpp_devtools.git",
            commit = "2816f44c8eef3300a5b6f9820c779502bf4887f4",
            package = "buckmod/cpp_devtools",
        ),
        "cxx_rules": git(
            "https://github.com/buckmod/rules_cpp_toolchain.git",
            commit = "43e48a3d4178823acabec5c37b21f2a56b85da47",
            package = "buckmod/rules_cpp_toolchain",
        ),
    },
)
