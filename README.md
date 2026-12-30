# Buck2 C++ starter

This repository builds a C++ application that imports the `math` module.
Clone it to try the example, or use Copier to create a project with its own
[Buckmod](https://github.com/buckmod/buckmod) name and lock. The checked-in
[DotSlash launcher](buck2) pins [Buck2 2026-12-15.1](https://github.com/buckmod/buck2/releases/tag/2026-12-15.1)
with Prelude, C++ module rules and the resolver. The project pins
toolchain rules and developer tools to Git commits in
[MODULE.bzl](MODULE.bzl).

## Run the example

Install Git, [DotSlash](https://dotslash-cli.com/), Python 3.11+ and a local
C++ toolchain. The default Clang configuration uses clang-scan-deps,
libc++ and LLD. DotSlash downloads Buck2 on first use. Buck2 fetches
the Git cells as needed. The checked-in lock is ready to build.

```sh
./buck2 mod check
./buck2 run //app:app
./buck2 test //...
```

The application exits successfully when `square(-7)` returns 49. The
`//app:smoke` test runs that binary. To use GCC on Linux, append
`-c cxx.compiler=gcc` to the run and test commands.

## Create a project

Use [uv](https://docs.astral.sh/uv/) and Copier 9.19 or later from the
parent of a new directory outside any Buck2 workspace. Review the
template before granting `--trust` to run its setup commands.

```sh
uvx copier copy --trust --defaults gh:buckmod/buck2-cpp-starter my-app
cd my-app
./buck2 run //app:app
./buck2 test //...
```

Copier uses the destination directory name by default. Pass
`--data project_name=calc` to set the Buckmod name explicitly. The name
may contain ASCII letters, digits, underscores, dots and hyphens. Start it
with a letter, digit or underscore. The application label and the C++
module name stay independent of the project name.

Copier selects the latest stable tag. Pass `--vcs-ref` with a reviewed
revision to select another release. For a local template use its checkout path
and `--vcs-ref HEAD`. The [Copier configuration](copier.yml) runs the project launcher
to resolve dependencies and verify the result.
For a manual review, use `--skip-tasks` in place of `--trust` and run
the two commands below after inspecting the generated files.

```sh
./buck2 mod resolve
./buck2 mod check
```

Commit the generated project, including `.copier-answers.yml`, `buck2`,
`.buckconfig`, `MODULE.bzl` and `.buckconfig.d/modules.lock`. Subsequent
checkouts can build directly. Keep machine settings in `.buckconfig.local`.

## Update a generated project

Start from a clean Git worktree. For updates between version tags, run
`uvx copier update --trust` in the generated project. Copier renders the
old and new versions and merges local edits. The template regenerates the
lock after the merge. If there are conflicts,
resolve them and rerun the two commands above. Review the diff and
run the tests before committing.

The root manifest uses a dedicated Starlark environment. Put shared values
above the final `module(...)` call. Source constructors are predeclared.
`./buck2 mod graph` and `./buck2 mod explain cxx_rules` inspect the installed
lock offline. Use `./buck2 mod check` to compare it with the declaration.

To update Git dependencies independently, change the commit IDs in
[MODULE.bzl](MODULE.bzl). To update Buck2, replace the executable `buck2`
file with the [launcher from the desired release](https://github.com/buckmod/buckmod/blob/main/docs/workspaces.md#pin-the-buck2-release).
Run `./buck2 mod resolve` and `./buck2 mod check` after
changing the launcher or Git pins. For published packages, follow the
[registry guide](https://github.com/buckmod/buckmod/blob/main/docs/workspaces.md#select-a-registry).
The optional Rust client imports missing records with `buckmod sync`.

The [root configuration](.buckconfig) registers BXL aliases. Run
`./buck2 bxl compdb -- --help` to see its arguments. When dropping
cpp_devtools, remove its aliases too. The toolchain supplies `explain`.

## Share the library

The consumer chooses the compiler and developer tools. Its Buck2 launcher
supplies the Prelude module rules. A [Git or Registry consumer](https://github.com/buckmod/buckmod/blob/main/docs/toolchains.md)
uses the public graph in the lock. The library's `dev_deps` stay in its own
workspace. Keep top-level loads in `PACKAGE` limited to local data and Prelude.
Buck2 resolves those loads before it evaluates the root check.

To verify the public target,
build an importer that depends on `calc//math:math`, substituting the
consumer's alias for `calc`.

## Configure the compiler

The launcher supplies `cxx_module` and `cxx_module_binary` through Prelude.
Call the rules directly in BUCK files and use `native.cxx_module` or
`native.cxx_module_binary` inside Starlark macros. An imported library
uses the same rules and configured toolchains as the root.

The root imports `cxx_rules` and `cpp_devtools` as development dependencies.
[PACKAGE](PACKAGE) registers the defaults and [modifier aliases](buck/config.bzl)
only at the workspace root. Use `-m release` to change the preset and
`-c cxx.compiler=gcc` to select GCC. Put machine-specific `[cxx]` settings
such as `llvm_prefix` or `gcc_prefix` in `.buckconfig.local`.

[The project bindings](buck/rules.bzl) pass explicit inputs to the toolchain
constructors. The [toolchains cell](buck/toolchains/.buckconfig) uses
`TOOLCHAINS` as its build file name. It [registers tools](buck/toolchains/TOOLCHAINS)
and [declares constraints](buck/toolchains/config/TOOLCHAINS) separately.
A recursive `BUCK` query on the imported library skips those registrations.

Keep `SDK = {}` in [buck/sdk.bzl](buck/sdk.bzl) for an installed compiler.
For [pinned SDKs](https://github.com/buckmod/rules_cpp_toolchain#pin-a-linux-sdk),
commit the selection and `buck/pins.json` together. A change to an SDK pin
takes effect at the next build. Changing a Git dependency requires `mod resolve`.
