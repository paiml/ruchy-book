#!/usr/bin/env bash
set -euo pipefail

RUCHY="${RUCHY:-ruchy}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MIN_LISTINGS=10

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

# every {{#include}} target in the chapters exists, and there is at least one
check_includes() {
  local src=$1 includes target
  includes=$(grep -ohE '\{\{#include +[^} ]+' "$src"/*.md || true)
  if [ -z "$includes" ]; then
    echo "FAIL: no {{#include}} in $src/*.md (anti-vacuity)" >&2
    return 1
  fi
  while read -r _ target; do
    target=${target%%:*} # drop :anchor or :10:20
    if [ ! -f "$src/$target" ]; then
      echo "FAIL: included file is missing: $target" >&2
      return 1
    fi
  done <<<"$includes"
}

# what must be in the book, checked without ruchy
check_book() {
  local root=$1 f
  local files=("$root"/listings/*.ruchy)
  check_includes "$root/src" || return 1
  for f in ch07_testing ch08_skins ch10_transpile; do
    if [ ! -f "$root/listings/$f.ruchy" ]; then
      echo "FAIL: listings/$f.ruchy is gone, its extra check would be skipped" >&2
      return 1
    fi
  done
  if [ "${#files[@]}" -lt "$MIN_LISTINGS" ]; then
    echo "FAIL: ${#files[@]} listings, the floor is $MIN_LISTINGS" >&2
    return 1
  fi
}

self_test() {
  local tmp
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' RETURN

  # positive control: a good listing must pass, or the failures below prove nothing.
  # A new process, so that set -e applies to every ruchy call.
  mkdir "$tmp/good"
  printf 'def main : Int := 42\n' >"$tmp/good/good.ruchy"
  printf '42\n' >"$tmp/good/good.out"
  if ! bash "$ROOT/scripts/verify-book.sh" "$tmp/good" >/dev/null; then
    echo "SELF-TEST FAIL: a good listing must pass (is $RUCHY working?)" >&2
    return 1
  fi

  # planted faults in a copy of the book
  mkdir "$tmp/book"
  cp -r "$ROOT/src" "$ROOT/listings" "$tmp/book/"
  if ! check_book "$tmp/book"; then
    echo "SELF-TEST FAIL: the book as it is must pass" >&2
    return 1
  fi
  # each listing with an extra check, gone with its include, count kept: only the guard sees it
  for f in ch07_testing ch08_skins ch10_transpile; do
    mkdir "$tmp/$f"
    cp -r "$ROOT/src" "$ROOT/listings" "$tmp/$f/"
    rm "$tmp/$f/listings/$f.ruchy"
    sed -i "/{{#include [^}]*$f\.ruchy/d" "$tmp/$f"/src/*.md
    : >"$tmp/$f/listings/filler.ruchy"
    if ! check_includes "$tmp/$f/src" || check_book "$tmp/$f" 2>/dev/null; then
      echo "SELF-TEST FAIL: a book without $f.ruchy must fail" >&2
      return 1
    fi
  done
  # one listing deleted together with its include: only the floor sees it
  rm "$tmp/book/listings/ch01_hello.ruchy"
  : >"$tmp/book/src/ch01-getting-started.md"
  if check_book "$tmp/book" 2>/dev/null; then
    echo "SELF-TEST FAIL: a listing below the floor must fail" >&2
    return 1
  fi
  rm "$tmp/book/listings/ch08_skins.en"
  if check_includes "$tmp/book/src" 2>/dev/null; then
    echo "SELF-TEST FAIL: a missing include target must fail" >&2
    return 1
  fi
  for f in "$tmp"/book/src/*.md; do : >"$f"; done
  if check_includes "$tmp/book/src" 2>/dev/null; then
    echo "SELF-TEST FAIL: a book with no include must fail" >&2
    return 1
  fi

  mkdir "$tmp/empty"
  if verify_dir "$tmp/empty" 2>/dev/null; then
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

case "${1:-}" in
  --self-test) self_test ;;
  "")
    check_book "$ROOT"
    verify_dir "$ROOT/listings"
    ;;
  *) verify_dir "$1" ;;
esac
