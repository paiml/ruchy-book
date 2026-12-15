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
        if grep -q BADCOMPILE "$2"; then exit 1; fi
        out="a.out"
        prev=""
        for arg in "$@"; do
            if [ "$prev" = "-o" ]; then out="$arg"; fi
            prev="$arg"
        done
        printf '#!/usr/bin/env bash\necho "stub output"\n' > "$out"
        chmod +x "$out"
        exit 0 ;;
esac
exit 0
STUB
chmod +x "$WORK_DIR/bin/ruchy"

printf 'fun main() {\n    println("hello")\n}\n' > "$WORK_DIR/clean.ruchy"
printf '// BADCOMPILE\nfun main() {\n    println("hello")\n}\n' > "$WORK_DIR/badcompile.ruchy"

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

echo "falsification compile: $PASSED passed, $FAILED failed"
[ "$FAILED" -eq 0 ]
