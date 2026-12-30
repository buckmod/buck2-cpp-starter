# Use a clangup SDK in a Linux workspace

Use this adapter to pin the host Clang, target sysroots and matching
libc++ builds. The [starter](../../README.md) uses an installed compiler
by default. Copier leaves this example in the template repository.

## Enable the adapter

Check out the same starter revision beside the generated project as
`buck2-cpp-starter`. From the project root, copy the adapter once.

```sh
cp -R ../buck2-cpp-starter/examples/clangup/buck/. buck/
```

In `buck/rules.bzl` change the load of `compiler_inputs` to the following.

```python
load(":clangup.bzl", "compiler_inputs")
```

Keep `buck/system.bzl` for the installed compiler fallback. The root
`PACKAGE` loads only local presets, profile data and Prelude. The
toolchains cell loads the provider through the root bindings.

## Pin a Linux SDK

Generate `buck/pins.json` from exact revisions with the
[pin generator](clangup_index.py). It checks the manifest digests
and artifact metadata against the selected releases.

```sh
python3 ../buck2-cpp-starter/examples/clangup/clangup_index.py \
  clang@23.1.8-1 libcxx@23.1.8-1 el7@2026.12.1-1 el8@2026.12.1-1 > buck/pins.json
```

Set `buck/sdk.bzl` to select a host compiler and target profiles.

```python
SDK = dict(
    compiler = "clang@23.1.8-1",
    runtime = "libcxx@23.1.8-1",
    host = "x86_64-unknown-linux-gnu",
    targets = {
        "host": struct(triple = "x86_64-unknown-linux-gnu", sysroot = "el7@2026.12.1-1"),
        "arm": struct(triple = "aarch64-unknown-linux-gnu", sysroot = "el8@2026.12.1-1"),
    },
)
```

Commit both files. In the starter, `declare_sdk_platforms` creates a platform
for each profile. The project aliases the first one to `toolchains//config:default`.
`./buck2 build -m arm //app:app` selects the ARM64 profile.

The [release selector](buck/releases.bzl) checks host and target
compatibility. The [input rules](buck/inputs.bzl) choose the appropriate
archives and let Prelude share each download across configurations.
The [compiler adapter](buck/clangup.bzl) supplies compiler options
and `CxxRuntimeInfo` targets. Use `linkage = "shared"` for a shared
C++ runtime. Package its libraries for deployment.

With `source = True` or no compatible binary, the adapter builds libc++
from source. On a supported GNU profile, `-m msan` builds an instrumented
runtime using the matching prebuilt or source-built seed. The adapter
fixes runtime build options independently of application settings.
The runtime dependency retains its SDK and platform. Its `-B` paths
precede project search paths so that `import std` uses the selected
runtime's module manifest.

```sh
./buck2 build //app:app -m host -m build_runtime
./buck2 build //app:app -m host -m msan
./buck2 bxl explain -m host -m msan -- --target root//app:app
```

Use `./buck2 mod explain cxx_rules` for the rules revision. SDK edits
take effect on the next Buck2 invocation and leave the module lock unchanged.
Commit the adapter, its registration and both SDK files together.

## Host tools in cross builds

The [configuration model](https://github.com/buckmod/rules_cpp_toolchain/blob/main/README.md#configuration-model)
distinguishes the target platform from the execution platform. Select
the target SDK for the application and a host SDK for build tools.
An executable used by a `genrule` through `$(exe :codegen)`, such as a
FlatBuffers generator, runs with a GNU SDK matching the Linux host CPU.
Register a native profile alongside the cross profile. A single native match is
selected regardless of declaration order. If several profiles match,
select one by name in the root configuration.

```ini
[cxx]
host_sdk = host
```

A workspace with only cross profiles can build targets that need no C++
execution dependencies. Inspect the generator and target profiles together
with `./buck2 cquery 'filter("toolchains//:cxx$",deps(//gen:target))' -m arm --json --output-attribute runtime_info`.
The first profile remains the default for target code.

## SDK tests

Run these commands from the starter checkout on x86-64 Linux.

```sh
./buck2 bxl //examples/clangup/tests/clangup.bxl:test
python3 -B -m unittest discover -s examples/clangup/tests -v
```

The default suite uses staged metadata and checks configuration projection
and host tool selection. The integration tests use environment variables
to locate the SDK artifacts.

To also compile runtimes, set `LLVM_PREFIX`, `SDK_SYSROOT`,
`SDK_RUNTIME_PREFIX` and `SDK_RUNTIME_SOURCES` to absolute paths to a
matching clangup Linux Clang installation, GNU sysroot, extracted
libc++ runtime and runtime sources. The source can be a directory or
tar archive. Set `SDK_RUNTIME_JOBS` to control parallelism. The same test
command checks static and shared linking, inspects the standard module
inputs and runs both initialized and deliberately uninitialized MSan probes.

To run the cross-generator probe on x86-64 Linux, use the same
`LLVM_PREFIX`. Set `SDK_HOST_SYSROOT` and `SDK_HOST_RUNTIME` to the
x86-64 EL7 and libc++ archives, and `SDK_ARM_SYSROOT` and
`SDK_ARM_RUNTIME` to the AArch64 EL8 and libc++ archives. Use the
published `.tar.zst` files for these four variables.

```sh
python3 -m unittest discover -s examples/clangup/tests -v -k test_cross_generator
```

The first profile targets ARM64. The generator requires x86-64 at
compile time and runs on the host. The application includes the generated
header and requires AArch64. The test checks its ELF machine field.
