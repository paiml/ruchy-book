#!/usr/bin/env bash
set -euo pipefail

RUCHY="${RUCHY:-ruchy}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LISTINGS="${1:-$ROOT/listings}"

verify_dir() {
  local dir="$1"
  local count=0
  local f got want

  for f in "$dir"/*.ruchy; do
    if [ ! -e "$f" ]; then
      continue
    fi
    count=$((count + 1))
    "$RUCHY" check "$f" >/dev/null
    got=$("$RUCHY" run "$f")
    if [ ! -f "${f%.ruchy}.out" ]; then
      echo "FAIL: missing ${f%.ruchy}.out" >&2
      return 1
    fi
    want=$(cat "${f%.ruchy}.out")
    if [ "$got" != "$want" ]; then
      echo "FAIL: $f: got '$got', want '$want'" >&2
      return 1
    fi
  done

  if [ "$count" -eq 0 ]; then
    echo "FAIL: zero .ruchy files in $dir (anti-vacuity)" >&2
    return 1
  fi

  if [ -f "$dir/ch07_testing.ruchy" ]; then
    "$RUCHY" test "$dir/ch07_testing.ruchy" >/dev/null
  fi
  if [ -f "$dir/ch08_skins.ruchy" ]; then
    local base_ir alt_ir ext
    base_ir=$("$RUCHY" ir "$dir/ch08_skins.ruchy")
    for ext in yaml en voice; do
      alt_ir=$("$RUCHY" ir "$dir/ch08_skins.$ext")
      if [ "$base_ir" != "$alt_ir" ]; then
        echo "FAIL: IR mismatch for ch08_skins.$ext" >&2
        return 1
      fi
    done
  fi
  if [ -f "$dir/ch10_transpile.ruchy" ]; then
    "$RUCHY" transpile "$dir/ch10_transpile.ruchy" >/dev/null
  fi

  echo "OK: verified $count listings in $dir"
}

self_test() {
  local tmp
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' RETURN

  if verify_dir "$tmp" 2>/dev/null; then
    echo "SELF-TEST FAIL: empty dir must fail" >&2
    return 1
  fi
  printf 'def main : Int := 1\n' > "$tmp/bad.ruchy"
  printf '2\n' > "$tmp/bad.out"
  if verify_dir "$tmp" 2>/dev/null; then
    echo "SELF-TEST FAIL: wrong output must fail" >&2
    return 1
  fi
  printf 'def main : Int := (\n' > "$tmp/bad.ruchy"
  if verify_dir "$tmp" 2>/dev/null; then
    echo "SELF-TEST FAIL: syntax error must fail" >&2
    return 1
  fi
  echo "SELF-TEST PASS"
}

if [ "${1:-}" = "--self-test" ]; then
  self_test
else
  verify_dir "$LISTINGS"
fi
