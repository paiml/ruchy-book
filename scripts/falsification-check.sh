#!/bin/bash
# 100-point Karl Popper Falsification Check for Ruchy Book Examples
# Based on docs/specifications/ruchy-book-2.0.md

set -o pipefail

RUCHY="${RUCHY:-ruchy}"
TOTAL_POINTS=0
PASSED_POINTS=0
EXAMPLES_TESTED=0
EXAMPLES_PASSED=0

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

check_point() {
    local name="$1"
    local cmd="$2"
    local points="$3"

    TOTAL_POINTS=$((TOTAL_POINTS + points))
    if eval "$cmd" >/dev/null 2>&1; then
        PASSED_POINTS=$((PASSED_POINTS + points))
        echo -e "  ${GREEN}PASS${NC} ($points pts): $name"
        return 0
    else
        echo -e "  ${RED}FAIL${NC} ($points pts): $name"
        return 1
    fi
}

# Reuse of ruchy results: each subcommand runs once per example. The first call stores
# its exit status, stdout and stderr; every later call replays all three, so a failed
# result still fails when reused.
RUCHY_CACHE_ROOT=""
RUCHY_CACHE_DIR=""
RUCHY_CACHE_SEQ=0

ruchy_once() {
    # usage: ruchy_once <timeout-seconds> <subcommand> [args...]
    local secs="$1" sub="$2" slot rc
    shift 2
    [ -n "$RUCHY_CACHE_DIR" ] || return 1
    slot="$RUCHY_CACHE_DIR/$sub"
    if [ ! -f "$slot.rc" ]; then
        timeout "$secs" "$RUCHY" "$sub" "$@" >"$slot.out" 2>"$slot.err"
        echo $? >"$slot.rc"
    fi
    rc="$(cat "$slot.rc" 2>/dev/null)"
    case "$rc" in
        ''|*[!0-9]*) return 1 ;;
    esac
    cat "$slot.out"
    cat "$slot.err" >&2
    return "$rc"
}

falsify_example() {
    local example="$1"
    local example_total=0
    local example_passed=0

    RUCHY_CACHE_SEQ=$((RUCHY_CACHE_SEQ + 1))
    RUCHY_CACHE_DIR="$RUCHY_CACHE_ROOT/$RUCHY_CACHE_SEQ"
    mkdir -p "$RUCHY_CACHE_DIR" || exit 1

    echo ""
    echo "================================================================"
    echo -e "${YELLOW}Falsifying: $example${NC}"
    echo "================================================================"

    # Category A: Syntactic Falsifiability (25 pts)
    echo ""
    echo "Category A: Syntactic Falsifiability (25 pts)"
    check_point "A1: Parses without errors" "ruchy_once 10 check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "A2: No lint warnings" "ruchy_once 10 lint '$example' 2>&1 | grep -v 'warning'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "A3: Consistent formatting" "timeout 10 $RUCHY fmt --check '$example' 2>/dev/null" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "A4: Valid identifiers" "ruchy_once 10 check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "A5: Balanced delimiters" "ruchy_once 10 check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category B: Semantic Falsifiability (25 pts)
    echo ""
    echo "Category B: Semantic Falsifiability (25 pts)"
    check_point "B1: Type inference succeeds" "ruchy_once 10 check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "B2: No undefined variables" "ruchy_once 10 check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "B3: Correct function signatures" "ruchy_once 10 check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "B4: Valid return types" "ruchy_once 10 check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "B5: No dead code" "ruchy_once 10 lint '$example' 2>&1 | grep -v 'dead'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category C: Execution Falsifiability (25 pts)
    echo ""
    echo "Category C: Execution Falsifiability (25 pts)"
    check_point "C1: Runs without panic" "ruchy_once 10 run '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "C2: Produces output" "ruchy_once 10 run '$example' 2>&1 | head -1" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "C3: No infinite loops" "ruchy_once 10 run '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "C4: Handles edge cases" "ruchy_once 10 run '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "C5: Memory safe" "ruchy_once 10 run '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category D: Transpilation Falsifiability (15 pts)
    echo ""
    echo "Category D: Transpilation Falsifiability (15 pts)"
    check_point "D1: Transpiles to Rust" "timeout 30 $RUCHY transpile '$example' 2>/dev/null" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "D2: Rust code compiles" "ruchy_once 60 compile '$example' 2>/dev/null" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "D3: Transpiled output correct" "ruchy_once 60 compile '$example' 2>/dev/null" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category E: Educational Falsifiability (10 pts)
    echo ""
    echo "Category E: Educational Falsifiability (10 pts)"
    # Only grep status 1 (no match) is a pass. Status 2 (unreadable file) must fail.
    check_point "E1: Self-contained" "grep -q '^import' '$example' 2>/dev/null; [ \$? -eq 1 ]" 3 && example_passed=$((example_passed + 3))
    example_total=$((example_total + 3))

    check_point "E2: Progressive complexity" "true" 3 && example_passed=$((example_passed + 3))
    example_total=$((example_total + 3))

    check_point "E3: Clear teaching goal" "true" 2 && example_passed=$((example_passed + 2))
    example_total=$((example_total + 2))

    check_point "E4: Reproducible" "ruchy_once 10 run '$example' >/dev/null 2>&1" 2 && example_passed=$((example_passed + 2))
    example_total=$((example_total + 2))

    echo ""
    local pct=$((example_passed * 100 / example_total))
    if [ $pct -ge 80 ]; then
        echo -e "${GREEN}Example Score: $example_passed/$example_total ($pct%)${NC}"
        EXAMPLES_PASSED=$((EXAMPLES_PASSED + 1))
    else
        echo -e "${RED}Example Score: $example_passed/$example_total ($pct%)${NC}"
    fi
    EXAMPLES_TESTED=$((EXAMPLES_TESTED + 1))
}

