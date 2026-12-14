#!/usr/bin/env bash
# Quality Gates for TDD-Driven Ruchy Book
#
# This script enforces MANDATORY quality gates (fail-closed, anti-vacuous)
# NO COMMITS allowed unless ALL gates pass
#
# Toyota Way: Quality built-in, not bolted-on

set -e  # Exit on any failure

echo "🔒 MANDATORY Quality Gates for Ruchy Book"
echo "=========================================="
echo ""

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Track gate status
GATES_PASSED=0
GATES_FAILED=0

# Function to check a gate
check_gate() {
    local gate_name="$1"
    local command="$2"
    local required="$3"

    echo -n "🔍 Checking $gate_name... "

    if eval "$command"; then
        echo -e "${GREEN}✅ PASS${NC} (Required: $required)"
        GATES_PASSED=$((GATES_PASSED + 1))
        return 0
    else
        echo -e "${RED}❌ FAIL${NC} (Required: $required)"
        GATES_FAILED=$((GATES_FAILED + 1))
        return 1
    fi
}

# Collect every .ruchy test file recursively. No globstar: `**` is not
# recursive in a non-globstar shell, so a glob would silently skip nested files.
# `find -L` follows symlinked test directories and symlinked test files, and
# `! -type d` keeps every non-directory entry, so a dangling .ruchy symlink is
# collected (and counted below) instead of being silently skipped.
TEST_FILES=()
DANGLING_TESTS=0
if [ -d "tests" ]; then
    while IFS= read -r f; do
        TEST_FILES+=("$f")
    done < <(find -L tests -name "*.ruchy" ! -type d | sort)
    for f in "${TEST_FILES[@]}"; do
        [ -e "$f" ] || DANGLING_TESTS=$((DANGLING_TESTS + 1))
    done
fi
TOTAL_TESTS="${#TEST_FILES[@]}"

# Gate 1: All examples must pass ruchy test
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "GATE 1: Test Compilation"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ ! -d "tests" ]; then
    echo -e "${RED}❌ tests/ directory not found (anti-vacuity gate)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
elif [ "$TOTAL_TESTS" -eq 0 ]; then
    echo -e "${RED}❌ No .ruchy test files under tests/ (anti-vacuity gate)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
elif [ "$DANGLING_TESTS" -gt 0 ]; then
    echo -e "${RED}❌ $DANGLING_TESTS dangling .ruchy symlink(s) under tests/ (fail-closed)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
elif ! command -v ruchy >/dev/null 2>&1; then
    echo -e "${RED}❌ ruchy not installed (fail-closed)${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
else
    PASSING_TESTS=0
    for test_file in "${TEST_FILES[@]}"; do
        if ruchy test "$test_file" &>/dev/null; then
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
        if ! ruchy lint --strict "$test_file" &>/dev/null; then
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
    # Match the whole number, decimals included ("85.7%"), before the %.
    COVERAGE_RAW="$(ruchy coverage tests/ 2>/dev/null | grep -oE '[0-9]+(\.[0-9]+)?%' | head -1 | tr -d '%' || true)"
    COVERAGE_RAW="${COVERAGE_RAW:-0}"
    # Compare on the integer part: 85.7 -> 85, 79.9 -> 79.
    COVERAGE="${COVERAGE_RAW%%.*}"

    if [ "$COVERAGE" -ge 80 ]; then
        echo -e "${GREEN}✅ Coverage: $COVERAGE_RAW% (Required: ≥80%)${NC}"
        GATES_PASSED=$((GATES_PASSED + 1))
    else
        echo -e "${RED}❌ Coverage: $COVERAGE_RAW% (Required: ≥80%)${NC}"
        GATES_FAILED=$((GATES_FAILED + 1))
    fi
fi

echo ""

# Gate 5: INTEGRATION.md exists and is recent
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "GATE 5: Integration Report"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ -f "INTEGRATION.md" ]; then
    # Check if file was modified in last 24 hours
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
    if mdbook build &>/dev/null; then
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
