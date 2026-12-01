# eviSeal — A3 baseline reproduction (ProofTrail 0.2.0)

This repository holds the A3 baseline for the eviSeal capstone project (CS299, MEng Cybersecurity). We run ProofTrail 0.2.0, the baseline selected in A2, and record what a receiving team can and cannot establish from a signed evidence package. All data is synthetic or public (NIST CFReDS); no real investigation evidence is used.

**Status (1 December 2026):** the A3 baseline runs are complete.

- **Windows 11 + Docker Desktop (WSL2), 28–29 Nov 2026:** 21 scenarios × 3 repetitions = 63 verifier runs, plus performance runs (1 KiB, 8 MiB, 128 MiB and a 318 MiB NIST CFReDS ext4 partition). Raw outputs: [`evidence/windows/raw/`](evidence/windows/raw/).
- **Fedora + Docker, 30 Nov 2026:** independent cross-check of 5 scenarios on a second machine. Raw outputs: [`evidence/fedora/five-checks.zip`](evidence/fedora/five-checks.zip), indexed in [`run_results.csv`](run_results.csv).
- **eviSeal itself is not implemented yet.** The Accept / Hold / Reject decisions below are the *expected* receiver decisions from the A2 policy, fixed before the runs. The design is A4 and the proof of concept is A5.

## Results summary

### Verifier outcomes (Windows, identical in all three repetitions)

| ProofTrail outcome | Scenarios | Count |
|---|---|---|
| `passed` (exit 0), incl. passed with warnings or skipped checks | N1–N3, P1–P6, A1, A2, A4, I1 | 13 |
| `failed` (exit 1) | T1, T2, T3, T5, T6, T7 | 6 |
| refused / blocked (exit 2) | T4 (no public key), A3 (export blocked) | 2 |

### Comparison with the expected receiver decision

A receiver that accepts every exit-0 result agrees with the expected decision in **11 of 21** scenarios, makes **10 incorrect acceptances** and **0 incorrect rejections**.

| Root cause of the incorrect acceptance | Scenarios |
|---|---|
| The verifier warned or skipped a check, but the overall result was still `passed` | P1, P2, P3, P6 |
| The verifier has no option to require the check (expected case, signed intake) | P4, P5 |
| The check is not offered by the baseline (grant authority and scope, image-content inventory) | A1, A2, A4, I1 |

The Fedora cross-check (N1, T1, T2, P2, N2) produced the same outcomes as the corresponding Windows scenarios.

### Performance (Windows, median of 3)

| Input | Acquire | Export | Verify | Peak memory acquire / export | Peak memory verify | Package size |
|---|---|---|---|---|---|---|
| 1 KiB | 0.460 s | 0.476 s | 0.017 s | 134 MiB | 4.5 MiB | 9,974 B |
| 8 MiB | 0.587 s | 0.648 s | 0.086 s | 134 MiB | 7.5 MiB | 8,397,565 B |
| 128 MiB | 2.468 s | 2.595 s | 0.671 s | 134 MiB | 8.3 MiB | 134,226,708 B |
| CFReDS ext4, 318 MiB | 6.264 s | 6.254 s | 1.869 s | 134 MiB | 8.3 MiB | 333,441,819 B |

The constant 134 MiB peak during acquire and export comes from ProofTrail's Argon2id key derivation (64 MiB memory cost).

## Reproduce

You need Docker. All runs are offline after the image is built.

### A. Full Windows suite (21 scenarios × 3, plus performance)

From the repository root (PowerShell or a Linux shell):

```sh
docker build -t eviseal-baseline:0.2.0 -f harness/Dockerfile .
docker run --rm -it --network none -v "${PWD}:/workspace" -w /workspace eviseal-baseline:0.2.0 bash
```

Inside the container:

```sh
bash harness/run_baseline.sh      # 21 scenarios x 3 repetitions, about 1-2 min
bash harness/perf.sh              # 1 KiB, 8 MiB, 128 MiB x 3
cat results/summary.md
```

Optional: `REPS=5 bash harness/run_baseline.sh`. To include the CFReDS partition in the performance run, see [`docs/windows-harness.md`](docs/windows-harness.md).

**Expected output:** `results/summary.md` shows every scenario as consistent across repetitions, 11 correct, 10 incorrect acceptances and 0 incorrect rejections, with the outcomes in the table above. Each repetition uses a new vault, keys and files, so hashes, IDs and timings differ between runs; the decisions do not.

New runs write to `results/`, which Git ignores. The committed record of our runs is `evidence/windows/raw/`.

### B. Fedora five-check replay

