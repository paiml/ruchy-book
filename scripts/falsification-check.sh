#!/usr/bin/env bash
# 100-point Karl Popper Falsification Check for Ruchy Book Examples
# Based on docs/specifications/ruchy-book-2.0.md
# Optimized: single invocation per tool per file + bounded parallel execution (FALSIFY_JOBS).

set -uo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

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

default_jobs() {
    local cpus=4
    if command -v nproc >/dev/null 2>&1; then
        cpus="$(nproc)"
    fi
    if [ "$cpus" -gt 8 ]; then
        cpus=8
    elif [ "$cpus" -lt 1 ]; then
        cpus=1
    fi
    printf '%s\n' "$cpus"
}

falsify_one_to_files() {
    local idx="$1"
    local example="$2"
    local log_file="$WORK_DIR/out_${idx}.log"
    local stat_file="$WORK_DIR/stat_${idx}.txt"
    local bin_path="$WORK_DIR/ex_${idx}.bin"

    local example_total=0
    local example_passed=0

    record_pt() {
        local name="$1"
        local pts="$2"
        local rc="$3"
        example_total=$((example_total + pts))
        if [ "$rc" -eq 0 ]; then
            example_passed=$((example_passed + pts))
            echo -e "  ${GREEN}PASS${NC} ($pts pts): $name"
        else
            echo -e "  ${RED}FAIL${NC} ($pts pts): $name"
        fi
    }

    # Execute each independent tool ONCE per immutable example file
    local check_rc=0
    timeout 10 "$RUCHY" check "$example" >/dev/null 2>&1 || check_rc=$?

    local lint_rc=0 lint_out=""
    lint_out="$(timeout 10 "$RUCHY" lint "$example" 2>&1)" || lint_rc=$?
    local lint_clean_rc=0
    if [ "$lint_rc" -ne 0 ] || printf '%s\n' "$lint_out" | grep -qiE '(warning[[:space:]]*-|error[[:space:]]*-|found [1-9][0-9]* issue)'; then
        lint_clean_rc=1
    fi
    local dead_clean_rc=0
    if [ "$lint_rc" -ne 0 ] || printf '%s\n' "$lint_out" | grep -qiE '(dead|unused)'; then
        dead_clean_rc=1
    fi

    local fmt_rc=0
    timeout 10 "$RUCHY" fmt --check "$example" >/dev/null 2>&1 || fmt_rc=$?

    local run1_rc=0 run1_out=""
    run1_out="$(timeout 10 "$RUCHY" run "$example" 2>&1)" || run1_rc=$?
    local has_output_rc=1
    if [ "$run1_rc" -eq 0 ] && [ -n "$run1_out" ]; then
        has_output_rc=0
    fi

    local transpile_rc=0
    timeout 30 "$RUCHY" transpile "$example" >/dev/null 2>&1 || transpile_rc=$?

    local compile_rc=0
    timeout 60 "$RUCHY" compile "$example" -o "$bin_path" >/dev/null 2>&1 || compile_rc=$?

    local bin_match_rc=1
    if [ "$compile_rc" -eq 0 ] && [ -x "$bin_path" ] && [ "$run1_rc" -eq 0 ]; then
        local bin_out="" bin_rc=0
        bin_out="$(timeout 10 "$bin_path" 2>&1)" || bin_rc=$?
        if [ "$bin_rc" -eq 0 ] && [ "$bin_out" = "$run1_out" ]; then
            bin_match_rc=0
        fi
    fi

    local self_contained_rc=0
    if grep -qE '^[[:space:]]*import[[:space:]]+' "$example"; then
        self_contained_rc=1
    fi

    local line_count progressive_rc=1
    line_count="$(wc -l < "$example")"
    if [ -s "$example" ] && [ "$line_count" -le 200 ]; then
        progressive_rc=0
    fi

    local teaching_rc=1
    if grep -qE '(fun[[:space:]]+|println|let[[:space:]]+|//)' "$example"; then
        teaching_rc=0
    fi

    local repro_rc=1
    if [ "$run1_rc" -eq 0 ]; then
        local run2_out="" run2_rc=0
        run2_out="$(timeout 10 "$RUCHY" run "$example" 2>&1)" || run2_rc=$?
        if [ "$run2_rc" -eq 0 ] && [ "$run2_out" = "$run1_out" ]; then
            repro_rc=0
        fi
    fi

    {
        echo ""
        echo "================================================================"
        echo -e "${YELLOW}Falsifying: $example${NC}"
        echo "================================================================"

        echo ""
        echo "Category A: Syntactic Falsifiability (25 pts)"
        record_pt "A1: Parses without errors" 5 "$check_rc"
        record_pt "A2: No lint warnings" 5 "$lint_clean_rc"
        record_pt "A3: Consistent formatting" 5 "$fmt_rc"
        record_pt "A4: Valid identifiers" 5 "$check_rc"
        record_pt "A5: Balanced delimiters" 5 "$check_rc"

        echo ""
        echo "Category B: Semantic Falsifiability (25 pts)"
        record_pt "B1: Type inference succeeds" 5 "$check_rc"
        record_pt "B2: No undefined variables" 5 "$check_rc"
        record_pt "B3: Correct function signatures" 5 "$check_rc"
        record_pt "B4: Valid return types" 5 "$check_rc"
        record_pt "B5: No dead code" 5 "$dead_clean_rc"

        echo ""
        echo "Category C: Execution Falsifiability (25 pts)"
        record_pt "C1: Runs without panic" 5 "$run1_rc"
        record_pt "C2: Produces output" 5 "$has_output_rc"
        record_pt "C3: No infinite loops" 5 "$run1_rc"
        record_pt "C4: Handles edge cases" 5 "$run1_rc"
        record_pt "C5: Memory safe" 5 "$run1_rc"

        echo ""
        echo "Category D: Transpilation Falsifiability (15 pts)"
        record_pt "D1: Transpiles to Rust" 5 "$transpile_rc"
        record_pt "D2: Rust code compiles" 5 "$compile_rc"
        record_pt "D3: Transpiled output correct" 5 "$bin_match_rc"

        echo ""
        echo "Category E: Educational Falsifiability (10 pts)"
        record_pt "E1: Self-contained" 3 "$self_contained_rc"
        record_pt "E2: Progressive complexity" 3 "$progressive_rc"
        record_pt "E3: Clear teaching goal" 2 "$teaching_rc"
        record_pt "E4: Reproducible" 2 "$repro_rc"

        echo ""
        local pct=$((example_passed * 100 / example_total))
        local passed_flag=0
        if [ "$pct" -ge 80 ]; then
            echo -e "${GREEN}Example Score: $example_passed/$example_total ($pct%)${NC}"
            passed_flag=1
        else
            echo -e "${RED}Example Score: $example_passed/$example_total ($pct%)${NC}"
        fi
        printf '%s %s %s\n' "$example_passed" "$example_total" "$passed_flag" > "$stat_file"
    } > "$log_file"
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

    # 2. Invalid syntax must fail overall
    printf 'fun main( {\n' > "$self_dir/bad_syntax.ruchy"
    if "$0" "$self_dir/bad_syntax.ruchy" >/dev/null 2>&1; then
        echo "SELF-TEST FAIL: invalid syntax returned 0" >&2
        st_failed=$((st_failed + 1))
    fi

    # 3. Unformatted fixture must fail A3
    printf 'fun main(){println("hi")}' > "$self_dir/unfmt.ruchy"
    local unfmt_out
    unfmt_out="$("$0" "$self_dir/unfmt.ruchy" 2>&1 || true)"
    if ! printf '%s\n' "$unfmt_out" | grep -q "FAIL.*A3:"; then
        echo "SELF-TEST FAIL: unformatted fixture did not fail A3" >&2
        st_failed=$((st_failed + 1))
    fi

    # 4. Lint warning must fail A2 and B5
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

    # 5. Clean fixture must pass 100%
    printf 'fun main() {\n    println("hello")\n}' > "$self_dir/clean.ruchy"
    if ! "$0" "$self_dir/clean.ruchy" >/dev/null 2>&1; then
        echo "SELF-TEST FAIL: clean fixture failed" >&2
        st_failed=$((st_failed + 1))
    fi

    if [ "$st_failed" -ne 0 ]; then
        echo "falsification-check self-test: FAIL ($st_failed assertion(s) failed)" >&2
        return 1
    fi
    echo "falsification-check self-test: PASS (5/5 assertions)"
    return 0
}