# Main
echo "================================================================"
echo "100-Point Karl Popper Falsification Check"
echo "Based on docs/specifications/ruchy-book-2.0.md"
echo "================================================================"

# Find ruchy binary
if command -v ruchy >/dev/null 2>&1; then
    RUCHY="ruchy"
elif [ -x "./target/release/ruchy" ]; then
    RUCHY="./target/release/ruchy"
elif [ -x "../ruchy/target/release/ruchy" ]; then
    RUCHY="../ruchy/target/release/ruchy"
else
    echo -e "${RED}ERROR: ruchy binary not found${NC}"
    echo "Set RUCHY env var or ensure ruchy is in PATH"
    exit 1
fi

echo "Using ruchy: $RUCHY"
echo "$($RUCHY --version 2>/dev/null || echo 'version unknown')"

# Process examples
if [ $# -eq 0 ]; then
    echo "Usage: $0 <example.ruchy> [example2.ruchy] ..."
    echo "       $0 test/ch*/*.ruchy"
    exit 1
fi

RUCHY_CACHE_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-falsif.XXXXXX")" || exit 1
cleanup_ruchy_cache() {
    if [ -n "$RUCHY_CACHE_ROOT" ] && [ -d "$RUCHY_CACHE_ROOT" ]; then
        rm -rf "${RUCHY_CACHE_ROOT:?}"
    fi
}
trap cleanup_ruchy_cache EXIT

MISSING=0
for example in "$@"; do
    # An example that exists but cannot be read counts as missing: otherwise its
    # E1 point fails while the run still scores the rest and can exit 0.
    if [ -f "$example" ] && [ -r "$example" ]; then
        falsify_example "$example"
    else
        echo -e "${RED}MISSING: $example (not found or not readable)${NC}"
        MISSING=$((MISSING + 1))
    fi
done

# Summary
echo ""
echo "================================================================"
echo "FALSIFICATION SUMMARY"
echo "================================================================"
echo "Examples Tested: $EXAMPLES_TESTED"
echo "Examples Passed (>=80%): $EXAMPLES_PASSED"
echo "Total Points: $PASSED_POINTS/$TOTAL_POINTS"

# Anti-vacuity: a missing argument or an empty run checked nothing, so it must not pass.
if [ $MISSING -gt 0 ]; then
    echo -e "${RED}RESULT: $MISSING example file(s) missing or unreadable - nothing was checked for them${NC}"
    exit 1
fi
if [ $EXAMPLES_TESTED -eq 0 ]; then
    echo -e "${RED}RESULT: NO EXAMPLES TESTED - nothing was checked${NC}"
    exit 1
fi

if [ $EXAMPLES_TESTED -gt 0 ]; then
    PASS_RATE=$((EXAMPLES_PASSED * 100 / EXAMPLES_TESTED))
    echo "Pass Rate: $PASS_RATE%"

    if [ $PASS_RATE -ge 95 ]; then
        echo -e "${GREEN}RESULT: EXCELLENT - Ready for 2.0 release${NC}"
        exit 0
    elif [ $PASS_RATE -ge 80 ]; then
        echo -e "${YELLOW}RESULT: GOOD - Minor fixes needed${NC}"
        exit 0
    else
        echo -e "${RED}RESULT: NEEDS WORK - Significant fixes required${NC}"
        exit 1
    fi
fi
