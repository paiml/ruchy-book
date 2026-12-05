#!/usr/bin/env bash
# Test suite for ruchy-book gate scripts (anti-vacuity, fail-closed, --self-test).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-book-gate-tests.XXXXXX")"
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

assert_fails() {
    local label="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        echo "FAIL: expected non-zero exit for: $label"
        FAILED=$((FAILED + 1))
    else
        echo "PASS: $label"
        PASSED=$((PASSED + 1))
    fi
}

assert_passes() {
    local label="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        echo "PASS: $label"
        PASSED=$((PASSED + 1))
    else
        echo "FAIL: expected exit 0 for: $label"
        FAILED=$((FAILED + 1))
    fi
}

# 1. falsification-check.sh anti-vacuity: nonexistent file MUST fail (not exit 0)
assert_fails "falsification-check rejects nonexistent file (anti-vacuity)" \
    bash "$REPO_ROOT/scripts/falsification-check.sh" "$WORK_DIR/does-not-exist.ruchy"

# 2. falsification-check.sh respects RUCHY override and fails closed
assert_fails "falsification-check respects missing RUCHY env override" \
    env RUCHY="/nonexistent/ruchy-bin" bash "$REPO_ROOT/scripts/falsification-check.sh" "$WORK_DIR/does-not-exist.ruchy"

# 3. falsification-check.sh --self-test runs and asserts its own failure modes
SELF_TEST_OUT="$(bash "$REPO_ROOT/scripts/falsification-check.sh" --self-test 2>&1 || true)"
if bash "$REPO_ROOT/scripts/falsification-check.sh" --self-test >/dev/null 2>&1 \
    && printf '%s\n' "$SELF_TEST_OUT" | grep -q "self-test: PASS"; then
    echo "PASS: falsification-check --self-test passes"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: falsification-check --self-test failed or missing self-test pass marker"
    FAILED=$((FAILED + 1))
fi

# 4. falsification-check.sh rejects unformatted, lint-warning, silent, and import fixtures per point
printf 'fun main(){println("hi")}' > "$WORK_DIR/unformatted.ruchy"
UNFMT_OUT="$(cd "$WORK_DIR" && bash "$REPO_ROOT/scripts/falsification-check.sh" "$WORK_DIR/unformatted.ruchy" 2>&1 || true)"
if printf '%s\n' "$UNFMT_OUT" | grep -q "FAIL.*A3:"; then
    echo "PASS: falsification-check A3 rejects unformatted code"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: falsification-check A3 silently passed unformatted code"
    FAILED=$((FAILED + 1))
fi

cat > "$WORK_DIR/unused_warn.ruchy" <<'EOF'
fun main() {
    let unused_value = 42
    println("hi")
}
EOF
WARN_OUT="$(cd "$WORK_DIR" && bash "$REPO_ROOT/scripts/falsification-check.sh" "$WORK_DIR/unused_warn.ruchy" 2>&1 || true)"
if printf '%s\n' "$WARN_OUT" | grep -q "FAIL.*A2:"; then
    echo "PASS: falsification-check A2 rejects lint warnings"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: falsification-check A2 silently passed lint warnings"
    FAILED=$((FAILED + 1))
fi

cat > "$WORK_DIR/no_output.ruchy" <<'EOF'
fun main() {
    let x = 1 + 2
    let _ = x
}
EOF
SILENT_OUT="$(cd "$WORK_DIR" && bash "$REPO_ROOT/scripts/falsification-check.sh" "$WORK_DIR/no_output.ruchy" 2>&1 || true)"
if printf '%s\n' "$SILENT_OUT" | grep -q "FAIL.*C2:"; then
    echo "PASS: falsification-check C2 rejects empty output"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: falsification-check C2 silently passed empty output"
    FAILED=$((FAILED + 1))
fi

cat > "$WORK_DIR/has_import.ruchy" <<'EOF'
import std::io
fun main() {
    println("hi")
}
EOF
IMPORT_OUT="$(cd "$WORK_DIR" && bash "$REPO_ROOT/scripts/falsification-check.sh" "$WORK_DIR/has_import.ruchy" 2>&1 || true)"
if printf '%s\n' "$IMPORT_OUT" | grep -q "FAIL.*E1:"; then
    echo "PASS: falsification-check E1 rejects import statements"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: falsification-check E1 silently passed import statements"
    FAILED=$((FAILED + 1))
fi

# 5. falsification-check.sh must not leave compiled a.out cruft in CWD
CLEAN_DIR="$WORK_DIR/clean_cwd"
mkdir -p "$CLEAN_DIR"
printf 'fun main() {\n    println("hello")\n}' > "$CLEAN_DIR/clean.ruchy"
(cd "$CLEAN_DIR" && bash "$REPO_ROOT/scripts/falsification-check.sh" "$CLEAN_DIR/clean.ruchy" >/dev/null 2>&1 || true)
if [ ! -e "$CLEAN_DIR/a.out" ]; then
    echo "PASS: falsification-check leaves no a.out in CWD"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: falsification-check leaked a.out in CWD"
    FAILED=$((FAILED + 1))
fi

# 6. quality-gates.sh has portable bash shebang and passing --self-test
FIRST_LINE="$(head -n 1 "$REPO_ROOT/scripts/quality-gates.sh")"
if [ "$FIRST_LINE" = "#!/usr/bin/env bash" ]; then
    echo "PASS: quality-gates.sh has portable bash shebang"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: quality-gates.sh has broken shebang: $FIRST_LINE"
    FAILED=$((FAILED + 1))
fi

assert_passes "quality-gates.sh --self-test passes" \
    bash "$REPO_ROOT/scripts/quality-gates.sh" --self-test

# 7. Makefile lint-markdown must fail closed on broken internal links (not swallow via subshell)
BROKEN_BOOK="$WORK_DIR/broken_book"
mkdir -p "$BROKEN_BOOK/src"
cp "$REPO_ROOT/Makefile" "$BROKEN_BOOK/Makefile"
printf '# Ch1\nSee [missing](nonexistent-chapter.md).\n' > "$BROKEN_BOOK/src/ch01.md"
assert_fails "Makefile lint-markdown fails on broken internal links" \
    make -C "$BROKEN_BOOK" lint-markdown

echo ""
echo "Gate test summary: $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
