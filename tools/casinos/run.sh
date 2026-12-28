#!/bin/bash
# bash run.sh LIST.csv NAME     Looks at every site in LIST (columns site, country), first by script, then in a browser what a script couldn't settle.
cd "$(dirname "$0")" || exit 1; W=$(mktemp -d)
python3 look.py "$1" "$2" "$W" || exit 1
for n in 1 2; do
  [ -f status.py ] && python3 status.py trim "$W/browser.txt"
  [ -s "$W/browser.txt" ] || break
  bash browser.sh "$W/browser.txt" "$W/pages$n"; python3 look.py $n "$2" "$W"
done
rm -rf "$W"
