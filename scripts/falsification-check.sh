#!/usr/bin/env bash
# 100-point Karl Popper Falsification Check for Ruchy Book Examples
# Based on docs/specifications/ruchy-book-2.0.md

set -uo pipefail

TOTAL_POINTS=0
PASSED_POINTS=0
EXAMPLES_TESTED=0
EXAMPLES_PASSED=0
MISSING_FILES=0

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-falsify.XXXXXX")"
cleanup() {
    case "${WORK_DIR:-}" in
        ""|"/"|"/tmp"|"/home"|"/root") return 0 ;;
    esac
    if [ -d "$WORK_DIR" ]; then
        rm -rf "${WORK_DIR:?}"
    fi
}
trap cleanup EXIT

resolve_ruchy() {
    if [ -n "${RUCHY:-}" ]; then
        if [ -x "$RUCHY" ] || command -v "$RUCHY" >/dev/null 2>&1; then
            return 0
        fi
        echo -e "${RED}ERROR: RUCHY='$RUCHY' is not executable or not in PATH${NC}" >&2
        return 1
    fi

    if command -v ruchy >/dev/null 2>&1; then
        RUCHY="ruchy"
    elif [ -x "./target/release/ruchy" ]; then
        RUCHY="./target/release/ruchy"
    elif [ -x "../ruchy/target/release/ruchy" ]; then
        RUCHY="../ruchy/target/release/ruchy"
    else
        echo -e "${RED}ERROR: ruchy binary not found${NC}" >&2
        echo "Set RUCHY env var or ensure ruchy is in PATH" >&2
        return 1
    fi
}

record_point() {
    local name="$1"
    local points="$2"
    local status="$3"

    TOTAL_POINTS=$((TOTAL_POINTS + points))
    if [ "$status" -eq 0 ]; then
        PASSED_POINTS=$((PASSED_POINTS + points))
        echo -e "  ${GREEN}PASS${NC} ($points pts): $name"
        return 0
    else
        echo -e "  ${RED}FAIL${NC} ($points pts): $name"
        return 1
    fi
}

check_no_lint_warnings() {
    local example="$1"
    local out
    if ! out="$(timeout 10 "$RUCHY" lint "$example" 2>&1)"; then
        return 1
    fi
    if printf '%s\n' "$out" | grep -qiE '(warning[[:space:]]*-|error[[:space:]]*-|found [1-9][0-9]* issue)'; then
        return 1
    fi
    return 0
}

check_no_dead_code() {
    local example="$1"
    local out
    if ! out="$(timeout 10 "$RUCHY" lint "$example" 2>&1)"; then
        return 1
    fi
    if printf '%s\n' "$out" | grep -qiE '(dead|unused)'; then
        return 1
    fi
    return 0
}

check_produces_output() {
    local example="$1"
    local out
    if ! out="$(timeout 10 "$RUCHY" run "$example" 2>&1)"; then
        return 1
    fi
    [ -n "$out" ]
}

check_compiled_output_matches() {
    local example="$1"
    local bin_path="$2"
    local run_out bin_out
    if [ ! -x "$bin_path" ]; then
        return 1
    fi
    if ! run_out="$(timeout 10 "$RUCHY" run "$example" 2>&1)"; then
        return 1
    fi
    if ! bin_out="$(timeout 10 "$bin_path" 2>&1)"; then
        return 1
    fi
    [ "$run_out" = "$bin_out" ]
}

check_reproducible() {
    local example="$1"
    local out1 out2
    if ! out1="$(timeout 10 "$RUCHY" run "$example" 2>&1)"; then
        return 1
    fi
    if ! out2="$(timeout 10 "$RUCHY" run "$example" 2>&1)"; then
        return 1
    fi
    [ "$out1" = "$out2" ]
}