```sh
docker build -t eviseal-prooftrail-a3:0.2.0 .
docker run --rm -it --network none --user "$(id -u):$(id -g)" \
  -e HOME=/tmp -v "${PWD}:/workspace:Z" -w /workspace \
  eviseal-prooftrail-a3:0.2.0 bash scripts/finish_fedora_checks.sh
```

**Expected output:** N1 passed; T1 failed (exhibit digests); T2 failed (`manifest_files`: `cover.md` missing); P2 passed with a `ledger_chain` warning; N2 passed with the checkpoint matched.

### C. Check the committed Fedora evidence without rerunning

```sh
sha256sum evidence/fedora/five-checks.zip      # must equal source_bundle_sha256 in run_results.csv
mkdir -p /tmp/fc && cd /tmp/fc && unzip -q /workspace/evidence/fedora/five-checks.zip
cd five-checks && sha256sum -c SHA256SUMS      # every line must report OK
```

## Test IDs

The Windows harness and this repository's original test plan use different IDs. In the table, "Windows only" means the scenario was not repeated on Fedora.

| Repository test | Harness scenario | Condition | Expected decision |
|---|---|---|---|
| T01 | N1 | Intact signed package | Accept |
| T02 | T1 | Exhibit modified after export | Reject |
| T03 | T2 | Manifest-listed member removed | Reject |
| T04-old | P2 | Older export; retained checkpoint is beyond its ledger excerpt | Reject (known superseded) or Hold (warning only)¹ |
| T04-current | N2 | Current export; checkpoint matched | Accept |
| T05 | N3, I1 (Windows only) | ext4 image: genuine extraction / file never in the image | Accept / Hold |
| T06 | P4 (Windows only) | Valid package for a different case | Reject |
| — | T3–T7, P1, P3, P5, P6, A1–A4 (Windows only) | See [`harness/cases.csv`](harness/cases.csv) | See `cases.csv` |

¹ The harness records Reject for P2 because the team knew a newer export existed. A receiver with only the checkpoint warning would use Hold. Either way, ProofTrail's `passed` is an incorrect acceptance. See report section 3.2.

## Repository layout

| Path | Content |
|---|---|
| [`harness/`](harness/) | Windows suite: `Dockerfile`, `cases.csv` (scenarios and expected decisions), `run_baseline.sh`, `tamper.py`, `summarize.py`, `perf.sh` |
| [`evidence/windows/raw/`](evidence/windows/raw/) | Raw Windows outputs: `results.csv`, `results_classified.csv`, `summary.md`, `perf.csv`, `environment.txt`, `json/`, `logs/`, `groundtruth/` |
| [`evidence/windows/windows_scenario_summary.csv`](evidence/windows/windows_scenario_summary.csv) | One row per Windows scenario, linked to the raw files |
| [`evidence/fedora/five-checks.zip`](evidence/fedora/five-checks.zip) | Fedora packages, per-run JSON reports, public key, checkpoint, ground truth and `SHA256SUMS` |
| [`run_results.csv`](run_results.csv) | Index of the five Fedora runs |
| [`ground_truth.csv`](ground_truth.csv) | Test conditions and how ground truth was established, independently of ProofTrail |
| [`Dockerfile`](Dockerfile), [`scripts/`](scripts/) | Fedora image, replay script and capture helper |
| [`fixtures/`](fixtures/), [`fixtures.csv`](fixtures.csv) | Synthetic source files and their hashes |
| [`docs/lab.md`](docs/lab.md) | How the Fedora cross-check was produced and how to replay it |
| [`docs/windows-harness.md`](docs/windows-harness.md) | Details of the Windows suite and the CFReDS dataset |
| [`docs/submission.md`](docs/submission.md) | Where each A3 requirement is met |

## Data, licence and privacy

- **Synthetic fixtures** were created by the team and contain no personal data.
- **NIST CFReDS DFR-15** is a public NIST test image intended for tool testing. Its disk image is not redistributed here; `docs/windows-harness.md` gives its source and the SHA-256 values we checked.
- **No secrets are committed.** Vaults, private keys and working directories are excluded by `.gitignore`. Only public keys are included.

## Safety notes

- The scripts pass passphrases through `PROOFTRAIL_PASSPHRASE` and `PROOFTRAIL_KEY_PASSPHRASE`, which ProofTrail reads when no terminal is available. They and the passphrase values in the scripts are for testing only. Never use them with real evidence.
- Scripts must keep Unix (LF) line endings; `.gitattributes` enforces this. If a script fails with `$'\r': command not found`, run `sed -i 's/\r$//' harness/*.sh scripts/*.sh`.
