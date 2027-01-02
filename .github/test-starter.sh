#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
./buck2 mod check
python3 -B -m unittest discover -s .github/tests -v
./buck2 bxl //examples/clangup/tests/clangup.bxl:test
python3 -B -m unittest discover -s examples/clangup/tests -v
python3 - <<'CHECK'
import configparser

lock = configparser.ConfigParser(interpolation=None)
lock.read(".buckconfig.d/modules.lock")
for name in ("cpp_devtools", "rules_cpp_toolchain"):
    assert lock["buckmod_packages"]["buckmod." + name] == "buckmod/" + name
    assert name not in lock["cells"]
CHECK
./buck2 test //app:smoke

# Both archive styles consume the same PIC compilation. Check the members
# themselves so an unstripped object cannot slip through the link inputs.
debug_archive=$(./buck2 build -m debug '//math:math[static]' --show-full-simple-output)
readelf -SW "$debug_archive" | grep -F '.debug_info' >/dev/null
for style in static static-pic; do
    archive=$(./buck2 build -m debug "//math:math[$style][stripped]" --show-full-simple-output)
    test "$(ar t "$archive" | wc -l)" -eq 2
    sections=$(readelf -SW "$archive")
    if [[ "$sections" == *".debug_info"* ]]; then
        echo "Module debug sections remain in $archive" >&2
        exit 1
    fi
done
./buck2 build -m release '//math:math[static][stripped]' //app:app

work=$(mktemp -d)
cleanup() {
    for project in "$work/"*-sample "$work/"*-inline; do
        if [[ -x "$project/buck2" ]]; then
            (cd "$project" && ./buck2 kill) >/dev/null 2>&1 || true
        fi
    done
    rm -rf "$work"
}
trap cleanup EXIT

# Use local tags so the update test exercises the current checkout before release.
export GIT_AUTHOR_NAME=Starter GIT_AUTHOR_EMAIL=starter@example.invalid
export GIT_COMMITTER_NAME=$GIT_AUTHOR_NAME GIT_COMMITTER_EMAIL=$GIT_AUTHOR_EMAIL
git init -q "$work/template"
git -c safe.directory="$PWD" archive HEAD | tar x -C "$work/template"
cd "$work/template"
git add .
git commit -qm 'Initial template'
git tag v0.1.0
copier copy --trust --defaults "$PWD" "$work/registry-sample"
copier copy --trust --defaults --data dependency_source=git "$PWD" "$work/git-sample"
copier copy --skip-tasks --defaults --data project_name=calc "$PWD" "$work/other"
grep -Fq '"calc",' "$work/other/MODULE.bzl"
for source in registry git; do
    plain="$work/$source-sample"
    for file in PACKAGE math/BUCK math/square.cc buck/toolchains/config/TOOLCHAINS; do
        cmp "$file" "$plain/$file"
    done
    inline="$work/$source-inline"
    setup=--skip-tasks
    if [[ -n ${BUCKMOD_REGISTRY:-} ]]; then setup=--trust; fi
    copier copy "$setup" --defaults -d dependency_source="$source" -d inline_tests=true "$PWD" "$inline"
    grep -Fxq 'inline_tests: true' "$inline/.copier-answers.yml"
    grep -Fq '"rules_mtest": "zhscn/mtest.rules@' "$inline/MODULE.bzl"
    grep -Fq '"mtest": "zhscn/mtest@' "$inline/MODULE.bzl"
    grep -Fq '@rules_mtest//:defs.bzl' "$inline/math/BUCK"
    grep -Fq 'unit_tests[on]' "$inline/PACKAGE"
    grep -Fq 'MTEST_CASE(' "$inline/math/square.cc"
    if [[ -n ${BUCKMOD_REGISTRY:-} ]]; then
        (
            cd "$inline"
            ./buck2 mod check
            ./buck2 test //...
            ./buck2 run //math:math-unit -- --list | grep -Fx 'multiply opposite signs'
            ./buck2 test //... -m release
            ./buck2 test //math:math-unit -m release -m unit_tests
        )
    fi
