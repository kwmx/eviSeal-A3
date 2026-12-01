# Windows suite: scenarios, ground truth and CFReDS

The suite in [`../harness/`](../harness/) produced the 63 Windows runs reported in A3. It ran on 28–29 November 2026.

## Environment of the recorded runs

The full record is in `evidence/windows/raw/environment.txt`.

| Item | Value |
|---|---|
| Host | Windows 11, Docker Desktop with WSL2 (kernel 6.6.87.2), 8 CPUs, 7.7 GiB RAM available to the container |
| Image | `eviseal-baseline:0.2.0`, built from [`../harness/Dockerfile`](../harness/Dockerfile) on `rust:1.100-bookworm` (Debian 12) |
| Baseline | `prooftrail 0.2.0`, `pt-verify 0.2.0` (crate `prooftrail-verify`), installed with `cargo install --locked` |
| Helpers | GNU time, jq, python3, e2fsprogs (debugfs), The Sleuth Kit 4.11.1, mtools, dosfstools |

## How a run works

1. `run_baseline.sh` reads [`cases.csv`](../harness/cases.csv). The expected decision for every scenario was written there **before** the runs.
2. For each repetition (`REPS`, default 3) it creates a new vault and five Ed25519 keys: `examiner-01`, `examiner-02`, `leader-01`, `investigator-02`, `intruder-03`.
3. It builds each scenario's package. Tampering uses [`tamper.py`](../harness/tamper.py), which supports `modify-exhibit`, `remove-file`, `set-case` and `drop-last-event`.
4. It runs `pt-verify --json`, or `prooftrail export` for A3, and records:
   - result and exit code;
   - warned, failed and skipped checks;
   - wall time (nanosecond clock);
   - peak memory (GNU time `%M`);
   - package size.
5. [`summarize.py`](../harness/summarize.py) maps ProofTrail outcomes to receiver decisions and compares them with the expected decisions:
   - `passed`, including with warnings or skipped checks → Accept;
   - `failed`, or refused / blocked → Reject.

   ProofTrail has no Hold outcome. Each scenario is classified as `correct`, `incorrect_acceptance`, `incorrect_rejection`, `unexpected_hold` or `other_mismatch`.

## Ground truth (independent of ProofTrail)

- **Tampered packages:**
  - Each change is made by the script: a fixed `tamper.py` mode and target, or a specific key or command option.
  - What was changed is recorded in the `notes` column of `results.csv` (for example "cover.md removed", "case-n1 changed to case-zz").
  - The condition is therefore known before verification and does not depend on verifier output.
  - The expected decision comes from the A2 receiver policy.
- **ext4 scenarios (N3, I1):**
  - The image is built with `mkfs.ext4` from files whose SHA-256 values are recorded first.
  - The `debugfs` listing of the image is saved under `groundtruth/`.
  - I1 records as "extracted" a file that the listing shows was never in the image.
- **Freshness scenarios (P1, P2, N2):** the export order is known because the harness creates the exports itself. The checkpoint is taken from the ledger after a later export, outside the package.

## NIST CFReDS DFR-15 (performance and image ground truth)

| Item | Value |
|---|---|
| Source | NIST CFReDS, DFR-15 "list one of each object", `https://cfreds-archive.nist.gov/dfr-images/dfr-15-ext.dd.bz2` (public test data) |
| `dfr-15-ext.dd.bz2` | 2,277,791 bytes, SHA-256 `522d8c46e5875d9b18b09d9b932c9f0a2603d92b3902ff9df97859c010097ef1` |
| `dfr-15-ext.dd` | 1,073,742,336 bytes, SHA-256 `89f3c2499bd3ec6fdf59d6d923d9ae62c9447505f8573046b0e72c86eef79712` |
| Partitions (`mmls`) | Ext2 at sector 61, Ext3 at 651236, Ext4 at 1302472 |
| Ext4 partition used | `dd skip=1302472 count=651236` → 333,432,832 bytes (318 MiB), SHA-256 `ca7cfcffcbba74771c8a484d8bd6f920ad37e301692b060ac9ebae8bc7152e37` |
| Ground truth (`fls -r -p`, Sleuth Kit 4.11.1) | 10 entries, 0 deleted, listed below; saved under `evidence/windows/raw/groundtruth/cfreds/` |

The ten entries, with their inode numbers:

- `lost+found` (11)
- `Canopus-X4.txt` (12)
- `Canopus-hard-link-X4.txt` (hard link, inode 12)
- `.hidden-X4.txt` (13)
- `Mintaka-X4.txt` (14)
- `Mintaka-symbolic-link-X4.txt` (symlink, 15)
- `Lyra-dir-X4` (directory, 32641)
- `Lyra-dir-X4/Vega-FileInDir-X4` (32642)
- `Lyra-sym-linkToDir-X4` (symlink to directory, 16)
- `$OrphanFiles` (virtual)

The disk image is not committed (`data/` is ignored). To reproduce the CFReDS performance row, run these inside the container:

```sh
mkdir -p data && cd data
# download dfr-15-ext.dd.bz2 from the URL above into data/, then:
sha256sum dfr-15-ext.dd.bz2            # 522d8c46...097ef1
bunzip2 -k dfr-15-ext.dd.bz2
mmls dfr-15-ext.dd
dd if=dfr-15-ext.dd of=dfr-15-ext4-p3.dd bs=512 skip=1302472 count=651236
sha256sum dfr-15-ext4-p3.dd            # ca7cfcff...152e37
fls -r -p dfr-15-ext4-p3.dd
cd .. && CFREDS=/workspace/data/dfr-15-ext4-p3.dd bash harness/perf.sh
```

## Known biases and limits

- **One filesystem profile.** Only ext4 is covered, and only one CFReDS partition.
- **Small synthetic data.** Most packages contain small synthetic files.
- **Team-written expectations.** The team wrote the expected decisions from its own A2 policy. To limit this bias, they were fixed before the runs and published in `cases.csv`.
- **One machine for timings.** All Windows timings come from one laptop under WSL2. An earlier session on 28 Nov gave about 4.0 s for 128 MiB acquire and export, against 2.5 s on 29 Nov, so the timings vary between sessions.
- **Consistency, not significance.** Three repetitions show the decisions are consistent; they do not give statistical significance.
