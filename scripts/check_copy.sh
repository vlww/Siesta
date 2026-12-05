#!/usr/bin/env bash
# Fails if a forbidden word (PRODUCT_SPEC.md section 2) appears in the built console, the console
# source, or the phone app's user-facing strings. /presenter is the only exclusion.
set -u
cd "$(dirname "$0")/.."
WORDS='bikes?|rides?|hoodies?|gyms?|replay[a-z]*|demos?|tests?|simulat[a-z]*|recorded|s1b|s2|s3|ectemp|psi|kalman|acgih|niosh|models?|algorithms?'
fail=0

scan() {   # scan <label> <files...>: whole-word, case-insensitive
  local label=$1; shift
  [ $# -eq 0 ] && { echo "check_copy: no files for $label"; fail=1; return; }
  local hits
  hits=$(grep -niE "\\b($WORDS)\\b" "$@" 2>/dev/null)
  if [ -n "$hits" ]; then echo "FORBIDDEN in $label:"; echo "$hits" | head -40; fail=1
  else echo "ok  $label ($# files)"; fi
}

# 1. built console (our chunks only: vendor = third-party libraries, presenter = excluded page)
built=$(find dashboard-v2/dist -type f \( -name '*.html' -o -name '*.js' -o -name '*.css' \) \
  ! -name 'presenter*' ! -name 'vendor-*' 2>/dev/null)
scan "dashboard-v2/dist" $built

# 2. console source (excluding src/presenter)
src=$(find dashboard-v2/src dashboard-v2/index.html -type f ! -path '*/presenter/*' 2>/dev/null)
scan "dashboard-v2/src" $src

# 3. phone app + widgets / Live Activity: every string literal
if [ -d app/ios/Siesta ]; then
  tmp=$(mktemp -d)
  for f in $(find app/ios/Siesta app/ios/SiestaWidgets -name '*.swift'); do
    grep -oE '"([^"\\]|\\.)*"' "$f" | sed "s|^|$(basename "$f"): |" >> "$tmp/strings.txt"
  done
  find app/ios/Siesta app/ios/SiestaWidgets -name '*.plist' -o -name '*.strings' | xargs cat >> "$tmp/strings.txt" 2>/dev/null
  scan "app/ios string literals" "$tmp/strings.txt"
  rm -rf "$tmp"
fi

[ $fail -eq 0 ] && echo "check_copy: PASS" || echo "check_copy: FAIL"
exit $fail
