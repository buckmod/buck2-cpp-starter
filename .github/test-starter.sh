#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
./buck2 mod check
./buck2 test //app:smoke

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
git -c safe.directory="$PWD" show v0.1.0:.buckconfig.d/buckmod-commands > "$work/commands"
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
grep -Fq '"sample",' MODULE.bzl
test -s .copier-answers.yml
test -s .buckconfig.d/modules.lock
./buck2 cpp --help | grep -F compdb
./buck2 mod check
test ! -e .buckconfig.d/buckmod-commands
./buck2 test //app:smoke -c rules_cppm.compiler=gcc
git init -q
git add .
git commit -qm 'Generated project'
sed -i 's/"sample",/"renamed",/' MODULE.bzl
sed -i 's/square(-7) != 49/square(-8) != 64/' app/main.cc
# Reproduce v0.1.0's generated file, which Copier excluded from the template.
cp "$work/commands" .buckconfig.d/buckmod-commands
git add .buckconfig.d/buckmod-commands
git commit -qam 'Customize project and application'

echo 'Updated documentation.' >> "$work/template/README.md.jinja"
git -C "$work/template" commit -qam 'Extend project documentation'
git -C "$work/template" tag v0.2.0
copier update --trust --defaults
test ! -e .buckconfig.d/buckmod-commands
./buck2 cpp --help | grep -F compdb
grep -Fq 'Updated documentation.' README.md
grep -Fq '"renamed",' MODULE.bzl
grep -Fq 'square(-8)' app/main.cc
./buck2 mod check
./buck2 test //app:smoke
