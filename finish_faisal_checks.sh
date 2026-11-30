#!/usr/bin/env bash
# Run inside eviseal-faisal-lab. Every invocation uses a new attempt and case.
set -euo pipefail
umask 077

REPO=/workspace
WORK=/workspace/work/faisal
OLD_RUNS=/workspace/evidence/faisal
HELPER=/workspace/scripts/capture_verify.py
PUB=/workspace/work/faisal/vault/keys/examiner-01.pub.pem
die() { printf 'Stopped: %s\n' "$*" >&2; exit 1; }

for tool in python3 prooftrail pt-verify mktemp; do
    command -v "$tool" >/dev/null || die "Missing command: $tool"
done
[[ -d "$WORK/vault" && -f "$PUB" && -f "$HELPER" ]] ||
    die "Expected vault, public key or capture helper is missing."
SCRIPT=$(python3 -c 'from pathlib import Path; import sys; print(Path(sys.argv[1]).resolve())' "$0")
cd "$WORK"

# Reuse only completed N1/T1 records that still match their input bytes and key.
python3 - "$WORK" "$OLD_RUNS" "$PUB" <<'PY_PREFLIGHT'
import hashlib, json, sys
from pathlib import Path
def digest(p): return hashlib.sha256(p.read_bytes()).hexdigest()
work, runs, public = map(Path, sys.argv[1:])
assert b"BEGIN PUBLIC KEY" in public.read_bytes() and b"PRIVATE KEY" not in public.read_bytes(), "Not a public-key PEM"
for case in ("N1", "T1"):
    archive = work / (case + ".zip")
    run = runs / case / "run-01"
    m = json.loads((run / "metadata.json").read_text())
    r = json.loads((run / "report.json").read_text())
    assert m["capture_status"] == "COMPLETED", case + ": previous capture is incomplete"
    assert digest(archive) == m["archive_sha256_before"] == m["archive_sha256_after"], case + ": archive changed"
    assert digest(public) == m["public_key_sha256"], case + ": public key changed"
    assert r["result"] in ("passed", "failed"), case + ": no completed verification result"
    assert (run / "command.json").is_file(), case + ": command record missing"
    if case == "N1":
        checks = {c["id"]: c["status"] for c in r["checks"]}
        assert r["result"] == "passed" and checks["manifest_signature"] == "pass", "N1 is not a verified source"
print("Existing N1/T1 evidence matches the archives and public key.")
PY_PREFLIGHT

ATTEMPT=$(mktemp -d "$WORK/finish-$(date -u +%Y%m%dT%H%M%SZ)-XXXXXX")
ID=$(basename "$ATTEMPT")
CASE=$(printf 'faisal-%s' "$ID" | tr '[:upper:]' '[:lower:]')
mkdir "$ATTEMPT/producer" "$ATTEMPT/ground-truth" "$ATTEMPT/run-evidence"
trap 'rc=$?; if (( rc != 0 )); then printf "\nPartial work retained at %s\nRun this script again for a fresh attempt; nothing is overwritten.\n" "$ATTEMPT" >&2; fi' EXIT
printf 'Attempt: %s\nUse the existing vault/key passphrases when prompted.\n' "$ID"

run_cli() {
    local label=$1 rc
    shift
    printf '%q ' "$@" >> "$ATTEMPT/producer/commands.txt"
    printf '\n' >> "$ATTEMPT/producer/commands.txt"
    # Keep all terminal streams attached for interactive passphrase prompts.
    if "$@"; then rc=0; else rc=$?; fi
    printf '%s exit=%s\n' "$label" "$rc" >> "$ATTEMPT/producer/exits.txt"
    [[ "$rc" -eq 0 ]] || die "$label failed; its command and exit were retained."
}

capture() {
    local case=$1 archive=$2 checkpoint=$3 rc
    set -- --test-id "$case" --run-id 01 --observer Faisal \
        --environment-id FAISAL-01 --archive "$archive" --public-key "$PUB" \
        --out "$ATTEMPT/run-evidence/$case/run-01"
    if [[ -n "$checkpoint" ]]; then set -- "$@" --checkpoint-file "$checkpoint"; fi
    # A verifier rejection can return 1; it must not stop evidence collection.
    if python3 "$HELPER" "$@"; then rc=0; else rc=$?; fi
    python3 - "$ATTEMPT/run-evidence/$case/run-01" "$rc" <<'PY_CAPTURE'
import json, sys
from pathlib import Path
p=Path(sys.argv[1]); rc=int(sys.argv[2])
m=json.loads((p/"metadata.json").read_text())
r=json.loads((p/"report.json").read_text())
assert m["capture_status"]=="COMPLETED", "Capture did not complete: inspect metadata/stderr"
assert m["raw_report_is_valid_json"], "No valid verifier report"
assert m["baseline_exit_code"]==rc, "Capture and verifier exit codes differ"
print("Recorded:", m["test_id"], "result=", r.get("result"), "exit=", rc)
PY_CAPTURE
}

