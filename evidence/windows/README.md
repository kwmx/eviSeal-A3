# Windows baseline evidence (28–29 November 2026)

These files were produced by [`../../harness/run_baseline.sh`](../../harness/run_baseline.sh) and [`../../harness/perf.sh`](../../harness/perf.sh) inside the `eviseal-baseline:0.2.0` container. The image was built from [`../../harness/Dockerfile`](../../harness/Dockerfile). The files were copied unchanged from the run's `results/` folder.

| File in `raw/` | Content |
|---|---|
| `environment.txt` | Tool versions, OS, kernel, CPU and memory of the run |
| `results.csv` | 63 rows (21 scenarios × 3 repetitions). Columns: expected decision, ProofTrail result, exit code, warned / failed / skipped checks, wall time, peak memory, package size, notes |
| `results_classified.csv` | Same rows plus the actual receiver decision and the classification |
| `summary.md` | Per-scenario table, totals and performance medians, as used in the report |
| `json/rep<N>_<case>.json` (+ `.err`) | Full `pt-verify --json` report and stderr for every verification run (20 scenarios × 3; A3 is an export, see `logs/`) |
| `logs/<case>.txt`, `logs/rep<N>_A3_export.txt`, `logs/perf.log` | Readable verifier output (repetition 1), A3 export attempts, performance log |
| `groundtruth/rep<N>/` | `debugfs` listings and SHA-256 values for the ext4 scenarios N3 and I1 |
| `groundtruth/cfreds/` | NIST CFReDS DFR-15 ground truth: SHA-256 of the download, the full disk and the ext4 partition; `fsstat`; `fls` listings (all, allocated, deleted: 10 / 10 / 0 entries) |
| `perf.csv` | Every performance measurement (size, repetition, step, exit, time, peak memory, package size) |

Working vaults (`work/`) and generated performance inputs (`perf-inputs/`) were not copied. They contain private keys or large random files, and the scripts regenerate them.

**Known recording issue:** in `results.csv` the `pt_result` field for T4 (no public key) is empty. The original script could not parse the verifier's non-JSON usage error. The exit code (2) and the decision (Reject, correct) were recorded correctly. The committed `harness/run_baseline.sh` contains the fix, so new runs record `refused`.
