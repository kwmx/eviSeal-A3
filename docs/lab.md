# Fedora cross-check procedure

This page describes how the five Fedora runs in [`../evidence/fedora/five-checks.zip`](../evidence/fedora/five-checks.zip) were produced on 30 November 2026, and how to replay them. The full 21-scenario Windows suite is described in [`windows-harness.md`](windows-harness.md).

## Environment

The image is built from the root [`Dockerfile`](../Dockerfile):
- base `rust:1.100-bookworm`;
- `prooftrail` 0.2.0 and `prooftrail-verify` 0.2.0, installed with `cargo install --locked`;
- Python 3 and GNU time.

The runs used the Rust verifier `pt-verify`. Python only captures the runs. The run was offline (`--network none`) and used only the synthetic fixture `fixtures/evidence.txt`.

## What the replay script does

[`../scripts/finish_fedora_checks.sh`](../scripts/finish_fedora_checks.sh) runs these steps in a new vault:

1. Creates an Ed25519 key `examiner-01` and copies its public key to `reference/`, outside the package.
2. **N1.** Acquires the fixture with a signed intake event and exports the case.
3. **T1.** Copies N1 and flips one bit at byte 0 of the embedded exhibit. The signed manifest is kept.
4. **T2.** Copies N1 and removes `cover.md`, which the manifest lists.
5. **Mutation record.** Before verification, records the changed member, the offset, the bytes and hashes before and after, and checks that every other member is byte-identical to N1. The record is saved as `mutation-record.json`, or `ground-truth/T2.json` in the original bundle.
6. **P2 and N2.** Exports a second case, adds a signed analysis event, and exports the case again. The first export is P2 (older) and the second is N2 (current).
7. **Checkpoint.** Reads one checkpoint from the live ledger after the second export. Both P2 and N2 are verified against this same checkpoint.

Each verification goes through [`../scripts/capture_verify.py`](../scripts/capture_verify.py). It runs `pt-verify --json` with the public key, plus the checkpoint for P2 and N2, and returns the verifier's exit code. It stops if the output directory already exists, if the run exceeds 120 s, or if the archive is larger than 64 MiB.

## Files recorded for each run

| File | Content |
| --- | --- |
| `report.json` | Raw verifier JSON output |
| `stderr.txt` | Verifier diagnostics |
| `command.json` | Executed arguments |
| `metadata.json` | Input hashes, exit code, capture status and timing |
| `metrics.txt` | GNU time measurements, including peak memory in KiB |

[`../run_results.csv`](../run_results.csv) has one row per run. Each row links to its `report.json` inside the bundle and records the result, the exit code, and every warning and skipped check.

## Replay

```sh
docker build -t eviseal-prooftrail-a3:0.2.0 .
docker run --rm -it --network none --user "$(id -u):$(id -g)" \
  -e HOME=/tmp -v "${PWD}:/workspace:Z" -w /workspace \
  eviseal-prooftrail-a3:0.2.0 bash scripts/finish_fedora_checks.sh
```

The script asks for a vault passphrase and a key passphrase. Choose disposable values; they protect only the lab vault.

The script writes the run to two places:
- **Public outputs** go to `evidence/fedora/replays/<run-id>/`: packages, the public key, the checkpoint, the mutation record and the run files.
- **The private vault** stays under `work/fedora/`, which Git ignores.

Keys, hashes and timestamps differ from the original run. The outcomes should match: N1 passed, T1 failed, T2 failed, P2 passed with a `ledger_chain` warning, and N2 passed.
