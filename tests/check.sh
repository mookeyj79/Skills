#!/usr/bin/env bash
# The repo's checks, the same ones CI runs. From the repo root:
#   tests/check.sh        lint, then tests
#   tests/check.sh lint   ShellCheck, plus the text checks
#   tests/check.sh text   SKILL.md frontmatter quoted (awk only)
#   tests/check.sh test   bats
set -u
cd "$(dirname "$0")/.." || exit 1

need() {
    command -v "$1" >/dev/null 2>&1 ||
        { echo "check: $1 is missing; install it from your package manager (sudo apt-get install $1, or brew install $1)" >&2; exit 1; }
}

lint() {
    need shellcheck
    shellcheck -x skills/*/*.sh tests/check.sh .githooks/pre-commit || return 1
    text
}

text() {
    # sbx parses SKILL.md frontmatter as strict YAML: an unquoted value with ": " or " #" in it
    # is rejected and the skill is skipped. Quote such values.
    if awk 'FNR == 1 { fm = ($0 == "---"); next }
            fm && $0 == "---" { fm = 0 }
            fm && match($0, /^[A-Za-z_-]+: /) {
                v = substr($0, RLENGTH + 1)
                if (v !~ /^["\047]/ && (v ~ /: / || v ~ / #/)) { print FILENAME ":" FNR ": " $0; bad = 1 }
            }
            END { exit !bad }' skills/*/SKILL.md; then
        echo "check: quote the value on the SKILL.md frontmatter lines above" >&2
        return 1
    fi
}

tests() {
    need bats
    bats tests/
}

case "${1:-all}" in
    lint) lint ;;
    text) text ;;
    test) tests ;;
    all)  lint && tests ;;
    *)    echo "usage: tests/check.sh [lint|text|test]" >&2; exit 2 ;;
esac
