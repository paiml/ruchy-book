#!/usr/bin/env bash
# Falsifier for the D2 and D3 points of scripts/falsification-check.sh. The two points
# compiled each example into the working directory, so every run left an a.out there,
# and D3 repeated D2's exit-status check. This script fails while a compile writes
# into the caller's directory and passes once compile output goes to a scratch path.
# Set FALSIF_SCRIPT to test another copy of the check script.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="${FALSIF_SCRIPT:-$SCRIPT_DIR/falsification-check.sh}"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/ruchy-falsif-compile.XXXXXX")"
cleanup() {
    case "${WORK_DIR:-}" in
        ""|"/"|"/tmp"|"/home"|"/root") return 0 ;;
    esac
    if [ -d "$WORK_DIR" ]; then
        rm -rf "${WORK_DIR:?}"
    fi
}
trap cleanup EXIT

# Stub ruchy. Like real `ruchy compile`, it writes ./a.out when no -o is given and
# writes to the -o path otherwise. A BADCOMPILE marker in the example makes compile fail.
mkdir -p "$WORK_DIR/bin" "$WORK_DIR/cwd"
cat > "$WORK_DIR/bin/ruchy" <<'STUB'
#!/usr/bin/env bash
case "$1" in
    --version) echo "ruchy stub"; exit 0 ;;
    check|transpile|fmt) exit 0 ;;
    lint) echo "No issues found in $2"; exit 0 ;;
    run) echo "stub output"; exit 0 ;;
    compile)
        printf '%s\n' "$*" >> "${RUCHY_STUB_LOG:-/dev/null}"
        if grep -q BADCOMPILE "$2"; then exit 1; fi
        out="a.out"
        prev=""
        for arg in "$@"; do
            if [ "$prev" = "-o" ]; then out="$arg"; fi
            prev="$arg"
        done
        # NOBIN: reports success and writes no binary. DIFFBIN: the binary prints other text.
        if grep -q NOBIN "$2"; then exit 0; fi
        body='echo "stub output"'
        if grep -q DIFFBIN "$2"; then body='echo "compiled other"'; fi
        printf '#!/usr/bin/env bash\n%s\n' "$body" > "$out"
        chmod +x "$out"
        exit 0 ;;
esac
exit 0
STUB
chmod +x "$WORK_DIR/bin/ruchy"

printf 'fun main() {\n    println("hello")\n}\n' > "$WORK_DIR/clean.ruchy"
printf '// BADCOMPILE\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/badcompile.ruchy"
printf '// NOBIN\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/nobin.ruchy"
printf '// DIFFBIN\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/diffbin.ruchy"

PASSED=0
FAILED=0

# Runs the check from a fresh directory, so any file it leaves behind is visible.
run_check() {
    local dir="$WORK_DIR/cwd.$RANDOM"
    mkdir -p "$dir"
    (cd "$dir" && PATH="$WORK_DIR/bin:$PATH" TMPDIR="$WORK_DIR" bash "$CHECK" "$WORK_DIR/$1" 2>&1) || true
    echo "$dir" > "$WORK_DIR/last_dir"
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
CLEAN_DIR="$(cat "$WORK_DIR/last_dir")"
expect "control: clean example passes D2" "$CLEAN_OUT" 'PASS.*D2:'
expect "control: clean example passes D3" "$CLEAN_OUT" 'PASS.*D3:'
if [ -e "$CLEAN_DIR/a.out" ]; then
    echo "FAIL: D2/D3 left a.out in the working directory"
    FAILED=$((FAILED + 1))
else
    echo "PASS: a compile leaves no a.out in the working directory"
    PASSED=$((PASSED + 1))
fi

BAD_OUT="$(run_check badcompile.ruchy)"
expect "D2 fails an example that does not compile" "$BAD_OUT" 'FAIL.*D2:'
expect "D3 fails an example that does not compile" "$BAD_OUT" 'FAIL.*D3:'

# D3 must test the binary D2 built. D2 can pass with no binary (exit 0 only), and D3
# must then fail; a binary whose output differs from `ruchy run` must fail D3 too.
NOBIN_OUT="$(run_check nobin.ruchy)"
expect "D2 passes when compile exits 0 (exit status only)" "$NOBIN_OUT" 'PASS.*D2:'
expect "D3 fails when D2 produced no binary" "$NOBIN_OUT" 'FAIL.*D3:'
DIFF_OUT="$(run_check diffbin.ruchy)"
expect "D3 fails when the compiled binary prints other output" "$DIFF_OUT" 'FAIL.*D3:'
expect "control: clean example passes D3 (binary output equals run output)" "$CLEAN_OUT" 'PASS.*D3:'

# TMPDIR names a directory that does not exist, so mktemp cannot make the scratch
# directory. The check must exit non-zero before any compile runs. A run that carries on
# would compile to a path outside any scratch directory and could still report a pass.
NODIR_TMP="$WORK_DIR/no-such-dir"
NODIR_CWD="$WORK_DIR/cwd.nodir"
NODIR_LOG="$WORK_DIR/nodir-compile.log"
mkdir -p "$NODIR_CWD"
NODIR_RC=0
(cd "$NODIR_CWD" && PATH="$WORK_DIR/bin:$PATH" TMPDIR="$NODIR_TMP" RUCHY_STUB_LOG="$NODIR_LOG" \
    bash "$CHECK" "$WORK_DIR/clean.ruchy" >/dev/null 2>&1) || NODIR_RC=$?
if [ "$NODIR_RC" -ne 0 ]; then
    echo "PASS: unusable TMPDIR makes the check exit non-zero"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: unusable TMPDIR made the check exit 0"
    FAILED=$((FAILED + 1))
fi

COMPILES_OUTSIDE=0
if [ -f "$NODIR_LOG" ]; then
    while IFS= read -r line; do
        out_path=""
        case "$line" in *" -o "*) out_path="${line##* -o }" ;; esac
        case "$out_path" in
            "$WORK_DIR"/?*) ;;
            *) COMPILES_OUTSIDE=$((COMPILES_OUTSIDE + 1)) ;;
        esac
    done < "$NODIR_LOG"
fi
if [ "$COMPILES_OUTSIDE" -eq 0 ]; then
    echo "PASS: no compile runs when the scratch directory cannot be created"
    PASSED=$((PASSED + 1))
else
    echo "FAIL: $COMPILES_OUTSIDE compile call(s) with an output path outside a scratch directory"
    FAILED=$((FAILED + 1))
fi

echo "falsification compile: $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
