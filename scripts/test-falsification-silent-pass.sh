#!/usr/bin/env bash
# Falsifier for the A2, A3, B5, C2 and E1 points, and the RUCHY override, of
# scripts/falsification-check.sh. Each point must be able to FAIL. A point
# that ends in `|| true`, or whose grep cannot fail as intended, passes for
# every input, so this script fails on such a tree and passes once it is fixed.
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

# Stub ruchy. A marker line in the example selects its output: UNFORMATTED (fmt --check
# fails), LINTWARN (lint prints a warning in ruchy 4.2.1's format), SILENT (run prints nothing).
mkdir -p "$WORK_DIR/bin" "$WORK_DIR/alt"
cat > "$WORK_DIR/bin/ruchy" <<'STUB'
#!/usr/bin/env bash
for last; do :; done
case "$1" in
    --version) echo "ruchy stub"; exit 0 ;;
    fmt) if grep -q UNFORMATTED "$last"; then exit 1; fi ;;
    lint)
        # Real ruchy names the file by the path it was given, so the stub does too.
        if grep -q LINTWARN "$last"; then
            echo "⚠ Found 1 issues in $last"
            echo "  $last:2: Warning - unused variable: unused"
            echo ""
            echo "Summary: 0 Errors, 1 Warning"
        else
            echo "✓ No issues found in $last"
        fi
        exit 0 ;;
    run)
        if grep -q SILENT "$last"; then exit 0; fi
        # FLAKY: every run prints a new count, so two runs never agree (E4 must fail).
        if grep -q FLAKY "$last"; then
            n=$(( $(cat "$FLAKY_COUNT" 2>/dev/null || echo 0) + 1 ))
            echo "$n" > "$FLAKY_COUNT"
            echo "tick $n"
            exit 0
        fi ;;
esac
echo "stub output"
exit 0
STUB
chmod +x "$WORK_DIR/bin/ruchy"
# A second ruchy, reachable only through RUCHY=..., so an override that is ignored shows up.
printf '#!/usr/bin/env bash\necho "ruchy alt"\n' > "$WORK_DIR/alt/ruchy-alt"
chmod +x "$WORK_DIR/alt/ruchy-alt"

printf 'fun main() {\n    println("hello")\n}\n' > "$WORK_DIR/clean.ruchy"
printf '// UNFORMATTED\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/unformatted.ruchy"
printf 'import std::io\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/imports.ruchy"
printf '// LINTWARN\nfun main() {\n    let unused = 1;\n    println("hello")\n}\n' > "$WORK_DIR/lintwarn.ruchy"
printf '// SILENT\nfun main() {\n}\n' > "$WORK_DIR/silent.ruchy"

# Lint-clean examples whose PATH holds a pattern word. Ruchy prints the path, so the
# path must not decide B5 (dead|unused|unreachable) or A2 (warning|error).
for word in unused unreachable dead warning error; do
    mkdir -p "$WORK_DIR/$word-dir"
    cp "$WORK_DIR/clean.ruchy" "$WORK_DIR/$word-dir/clean.ruchy"
done
# A real lint finding inside a path that holds a pattern word must still fail B5.
mkdir -p "$WORK_DIR/unused-dir"
cp "$WORK_DIR/lintwarn.ruchy" "$WORK_DIR/unused-dir/lintwarn.ruchy"

printf '// FLAKY\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/flaky.ruchy"
printf 'fun main() {\n    import std::io\n    println("hello")\n}\n' > "$WORK_DIR/indented_import.ruchy"
export FLAKY_COUNT="$WORK_DIR/flaky.count"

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
# E1 used '^import', so an indented import (inside a function) passed as self-contained.
INDENT_OUT="$(run_check indented_import.ruchy)"
expect "E1 fails an example with an indented import" "$INDENT_OUT" 'FAIL.*E1:'

# E4 ran the example once, the same command as C1, so it could never see a changed output.
FLAKY_OUT="$(run_check flaky.ruchy)"
expect "E4 fails an example whose output differs between two runs" "$FLAKY_OUT" 'FAIL.*E4:'
expect "control: clean example passes E4" "$CLEAN_OUT" 'PASS.*E4:'

