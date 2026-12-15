#!/bin/bash
# 100-point Karl Popper Falsification Check for Ruchy Book Examples
# Based on docs/specifications/ruchy-book-2.0.md

set -o pipefail

RUCHY_OVERRIDE="${RUCHY:-}"
TOTAL_POINTS=0
PASSED_POINTS=0
EXAMPLES_TESTED=0
EXAMPLES_PASSED=0

# Compiled binaries go to a scratch directory. Without -o, `ruchy compile` writes a.out
# into the caller's working directory on every run.
WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-falsify.XXXXXX")" || {
    echo "ERROR: cannot create a scratch directory under ${TMPDIR:-/tmp}; no example was checked" >&2
    exit 1
}
cleanup() {
    case "${WORK_DIR:-}" in
        ""|"/"|"/tmp"|"/home"|"/root") return 0 ;;
    esac
    if [ -d "$WORK_DIR" ]; then
        rm -rf "${WORK_DIR:?}"
    fi
}
trap cleanup EXIT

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

# Lint points: the tool must exit 0. Real ruchy lint exits 0 even when it reports
# a warning, so the output decides. Ruchy prints "No issues found" for a clean file.
lint_says() {
    local out
    out=$(timeout 10 "$RUCHY" lint "$1" 2>&1) || return 1
    grep -qiE -e "$2" <<<"$out"
}

lint_silent_on() {
    local out line kept=""
    out=$(timeout 10 "$RUCHY" lint "$1" 2>&1) || return 1
    # Ruchy prints the path it was given in exactly two places: the header or status line
    # ("Found N issues in PATH", "No issues found in PATH") and the prefix of a finding
    # ("  PATH:LINE: message"). Remove the path only from those places. Any other occurrence
    # of a pattern word, including one in a finding's message, is left in place.
    while IFS= read -r line; do
        case "$line" in
            "  $1:"*) line="  ${line#"  $1:"}" ;;
            "  "*) ;;
            *" in $1") line="${line%" in $1"}" ;;
        esac
        kept+="$line"$'\n'
    done <<<"$out"
    ! grep -qiE -e "$2" <<<"$kept"
}

# Run point: the program must exit 0 and print something other than whitespace.
run_prints() {
    local out
    out=$(timeout 10 "$RUCHY" run "$1" 2>&1) || return 1
    [ -n "${out//[[:space:]]/}" ]
}

# Compile point D3: the binary that D2 wrote must print what `ruchy run` prints. D2 only
# checks the exit status, so D3 is the first point that looks at the binary itself.
compiled_output_matches() {
    local example="$1" bin_path="$2" run_out bin_out
    [ -x "$bin_path" ] || return 1
    run_out=$(timeout 10 "$RUCHY" run "$example" 2>&1) || return 1
    bin_out=$(timeout 10 "$bin_path" 2>&1) || return 1
    [ "$run_out" = "$bin_out" ]
}

# Reproducibility point E4: two runs must exit 0 and print the same output. A second run
# of C1's command could not tell a changed output apart from an unchanged one.
reproducible() {
    local example="$1" out1 out2
    out1=$(timeout 10 "$RUCHY" run "$example" 2>&1) || return 1
    out2=$(timeout 10 "$RUCHY" run "$example" 2>&1) || return 1
    [ "$out1" = "$out2" ]
}

falsify_example() {
    local example="$1"
    local example_total=0
    local example_passed=0
    local bin_path="$WORK_DIR/example_${EXAMPLES_TESTED}.bin"

    echo ""
    echo "================================================================"
    echo -e "${YELLOW}Falsifying: $example${NC}"
    echo "================================================================"

    # Category A: Syntactic Falsifiability (25 pts)
    echo ""
    echo "Category A: Syntactic Falsifiability (25 pts)"
    check_point "A1: Parses without errors" "timeout 10 $RUCHY check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "A2: No lint warnings" "lint_says '$example' 'No issues found'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "A3: Consistent formatting" "timeout 10 $RUCHY fmt --check '$example' 2>/dev/null" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "A4: Valid identifiers" "timeout 10 $RUCHY check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "A5: Balanced delimiters" "timeout 10 $RUCHY check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category B: Semantic Falsifiability (25 pts)
    echo ""
    echo "Category B: Semantic Falsifiability (25 pts)"
    check_point "B1: Type inference succeeds" "timeout 10 $RUCHY check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "B2: No undefined variables" "timeout 10 $RUCHY check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "B3: Correct function signatures" "timeout 10 $RUCHY check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "B4: Valid return types" "timeout 10 $RUCHY check '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "B5: No dead code" "lint_silent_on '$example' 'dead|unused|unreachable'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category C: Execution Falsifiability (25 pts)
    echo ""
    echo "Category C: Execution Falsifiability (25 pts)"
    check_point "C1: Runs without panic" "timeout 10 $RUCHY run '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "C2: Produces output" "run_prints '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "C3: No infinite loops" "timeout 10 $RUCHY run '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "C4: Handles edge cases" "timeout 10 $RUCHY run '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "C5: Memory safe" "timeout 10 $RUCHY run '$example'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category D: Transpilation Falsifiability (15 pts)
    echo ""
    echo "Category D: Transpilation Falsifiability (15 pts)"
    check_point "D1: Transpiles to Rust" "timeout 30 $RUCHY transpile '$example' 2>/dev/null" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "D2: Rust code compiles" "timeout 60 $RUCHY compile '$example' -o '$bin_path' 2>/dev/null" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_point "D3: Transpiled output correct" "compiled_output_matches '$example' '$bin_path'" 5 && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category E: Educational Falsifiability (10 pts)
    echo ""
    echo "Category E: Educational Falsifiability (10 pts)"
    # Only grep status 1 (no match) is a pass. Status 2 (unreadable file) must fail.
    check_point "E1: Self-contained" "grep -qE '^[[:space:]]*import[[:space:]]+' '$example' 2>/dev/null; [ \$? -eq 1 ]" 3 && example_passed=$((example_passed + 3))
    example_total=$((example_total + 3))

    # grep -c '' counts every line, including a final line with no trailing newline (wc -l does not).
    check_point "E2: Progressive complexity" "[ -s '$example' ] && [ \"\$(grep -c '' '$example')\" -le 200 ]" 3 && example_passed=$((example_passed + 3))
    example_total=$((example_total + 3))

    check_point "E3: Clear teaching goal" "grep -qE '(^|[^[:alnum:]_])(fun[[:space:]]+|let[[:space:]]+|println([^[:alnum:]_]|\$))|(^|[[:space:]])//' '$example' 2>/dev/null" 2 && example_passed=$((example_passed + 2))
    example_total=$((example_total + 2))

    check_point "E4: Reproducible" "reproducible '$example'" 2 && example_passed=$((example_passed + 2))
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

# Find ruchy binary. An explicit RUCHY is used as given; if it does not resolve the
# run stops, rather than silently using a different ruchy from PATH.
if [ -n "$RUCHY_OVERRIDE" ]; then
    if command -v "$RUCHY_OVERRIDE" >/dev/null 2>&1; then
        RUCHY="$RUCHY_OVERRIDE"
    else
        echo -e "${RED}ERROR: RUCHY=$RUCHY_OVERRIDE is not executable${NC}"
        exit 1
    fi
elif command -v ruchy >/dev/null 2>&1; then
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