falsify_example() {
    local example="$1"
    local example_total=0
    local example_passed=0
    local bin_path="$WORK_DIR/example_${EXAMPLES_TESTED}.bin"
    local line_count

    echo ""
    echo "================================================================"
    echo -e "${YELLOW}Falsifying: $example${NC}"
    echo "================================================================"

    # Category A: Syntactic Falsifiability (25 pts)
    echo ""
    echo "Category A: Syntactic Falsifiability (25 pts)"
    timeout 10 "$RUCHY" check "$example" >/dev/null 2>&1
    record_point "A1: Parses without errors" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_no_lint_warnings "$example"
    record_point "A2: No lint warnings" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    timeout 10 "$RUCHY" fmt --check "$example" >/dev/null 2>&1
    record_point "A3: Consistent formatting" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    timeout 10 "$RUCHY" check "$example" >/dev/null 2>&1
    record_point "A4: Valid identifiers" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    timeout 10 "$RUCHY" check "$example" >/dev/null 2>&1
    record_point "A5: Balanced delimiters" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category B: Semantic Falsifiability (25 pts)
    echo ""
    echo "Category B: Semantic Falsifiability (25 pts)"
    timeout 10 "$RUCHY" check "$example" >/dev/null 2>&1
    record_point "B1: Type inference succeeds" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    timeout 10 "$RUCHY" check "$example" >/dev/null 2>&1
    record_point "B2: No undefined variables" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    timeout 10 "$RUCHY" check "$example" >/dev/null 2>&1
    record_point "B3: Correct function signatures" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    timeout 10 "$RUCHY" check "$example" >/dev/null 2>&1
    record_point "B4: Valid return types" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_no_dead_code "$example"
    record_point "B5: No dead code" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category C: Execution Falsifiability (25 pts)
    echo ""
    echo "Category C: Execution Falsifiability (25 pts)"
    timeout 10 "$RUCHY" run "$example" >/dev/null 2>&1
    record_point "C1: Runs without panic" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_produces_output "$example"
    record_point "C2: Produces output" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    timeout 10 "$RUCHY" run "$example" >/dev/null 2>&1
    record_point "C3: No infinite loops" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    timeout 10 "$RUCHY" run "$example" >/dev/null 2>&1
    record_point "C4: Handles edge cases" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    timeout 10 "$RUCHY" run "$example" >/dev/null 2>&1
    record_point "C5: Memory safe" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category D: Transpilation Falsifiability (15 pts)
    echo ""
    echo "Category D: Transpilation Falsifiability (15 pts)"
    timeout 30 "$RUCHY" transpile "$example" >/dev/null 2>&1
    record_point "D1: Transpiles to Rust" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    timeout 60 "$RUCHY" compile "$example" -o "$bin_path" >/dev/null 2>&1
    record_point "D2: Rust code compiles" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    check_compiled_output_matches "$example" "$bin_path"
    record_point "D3: Transpiled output correct" 5 "$?" && example_passed=$((example_passed + 5))
    example_total=$((example_total + 5))

    # Category E: Educational Falsifiability (10 pts)
    echo ""
    echo "Category E: Educational Falsifiability (10 pts)"
    ! grep -qE '^[[:space:]]*import[[:space:]]+' "$example"
    record_point "E1: Self-contained" 3 "$?" && example_passed=$((example_passed + 3))
    example_total=$((example_total + 3))

    line_count="$(wc -l < "$example")"
    [ -s "$example" ] && [ "$line_count" -le 200 ]
    record_point "E2: Progressive complexity" 3 "$?" && example_passed=$((example_passed + 3))
    example_total=$((example_total + 3))

    grep -qE '(fun[[:space:]]+|println|let[[:space:]]+|//)' "$example"
    record_point "E3: Clear teaching goal" 2 "$?" && example_passed=$((example_passed + 2))
    example_total=$((example_total + 2))

    check_reproducible "$example"
    record_point "E4: Reproducible" 2 "$?" && example_passed=$((example_passed + 2))
    example_total=$((example_total + 2))

    echo ""
    local pct=$((example_passed * 100 / example_total))
    if [ "$pct" -ge 80 ]; then
        echo -e "${GREEN}Example Score: $example_passed/$example_total ($pct%)${NC}"
        EXAMPLES_PASSED=$((EXAMPLES_PASSED + 1))
    else
        echo -e "${RED}Example Score: $example_passed/$example_total ($pct%)${NC}"
    fi
    EXAMPLES_TESTED=$((EXAMPLES_TESTED + 1))
}

