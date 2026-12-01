# A3 submission record

Repository: https://github.com/kwmx/eviSeal-A3
Final evidence commit: `936de2a2e95a92f43387ca8994fd8b9b964f63a6` (raw results, harness, README)
Submitted state: tag `a3-submission` (evidence commit plus the Windows line-ending fix found by the clean-clone test)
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

## Final checks before freezing the commit

- [ ] `sha256sum evidence/fedora/five-checks.zip` equals `source_bundle_sha256` in `run_results.csv` and the hash in report Appendix A.3.
- [ ] `evidence/windows/raw/results.csv` has 63 data rows.
- [ ] `git ls-files | grep -Ei 'vault|\.key$|private'` prints nothing.
- [ ] A fresh clone builds `harness/Dockerfile` and `bash harness/run_baseline.sh` reproduces the 11 / 10 / 0 summary.
- [x] The final commit hash is written above.
- [ ] The report cites the tag `a3-submission` and its commit hash.
