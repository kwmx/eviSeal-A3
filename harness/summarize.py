#!/usr/bin/env python3
"""Summarize results.csv (and perf.csv if present) into summary.md.

Classification follows A1/A2:
  correct              actual decision == expected decision
  incorrect_acceptance expected Hold or Reject, actual Accept
  incorrect_rejection  expected Accept, actual Reject
  unexpected_hold      expected Accept or Reject, actual Hold
  other_mismatch       expected Hold, actual Reject
ProofTrail has no Hold outcome, so its passed results (with or without
warnings or skipped checks) map to Accept.
"""
import csv
import statistics
import sys
from collections import Counter, defaultdict
from pathlib import Path


def classify(expected, actual):
    if actual == expected:
        return "correct"
    if actual == "Accept":
        return "incorrect_acceptance"
    if expected == "Accept" and actual == "Reject":
        return "incorrect_rejection"
    if actual == "Hold":
        return "unexpected_hold"
    return "other_mismatch"


def main(out):
    out = Path(out)
    rows = list(csv.DictReader(open(out / "results.csv", newline="")))
    for r in rows:
        r["classification"] = classify(r["expected_decision"], r["actual_decision"])
    with open(out / "results_classified.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)

    by_case = defaultdict(list)
    for r in rows:
        by_case[r["case_id"]].append(r)

    lines = ["# ProofTrail baseline: results summary", ""]
    env = (out / "environment.txt")
    if env.exists():
        lines += ["```", env.read_text().strip(), "```", ""]

    lines += ["## Decisions per case", "",
              "| Case | Category | Expected | ProofTrail result | Exit codes | Actual | Classification | Consistent across runs | Median verify time (s) |",
              "|---|---|---|---|---|---|---|---|---|"]
    order = [r["case_id"] for r in csv.DictReader(open(Path(__file__).parent / "cases.csv"))]
    totals = Counter()
    for cid in order:
        rs = by_case.get(cid, [])
        if not rs:
            continue
        results = sorted({r["pt_result"] for r in rs})
        exits = sorted({r["exit_code"] for r in rs})
        actuals = sorted({r["actual_decision"] for r in rs})
        classes = sorted({r["classification"] for r in rs})
        consistent = "yes" if len(actuals) == 1 and len(results) == 1 else "NO"
        times = [float(r["wall_s"]) for r in rs if r["wall_s"]]
        med = f"{statistics.median(times):.3f}" if times else ""
        totals[classes[0] if len(classes) == 1 else "inconsistent"] += 1
        lines.append(f"| {cid} | {rs[0]['category']} | {rs[0]['expected_decision']} | {', '.join(results)} | "
                     f"{', '.join(exits)} | {', '.join(actuals)} | {', '.join(classes)} | {consistent} ({len(rs)} runs) | {med} |")

    lines += ["", "## Counts (one per case)", "",
              "| Outcome | Cases |", "|---|---|"]
    for k in ["correct", "incorrect_acceptance", "incorrect_rejection", "unexpected_hold", "other_mismatch", "inconsistent"]:
        lines.append(f"| {k} | {totals.get(k, 0)} |")
    lines.append(f"| total | {sum(totals.values())} |")

    perf = out / "perf.csv"
    if perf.exists():
        prow = list(csv.DictReader(open(perf, newline="")))
        groups = defaultdict(list)
        for p in prow:
            groups[(p["size_label"], p["bytes"], p["step"])].append(p)
        lines += ["", "## Performance (median of runs)", "",
                  "| Input | Bytes | Step | Runs | Median time (s) | Median peak memory (MiB) | Median package size (bytes) | Exit codes |",
                  "|---|---|---|---|---|---|---|---|"]
        for (label, size, step), ps in groups.items():
            t = statistics.median(float(p["wall_s"]) for p in ps)
            m = statistics.median(int(p["max_rss_kb"]) for p in ps) / 1024
            sizes = [int(p["package_bytes"]) for p in ps if p["package_bytes"]]
            s = str(int(statistics.median(sizes))) if sizes else ""
            ex = ",".join(sorted({p["exit_code"] for p in ps}))
            lines.append(f"| {label} | {size} | {step} | {len(ps)} | {t:.3f} | {m:.1f} | {s} | {ex} |")

    (out / "summary.md").write_text("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "results")