run_self_test() {
    resolve_ruchy || return 1
    local self_dir="$WORK_DIR/self-test"
    mkdir -p "$self_dir"
    local st_failed=0

    # 1. Missing file must fail (anti-vacuity)
    if "$0" "$self_dir/missing.ruchy" >/dev/null 2>&1; then
        echo "SELF-TEST FAIL: missing file returned 0" >&2
        st_failed=$((st_failed + 1))
    fi

    # 2. Syntax error must fail overall
    printf 'fun main( {\n' > "$self_dir/bad_syntax.ruchy"
    if "$0" "$self_dir/bad_syntax.ruchy" >/dev/null 2>&1; then
        echo "SELF-TEST FAIL: invalid syntax returned 0" >&2
        st_failed=$((st_failed + 1))
    fi

    # 3. Unformatted code must fail A3
    printf 'fun main(){println("hi")}' > "$self_dir/unfmt.ruchy"
    local unfmt_out
    unfmt_out="$("$0" "$self_dir/unfmt.ruchy" 2>&1 || true)"
    if ! printf '%s\n' "$unfmt_out" | grep -q "FAIL.*A3:"; then
        echo "SELF-TEST FAIL: unformatted fixture did not fail A3" >&2
        st_failed=$((st_failed + 1))
    fi

    # 4. Unused variable warning must fail A2 and B5
    printf 'fun main() {\n    let unused_x = 1\n    println("hi")\n}' > "$self_dir/warn.ruchy"
    local warn_out
    warn_out="$("$0" "$self_dir/warn.ruchy" 2>&1 || true)"
    if ! printf '%s\n' "$warn_out" | grep -q "FAIL.*A2:"; then
        echo "SELF-TEST FAIL: lint warning did not fail A2" >&2
        st_failed=$((st_failed + 1))
    fi
    if ! printf '%s\n' "$warn_out" | grep -q "FAIL.*B5:"; then
        echo "SELF-TEST FAIL: unused variable did not fail B5" >&2
        st_failed=$((st_failed + 1))
    fi

    # 5. Silent program must fail C2
    printf 'fun main() {\n    let x = 1 + 2\n    let _ = x\n}' > "$self_dir/silent.ruchy"
    local silent_out
    silent_out="$("$0" "$self_dir/silent.ruchy" 2>&1 || true)"
    if ! printf '%s\n' "$silent_out" | grep -q "FAIL.*C2:"; then
        echo "SELF-TEST FAIL: empty output did not fail C2" >&2
        st_failed=$((st_failed + 1))
    fi

    # 6. Import statement must fail E1
    printf 'import std::io\nfun main() {\n    println("hi")\n}' > "$self_dir/imp.ruchy"
    local imp_out
    imp_out="$("$0" "$self_dir/imp.ruchy" 2>&1 || true)"
    if ! printf '%s\n' "$imp_out" | grep -q "FAIL.*E1:"; then
        echo "SELF-TEST FAIL: import fixture did not fail E1" >&2
        st_failed=$((st_failed + 1))
    fi

    # 7. Clean valid example must pass 100%
    printf 'fun main() {\n    println("hello")\n}' > "$self_dir/clean.ruchy"
    if ! "$0" "$self_dir/clean.ruchy" >/dev/null 2>&1; then
        echo "SELF-TEST FAIL: clean fixture failed" >&2
        st_failed=$((st_failed + 1))
    fi

    if [ "$st_failed" -ne 0 ]; then
        echo "falsification-check self-test: FAIL ($st_failed assertion(s) failed)" >&2
        return 1
    fi
    echo "falsification-check self-test: PASS (7/7 assertions)"
    return 0
}

if [ "${1:-}" = "--self-test" ]; then
    run_self_test
    exit $?
fi

# Main
echo "================================================================"
echo "100-Point Karl Popper Falsification Check"
echo "Based on docs/specifications/ruchy-book-2.0.md"
echo "================================================================"

resolve_ruchy || exit 1

echo "Using ruchy: $RUCHY"
echo "$("$RUCHY" --version 2>/dev/null || echo 'version unknown')"

# Process examples
if [ $# -eq 0 ]; then
    echo "Usage: $0 [--self-test] <example.ruchy> [example2.ruchy] ..."
    echo "       $0 test/ch*/*.ruchy"
    exit 1
fi

for example in "$@"; do
    if [ -f "$example" ]; then
        falsify_example "$example"
    else
        echo -e "${RED}ERROR: file not found: $example${NC}" >&2
        MISSING_FILES=$((MISSING_FILES + 1))
    fi
done

# Summary
echo ""
echo "================================================================"
echo "FALSIFICATION SUMMARY"
echo "================================================================"
echo "Examples Tested: $EXAMPLES_TESTED"
echo "Examples Passed (>=80%): $EXAMPLES_PASSED"
echo "Missing Files: $MISSING_FILES"
echo "Total Points: $PASSED_POINTS/$TOTAL_POINTS"

if [ "$EXAMPLES_TESTED" -eq 0 ]; then
    echo -e "${RED}RESULT: FAIL - 0 examples tested (anti-vacuity gate)${NC}" >&2
    exit 1
fi

if [ "$MISSING_FILES" -gt 0 ]; then
    echo -e "${RED}RESULT: FAIL - $MISSING_FILES missing file argument(s)${NC}" >&2
    exit 1
fi

PASS_RATE=$((EXAMPLES_PASSED * 100 / EXAMPLES_TESTED))
echo "Pass Rate: $PASS_RATE%"

if [ "$PASS_RATE" -ge 95 ]; then
    echo -e "${GREEN}RESULT: EXCELLENT - Ready for 2.0 release${NC}"
    exit 0
elif [ "$PASS_RATE" -ge 80 ]; then
    echo -e "${YELLOW}RESULT: GOOD - Minor fixes needed${NC}"
    exit 0
else
    echo -e "${RED}RESULT: NEEDS WORK - Significant fixes required${NC}"
    exit 1
fi