printf '\nT2: remove only the authenticated cover.md from a new copy of N1.\n'
python3 - "$WORK/N1.zip" "$ATTEMPT/T2.zip" "$ATTEMPT/ground-truth/T2.json" <<'PY_T2'
import copy, hashlib, json, sys, zipfile
from pathlib import Path
source, target, record = map(Path, sys.argv[1:])
def digest(data): return hashlib.sha256(data).hexdigest()
before=digest(source.read_bytes())
with zipfile.ZipFile(source) as original:
    names=original.namelist()
    assert len(names)==len(set(names)), "Duplicate ZIP members"
    manifest=json.loads(original.read("manifest.json"))
    entries=[f for f in manifest["files"] if f["path"]=="cover.md"]
    assert len(entries)==1 and "cover.md" in names, "cover.md is not a manifest-listed member"
    cover=original.read("cover.md")
    assert digest(cover)==entries[0]["sha256"], "Original cover.md does not match the manifest"
    with zipfile.ZipFile(target, "x") as modified:
        for item in original.infolist():
            if item.filename != "cover.md":
                modified.writestr(copy.copy(item), original.read(item.filename))
    with zipfile.ZipFile(target) as modified:
        assert modified.namelist()==[n for n in names if n!="cover.md"]
        assert all(modified.read(n)==original.read(n) for n in modified.namelist())
assert digest(source.read_bytes())==before, "Original N1 changed"
data={"source_case":"N1","test_id":"T2","removed_member":"cover.md",
      "source_archive_sha256":before,"modified_archive_sha256":digest(target.read_bytes()),
      "removed_member_sha256":digest(cover),"removed_member_bytes":len(cover),
      "all_remaining_member_bytes_identical":True,"signed_manifest_unchanged":True,
      "baseline_expectation":"Missing authenticated member is reported; retain actual result.",
      "proposed_policy_reference":"Reject"}
record.write_text(json.dumps(data,indent=2)+"\n")
PY_T2
capture T2 "$ATTEMPT/T2.zip" ""

printf '\nP2/N2: create a fresh case and two genuine signed exports.\n'
printf 'Faisal A3 controlled checkpoint comparison.\n' > "$ATTEMPT/pair-input.txt"
run_cli 01-create prooftrail case create "$CASE"
run_cli 02-acquire prooftrail acquire "$CASE" "$ATTEMPT/pair-input.txt" --actor examiner-01 --sign
run_cli 03-old-export prooftrail export "$CASE" --out "$ATTEMPT/P2.zip" --sign examiner-01 --actor examiner-01
run_cli 04-analysis prooftrail custody append "$CASE" --event analysis --actor examiner-01 --detail note=faisal_checkpoint_crosscheck --sign
run_cli 05-current-export prooftrail export "$CASE" --out "$ATTEMPT/N2.zip" --sign examiner-01 --actor examiner-01
# The read-only checkpoint prints to a file; stdin/stderr remain attached.
printf 'prooftrail ledger checkpoint\n' >> "$ATTEMPT/producer/commands.txt"
if prooftrail ledger checkpoint > "$ATTEMPT/producer/06-checkpoint.log"; then
    printf '06-checkpoint exit=0\n' >> "$ATTEMPT/producer/exits.txt"
else
    rc=$?
    printf '06-checkpoint exit=%s\n' "$rc" >> "$ATTEMPT/producer/exits.txt"
    die "Could not read the live checkpoint."
fi
cat "$ATTEMPT/producer/06-checkpoint.log"

