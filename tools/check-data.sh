#!/usr/bin/env bash
# Run by the collect workflow before it commits (and runnable by hand): saved data is never lost.
# Compares every data file with the last commit and exits with an error, so nothing is saved, if
#   - a data file was deleted or got shorter,
#   - a row saved before (its time, source, metric and series) is gone; only a value may be updated,
#   - a raw Spindex reading in data/manual/spindex-raw/ was changed or deleted.
set -u
status=0
for f in $(git ls-files 'data/*.csv'); do
  if [ ! -f "$f" ]; then
    echo "::error::$f was deleted"; status=1; continue
  fi
  before=$(git show HEAD:"$f" | wc -l)
  after=$(wc -l < "$f")
  if [ "$after" -lt "$before" ]; then
    echo "::error::$f went from $before to $after lines"; status=1
  fi
  # A row's key is the line without its last field (the value). Values never contain commas.
  lost=$(LC_ALL=C comm -23 \
    <(git show HEAD:"$f" | tr -d '\r' | sed -E 's/,[^,]*$//' | LC_ALL=C sort -u) \
    <(tr -d '\r' < "$f" | sed -E 's/,[^,]*$//' | LC_ALL=C sort -u))
  if [ -n "$lost" ]; then
    echo "::error::$f lost $(printf '%s\n' "$lost" | wc -l) saved rows, for example: $(printf '%s\n' "$lost" | head -1)"; status=1
  fi
done
changed=$(git diff --name-only --diff-filter=DM HEAD -- data/manual/spindex-raw)
if [ -n "$changed" ]; then
  echo "::error::saved raw Spindex readings were changed or deleted: $changed"; status=1
fi
if [ "$status" -eq 0 ]; then echo "data check passed: nothing saved before is missing"; fi
exit $status
