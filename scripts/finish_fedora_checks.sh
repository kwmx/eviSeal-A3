#!/usr/bin/env bash
# Replay the five synthetic A3 checks in a fresh ProofTrail 0.2.0 vault.
# Run inside the team's Linux image with the repository mounted at /workspace.
set -euo pipefail
umask 077

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
helper="$repo/scripts/capture_verify.py"
fixture="$repo/fixtures/evidence.txt"
[[ -s "$fixture" && -f "$helper" ]] || { echo "Missing fixtures/evidence.txt or scripts/capture_verify.py" >&2; exit 2; }
for tool in prooftrail pt-verify python3; do
    command -v "$tool" >/dev/null || { echo "Missing $tool in the Linux image" >&2; exit 2; }
done
mkdir -p "$repo/work/fedora" "$repo/evidence/fedora/replays"
work=$(mktemp -d "$repo/work/fedora/replay-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX")
run_id=${work##*/}
out="$repo/evidence/fedora/replays/$run_id"
mkdir "$out"
mkdir "$out/runs" "$out/packages" "$out/reference"
cd "$work"
trap 'rc=$?; if (( rc != 0 )); then printf "Replay stopped. Partial evidence: %s\nPrivate work directory: %s\n" "$out" "$work" >&2; fi' EXIT
actor=examiner-01
public="$out/reference/$actor.pub.pem"
packages="$out/packages"
checkpoint="$out/reference/checkpoint.txt"

cat > "$out/conditions.txt" <<'CONDITIONS'
N1: intact signed export. Expect the integrity checks to pass.
T1: flip bit 0 of the first byte of its embedded exhibit. Expect a byte mismatch.
T2: remove only the manifest-listed cover.md. Expect a missing-member result.
P2: older signed export. Expect that the later checkpoint cannot be confirmed.
N2: current signed export. Expect confirmation of the same live ledger checkpoint.
The final verification result, each check and the process exit are recorded independently.
CONDITIONS
printf 'Replay %s\nChoose disposable vault and signing-key passphrases. Reuse them at later prompts.\n' "$run_id"
prooftrail init
prooftrail keys generate --id "$actor" --alg ed25519
cp "vault/keys/$actor.pub.pem" "$public"
prooftrail --version > "$out/reference/producer-version.txt"
pt-verify --version > "$out/reference/verifier-version.txt"

capture() {
    local label=$1
    shift
    local dest="$out/runs/$label/run-01" rc=0
    python3 "$helper" --test-id "$label" --run-id 01 --observer 'eviSeal team' \
        --environment-id FEDORA-REPLAY --archive "$packages/$label.zip" \
        --public-key "$public" --out "$dest" "$@" || rc=$?
    # The capture helper returns the verifier's exit code, including a rejection.
    python3 - "$dest" "$rc" <<'PY_CAPTURE'
import json
import sys
from pathlib import Path

dest = Path(sys.argv[1])
rc = int(sys.argv[2])
metadata = json.loads((dest / "metadata.json").read_text())
if (metadata["capture_status"] != "COMPLETED" or not metadata["raw_report_is_valid_json"]
        or rc not in (0, 1) or metadata["baseline_exit_code"] != rc):
    sys.exit(f"Capture incomplete or unexpected process exit. Inspect {dest}")
report = json.loads((dest / "report.json").read_text())
print(f"{metadata['test_id']}: verifier={report['result']}, exit={rc}")
PY_CAPTURE
}

prooftrail case create a3-integrity
prooftrail acquire a3-integrity "$fixture" --actor "$actor" --sign
prooftrail export a3-integrity --out "$packages/N1.zip" --sign "$actor" --actor "$actor"
capture N1

python3 - "$packages" "$fixture" "$out/mutation-record.json" <<'PY_MUTATIONS'
import copy
import hashlib
import json
import sys
from pathlib import Path
from zipfile import ZipFile

packages, fixture, record = map(Path, sys.argv[1:])
digest = lambda data: hashlib.sha256(data).hexdigest()
with ZipFile(packages / "N1.zip") as source:
    names = source.namelist()
    if len(names) != len(set(names)):
        sys.exit("The source export contains duplicate member names")
    manifest = json.loads(source.read("manifest.json"))
    listed = {entry["path"]: entry["sha256"] for entry in manifest["files"]}
    candidates = [n for n in names if n.startswith("exhibits/") and n.endswith("_evidence.txt")]
    if len(candidates) != 1:
        sys.exit("Expected exactly one embedded evidence.txt")
    exhibit = candidates[0]
    original = source.read(exhibit)
    cover = source.read("cover.md")
    if (not original or original != fixture.read_bytes() or listed.get("cover.md") != digest(cover)
            or listed.get(exhibit) != digest(original)):
        sys.exit("Fixture, cover or manifest do not match the expected source")
    altered = bytes([original[0] ^ 1]) + original[1:]
    for label in ("T1", "T2"):
        target = packages / (label + ".zip")
        kept = [n for n in names if not (label == "T2" and n == "cover.md")]
        with ZipFile(target, "x") as modified:
            for member in kept:
                data = altered if label == "T1" and member == exhibit else source.read(member)
                modified.writestr(copy.copy(source.getinfo(member)), data)
        with ZipFile(target) as checked:
            if checked.namelist() != kept:
                sys.exit(f"Unexpected member list in {label}")
            for member in kept:
                expected = altered if label == "T1" and member == exhibit else source.read(member)
                if checked.read(member) != expected:
                    sys.exit(f"Unexpected bytes in {label}/{member}")
record.write_text(json.dumps({
    "source": "N1", "T1": {"member": exhibit, "offset": 0, "before": original[0],
    "after": altered[0], "before_sha256": digest(original), "after_sha256": digest(altered)},
    "T2": {"removed_member": "cover.md", "removed_sha256": digest(cover)},
    "remaining_member_bytes_checked": True}, indent=2) + "\n")
PY_MUTATIONS
capture T1
capture T2

# These are two ordinary exports of the same case, with one signed analysis entry in between.
printf '%s\n' 'Team A3 controlled checkpoint comparison.' > pair-input.txt
prooftrail case create a3-checkpoint
prooftrail acquire a3-checkpoint "$work/pair-input.txt" --actor "$actor" --sign
prooftrail export a3-checkpoint --out "$packages/P2.zip" --sign "$actor" --actor "$actor"
prooftrail custody append a3-checkpoint --event analysis --actor "$actor" --detail note=team_checkpoint_review --sign
prooftrail export a3-checkpoint --out "$packages/N2.zip" --sign "$actor" --actor "$actor"
prooftrail ledger checkpoint > "$work/checkpoint-output.txt"
python3 - "$work/checkpoint-output.txt" "$checkpoint" <<'PY_CHECKPOINT'
import re
import sys
from pathlib import Path

source, target = map(Path, sys.argv[1:])
output = re.sub(r"\x1b\[[0-9;]*m", "", source.read_text())
values = re.findall(r"(?m)^\s*(\d+:[0-9a-fA-F]{64})\s*$", output)
if len(values) != 1:
    sys.exit("Expected one live ledger checkpoint. Inspect " + str(source))
with target.open("x") as handle:
    handle.write(values[0] + "\n")
PY_CHECKPOINT
chmod 0444 "$checkpoint"
capture P2 --checkpoint-file "$checkpoint"
capture N2 --checkpoint-file "$checkpoint"
printf 'Completed five replay captures in %s/runs/\n' "$out"
