module(
    "buck2-cpp-starter",
    dev_deps = {
        "cpp_devtools": git(
            "https://github.com/buckmod/cpp_devtools.git",
            commit = "1e8e41c18ceab94b03306bd55449a03b379b4a43",
            package = "buckmod/cpp_devtools",
        ),
        "cxx_rules": git(
            "https://github.com/buckmod/rules_cpp_toolchain.git",
            commit = "8ca14790731fc9a8f63e174b1548c0c0d221d8d2",
            package = "buckmod/rules_cpp_toolchain",
        ),
    },
)
