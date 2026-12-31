"""Check the project policy against the exact Git pins shipped by Copier."""

import json
import shlex
import shutil
import subprocess
import tempfile
import textwrap
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]


class Presets(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.work = Path(temp.name)
        for name in ("buck", "math", "app"):
            shutil.copytree(REPO / name, self.work / name)
        for name in (
            ".buckconfig",
            "PACKAGE",
            "MODULE.bzl",
            ".buckconfig.d/modules.lock",
        ):
            dest = self.work / name
            dest.parent.mkdir(exist_ok=True)
            shutil.copyfile(REPO / name, dest)
        self.buck = REPO / "buck2"
        self.addCleanup(
            subprocess.run, [self.buck, "kill"], cwd=self.work, capture_output=True
        )

    def write(self, path, content):
        dest = self.work / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(textwrap.dedent(content).strip() + "\n")

    def buck2(self, *args):
        run = subprocess.run(
            [self.buck, *args],
            check=False,
            cwd=self.work,
            text=True,
            capture_output=True,
        )
        log = run.stdout + run.stderr
        self.assertEqual(run.returncode, 0, log)
        return run.stdout

    def test_project_presets(self):
        for compiler in ("clang", "gcc"):
            for mode in ("debug", "release"):
                args = ("-c", "cxx.compiler=" + compiler, "-m", mode)
                entry = self.read("//app:app[compilation-database]", *args)[0]
                flags = self.arguments(entry)
                self.assertIn("-std=c++23", flags)
                self.assertEqual(flags.count("-pthread"), 1)
                self.assertIn("-g" if mode == "debug" else "-O2", flags)
                self.assertEqual("-DNDEBUG" in flags, mode == "release")
                self.assertEqual("-ffunction-sections" in flags, compiler == "clang")
                if compiler == "clang":
                    self.assertIn("-stdlib=libc++", flags)
                    hardening = "DEBUG" if mode == "debug" else "FAST"
                    self.assertIn(
                        "-D_LIBCPP_HARDENING_MODE=_LIBCPP_HARDENING_MODE_" + hardening,
                        flags,
                    )

    def test_preset_expansion(self):
        self.write("probe/BUCK", 'cxx_binary(name="app", srcs=["main.cc"])')
        self.write("probe/main.cc", "int main() {}")

        for compiler in ("clang", "gcc"):

            def args(*modes, compiler=compiler):
                return [
                    "-c",
                    "cxx.compiler=" + compiler,
                    *[x for m in modes for x in ("-m", m)],
                ]

            def flags(*modes):
                return self.arguments(
                    self.read("//probe:app[compilation-database]", *args(*modes))[0]
                )

            with self.subTest(compiler=compiler):
                # Equal sets of constraints configure the same target.
                release = ["opt", "no_symbols", "no_assertions"]
                release.extend(
                    ["hardening_fast", "thin_lto"]
                    if compiler == "clang"
                    else ["full_lto"]
                )
                self.assertEqual(
                    self.output("//probe:app", *args("release")),
                    self.output("//probe:app", *args(*release)),
                )
                selected = flags("release", "symbols", "assertions", "no_lto")
                self.assertIn("-O2", selected)
                self.assertIn("-g", selected)
                self.assertNotIn("-g0", selected)
                self.assertNotIn("-DNDEBUG", selected)
                self.assertFalse(any(x.startswith("-flto") for x in selected))
                self.assertIn("-Os", flags("release", "size"))
                self.assertIn("-O2", flags("size", "release"))
                fast = flags("fastbuild")
                self.assertIn("-g0", fast)
                self.assertNotIn("-DNDEBUG", fast)
                self.assertNotIn("-O2", fast)
                combined = flags("asan", "ubsan")
                for flag in [
                    "-fsanitize=address",
                    "-fsanitize=undefined",
                    "-fno-omit-frame-pointer",
                ]:
                    self.assertEqual(combined.count(flag), 1)
                self.assert_program("//probe:app", 0, *args("asan", "ubsan"))
                self.assertEqual(
                    flags("asan", "ubsan", "no_sanitize"), flags("no_sanitize")
                )
        self.assertIn(
            "-gsplit-dwarf=single",
            self.arguments(
                self.read(
                    "//probe:app[compilation-database]",
                    "-m",
                    "release",
                    "-m",
                    "no_lto",
                    "-m",
                    "split_dwarf",
                )[0]
            ),
        )
        self.assertNotIn(
            "-gsplit-dwarf=single",
            self.arguments(
                self.read(
                    "//probe:app[compilation-database]",
                    "-m",
                    "split_dwarf",
                    "-m",
                    "no_symbols",
                )[0]
            ),
        )

    def test_cache_policy(self):
        self.write(
            "buck/platforms/BUCK",
            """
            load("//buck:rules.bzl", "remote_platform")
            remote_platform(name="cache", properties={}, execute_remotely=False)
            remote_platform(name="worker", properties={})
        """,
        )
        self.write(
            "cache.bxl",
            """
            load("@prelude//cxx:cxx_toolchain_types.bzl", "CxxToolchainInfo")

            def _policy(ctx):
                cxx = ctx.configured_targets("toolchains//:cxx")
                info = ctx.analysis(cxx).providers()[CxxToolchainInfo]
                ctx.output.print_json([
                    info.c_compiler_info.allow_cache_upload,
                    info.cxx_compiler_info.allow_cache_upload,
                ])

            policy = bxl_main(impl = _policy, cli_args = {})
            """,
        )

        def policy(platform, *options):
            flags = ("-c", "build.execution_platforms=" + platform, *options)
            uploads = json.loads(self.buck2("bxl", "//cache.bxl:policy", *flags))
            actions = self.buck2(
                "aquery",
                "deps(//app:app)",
                "--json",
                "--output-attribute",
                ".*",
                *flags,
            )
            return "-fmodules-embed-all-files" in actions, uploads

        for label in (
            "//buck/platforms:cache",
            "root//buck/platforms:cache",
            "//buck/platforms:worker",
            "prelude//platforms:default",
        ):
            self.assertEqual(policy(label), (False, [None, None]))
            self.assertEqual(
                policy(
                    label,
                    "-c",
                    "cxx.portable_bmi=true",
                    "-c",
                    "cxx.allow_cache_upload=true",
                ),
                (True, [True, True]),
            )
        self.assertEqual(
            policy("//buck/platforms:cache", "-c", "cxx.portable_bmi=true"),
            (True, [None, None]),
        )

    def output(self, target, *flags):
        line = self.buck2("build", target, "--show-output", *flags)
        return self.work / line.split()[1]

    def read(self, target, *flags):
        return json.loads(self.output(target, *flags).read_text())

    def assert_program(self, target, expected, *flags):
        exe = self.output(target, *flags)
        self.assertEqual(subprocess.run([exe], check=False).returncode, expected)

    def arguments(self, entry):
        def expand(args):
            for arg in args:
                if arg.startswith("@"):
                    path = self.work / entry["directory"] / arg[1:]
                    yield from expand(shlex.split(path.read_text()))
                else:
                    yield arg

        return list(expand(entry["arguments"]))
