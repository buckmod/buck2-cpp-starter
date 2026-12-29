# Buck2 C++ starter

This repository builds a C++ application that imports the `math` module.
Clone it to try the example, or use Copier to create a project with its own
[Buckmod](https://github.com/buckmod/buckmod) name and lock. The checked-in
DotSlash launcher selects Buck2 and its bundled resolver. The project
pins the module rules, toolchain and developer tools to Git commits in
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
`-c rules_cppm.compiler=gcc` to the run and test commands.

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

Copier selects the latest stable tag. Pass `--vcs-ref v0.5.1` before the
URL to reproduce that release. For a local template use its checkout path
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

To update Git dependencies independently, change the commit IDs in
[MODULE.bzl](MODULE.bzl). The launcher selects Buck2, Prelude and the
bundled resolver. Run `./buck2 mod resolve` and `./buck2 mod check` after
changing the launcher or Git pins. For published packages, follow the
[registry guide](https://github.com/buckmod/buckmod/blob/main/docs/workspaces.md#select-a-registry).
The optional Rust client imports missing records with `buckmod sync`.

The [root configuration](.buckconfig) registers BXL aliases. Run
`./buck2 bxl compdb -- --help` to see its arguments. When dropping
cpp_devtools, remove its aliases too. The toolchain supplies `explain`.

## Share the library

Keep `platform = ["prelude", "toolchains"]` in [MODULE.bzl](MODULE.bzl).
The library needs those cells when another project loads `PACKAGE`.
A [Git consumer](https://github.com/buckmod/buckmod/blob/main/docs/workspaces.md#share-a-library-through-git)
reads the public dependencies from the committed lock and chooses its own
toolchain, development tools and overrides. To verify the public target,
build an importer that depends on `calc//math:math`, substituting the
consumer's alias for `calc`.

## Keep shared rules aligned

In `MODULE.bzl`, each key names a local alias. The `package` argument
identifies a Git dependency across workspaces. Keep `buckmod/rules_cppm`
and its revision consistent so libraries and their consumer share one
set of providers. The root selects the toolchain and development tools.

The starter includes [the SDK adapter](buck/clangup.bzl) because the
manifest loads before the toolchain cell exists. For a pinned
[Clangup SDK](https://github.com/buckmod/buckmod/blob/main/docs/toolchains.md#use-direct-sources),
load `clangup` and `sdk` from `//buck:clangup.bzl`. When updating the
toolchain, set `REV` to its commit in a sibling checkout and review the
updated adapter.

```sh
git -C ../rules_cpp_toolchain show "$REV:clangup.bzl" > buck/clangup.bzl.tmp &&
  mv buck/clangup.bzl.tmp buck/clangup.bzl
./buck2 mod resolve
./buck2 mod check
```
