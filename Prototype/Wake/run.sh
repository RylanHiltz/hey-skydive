#!/bin/bash
# The default only summarizes saved counts. No live integration or app build.
set -euo pipefail
src="$(cd "$(dirname "$0")" && pwd)"
case ${1:---report} in
  --report) cd "$src/Results"; exec python3 "$src/report.py" ;;
  --benchmark|--detector) mode="$1" ;;
  *) echo "Usage: bash run.sh [--report|--detector|--benchmark]" >&2; exit 2 ;;
esac
work=$(mktemp -d "${TMPDIR:-/tmp}/hey-keyword.XXXXXXXX")
cd "$work"
echo "Synthetic audio and results in $work"
voices=$(/usr/bin/say -v '?')
for voice in Daniel Rishi Moira Samantha Karen Tessa; do
    grep -q "^$voice " <<< "$voices" || { echo "Missing local voice $voice" >&2; exit 1; }
done
python3 "$src/fixtures.py"
python3 "$src/contrast.py"
compile=(swiftc -O -whole-module-optimization -module-cache-path "$work/cache" "$src/Signal.swift")
"${compile[@]}" "$src/Keyword.swift" "$src/StreamingTests.swift" -o stream-test
./stream-test
"${compile[@]}" "$src/Keyword.swift" "$src/Run.swift" -o kw
while read -r name strict relaxed; do
    ./kw dev 1 "--$name" > "$name-dev.tsv"
    ./kw test "$strict" "--$name" > "$name.tsv"
    ./kw test "$relaxed" "--$name" > "$name-relaxed.tsv"
done < "$src/thresholds.tsv"
for name in personal contrast-relaxed; do
    awk -F '\t' '$3=="voice" && $4=="voice"{print $1 "\t" $2 "\t" $3}' "$name.tsv" > hits.tsv
    if [[ "$name" == personal ]]; then
        ./kw hits 0.40 --personal --pace > personal-paced.tsv
    else
        ./kw hits 0.02 --contrast --pace > contrast-relaxed-paced.tsv
    fi
done
if [[ "$mode" == --benchmark ]]; then
    cp "$src/Reference/Core.swift.txt" Core.swift
    cat "$src/Reference/Listener.swift.txt" "$src/Baseline.swift" > AppleRunner.swift
    swiftc -O -module-cache-path "$work/cache" Core.swift "$src/Signal.swift" AppleRunner.swift -o comparison
    ./comparison all test.tsv | cut -f1-5 > apple.tsv
else
    echo "Using the previously measured Apple baseline for reference."
    cp "$src/Results/apple.tsv" apple.tsv
fi
python3 "$src/report.py"
