#!/usr/bin/env bash
# Falsifier for the A3 (formatting) and E1 (self-contained) points of
# scripts/falsification-check.sh. Each point must be able to FAIL. A point
# that ends in `|| true` passes for every input, so this script fails on such
# a tree and passes once the wrapper is gone.
# Set FALSIF_SCRIPT to test another copy of the check script.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="${FALSIF_SCRIPT:-$SCRIPT_DIR/falsification-check.sh}"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-falsif-silent.XXXXXX")"
cleanup() {
    case "${WORK_DIR:-}" in
        ""|"/"|"/tmp"|"/home"|"/root") return 0 ;;
    esac
    if [ -d "$WORK_DIR" ]; then
        rm -rf "${WORK_DIR:?}"
    fi
}
trap cleanup EXIT

# Stub ruchy: every subcommand succeeds, except `fmt --check` on a file marked UNFORMATTED.
mkdir -p "$WORK_DIR/bin"
cat > "$WORK_DIR/bin/ruchy" <<'STUB'
#!/usr/bin/env bash
if [ "$1" = "fmt" ]; then
    for last; do :; done
    if grep -q UNFORMATTED "$last"; then exit 1; fi
fi
echo "stub output"
exit 0
STUB
chmod +x "$WORK_DIR/bin/ruchy"

printf 'fun main() {\n    println("hello")\n}\n' > "$WORK_DIR/clean.ruchy"
printf '// UNFORMATTED\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/unformatted.ruchy"
printf 'import std::io\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/imports.ruchy"

PASSED=0
FAILED=0

run_check() {
    (cd "$WORK_DIR" && PATH="$WORK_DIR/bin:$PATH" bash "$CHECK" "$WORK_DIR/$1" 2>&1) || true
}

expect() {
    local label="$1" output="$2" pattern="$3"
    if grep -qE "$pattern" <<<"$output"; then
        echo "PASS: $label"
        PASSED=$((PASSED + 1))
    else
        echo "FAIL: $label (no line matching: $pattern)"
        FAILED=$((FAILED + 1))
    fi
}

CLEAN_OUT="$(run_check clean.ruchy)"
expect "control: clean example passes A3" "$CLEAN_OUT" 'PASS.*A3:'
expect "control: clean example passes E1" "$CLEAN_OUT" 'PASS.*E1:'

UNFMT_OUT="$(run_check unformatted.ruchy)"
expect "A3 fails an unformatted example" "$UNFMT_OUT" 'FAIL.*A3:'

IMPORT_OUT="$(run_check imports.ruchy)"
expect "E1 fails an example with an import" "$IMPORT_OUT" 'FAIL.*E1:'

# An unreadable example is not scored: it is reported as missing, the same as an absent file.
printf 'import std::io\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/unreadable.ruchy"
chmod 000 "$WORK_DIR/unreadable.ruchy"
UNREAD_OUT="$(run_check unreadable.ruchy)"
expect "unreadable example is reported MISSING, not scored" "$UNREAD_OUT" 'MISSING:.*not readable'

# Run level: an unreadable example must make the whole run exit 1, as a missing one does.
UNREAD_RUN_EXIT="$(cd "$WORK_DIR" && PATH="$WORK_DIR/bin:$PATH" bash "$CHECK" "$WORK_DIR/unreadable.ruchy" >/dev/null 2>&1; echo $?)"
expect "run exits 1 on an unreadable example" "exit=$UNREAD_RUN_EXIT" '^exit=1$'

echo "falsification silent-pass: $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
