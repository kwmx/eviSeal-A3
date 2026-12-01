# A3 submission record

Repository: https://github.com/kwmx/eviSeal-A3
Final evidence commit: `936de2a2e95a92f43387ca8994fd8b9b964f63a6` (raw results, harness, README)
Submitted state: tag `a3-submission` (evidence commit plus later fixes to scripts and documentation; results unchanged)
Lab setup revision: `f97c8117bbb4` (original Dockerfile)

## Where each A3 requirement is met

| A3 requirement | Where |
|---|---|
| Operational baseline in a safe lab; version and configuration documented | `harness/Dockerfile`, `Dockerfile`, `evidence/windows/raw/environment.txt`, Fedora `five-checks/provenance.json`; all runs offline (`--network none`) with synthetic or public data |
| Reproducible setup: repository URL, dependencies, container spec, configuration, expected output | `README.md` (sections "Reproduce" and "Expected output"), `docs/windows-harness.md` |
| At least four controlled test cases with normal, negative and security-positive cases | 21 scenarios in `harness/cases.csv`: 3 normal, 7 negative, 6 receiver-policy, 4 approval, 1 image |
| Dataset, licence or permission, ground-truth definition, privacy classification, known biases | `README.md` ("Data, licence and privacy"), `docs/windows-harness.md` ("Ground truth", "NIST CFReDS", "Known biases and limits"), `ground_truth.csv` |
| Baseline execution evidence: outputs, logs, measured results | `evidence/windows/raw/`, `evidence/fedora/five-checks.zip`, `run_results.csv` |
| Analysis of problems and limitations | `README.md` (root-cause table); report sections 4–5 |

## Checks completed on 1 December 2026

| Check | Result |
|---|---|
| SHA-256 of `evidence/fedora/five-checks.zip` | `59fa3e32…`; matches `source_bundle_sha256` in `run_results.csv` and report Appendix A.4 |
| `sha256sum -c SHA256SUMS` inside the bundle | All lines OK |
| Rows in `evidence/windows/raw/results.csv` | 63 (21 scenarios × 3) |
| Private keys, vaults or disk images in the repository | None |
| Fresh clone on Windows, `harness/Dockerfile` rebuilt, `REPS=1 bash harness/run_baseline.sh` | 11 correct, 10 incorrect acceptances, 0 incorrect rejections. The first attempt exposed a line-ending problem in `harness/cases.csv`, fixed in the tagged commit. |
| Report cover and reference [2] | Cite tag `a3-submission` |
