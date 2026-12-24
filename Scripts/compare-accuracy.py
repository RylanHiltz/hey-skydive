"""Compare two TSV replays with identical cases. Times are in milliseconds."""
from collections import Counter
from statistics import median
from sys import argv


def read(path):
    results = {}
    with open(path, encoding="utf8") as rows:
        for line in rows:
            name, profile, target, action, ms, _ = line.rstrip("\n").split("\t")
            key = (name, profile, target)
            if key in results:
                raise ValueError("Duplicate clip " + name)
            results[key] = (action, int(ms))
    return results


before, after = map(read, argv[1:])
if not before or before.keys() != after.keys():
    raise ValueError("Provide two runs with identical clips")
targets = sorted({k[2] for k in before} - {"ignore", "voice"})
for profile in ["all", "normal", "clean", "fast", "soft", "hiss", "fan", "mix", "conversation", *targets]:
    keys = [k for k in before if k[2] != "ignore" and (k[1] == profile or k[2] == profile or
            profile == "all" or (profile == "normal" and k[2] == "voice" and k[1] in ("clean", "fast")))]
    if not keys:
        continue
    matched = [k for k in keys if before[k][0] == after[k][0] == k[2]]
    print(f"{profile} (n={len(keys)})")
    for label, results in [("before", before), ("after", after)]:
        times = sorted(results[k][1] for k in keys if results[k][0] == k[2])
        paired = [results[k][1] for k in matched]
        print(label, "hits", len(times), "median", median(times) if times else "-",
              "matched median", median(paired) if paired else "-", "n", len(matched),
              "range", (min(times), max(times)) if times else "-")
for label, results in [("before", before), ("after", after)]:
    print(label, "negative controls", dict(Counter(v[0] for k, v in results.items() if k[2] == "ignore")))
for k in before:
    if before[k][0] != after[k][0]:
        print(*k[:2], before[k][0], "->", after[k][0])
