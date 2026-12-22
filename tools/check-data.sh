#!/usr/bin/env bash
# Run by the collect workflow before it commits (and runnable by hand): saved data is never lost.
# Compares every data file with the last commit and exits with an error, so nothing is saved, if
#   - a data file was deleted or got shorter (unless it was moved unchanged into data/archive/),
#   - a row saved before (its time, source, metric and series) is gone; only a value may be updated,
#   - a raw Spindex reading in data/manual/spindex-raw/ was changed or deleted.
set -u
status=0
# A file moved unchanged into data/archive/ (see data/archive/README.md) counts as kept: its old rows are all there.
archived=$(find data/archive -type f -name '*.csv' -exec git hash-object {} + 2>/dev/null)
for f in $(git ls-tree -r --name-only HEAD -- data | grep '\.csv$'); do
  if printf '%s\n' "$archived" | grep -qx "$(git rev-parse "HEAD:$f")"; then
    echo "$f is kept unchanged in data/archive/"; continue
  fi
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
