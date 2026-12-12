#!/usr/bin/env bash
set -eu
export LC_ALL=C

expected='expected type(scope): description; allowed types: build, chore, ci, docs, feat, fix, perf, refactor, revert, style, test'
reject() { printf 'check-subject: %s\n' "$1" >&2; exit 1; }

if (( $# != 0 )); then
    printf 'check-subject: no arguments accepted\n' >&2
    exit 2
fi

# A NUL delimiter is rejected before Bash can discard it from the subject.
subject=''
if IFS= read -r -d '' subject; then
    reject "$expected"
fi
subject=${subject%$'\n'}
if [[ $subject == *$'\n'* || $subject == *$'\r'* || $subject == *[[:cntrl:]]* ]]; then
    reject "$expected"
fi
if [[ $subject == *$'\xc2'[$'\x80'-$'\x9f']* ]]; then
    reject "$expected"
fi

breaking='^(build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test)(\([a-z0-9][a-z0-9._/-]*\))?!:'
if [[ $subject =~ $breaking ]]; then
    reject 'major releases are disabled; drop the ! marker'
fi
valid='^(build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test)(\([a-z0-9][a-z0-9._/-]*\))?: [^ ].*$'
if [[ ! $subject =~ $valid ]]; then
    reject "$expected"
fi