done
test ! -e "$work/other/.buckconfig.d/modules.lock"
if copier copy --skip-tasks --defaults --data 'project_name=bad name' "$PWD" "$work/bad" > "$work/invalid.log" 2>&1; then
    echo "Copier accepted an invalid Buckmod name" >&2
    exit 1
fi
grep -Fq 'Start with a letter' "$work/invalid.log"
if copier copy --skip-tasks --defaults --data dependency_source=unknown "$PWD" "$work/invalid" > "$work/source.log" 2>&1; then
    echo "Copier accepted an unknown dependency source" >&2
    exit 1
fi
grep -Fq "Invalid choice for 'dependency_source'" "$work/source.log"

check_source() {
    grep -Fxq "dependency_source: $1" .copier-answers.yml
    test -x ./buckmod
    cmp ./buckmod "$work/template/buckmod"
    ./buckmod unify --help >/dev/null
    ./buckmod --offline remove cpp_devtools --dry-run | grep -F '"cpp_devtools"' >/dev/null
    ./buck2 mod check
    python3 - "$1" "$work/template" <<'CHECK'
import configparser
import json
import sys
from pathlib import Path

source, template = sys.argv[1], Path(sys.argv[2])
path = Path(".buckconfig.d/modules.lock")
lock = configparser.ConfigParser(interpolation=None)
lock.read(path)
assert dict(lock["buckmod_packages"]) == {
    "buckmod." + name: "buckmod/" + name
    for name in ("cpp_devtools", "rules_cpp_toolchain")
}
if source == "registry":
    records = json.loads((template / "copier/records.json").read_text())
    line = next(line for line in path.read_text().splitlines() if line.startswith("# buckmod.records "))
    assert json.loads(line.removeprefix("# buckmod.records ")) == records
    assert set(lock["external_cells"].values()) == {"archive"}
    for release in records:
        assert f'"{release}"' in Path("MODULE.bzl").read_text()
else:
    pins = configparser.ConfigParser(interpolation=None)
    pins.read(template / path)
    assert set(lock["external_cells"].values()) == {"git"}
    assert dict(lock["buckmod_versions"]) == dict(pins["buckmod_versions"])
CHECK
}

for source in registry git; do
    project="$source-sample"
    cd "$work/$project"
    test -x ./buck2
    test ! -e .github
    test ! -e copier
    test ! -e records.json
    test ! -e copier.yml
    test ! -e examples
    test ! -e buck/pins.json
    grep -Fq "\"$project\"," MODULE.bzl
    cmp buck/sdk.bzl "$work/template/buck/sdk.bzl"
    check_source "$source"
    ./buck2 targets //math:math --json --output-attribute buck.type | grep -F "prelude//cxx/rules.bzl:cxx_module"
    ./buck2 bxl compdb -- --target root//app:app
    ./buck2 test //app:smoke -c cxx.compiler=gcc
    git init -q
    git add .
    git commit -qm 'Generated project'
    sed -i "s/\"$project\",/\"renamed\",/" MODULE.bzl
    sed -i 's/square(-7) != 49/square(-8) != 64/' app/main.cc
    git commit -qam 'Customize project and application'
done

echo 'Updated documentation.' >> "$work/template/README.md.jinja"
git -C "$work/template" commit -qam 'Extend project documentation'
git -C "$work/template" tag v0.2.0
for source in registry git; do
    project="$source-sample"
    cd "$work/$project"
    copier update --trust --defaults
    grep -Fq 'Updated documentation.' README.md
    grep -Fq '"renamed",' MODULE.bzl
    grep -Fq 'square(-8)' app/main.cc
    check_source "$source"
    ./buck2 bxl ci -- --target root//app:app --deps true
    ./buck2 test //app:smoke
done
