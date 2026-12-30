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
    assert lock["buckmod_packages"]["_bmr_buckmod__" + name] == "buckmod/" + name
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
    if [[ -x "$work/sample/buck2" ]]; then
        (cd "$work/sample" && ./buck2 kill) >/dev/null 2>&1 || true
    fi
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
copier copy --trust --defaults "$PWD" "$work/sample"
copier copy --skip-tasks --defaults --data project_name=calc "$PWD" "$work/other"
grep -Fq '"calc",' "$work/other/MODULE.bzl"
if copier copy --skip-tasks --defaults --data 'project_name=bad name' "$PWD" "$work/bad" > "$work/invalid.log" 2>&1; then
    echo "Copier accepted an invalid Buckmod name" >&2
    exit 1
fi
grep -Fq 'Start with a letter' "$work/invalid.log"

cd "$work/sample"
test -x ./buck2
./buck2 mod --help | grep -F resolve
test ! -e .github
test ! -e copier.yml
test ! -e examples
test ! -e buck/pins.json
grep -Fq '"sample",' MODULE.bzl
test -s .copier-answers.yml
cmp buck/sdk.bzl "$work/template/buck/sdk.bzl"
./buck2 targets //math:math --json --output-attribute buck.type | grep -F "prelude//cxx/rules.bzl:cxx_module"
test -s .buckconfig.d/modules.lock
./buck2 bxl compdb -- --help
./buck2 mod check
./buck2 test //app:smoke -c cxx.compiler=gcc
git init -q
git add .
git commit -qm 'Generated project'
sed -i 's/"sample",/"renamed",/' MODULE.bzl
sed -i 's/square(-7) != 49/square(-8) != 64/' app/main.cc
git commit -qam 'Customize project and application'

echo 'Updated documentation.' >> "$work/template/README.md.jinja"
git -C "$work/template" commit -qam 'Extend project documentation'
git -C "$work/template" tag v0.2.0
copier update --trust --defaults
./buck2 bxl compdb -- --help
grep -Fq 'Updated documentation.' README.md
grep -Fq '"renamed",' MODULE.bzl
grep -Fq 'square(-8)' app/main.cc
./buck2 mod check
./buck2 test //app:smoke