# Freeze one live-ledger reference, outside both package archives.
python3 - "$ATTEMPT" "$CASE" <<'PY_CHECKPOINT'
import datetime, hashlib, json, re, sys
from pathlib import Path
p=Path(sys.argv[1])
text=(p/"producer/06-checkpoint.log").read_text()
text=re.sub(r"\x1b\[[0-9;]*m", "", text)
values=re.findall(r"(?m)^\s*(\d+:[0-9a-fA-F]{64})\s*$", text)
assert len(values)==1, "Expected exactly one real ledger checkpoint; inspect producer log"
checkpoint=values[0]
with (p/"checkpoint.txt").open("x") as f: f.write(checkpoint+"\n")
digest=lambda f: hashlib.sha256(f.read_bytes()).hexdigest()
record={"case_id":sys.argv[2],"observer":"Faisal","captured_at_utc":datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "checkpoint":checkpoint,"checkpoint_sha256":digest(p/"checkpoint.txt"),
        "checkpoint_source":"Live ledger after the signed analysis event and current export; retained outside both packages.",
        "reference_scope":"Ledger-wide lab checkpoint, not a claimed per-case latest-version authority.",
        "same_reference_for":["P2","N2"],"input_sha256":digest(p/"pair-input.txt"),
        "P2_archive_sha256":digest(p/"P2.zip"),"N2_archive_sha256":digest(p/"N2.zip"),
        "P2_expected_observation":"Checkpoint cannot be confirmed from older excerpt; record warning/result/exit.",
        "N2_expected_observation":"Same checkpoint matches current excerpt; record actual checks.",
        "proposed_policy_reference":{"P2":"Hold if mandatory freshness remains unresolved","N2":"Accept if all mandatory conditions are met"}}
(p/"ground-truth/paired-checkpoint.json").write_text(json.dumps(record,indent=2)+"\n")
PY_CHECKPOINT
chmod 0444 "$ATTEMPT/checkpoint.txt"
capture P2 "$ATTEMPT/P2.zip" "$ATTEMPT/checkpoint.txt"
capture N2 "$ATTEMPT/N2.zip" "$ATTEMPT/checkpoint.txt"

printf '\nPackaging the five captured cases and synthetic ground truth.\n'
python3 - "$ATTEMPT" "$WORK" "$OLD_RUNS" "$PUB" "$HELPER" "$SCRIPT" "$REPO" <<'PY_PACKAGE'
import csv, hashlib, json, shutil, subprocess, sys, zipfile
from pathlib import Path, PurePosixPath
attempt,work,old,public,helper,script,repo=map(Path,sys.argv[1:])
def digest(p): return hashlib.sha256(p.read_bytes()).hexdigest()
paired=json.loads((attempt/"ground-truth/paired-checkpoint.json").read_text())
assert digest(attempt/"checkpoint.txt")==paired["checkpoint_sha256"], "Checkpoint changed"
assert b"PRIVATE KEY" not in public.read_bytes(), "Refusing a private-key reference"
bundle=attempt/"bundle"; bundle.mkdir()
allowed=("command.json","metadata.json","report.json","stderr.txt","metrics.txt")
records=[]
expected={"N1":"Accept if all mandatory conditions are met","T1":"Reject","T2":"Reject",
          "P2":"Hold if mandatory freshness is unresolved","N2":"Accept if all mandatory conditions are met"}
for case in ("N1","T1","T2","P2","N2"):
    source=old/case/"run-01" if case in ("N1","T1") else attempt/"run-evidence"/case/"run-01"
    archive=(work if case in ("N1","T1") else attempt)/(case+".zip")
    m=json.loads((source/"metadata.json").read_text()); r=json.loads((source/"report.json").read_text())
    assert m["capture_status"]=="COMPLETED"
    assert digest(archive)==m["archive_sha256_before"]==m["archive_sha256_after"], case+": input changed"
    assert digest(public)==m["public_key_sha256"], case+": wrong reference key"
    if case in ("P2","N2"):
        assert m["checkpoint_value"]==paired["checkpoint"]
        assert m["checkpoint_file_sha256"]==paired["checkpoint_sha256"]
    # Include only known laboratory packages, not vault/secret files.
    with zipfile.ZipFile(archive) as z:
        for item in z.infolist():
            parts=PurePosixPath(item.filename).parts
            assert "vault" not in parts and ".." not in parts and not item.filename.startswith("/")
            assert b"PRIVATE KEY-----" not in z.read(item.filename), "Private-key material in a package"
    dest=bundle/"runs"/case/"run-01"; dest.mkdir(parents=True)
    for name in allowed:
        if (source/name).is_file(): shutil.copyfile(source/name,dest/name)
    (bundle/"packages").mkdir(exist_ok=True)
    shutil.copyfile(archive,bundle/"packages"/archive.name)
    checks=r.get("checks",[])
    warnings=[c.get("summary","") for c in checks if c.get("status","").lower() in ("warn","warning")]
    skipped=[c.get("summary","") for c in checks if c.get("status","").lower() in ("skip","skipped")]
    records.append({"case_id":case,"raw_result":r.get("result"),"exit_code":m.get("baseline_exit_code"),
                    "warning_count":len(warnings),"warnings":" | ".join(warnings),
                    "skipped_count":len(skipped),"skipped":" | ".join(skipped),
                    "archive_sha256":digest(archive),"proposed_policy_reference":expected[case],
                    "evidence_directory":"runs/"+case+"/run-01"})
