#!/bin/bash
# bash browser.sh LIST FOLDER     Opens each address (first column of LIST) in a browser without a window, three at a time (more fills the memory of a
# computer with 8 GB, and pages then come back empty; BROWSERS=5 changes it), and saves what it
# built as FOLDER/1.html, FOLDER/2.html and so on. A new empty profile for each page, no clicks. (Started from Python, Chrome can hang.)
C=${CHROME:-$(cat chrome-path 2>/dev/null || command -v google-chrome || command -v chromium)}
mkdir -p "$2"; F=$(cd "$2" && pwd); export C F
one() {
  local n="${1%% *}" u="${1#* }" d i p; d=$(mktemp -d)
  "$C" --headless=new --disable-gpu --no-first-run --no-default-browser-check --mute-audio --disable-extensions --use-mock-keychain --password-store=basic \
    --user-data-dir="$d/p" --user-agent="hacksaw-tracker/1.0 (personal market research)" --virtual-time-budget=12000 --dump-dom "$u" > "$F/$n.html" 2> "$F/$n.err" < /dev/null & p=$!
  for i in $(seq 1 70); do sleep .5; kill -0 $p 2>/dev/null || break; done
  kill $p 2>/dev/null; pkill -f "user-data-dir=$d/p"; sleep .3; rm -rf "$d"
}
export -f one
cut -f1 "$1" | awk 'NF{print NR" "$1}' | tr '\n' '\0' | xargs -0 -n 1 -P ${BROWSERS:-3} bash -c 'one "$1"' _ 2>/dev/null
echo "pages opened: $(wc -l < "$1" | tr -d ' '), with content: $(find "$F" -name '*.html' -size +1k | wc -l | tr -d ' ')"
