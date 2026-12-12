#!/usr/bin/env bash
set -euo pipefail

script_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
checker=${SUBJECT_TEST_SCRIPT:-$script_dir/check-subject.sh}
test_shell=${SUBJECT_TEST_SHELL:-bash}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/upkeep-oci-subject-test.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
expected='expected type(scope): description; allowed types: build, chore, ci, docs, feat, fix, perf, refactor, revert, style, test'
breaking='major releases are disabled; drop the ! marker'

fail() { printf 'FAIL %s: %s\n' "$name" "$*" >&2; exit 1; }
run_case() {
    local name=$1 subject=$2 expected_status=$3 expected_error=${4:-} status=0 stderr
    shift 4
    if [[ -n ${SUBJECT_TEST_CASE:-} && $name != "$SUBJECT_TEST_CASE" ]]; then return; fi
    if [[ $name == nul ]]; then
        printf 'fix: x\0y\n' > "$tmp/input"
    else
        printf '%s' "$subject" > "$tmp/input"
    fi
    "$test_shell" "$checker" "$@" < "$tmp/input" > "$tmp/stdout" 2> "$tmp/stderr" || status=$?
    [[ $status == "$expected_status" ]] || fail "status $status, expected $expected_status"
    [[ ! -s $tmp/stdout ]] || fail 'unexpected stdout'
    if [[ $expected_status == 0 ]]; then
        [[ ! -s $tmp/stderr ]] || fail 'unexpected stderr'
    else
        stderr=$(< "$tmp/stderr")
        [[ $stderr == *"$expected_error"* ]] || fail "wrong stderr: $stderr"
        [[ $stderr != *$'\n'* ]] || fail 'expected one reason line'
        printf '%s\n' "$stderr" > "$tmp/expected-stderr"
        cmp -s "$tmp/expected-stderr" "$tmp/stderr" || fail 'expected one newline-terminated reason'
    fi
    printf 'PASS %s\n' "$name"
}

for type in build chore ci docs feat fix perf refactor revert style test; do
    run_case "type-$type" "$type: x"$'\n' 0 ''
done
run_case fix-empty-tags $'fix: handle empty tags\n' 0 ''
run_case feat-deps $'feat(deps): add x\n' 0 ''
run_case build-deps $'build(deps): bump github.com/go-git/go-git/v5 from 5.16.3 to 5.19.2\n' 0 ''
run_case docs-homebrew $'docs: list Homebrew first under install\n' 0 ''
run_case description-bang $'fix: handle ! in names\n' 0 ''
run_case scope-slash $'chore(ci/cd): x\n' 0 ''
run_case scope-characters $'fix(a0._/-): x\n' 0 ''
run_case scope-digit $'fix(0): x\n' 0 ''
run_case description-spaces $'fix: x  y \n' 0 ''
run_case description-unicode $'fix: caf\xc3\xa9\n' 0 ''
# A final newline is optional, so a complete subject at EOF is valid.
run_case no-trailing-newline 'fix: x' 0 ''
run_case breaking-feat $'feat!: x\n' 1 "$breaking"
run_case breaking-scope $'fix(api)!: x\n' 1 "$breaking"
run_case breaking-docs $'docs!: x\n' 1 "$breaking"
run_case breaking-empty-description $'fix!:\n' 1 "$breaking"
run_case uppercase-type $'Fix: x\n' 1 "$expected"
run_case unknown-type $'feature: x\n' 1 "$expected"
run_case no-colon $'fix x\n' 1 "$expected"
run_case no-space $'fix:x\n' 1 "$expected"
run_case two-spaces $'fix:  x\n' 1 "$expected"
run_case empty-description $'fix: \n' 1 "$expected"
run_case empty-scope $'fix(): x\n' 1 "$expected"
run_case uppercase-scope $'fix(API): x\n' 1 "$expected"
run_case space-before-scope $'fix (api): x\n' 1 "$expected"
run_case scope-leading-dot $'fix(.api): x\n' 1 "$expected"
run_case scope-leading-slash $'fix(/api): x\n' 1 "$expected"
run_case scope-leading-underscore $'fix(_api): x\n' 1 "$expected"
run_case scope-leading-dash $'fix(-api): x\n' 1 "$expected"
run_case scope-invalid-character $'fix(a+b): x\n' 1 "$expected"
run_case leading-space $' fix: x\n' 1 "$expected"
run_case merge-title $'Merge pull request #1 from a/b\n' 1 "$expected"
run_case revert-title $'Revert "fix: x"\n' 1 "$expected"
run_case empty-input '' 1 "$expected"
run_case blank-line $'\n' 1 "$expected"
run_case two-lines $'fix: x\nfix: y\n' 1 "$expected"
run_case extra-newline $'fix: x\n\n' 1 "$expected"
run_case carriage-return $'fix: x\r\n' 1 "$expected"
run_case tab $'fix: x\ty\n' 1 "$expected"
run_case nul '' 1 "$expected"
for code in {1..31} 127; do
    printf -v octal '%03o' "$code"
    printf -v control '%b' "\\$octal"
    run_case "control-$code" "fix: x${control}y"$'\n' 1 "$expected"
done
for code in {128..159}; do
    printf -v octal '%03o' "$code"
    printf -v control '%b' "\\302\\$octal"
    run_case "unicode-control-$code" "fix: x${control}y"$'\n' 1 "$expected"
done
run_case argument $'fix: x\n' 2 'no arguments accepted' extra
run_case empty-argument $'fix: x\n' 2 'no arguments accepted' ''
