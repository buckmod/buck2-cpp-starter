# Buck2 C++ starter

This repository builds a C++ application that imports the `math` module.
Clone it to try the example, or use Copier to create a project with its own
[Buckmod](https://github.com/buckmod/buckmod) name and lock. Each project
includes two DotSlash launchers.

- [`./buck2`](buck2) pins [Buck2 2027-01-01.1](https://github.com/buckmod/buck2/releases/tag/2027-01-01.1)
  with Prelude, C++ module rules and the resolver.
- [`./buckmod`](buckmod) pins [Buckmod CLI v0.2.0](https://github.com/buckmod/buckmod/releases/tag/v0.2.0)
  for registry access, dependency edits and version unification.

Copier defaults to published Registry packages. The checkout doubles as the
Git example and pins both development packages in [MODULE.bzl](MODULE.bzl).

## Run the example

Install Git, [DotSlash](https://dotslash-cli.com/), Python 3.11+ and a local
C++ toolchain. The default Clang configuration uses clang-scan-deps,
libc++ and LLD. DotSlash downloads each tool on first use. Buck2 fetches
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

### Choose a dependency source

Copier offers two choices for `dependency_source`. Both declare
`cxx_rules` and `cpp_devtools` as root development dependencies. The
`cxx_rules` alias refers to package `buckmod/rules_cpp_toolchain` in both
cases. Run `./buck2 mod explain cxx_rules` to see its canonical cell
`buckmod.rules_cpp_toolchain` and selected source.

| Choice | What goes into the generated manifest | How Buck2 obtains the code |
| --- | --- | --- |
| `registry` (default) | Exact `owner/package@version` selectors | Downloads archives from the official Registry and checks their SHA-256 digests |
| `git` | Git URLs and full commit IDs from this checkout | Fetches the selected Git revisions |

To use Git, run the following command from the parent directory.

```sh
uvx copier copy --trust --defaults --data dependency_source=git gh:buckmod/buck2-cpp-starter my-app
```

Omit `--defaults` to choose interactively. Copier saves the choice in
`.copier-answers.yml` for future updates. It selects the latest stable
template tag. Pass `--vcs-ref` to select a reviewed revision.

For the default Registry project, each template release supplies the [exact release
records](copier/records.json) for its [manifest](MODULE.bzl.jinja).
The [setup task](copier/resolve.py) passes a temporary copy to
`./buck2 mod resolve --records`. Buck2 records the selected URLs and
digests in the project lock. Initialization needs only the bundled
resolver. The first build still needs access to the archives.

For a manual review, use `--skip-tasks` in place of `--trust`. After
inspection, run `./buckmod sync` for Registry projects or `./buck2 mod resolve`
for Git projects, then run `./buck2 mod check`. To use the bundled records
directly, run `python3 /path/to/starter/copier/resolve.py registry` from
the project root with a matching template checkout.

Commit the generated project, including `.copier-answers.yml`, `buck2`, `buckmod`,
`.buckconfig`, `MODULE.bzl` and `.buckconfig.d/modules.lock`. Subsequent
checkouts can build directly. Keep machine settings in `.buckconfig.local`.

### Enable inline tests

Set `inline_tests=true` to test a private helper inside
`math/square.cc`. The option defaults to false. Both dependency sources
use `./buckmod sync` for inline projects. Select a registry containing
`zhscn/mtest.rules@0.1.0` and `zhscn/mtest@0.1.0`. For the Registry
toolchain option it must also include the [compiler and developer tool records](copier/records.json).

To try a local package set, run these commands from the starter checkout.
Set `MTEST` and `BUCKMOD` to the corresponding source directories.

```sh
python3 "$MTEST/tools/packages.py" --buckmod "$BUCKMOD" --include-records copier/records.json
python3 -m http.server 8137 --bind 127.0.0.1 --directory "$MTEST/out"
```

From another terminal in the parent directory, select that registry and
the local template. Keep the server available for new archive downloads.
A lock generated this way points to the local server.

```sh
BUCKMOD_REGISTRY=http://127.0.0.1:8137 uvx copier copy --trust --defaults --vcs-ref HEAD -d inline_tests=true ./buck2-cpp-starter calc
cd calc
./buck2 test //...
./buck2 test //... -m release
./buck2 test //math:math-unit -m release -m unit_tests
```

The shared build file loads `@rules_mtest//:defs.bzl` through a normal
dependency. The C++ runtime belongs to `dev_deps`. When another workspace
imports the library, it needs only the rule package. Debug enables inline
tests by default. Release and fastbuild run the public smoke test alone.
Append `-m unit_tests` or `-m no_unit_tests` to override the preset.

## Update a generated project

Start from a clean Git worktree. Review the new tag, then run
`uvx copier update --trust`. Copier merges local edits before regenerating
and checking the lock. Resolve any conflicts in the manifest, import
missing Registry records with `./buckmod sync` if needed, and run
`./buck2 mod resolve` and `./buck2 mod check`. Inspect the diff and run
the tests before committing.

The root manifest uses a dedicated Starlark environment. Put shared values
above the final `module(...)` call. Source constructors are predeclared.
`./buck2 mod graph` and `./buck2 mod explain cxx_rules` inspect the installed
lock offline. Use `./buck2 mod check` to compare it with the declaration.

The project's [Buckmod CLI](https://github.com/buckmod/buckmod/blob/main/docs/cli.md)
can update packages independently of the template. Check releases with
`./buckmod outdated` and review changes with `./buckmod update --dry-run`.
Preview [root overrides](https://github.com/buckmod/buckmod/blob/main/docs/cli.md#unify-version-requests)
for conflicting packaging revisions with `./buckmod unify --dry-run`.
Registry `add` and `update` include these proposals in the same diff.
After editing Registry versions by hand, run `./buckmod sync`. For Git,
preview a revision with `./buckmod update cxx_rules --rev "$COMMIT" --dry-run`,
or edit the commit IDs and run `./buck2 mod resolve`.

To upgrade the CLI, replace `./buckmod` with the executable launcher from
a [CLI release](https://github.com/buckmod/buckmod/releases) and verify
`./buckmod --version`. The project lock stays valid. To update Buck2,
replace the [launcher](https://github.com/buckmod/buckmod/blob/main/docs/workspaces.md#pin-the-buck2-release)
and run `./buck2 mod resolve`. Check the result with `./buck2 mod check`.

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

Buck2 supplies `cxx_module` and `cxx_module_binary` through Prelude.
Call the rules directly in BUCK files and use `native.cxx_module` or
`native.cxx_module_binary` inside Starlark macros. An imported library
uses the same rules and configured toolchains as the root.

The root imports `cxx_rules` and `cpp_devtools` as development dependencies.
[PACKAGE](PACKAGE) registers the defaults and [modifier aliases](buck/config.bzl)
only at the workspace root. Use `-m release` to change the preset and
`-c cxx.compiler=gcc` to select GCC. Put machine-specific `[cxx]` settings
such as `llvm_prefix` or `gcc_prefix` in `.buckconfig.local`.

### Combine build settings

The [configuration model](https://github.com/buckmod/rules_cpp_toolchain/blob/main/README.md#configuration-model)
explains how Buck2 applies modifiers. The starter defines the following
presets in [buck/config.bzl](buck/config.bzl). Use `-m opt` to change
optimization alone or `-m release` to apply the complete release preset.

| Preset | Optimization | Debug info | Assertions | Clang libc++ hardening | LTO |
| --- | --- | --- | --- | --- | --- |
| `debug` (default) | Off | Full | On | Debug | Off |
| `fastbuild` | Off | Off | On | Debug | Off |
| `release` | Speed | Off | Off | Fast | Thin with Clang, full with GCC |

```sh
./buck2 build //app:app -m release -m symbols -m no_lto
./buck2 test //app:smoke -m asan -m ubsan
./buck2 bxl explain -m release -m size -- --target root//app:app
```

Use `-m assertions` to keep assertions in a release build. ASan, TSan,
LSan and MSan share one setting. UBSan has its own switch.
`-m no_sanitize` clears both. Linux Clang can use `-m split_dwarf`
with LTO off. `-m symbols` and `-m no_symbols` select other values of
the same debug information setting.

Define project aliases in [PACKAGE](PACKAGE) with `cpp_config`, for
example `aliases = {"production": ["release", "no_rtti"]}`. The compiler
receives the resulting values. [Project bindings](buck/rules.bzl)
choose the compiler, C++23, the `project_options` defaults and the matching
Prelude module tools. Override options in `cpp_toolchains(...)` in
[buck/toolchains/TOOLCHAINS](buck/toolchains/TOOLCHAINS). That file also
registers Python, genrule and test tools. The [configuration package](buck/toolchains/config/TOOLCHAINS)
declares the constraints and default platform.

The [system adapter](buck/system.bzl) uses an installed compiler or an
explicit compiler distribution. For MSan, supply an instrumented runtime
to the Clang registration. The [optional clangup example](examples/clangup/README.md)
adds pinned Linux SDKs and builds instrumented libc++ on demand.

## Refresh the template pins

To refresh the template, update the exact selectors in
[`MODULE.bzl.jinja`](MODULE.bzl.jinja), then run `./buckmod sync` in a
reviewed Registry project with those selectors. Copy the JSON object
from the `# buckmod.records` line of its lock into
[`copier/records.json`](copier/records.json). The lifecycle test compares
these records with the generated lock. Maintain the Git pins separately
in [`MODULE.bzl`](MODULE.bzl).
