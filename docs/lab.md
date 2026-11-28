# Lab guide

## Build the baseline

A2 used Windows 11, Docker Desktop, `rust:1.100-bookworm`, ProofTrail 0.2.0 and the Rust `pt-verify` 0.2.0 executable. We use the Rust verifier, not the separate Python verifier. Python is only used to capture runs. The ext4 tools and capture helper are additions to the A2 environment.

From the repository root in PowerShell:

```powershell
docker build --progress=plain -t eviseal-prooftrail-a3:0.2.0 . > evidence/build.stdout.txt 2> evidence/build.stderr.txt
if ($LASTEXITCODE -ne 0) { throw "Build failed; inspect the build logs." }
docker image inspect eviseal-prooftrail-a3:0.2.0 > evidence/docker-image-inspect.json
docker image inspect rust:1.100-bookworm > evidence/base-image-inspect.json
New-Item -ItemType Directory -Force -Path work | Out-Null
docker run --rm -it --network none --mount "type=bind,source=$($PWD.Path),target=/workspace" --workdir /workspace/work eviseal-prooftrail-a3:0.2.0 bash
```

On Linux or macOS with a POSIX shell:

```sh
docker build --progress=plain -t eviseal-prooftrail-a3:0.2.0 . > evidence/build.stdout.txt 2> evidence/build.stderr.txt &&
docker image inspect eviseal-prooftrail-a3:0.2.0 > evidence/docker-image-inspect.json &&
docker image inspect rust:1.100-bookworm > evidence/base-image-inspect.json &&
mkdir -p work &&
docker run --rm -it --network none --mount "type=bind,source=$PWD,target=/workspace" --workdir /workspace/work eviseal-prooftrail-a3:0.2.0 bash
```

Record the resolved base image digest, built image ID and package versions. If the historical base tag is unavailable, agree on a replacement and document it before running the baseline. After a successful build, freeze the resolved base digest for subsequent builds. Cargo installs request the release lockfiles, but the base tag and apt packages are mutable.

## Record tool versions

Inside the container:

```sh
prooftrail --version > /workspace/evidence/prooftrail-version.txt
pt-verify --version > /workspace/evidence/pt-verify-version.txt
pt-verify --help > /workspace/evidence/pt-verify-help.txt
rustc --version > /workspace/evidence/rustc-version.txt
cargo --version > /workspace/evidence/cargo-version.txt
cargo install --list > /workspace/evidence/cargo-installed.txt
dpkg-query -W > /workspace/evidence/os-packages.txt
```

Copy `environment.template.json` to `environment.json` and record the actual environment and setup effort.

## T01 — intact package

Start with a fresh work directory and vault. Inside the container:

```sh
prooftrail init
prooftrail keys generate --id examiner-a3 --alg ed25519
prooftrail case create a3-case-001
prooftrail acquire a3-case-001 /workspace/fixtures/evidence.txt --actor examiner-a3 --sign
prooftrail export a3-case-001 --out /workspace/inputs/T01-untouched.zip --sign examiner-a3 --actor examiner-a3
cp vault/keys/examiner-a3.pub.pem /workspace/reference/examiner-a3.pub.pem
prooftrail ledger checkpoint > /workspace/reference/T01-checkpoint.txt
```

Record the package hash and size in `ground_truth.csv`. The receiving tester should obtain the public key and checkpoint independently of the archive and document their provenance in `reference/`. Check that the retained checkpoint has the format `NUMBER:64_HEX_DIGEST`.

Replace `YOUR_NAME` with your name and capture the first run:

```sh
python3 /workspace/scripts/capture_verify.py \
  --test-id T01 --run-id 01 --observer YOUR_NAME --environment-id ENV-A3-001 \
  --archive /workspace/inputs/T01-untouched.zip \
  --public-key /workspace/reference/examiner-a3.pub.pem \
  --checkpoint-file /workspace/reference/T01-checkpoint.txt \
  --out /workspace/evidence/T01/run-01
```

Review the report, including individual checks, warnings and skips. An exit code alone does not establish acceptance.

## Remaining core tests

Use the conditions in `ground_truth.csv` and preserve T01 as the control. For T02 (modified exhibit) and T03 (missing member), work with separate synthetic copies and record the independent fixture observations before verification. For T04, compare an older and current export against one independently retained checkpoint from the producer ledger after the current export. Use the same key, environment and verifier configuration for both runs. Record the export order and custody update in the evidence directory.

Reuse the capture command with the appropriate test ID, archive, reference and output directory. Optional T05 is described in [the ext4 guide](../OPTIONAL_EXT4.md). T06 compares package validity with the receiver's expected case context.

## Record the runs

The capture helper creates a new directory for each run and refuses to overwrite existing output. It defaults to a 120-second timeout and a 64 MiB archive limit.

| File | Contents |
| --- | --- |
| `report.json` | Raw verifier stdout |
| `stderr.txt` | Verifier diagnostics |
| `command.json` | Executed arguments |
| `metadata.json` | Input hashes, execution status, timing and result metadata |
| `metrics.txt` | GNU time measurements, when available |

Fill `run_results.csv` from these files and the individual verifier checks. Record warnings and skips even when the exit code is zero. A timeout or invalid JSON is an execution problem, not automatically an integrity failure.

GNU time measures the verifier inside the container, excluding build and container startup. Peak RSS is in KiB. Without GNU time, record wall time only. Leave unmeasured values blank. For repeat runs, reuse identical archive bytes and assign a new run ID and output directory.

The proposed eviSeal policy is a separate decision model, not an observed implementation result or a claim that ProofTrail packages satisfy an eviSeal schema.
