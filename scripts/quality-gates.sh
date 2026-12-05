#!/usr/bin/env bash
# Quality Gates for TDD-Driven Ruchy Book
#
# This script enforces MANDATORY quality gates (fail-closed, anti-vacuous).
# NO COMMITS allowed unless ALL gates pass.
#
# Toyota Way: Quality built-in, not bolted-on

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

run_self_test() {
    local st_dir
    st_dir="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-qgates-selftest.XXXXXX")"
    local st_failed=0

    # 1. Missing tests/ directory must fail closed (anti-vacuity)
    mkdir -p "$st_dir/case_no_tests/src"
    if (cd "$st_dir/case_no_tests" && bash "$SCRIPT_PATH" >/dev/null 2>&1); then
        echo "SELF-TEST FAIL: missing tests/ directory exited 0" >&2
        st_failed=$((st_failed + 1))
    fi

    # 2. Empty tests/ directory must fail closed (anti-vacuity)
    mkdir -p "$st_dir/case_empty_tests/tests" "$st_dir/case_empty_tests/src"
    touch "$st_dir/case_empty_tests/INTEGRATION.md"
    if (cd "$st_dir/case_empty_tests" && bash "$SCRIPT_PATH" >/dev/null 2>&1); then
        echo "SELF-TEST FAIL: 0 test files exited 0" >&2
        st_failed=$((st_failed + 1))
    fi

    # 3. Vaporware TODO in src/ must trigger Gate 3 failure
    mkdir -p "$st_dir/case_vapor/tests" "$st_dir/case_vapor/src"
    printf 'fun main() {\n    println("ok")\n}\n' > "$st_dir/case_vapor/tests/sample.ruchy"
    printf 'coming soon\n' > "$st_dir/case_vapor/src/ch01.md"
    local vapor_out
    vapor_out="$(cd "$st_dir/case_vapor" && bash "$SCRIPT_PATH" 2>&1 || true)"
    if ! printf '%s\n' "$vapor_out" | grep -q "Found .* vaporware"; then
        echo "SELF-TEST FAIL: vaporware in src/ was not detected" >&2
        st_failed=$((st_failed + 1))
    fi

    # 4. Missing required tools (ruchy / mdbook) must fail closed, not silently pass
    mkdir -p "$st_dir/case_notools/tests" "$st_dir/case_notools/src"
    printf 'fun main() {\n    println("ok")\n}\n' > "$st_dir/case_notools/tests/sample.ruchy"
    printf '# Clean\n' > "$st_dir/case_notools/src/ch01.md"
    touch "$st_dir/case_notools/INTEGRATION.md"
    local notools_out
    notools_out="$(cd "$st_dir/case_notools" && env PATH="/usr/bin:/bin" bash "$SCRIPT_PATH" 2>&1 || true)"
    if (cd "$st_dir/case_notools" && env PATH="/usr/bin:/bin" bash "$SCRIPT_PATH" >/dev/null 2>&1); then
        echo "SELF-TEST FAIL: missing ruchy/mdbook tools exited 0" >&2
        st_failed=$((st_failed + 1))
    fi
    if ! printf '%s\n' "$notools_out" | grep -q "QUALITY GATES FAILED"; then
        echo "SELF-TEST FAIL: script aborted before summary (set -e / arithmetic bug)" >&2
        st_failed=$((st_failed + 1))
    fi

    case "$st_dir" in
        ""|"/"|"/tmp"|"/home"|"/root") ;;
        *) rm -rf "${st_dir:?}" ;;
    esac

    if [ "$st_failed" -ne 0 ]; then
        echo "quality-gates self-test: FAIL ($st_failed assertion(s) failed)" >&2
        return 1
    fi
    echo "quality-gates self-test: PASS (4/4 assertions)"
    return 0
}

SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
if [ "${1:-}" = "--self-test" ]; then
    run_self_test
    exit $?
fi

echo "🔒 MANDATORY Quality Gates for Ruchy Book"
echo "=========================================="
echo ""

GATES_PASSED=0
GATES_FAILED=0

# Collect all .ruchy test files (recursive, anti-vacuous)
TEST_FILES=()
if [ -d "tests" ]; then
    while IFS= read -r f; do
        TEST_FILES+=("$f")
    done < <(find tests -name "*.ruchy" -type f | sort)
fi
TOTAL_TESTS="${#TEST_FILES[@]}"

# Gate 1: All examples must pass ruchy test
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "GATE 1: Test Compilation"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ ! -d "tests" ]; then
    echo -e "${RED}❌ Tests directory not found${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
elif [ "$TOTAL_TESTS" -eq 0 ]; then
    echo -e "${RED}❌ No .ruchy test files found in tests/ (anti-vacuity gate)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
elif ! command -v ruchy >/dev/null 2>&1; then
    echo -e "${RED}❌ ruchy not installed (fail-closed)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
else
    PASSING_TESTS=0
    for test_file in "${TEST_FILES[@]}"; do
        if ruchy test "$test_file" >/dev/null 2>&1; then
            PASSING_TESTS=$((PASSING_TESTS + 1))
        fi
    done

    if [ "$PASSING_TESTS" -eq "$TOTAL_TESTS" ]; then
        echo -e "${GREEN}✅ All $TOTAL_TESTS tests pass${NC}"
        GATES_PASSED=$((GATES_PASSED + 1))
    else
        echo -e "${RED}❌ Only $PASSING_TESTS/$TOTAL_TESTS tests pass${NC}"
        GATES_FAILED=$((GATES_FAILED + 1))
    fi
fi

echo ""

# Gate 2: Lint compliance
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "GATE 2: Lint Compliance"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ "$TOTAL_TESTS" -eq 0 ]; then
    echo -e "${RED}❌ No .ruchy files to lint (anti-vacuity gate)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