# An unreadable example is not scored: it is reported as missing, the same as an absent file.
printf 'import std::io\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/unreadable.ruchy"
chmod 000 "$WORK_DIR/unreadable.ruchy"
UNREAD_OUT="$(run_check unreadable.ruchy)"
expect "unreadable example is reported MISSING, not scored" "$UNREAD_OUT" 'MISSING:.*not readable'

# Run level: an unreadable example must make the whole run exit 1, as a missing one does.
UNREAD_RUN_EXIT="$(cd "$WORK_DIR" && PATH="$WORK_DIR/bin:$PATH" bash "$CHECK" "$WORK_DIR/unreadable.ruchy" >/dev/null 2>&1; echo $?)"
expect "run exits 1 on an unreadable example" "exit=$UNREAD_RUN_EXIT" '^exit=1$'

# A2 and B5 read the lint output. A warning line that lacks the word "warning" used to pass.
LINT_OUT="$(run_check lintwarn.ruchy)"
expect "A2 fails an example that lint warns on" "$LINT_OUT" 'FAIL.*A2:'
expect "B5 fails an example with an unused binding" "$LINT_OUT" 'FAIL.*B5:'
expect "control: clean example passes A2" "$CLEAN_OUT" 'PASS.*A2:'
expect "control: clean example passes B5" "$CLEAN_OUT" 'PASS.*B5:'

# A lint-clean example whose path holds a pattern word must not fail B5 or A2.
for word in unused unreachable dead; do
    expect "B5 passes a lint-clean example whose path holds '$word'" "$(run_check "$word-dir/clean.ruchy")" 'PASS.*B5:'
done
expect "A2 passes a lint-clean example whose path holds 'warning'" "$(run_check warning-dir/clean.ruchy)" 'PASS.*A2:'
expect "A2 passes a lint-clean example whose path holds 'error'" "$(run_check error-dir/clean.ruchy)" 'PASS.*A2:'
# A real finding in a path that holds a pattern word must still fail B5.
expect "B5 still fails a real finding in a path holding 'unused'" "$(run_check unused-dir/lintwarn.ruchy)" 'FAIL.*B5:'
# A file with no extension named for a pattern word, with a real finding, must still fail B5.
cp "$WORK_DIR/lintwarn.ruchy" "$WORK_DIR/unused"
expect "B5 still fails a real finding in a file named 'unused' with no extension" "$(run_check unused)" 'FAIL.*B5:'
# A bare relative argument named 'dead', with a real finding, must still fail B5.
cp "$WORK_DIR/lintwarn.ruchy" "$WORK_DIR/dead"
expect "B5 still fails a real finding in a bare relative argument 'dead'" "$(cd "$WORK_DIR" && PATH="$WORK_DIR/bin:$PATH" bash "$CHECK" dead 2>&1)" 'FAIL.*B5:'

# C2 used `| head -1`, which exits 0 for a program that prints nothing.
SILENT_OUT="$(run_check silent.ruchy)"
expect "C2 fails a program that prints nothing" "$SILENT_OUT" 'FAIL.*C2:'
expect "control: clean example passes C2" "$CLEAN_OUT" 'PASS.*C2:'

# RUCHY selects the binary, and an unresolvable RUCHY stops the run instead of using PATH.
OVR_OUT="$(cd "$WORK_DIR" && RUCHY="$WORK_DIR/alt/ruchy-alt" PATH="$WORK_DIR/bin:$PATH" bash "$CHECK" "$WORK_DIR/clean.ruchy" 2>&1)"
expect "RUCHY override is the binary used" "$OVR_OUT" 'Using ruchy: .*/alt/ruchy-alt$'
BAD_OUT="$(cd "$WORK_DIR" && RUCHY="$WORK_DIR/missing" PATH="$WORK_DIR/bin:$PATH" bash "$CHECK" "$WORK_DIR/clean.ruchy" 2>&1; echo "exit=$?")"
expect "unresolvable RUCHY is reported" "$BAD_OUT" 'RUCHY=.*not executable'
expect "unresolvable RUCHY exits 1" "$BAD_OUT" '^exit=1$'

echo "falsification silent-pass: $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