with (bundle/"summary.csv").open("w",newline="") as f:
    writer=csv.DictWriter(f,fieldnames=records[0].keys()); writer.writeheader(); writer.writerows(records)
shutil.copytree(attempt/"ground-truth",bundle/"ground-truth")
shutil.copyfile(attempt/"pair-input.txt",bundle/"ground-truth/pair-input.txt")
shutil.copytree(attempt/"producer",bundle/"producer")
(bundle/"reference").mkdir()
shutil.copyfile(attempt/"checkpoint.txt",bundle/"reference/checkpoint.txt")
shutil.copyfile(public,bundle/"reference/examiner-01.pub.pem")
commit="unavailable"; tracked_changes="unavailable"
if shutil.which("git"):
    try:
        commit=subprocess.check_output(["git","-C",str(repo),"rev-parse","HEAD"],stderr=subprocess.DEVNULL,text=True).strip()
        tracked_changes=subprocess.check_output(["git","-C",str(repo),"status","--porcelain","--untracked-files=no"],stderr=subprocess.DEVNULL,text=True).strip()
    except subprocess.CalledProcessError: pass
versions={}
for tool in ("prooftrail","pt-verify","python3"):
    r=subprocess.run([tool,"--version"],capture_output=True,text=True,check=False)
    versions[tool]=(r.stdout+r.stderr).strip()
(bundle/"provenance.json").write_text(json.dumps({"observer":"Faisal","environment_id":"FAISAL-01",
    "repository_commit":commit,"tracked_worktree_changes":tracked_changes,
    "finish_script_sha256":digest(script.resolve()),"capture_helper_sha256":digest(helper),
    "public_key_sha256":digest(public),"versions":versions,
    "remote_url":"not collected","cases":["N1","T1","T2","P2","N2"]},indent=2)+"\n")
(bundle/"README.txt").write_text(
    "Faisal independent checks: existing N1/T1 plus new T2/P2/N2.\n"
    "summary.csv preserves actual results and separate proposed-policy references.\n"
    "A passed result with warnings is not converted into an eviSeal Accept decision.\n"
    "P2/N2 used one frozen live-ledger checkpoint after a signed event/current export.\n"
    "This is a ledger-wide lab reference, not proof of a per-case latest-version policy.\n"
    "The public key is included for reproducibility; its trust comes from the controlled lab setup.\n"
    "Only selected five-case records, synthetic packages and preparation evidence are included.\n"
    "No vault, private signing key, environment-variable dump or remote URL is included.\n")
paths=sorted(p for p in bundle.rglob("*") if p.is_file())
(bundle/"SHA256SUMS").write_text("".join(digest(p)+"  "+p.relative_to(bundle).as_posix()+"\n" for p in paths))
output=old/("faisal-five-checks-"+attempt.name+".zip")
with zipfile.ZipFile(output,"x",zipfile.ZIP_DEFLATED) as z:
    for p in sorted(bundle.rglob("*")):
        if p.is_file(): z.write(p,"faisal-five-checks/"+p.relative_to(bundle).as_posix())
with zipfile.ZipFile(output) as z: assert z.testzip() is None
output.chmod(0o644)  # Allow the host user to read this synthetic-only ZIP.
print("\nSaved:",output)
print("SHA-256:",digest(output))
print("Host file: ~/lab/eviSeal-A3/evidence/faisal/"+output.name)
print("Read summary.csv and attach this ZIP. Unexpected results remain recorded unchanged.")
PY_PACKAGE