elif ! command -v ruchy >/dev/null 2>&1; then
    echo -e "${RED}❌ ruchy not installed (fail-closed)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
else
    LINT_ISSUES=0
    for test_file in "${TEST_FILES[@]}"; do
        if ! ruchy lint --strict "$test_file" >/dev/null 2>&1; then
            LINT_ISSUES=$((LINT_ISSUES + 1))
        fi
    done

    if [ "$LINT_ISSUES" -eq 0 ]; then
        echo -e "${GREEN}✅ All $TOTAL_TESTS files pass strict linting${NC}"
        GATES_PASSED=$((GATES_PASSED + 1))
    else
        echo -e "${RED}❌ $LINT_ISSUES/$TOTAL_TESTS files have lint issues${NC}"
        GATES_FAILED=$((GATES_FAILED + 1))
    fi
fi

echo ""

# Gate 3: No vaporware documentation
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "GATE 3: No Vaporware"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ ! -d "src" ]; then
    echo -e "${RED}❌ src/ directory not found (anti-vacuity gate)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
else
    VAPORWARE_MATCHES="$(grep -rn "coming soon\|not yet implemented\|TODO\|FIXME" src/ 2>/dev/null || true)"
    if [ -z "$VAPORWARE_MATCHES" ]; then
        echo -e "${GREEN}✅ No vaporware documentation found${NC}"
        GATES_PASSED=$((GATES_PASSED + 1))
    else
        VAPORWARE_COUNT="$(printf '%s\n' "$VAPORWARE_MATCHES" | wc -l)"
        echo -e "${RED}❌ Found $VAPORWARE_COUNT vaporware references${NC}"
        printf '%s\n' "$VAPORWARE_MATCHES" | head -5
        GATES_FAILED=$((GATES_FAILED + 1))
    fi
fi

echo ""

# Gate 4: Coverage threshold
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "GATE 4: Test Coverage"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if ! command -v ruchy >/dev/null 2>&1 || ! ruchy coverage --help >/dev/null 2>&1; then
    echo -e "${RED}❌ ruchy coverage command unavailable (fail-closed)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
elif [ "$TOTAL_TESTS" -eq 0 ]; then
    echo -e "${RED}❌ No test files for coverage (anti-vacuity gate)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
else
    COVERAGE="$(ruchy coverage tests/ 2>/dev/null | grep -oE '[0-9]+%' | head -1 | tr -d '%' || echo "0")"
    COVERAGE="${COVERAGE:-0}"

    if [ "$COVERAGE" -ge 80 ]; then
        echo -e "${GREEN}✅ Coverage: $COVERAGE% (Required: ≥80%)${NC}"
        GATES_PASSED=$((GATES_PASSED + 1))
    else
        echo -e "${RED}❌ Coverage: $COVERAGE% (Required: ≥80%)${NC}"
        GATES_FAILED=$((GATES_FAILED + 1))
    fi
fi

echo ""

# Gate 5: INTEGRATION.md exists and is recent
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "GATE 5: Integration Report"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ -f "INTEGRATION.md" ]; then
    if [ "$(find INTEGRATION.md -mtime -1 | wc -l)" -eq 1 ]; then
        echo -e "${GREEN}✅ INTEGRATION.md is up to date${NC}"
        GATES_PASSED=$((GATES_PASSED + 1))
    else
        echo -e "${YELLOW}⚠️  INTEGRATION.md may be stale (>24 hours old)${NC}"
        echo "   Run: deno run --allow-all scripts/tdd-harness.ts"
        GATES_FAILED=$((GATES_FAILED + 1))
    fi
else
    echo -e "${RED}❌ INTEGRATION.md not found${NC}"
    echo "   Run: deno run --allow-all scripts/tdd-harness.ts"
    GATES_FAILED=$((GATES_FAILED + 1))
fi

echo ""

# Gate 6: Book builds without errors
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "GATE 6: Book Build"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if ! command -v mdbook >/dev/null 2>&1; then
    echo -e "${RED}❌ mdbook not installed (fail-closed)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
else
    if mdbook build >/dev/null 2>&1; then
        echo -e "${GREEN}✅ Book builds successfully${NC}"
        GATES_PASSED=$((GATES_PASSED + 1))
    else
        echo -e "${RED}❌ Book build failed${NC}"
        GATES_FAILED=$((GATES_FAILED + 1))
    fi
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "QUALITY GATE SUMMARY"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

TOTAL_GATES=$((GATES_PASSED + GATES_FAILED))
if [ "$TOTAL_GATES" -eq 0 ]; then
    echo -e "${RED}❌ QUALITY GATES FAILED (0 gates executed)${NC}"
    exit 1
fi
PASS_RATE=$((GATES_PASSED * 100 / TOTAL_GATES))

echo "Gates Passed: $GATES_PASSED/$TOTAL_GATES ($PASS_RATE%)"
echo ""

if [ "$GATES_FAILED" -eq 0 ]; then
    echo -e "${GREEN}✅ ALL QUALITY GATES PASSED${NC}"
    echo ""
    echo "Book is ready for release!"
    exit 0
else
    echo -e "${RED}❌ QUALITY GATES FAILED${NC}"
    echo ""
    echo "The following must be fixed before commit:"
    echo "1. Run: deno run --allow-all scripts/tdd-harness.ts"
    echo "2. Fix all failing tests"
    echo "3. Address lint issues"
    echo "4. Remove vaporware documentation"
    echo "5. Increase test coverage"
    echo ""
    echo "Toyota Way: Never allow defects to pass downstream!"
    exit 1
fi