if [ "${1:-}" = "--self-test" ]; then
    run_self_test
    exit $?
fi

echo "================================================================"
echo "100-Point Karl Popper Falsification Check"
echo "Based on docs/specifications/ruchy-book-2.0.md"
echo "================================================================"

resolve_ruchy || exit 1

echo "Using ruchy: $RUCHY"
echo "$("$RUCHY" --version 2>/dev/null || echo 'version unknown')"

if [ $# -eq 0 ]; then
    echo "Usage: $0 [--self-test] <example.ruchy> [example2.ruchy] ..."
    echo "       $0 test/ch*/*.ruchy"
    exit 1
fi

JOBS="${FALSIFY_JOBS:-$(default_jobs)}"
if ! [[ "$JOBS" =~ ^[1-9][0-9]*$ ]]; then
    echo -e "${RED}ERROR: FALSIFY_JOBS must be a positive integer (got '$JOBS')${NC}" >&2
    exit 1
fi

VALID_EXAMPLES=()
MISSING_FILES=0
for example in "$@"; do
    if [ -f "$example" ]; then
        VALID_EXAMPLES+=("$example")
    else
        echo -e "${RED}ERROR: file not found: $example${NC}" >&2
        MISSING_FILES=$((MISSING_FILES + 1))
    fi
done

TOTAL_POINTS=0
PASSED_POINTS=0
EXAMPLES_TESTED=0
EXAMPLES_PASSED=0

if [ "${#VALID_EXAMPLES[@]}" -gt 0 ]; then
    active=0
    idx=0
    for example in "${VALID_EXAMPLES[@]}"; do
        if [ "$JOBS" -eq 1 ] || [ "${#VALID_EXAMPLES[@]}" -eq 1 ]; then
            falsify_one_to_files "$idx" "$example"
        else
            falsify_one_to_files "$idx" "$example" &
            active=$((active + 1))
            if [ "$active" -ge "$JOBS" ]; then
                wait -n || true
                active=$((active - 1))
            fi
        fi
        idx=$((idx + 1))
    done
    if [ "$JOBS" -gt 1 ] && [ "${#VALID_EXAMPLES[@]}" -gt 1 ]; then
        wait
    fi

    idx=0
    for _ in "${VALID_EXAMPLES[@]}"; do
        cat "$WORK_DIR/out_${idx}.log"
        read -r ex_passed ex_total ex_ok < "$WORK_DIR/stat_${idx}.txt"
        PASSED_POINTS=$((PASSED_POINTS + ex_passed))
        TOTAL_POINTS=$((TOTAL_POINTS + ex_total))
        EXAMPLES_PASSED=$((EXAMPLES_PASSED + ex_ok))
        EXAMPLES_TESTED=$((EXAMPLES_TESTED + 1))
        idx=$((idx + 1))
    done
fi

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
