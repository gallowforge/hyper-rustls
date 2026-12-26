#!/bin/bash
# Compares results.txt with what is expected: both test calls of a cell pass
# where "pass" is expected and both fail (the test itself, not the build)
# where "fail" is expected.
set -u
bad=0
while read -r line; do
    eval "$line"
    if [ "$test1" != "$expected" ] || [ "$test2" != "$expected" ]; then
        bad=1
        echo "NOT AS EXPECTED: $line"
    fi
done < "$RUNNER_TEMP/out/results.txt"
cat "$RUNNER_TEMP/out/results.txt"
[ "$bad" = 0 ] && echo "all cells as expected"
exit $bad
