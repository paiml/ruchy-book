#!/usr/bin/env bash
set -euo pipefail

RUCHY="${RUCHY:-ruchy}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MIN_LISTINGS=10

verify_dir() {
  local dir="$1"
  local count=0
  local f got want all

  mapfile -d '' -t all < <(find -L "$dir" -name '*.ruchy' -print0 | sort -z)
  for f in "${all[@]}"; do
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

# mdbook's own rule: an escaped link is printed as text, any other one is expanded
LINK='\\\{\{#.*\}\}|\{\{\s*#[a-zA-Z0-9_]+\s+[^}]+\}\}'

# every file that a page of the book includes exists, and there is at least one include.
# Not checked: whether the anchor or line range after the path exists.
check_includes() {
  local src=$1 page found links link type target rc count=0
  while IFS= read -r -d '' page; do
    rc=0
    found=$(LC_ALL=C grep -ozP "$LINK" "$page" | tr '\0' '\001') || rc=$?
    if [ "$rc" -gt 1 ]; then
      echo "FAIL: cannot search $page" >&2
      return 1
    fi
    mapfile -d $'\001' -t links < <(printf '%s' "$found")
    for link in "${links[@]}"; do
      [[ $link == '{{'* ]] || continue # escaped
      link=${link%'}}'}
      read -r -d '' type target _ <<<"${link#*#}" || true
      case $type in
        include | rustdoc_include) target=${target%%:*} ;; # drop :anchor or :10:20
        playground | playpen) ;;                           # mdbook keeps a colon here
        *) continue ;;
      esac
      count=$((count + 1))
      if [ ! -f "${page%/*}/$target" ]; then
        echo "FAIL: $page: included file is missing: $target" >&2
        return 1
      fi
    done
  done < <(find -L "$src" -type f -name '*.md' -print0)
  if [ "$count" -eq 0 ]; then
    echo "FAIL: no include in any page below $src (anti-vacuity)" >&2
    return 1
  fi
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
    find "$tmp/$f/src" -name '*.md' -exec sed -i "/{{#include [^}]*$f\.ruchy/d" {} +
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
  find "$tmp/book/src" -name '*.md' -exec truncate -s 0 {} +
  if check_includes "$tmp/book/src" 2>/dev/null; then
    echo "SELF-TEST FAIL: a book with no include must fail" >&2
    return 1
  fi

  # include forms and folders, each planted in a fresh copy of the pages
  mkdir -p "$tmp/forms/src/part"
  cp -r "$ROOT/src/." "$tmp/forms/src/"
  cp -r "$ROOT/listings" "$tmp/forms/"
  printf '{{ #include gone.ruchy }}\n' >"$tmp/forms/src/planted.md"
  if check_includes "$tmp/forms/src" 2>/dev/null; then
    echo "SELF-TEST FAIL: a missing target in the spaced form must fail" >&2
    return 1
  fi
  rm "$tmp/forms/src/planted.md"
  printf '{{#include gone.ruchy}}\n' >"$tmp/forms/src/part/planted.md"
  if check_includes "$tmp/forms/src" 2>/dev/null; then
    echo "SELF-TEST FAIL: a missing target in a subfolder page must fail" >&2
    return 1
  fi
  rm "$tmp/forms/src/part/planted.md"
  printf '\\{{#include gone.ruchy}}\n' >"$tmp/forms/src/planted.md"
  if ! check_includes "$tmp/forms/src"; then
    echo "SELF-TEST FAIL: an escaped include reads no file and must pass" >&2
    return 1
  fi
  mkdir -p "$tmp/nested/sub"
  cp "$tmp/good/good.ruchy" "$tmp/good/good.out" "$tmp/nested/"
  cp "$tmp/good/good.ruchy" "$tmp/nested/sub/uncovered.ruchy"
  if bash "$ROOT/scripts/verify-book.sh" "$tmp/nested" >/dev/null 2>&1; then
    echo "SELF-TEST FAIL: a listing without .out in a subfolder must fail" >&2
    return 1
  fi

  mkdir "$tmp/empty"
  if verify_dir "$tmp/empty" 2>/dev/null; then
    echo "SELF-TEST FAIL: empty dir must fail" >&2
    return 1
  fi
  mkdir "$tmp/bad"
  printf 'def main : Int := 1\n' > "$tmp/bad/bad.ruchy"
  printf '2\n' > "$tmp/bad/bad.out"
  if verify_dir "$tmp/bad" 2>/dev/null; then
    echo "SELF-TEST FAIL: wrong output must fail" >&2
    return 1
  fi
  printf 'def main : Int := (\n' > "$tmp/bad/bad.ruchy"
  if verify_dir "$tmp/bad" 2>/dev/null; then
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
