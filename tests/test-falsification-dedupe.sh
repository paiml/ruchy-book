#!/usr/bin/env bash
# Falsifier for the ruchy-call reuse in scripts/falsification-check.sh.
#   (a) no ruchy subcommand runs twice on one example;
#   (b) a result that failed once still fails when a later point reuses it;
#   (c) stdout and exit code match the pre-reuse script (pinned commit) on the same fixtures.
# Set FALSIF_SCRIPT to test another copy of the check script.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
CHECK="${FALSIF_SCRIPT:-$REPO_DIR/scripts/falsification-check.sh}"
# Last commit that changed falsification-check.sh before ruchy-call reuse.
BASELINE_SHA=4e9fde0d51896652e4531ca25723af257a002930

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-falsif-dedupe.XXXXXX")"
trap 'rm -rf "${WORK_DIR:?}"' EXIT

PASSED=0
FAILED=0
expect() {
    # expect <label> <output> <pattern>
    if grep -qE "$3" <<<"$2"; then
        echo "PASS: $1"
        PASSED=$((PASSED + 1))
    else
        echo "FAIL: $1 (no line matching: $3)"
        FAILED=$((FAILED + 1))
    fi
}

BASELINE="$WORK_DIR/baseline-check.sh"
if ! git -C "$REPO_DIR" show "$BASELINE_SHA:scripts/falsification-check.sh" >"$BASELINE" 2>/dev/null; then
    echo "FAIL: baseline $BASELINE_SHA unavailable in this checkout (needs git history)"
    exit 1
fi

# Fake ruchy: logs each subcommand call and picks its result from markers in the file.
# FAILME: check and run fail. WARNSPLIT: lint warns on stdout, notes on stderr, exit 0.
# LINTFAIL: lint prints clean text, exit 1. FLAKY: check fails on its first call only.
FAKE_DIR="$WORK_DIR/fake"
mkdir -p "$FAKE_DIR/bin"
export FAKE_LOG="$FAKE_DIR/calls.log" FAKE_DIR
cat > "$FAKE_DIR/bin/ruchy" <<'STUB'
#!/usr/bin/env bash
sub="$1"
[ "$sub" = "--version" ] && { echo "ruchy fake-0.0.0"; exit 0; }
for last; do :; done
file="$last"
printf '%s %s\n' "$sub" "$file" >> "$FAKE_LOG"
case "$sub" in
    check)
        if grep -q FLAKY "$file"; then
            seen="$FAKE_DIR/seen-$(basename "$file")"
            [ -e "$seen" ] && exit 0
            touch "$seen"; echo "error: flaky first call" >&2; exit 1
        fi
        grep -q FAILME "$file" && { echo "error: parse" >&2; exit 1; }
        ;;
    run)
        grep -q FAILME "$file" && { echo "panic" >&2; exit 1; }
        echo "hello"
        ;;
    lint)
        grep -q WARNSPLIT "$file" && { echo "warning: unused x"; echo "note: all good" >&2; exit 0; }
        grep -q LINTFAIL "$file" && { echo "clean text"; exit 1; }
        ;;
    transpile) echo "fn main() {}" ;;
esac
exit 0
STUB
chmod +x "$FAKE_DIR/bin/ruchy"

FIX="$WORK_DIR/fixtures"
mkdir -p "$FIX"
body='fun main() {\n    println("hello")\n}\n'
printf "$body" > "$FIX/pass.ruchy"
printf "// FAILME\n$body" > "$FIX/failme.ruchy"
printf "// WARNSPLIT\n$body" > "$FIX/warnsplit.ruchy"
printf "// LINTFAIL\n$body" > "$FIX/lintfail.ruchy"
printf "// FLAKY\n$body" > "$FIX/flaky.ruchy"

run_check() {
    # run_check <script> <example>...: prints the check's output, then exit=N.
    local script="$1"
    shift
    (cd "$WORK_DIR" && PATH="$FAKE_DIR/bin:$PATH" bash "$script" "$@" 2>&1)
    echo "exit=$?"
}

# (a) Each subcommand runs at most once per example.
: > "$FAKE_LOG"
run_check "$CHECK" "$FIX/pass.ruchy" >/dev/null
DUPES="$(sort "$FAKE_LOG" | uniq -d)"
if [ -z "$DUPES" ]; then
    echo "PASS: (a) no ruchy call repeats for one example"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: (a) repeated ruchy calls: $DUPES"
    FAILED=$((FAILED + 1))
fi
for sub in check lint fmt run transpile compile; do
    n="$(grep -cxF "$sub $FIX/pass.ruchy" "$FAKE_LOG")"
    if [ "$n" = "1" ]; then
        echo "PASS: (a) $sub runs once for one example"
        PASSED=$((PASSED + 1))
    else
        echo "FAIL: (a) $sub runs $n times for one example (want 1)"
        FAILED=$((FAILED + 1))
    fi
done

# (b) A failure must still fail when its result is reused.
FAIL_OUT="$(run_check "$CHECK" "$FIX/failme.ruchy")"
expect "(b) failing check FAILs (A1)" "$FAIL_OUT" 'FAIL.*\(5 pts\): A1:'
expect "(b) reused failing check FAILs (A4)" "$FAIL_OUT" 'FAIL.*\(5 pts\): A4:'
expect "(b) reused failing check FAILs (B4)" "$FAIL_OUT" 'FAIL.*\(5 pts\): B4:'
expect "(b) reused failing run FAILs (C5)" "$FAIL_OUT" 'FAIL.*\(5 pts\): C5:'
expect "(b) reused failing run FAILs (E4)" "$FAIL_OUT" 'FAIL.*\(2 pts\): E4:'
FLAKY_OUT="$(run_check "$CHECK" "$FIX/flaky.ruchy")"
expect "(b) check failed once: first point FAILs (A1)" "$FLAKY_OUT" 'FAIL.*\(5 pts\): A1:'
expect "(b) check failed once: reused point FAILs (A4)" "$FLAKY_OUT" 'FAIL.*\(5 pts\): A4:'
expect "(b) check failed once: reused point FAILs (B3)" "$FLAKY_OUT" 'FAIL.*\(5 pts\): B3:'
WARN_OUT="$(run_check "$CHECK" "$FIX/warnsplit.ruchy")"
expect "(b) reused lint keeps stderr: A2 PASSes on a note" "$WARN_OUT" 'PASS.*\(5 pts\): A2:'
LINT_OUT="$(run_check "$CHECK" "$FIX/lintfail.ruchy")"
expect "(b) reused lint keeps exit 1: A2 FAILs" "$LINT_OUT" 'FAIL.*\(5 pts\): A2:'
expect "(b) reused lint keeps exit 1: B5 FAILs" "$LINT_OUT" 'FAIL.*\(5 pts\): B5:'

# (c) Same output and exit code as the pinned script on the same fixtures.
ARGS=("$FIX/pass.ruchy" "$FIX/failme.ruchy" "$FIX/warnsplit.ruchy" "$FIX/lintfail.ruchy")
if [ "$(run_check "$BASELINE" "${ARGS[@]}")" = "$(run_check "$CHECK" "${ARGS[@]}")" ]; then
    echo "PASS: (c) output and exit code match the pinned script"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: (c) output or exit code differs from the pinned script"
    FAILED=$((FAILED + 1))
fi
MISSING_OUT="$(run_check "$CHECK" "$FIX/pass.ruchy" "$FIX/absent.ruchy")"
expect "(c) a missing example still fails the run" "$MISSING_OUT" '^exit=1$'

echo "falsification dedupe: $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
