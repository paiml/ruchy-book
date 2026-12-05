#!/usr/bin/env bash
# RED/GREEN test suite for scripts/falsification-check.sh redundant-invocation & parallelism optimization.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
REAL_RUCHY="$(command -v ruchy)"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-speed-test.XXXXXX")"
cleanup() {
    case "${WORK_DIR:-}" in
        ""|"/"|"/tmp"|"/home"|"/root") return 0 ;;
    esac
    if [ -d "$WORK_DIR" ]; then
        rm -rf "${WORK_DIR:?}"
    fi
}
trap cleanup EXIT

PASSED=0
FAILED=0

# Build a counting shim for ruchy so we measure exact subprocess calls per example
SHIM_BIN="$WORK_DIR/bin"
LOG_FILE="$WORK_DIR/ruchy_calls.log"
mkdir -p "$SHIM_BIN"
cat > "$SHIM_BIN/ruchy" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\${1:-}" >> "$LOG_FILE"
exec "$REAL_RUCHY" "\$@"
EOF
chmod +x "$SHIM_BIN/ruchy"

SAMPLE="$WORK_DIR/sample.ruchy"
printf 'fun main() {\n    println("hello")\n}' > "$SAMPLE"

RUN_DIR="$WORK_DIR/run"
mkdir -p "$RUN_DIR"
: > "$LOG_FILE"
(cd "$RUN_DIR" && PATH="$SHIM_BIN:$PATH" bash "$REPO_ROOT/scripts/falsification-check.sh" "$SAMPLE" >/dev/null 2>&1 || true)

CHECK_CALLS="$(grep -c '^check$' "$LOG_FILE" || true)"
LINT_CALLS="$(grep -c '^lint$' "$LOG_FILE" || true)"
RUN_CALLS="$(grep -c '^run$' "$LOG_FILE" || true)"
COMPILE_CALLS="$(grep -c '^compile$' "$LOG_FILE" || true)"

assert_le() {
    local label="$1"
    local got="$2"
    local max="$3"
    if [ "$got" -le "$max" ] && [ "$got" -ge 1 ]; then
        echo "PASS: $label ($got <= $max)"
        PASSED=$((PASSED + 1))
    else
        echo "FAIL: $label (got $got, expected 1..$max)"
        FAILED=$((FAILED + 1))
    fi
}

assert_le "ruchy check called once per example" "$CHECK_CALLS" 1
assert_le "ruchy lint called once per example" "$LINT_CALLS" 1
assert_le "ruchy compile called once per example" "$COMPILE_CALLS" 1
assert_le "ruchy run called at most twice per example (exec + reproducibility)" "$RUN_CALLS" 2

# Verify multi-file run with FALSIFY_JOBS=4 tests all files accurately and leaves no a.out
cp "$SAMPLE" "$WORK_DIR/s1.ruchy"
cp "$SAMPLE" "$WORK_DIR/s2.ruchy"
cp "$SAMPLE" "$WORK_DIR/s3.ruchy"
cp "$SAMPLE" "$WORK_DIR/s4.ruchy"
PAR_DIR="$WORK_DIR/par"
mkdir -p "$PAR_DIR"
PAR_OUT="$(cd "$PAR_DIR" && FALSIFY_JOBS=4 bash "$REPO_ROOT/scripts/falsification-check.sh" \
    "$WORK_DIR/s1.ruchy" "$WORK_DIR/s2.ruchy" "$WORK_DIR/s3.ruchy" "$WORK_DIR/s4.ruchy" 2>&1 || true)"

if printf '%s\n' "$PAR_OUT" | grep -q "Examples Tested: 4" \
    && printf '%s\n' "$PAR_OUT" | grep -q "Total Points: 400/400"; then
    echo "PASS: parallel multi-example scoring preserves exact 400/400 total"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: parallel multi-example output unexpected"
    FAILED=$((FAILED + 1))
fi

if [ ! -e "$PAR_DIR/a.out" ]; then
    echo "PASS: no a.out artifact leaked in CWD"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: a.out leaked in CWD"
    FAILED=$((FAILED + 1))
fi

# Verify --self-test passes
ST_OUT="$(bash "$REPO_ROOT/scripts/falsification-check.sh" --self-test 2>&1 || true)"
if bash "$REPO_ROOT/scripts/falsification-check.sh" --self-test >/dev/null 2>&1 \
    && printf '%s\n' "$ST_OUT" | grep -q "self-test: PASS"; then
    echo "PASS: falsification-check --self-test passes"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: falsification-check --self-test failed"
    FAILED=$((FAILED + 1))
fi

echo ""
echo "Speed test summary: $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
