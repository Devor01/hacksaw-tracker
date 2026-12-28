#!/bin/bash
# bash test.sh TEST RESULT.csv     Can this computer read casinos' own pages? Looks at the casinos in test-sites.csv, in a temporary copy of this
# folder, and writes what their pages showed to RESULT.csv. It always writes something, also when it fails, and stops after about five minutes.
here=$(cd "$(dirname "$0")" && pwd); d=$(mktemp -d); cp -R "$here/." "$d"; cd "$d" || exit 0
echo "https://example.com/" > control.txt; bash browser.sh control.txt control > /dev/null     # does the browser work at all?
$(command -v timeout > /dev/null && echo timeout 240) bash run.sh test-sites.csv github > log.txt 2>&1; echo $? > code.txt
python3 rows.py "$1" > "$2"
[ -s "$2" ] || printf 'time,source,metric,series,value\n%s,casinos,exit_code,%s|the test itself failed,1\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" > "$2"
exit 0
