#!/usr/bin/env bash
# Structural verification for the IDLE-AI architecture documentation.
# Exits 0 when every check passes, 1 otherwise.
#
# Scratch output is written to .verify/ (gitignored). Every output file is
# truncated on write, so no cleanup step is needed.
set -uo pipefail
cd "$(dirname "$0")/.."

OUT=".verify"
mkdir -p "$OUT"
fail=0

# Published docs only: the spec and plan under docs/superpowers/ are working
# documents and are deliberately exempt from these checks.
docs() {
  find . -name '*.md' \
    -not -path './.git/*' \
    -not -path './docs/superpowers/*'
}

echo "==> 1. Placeholder scan"
if docs | xargs grep -nE '\b(TBD|TODO|FIXME|XXX)\b' > "$OUT/placeholders.txt" 2>/dev/null; then
  echo "FAIL: placeholder markers found"
  cat "$OUT/placeholders.txt"
  fail=1
else
  echo "    OK"
fi

echo "==> 2. Code fence balance"
: > "$OUT/fences.txt"
while IFS= read -r f; do
  n=$(grep -c '^```' "$f")
  if (( n % 2 != 0 )); then
    echo "$f has $n fence markers (odd)" >> "$OUT/fences.txt"
  fi
done < <(docs)
if [ -s "$OUT/fences.txt" ]; then
  echo "FAIL: unbalanced code fences"
  cat "$OUT/fences.txt"
  fail=1
else
  echo "    OK"
fi

echo "==> 3. Mermaid fence openers are well formed"
: > "$OUT/mermaid.txt"
while IFS= read -r f; do
  # A mermaid block must open with exactly ```mermaid on its own line.
  grep -nE '^```(mermaid[A-Za-z]+|Mermaid)' "$f" >> "$OUT/mermaid.txt" 2>/dev/null || true
done < <(docs)
if [ -s "$OUT/mermaid.txt" ]; then
  echo "FAIL: malformed mermaid fence openers"
  cat "$OUT/mermaid.txt"
  fail=1
else
  echo "    OK"
fi

echo "==> 4. Internal links resolve"
: > "$OUT/links.txt"
while IFS= read -r f; do
  d=$(dirname "$f")
  grep -oE '\]\([^)]+\)' "$f" 2>/dev/null \
    | sed -E 's/^\]\(//; s/\)$//' \
    | while IFS= read -r link; do
        case "$link" in
          http://*|https://*|mailto:*|'#'*) continue ;;
        esac
        target="${link%%#*}"
        [ -z "$target" ] && continue
        if [ ! -e "$d/$target" ]; then
          echo "$f -> $link" >> "$OUT/links.txt"
        fi
      done
done < <(docs)
if [ -s "$OUT/links.txt" ]; then
  echo "FAIL: broken internal links"
  cat "$OUT/links.txt"
  fail=1
else
  echo "    OK"
fi

echo "==> 5. Contract addresses are whitelisted"
docs | xargs grep -ohE '0x[0-9a-fA-F]{40}' 2>/dev/null \
  | tr 'A-F' 'a-f' | sort -u > "$OUT/found-addresses.txt"
tr 'A-F' 'a-f' < tools/known-addresses.txt \
  | grep -oE '0x[0-9a-f]{40}' | sort -u > "$OUT/known-addresses.txt"
comm -23 "$OUT/found-addresses.txt" "$OUT/known-addresses.txt" > "$OUT/unknown-addresses.txt"
if [ -s "$OUT/unknown-addresses.txt" ]; then
  echo "FAIL: addresses not present in tools/known-addresses.txt"
  cat "$OUT/unknown-addresses.txt"
  fail=1
else
  echo "    OK"
fi

echo "==> 6. Deployer credential is not reproduced"
# The leaked key must never appear in the documentation. Match on a
# distinctive prefix rather than storing the whole value here.
if docs | xargs grep -nil 'b2a4beeb5db5eb35' > "$OUT/credential.txt" 2>/dev/null; then
  echo "FAIL: leaked deployer key present in documentation"
  cat "$OUT/credential.txt"
  fail=1
else
  echo "    OK"
fi

echo
if [ "$fail" -eq 0 ]; then
  echo "All checks passed."
else
  echo "Verification failed."
fi
exit "$fail"
