#!/usr/bin/env bash
# eviSeal A3 - automated ProofTrail baseline run.
# Runs every case in cases.csv REPS times, each repetition in a fresh vault,
# and writes one row per case and repetition to results/results.csv.
#
# Usage (inside the container, from /workspace):  bash harness/run_baseline.sh
# Optional:  REPS=3 OUT=/workspace/results bash harness/run_baseline.sh
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
REPS=${REPS:-3}
OUT=${OUT:-$ROOT/results}
TAMPER="python3 $HERE/tamper.py"

# Test-only passphrases. ProofTrail reads these undocumented variables when no
# terminal is available. Never use this method with real evidence.
export PROOFTRAIL_PASSPHRASE='eviseal-test-vault'
export PROOFTRAIL_KEY_PASSPHRASE='eviseal-test-key'
unset PROOFTRAIL_OFFLINE PROOFTRAIL_VAULT

mkdir -p "$OUT/logs" "$OUT/json" "$OUT/groundtruth"
CSV="$OUT/results.csv"
echo "rep,case_id,category,expected_decision,measured_step,pt_result,exit_code,actual_decision,warn_checks,fail_checks,skip_checks,wall_s,max_rss_kb,package_bytes,notes" > "$CSV"

# ---- environment record -------------------------------------------------
{
  echo "date_utc: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "prooftrail: $(prooftrail --version)"
  echo "pt-verify: $(pt-verify --version)"
  echo "rustc: $(rustc --version 2>/dev/null || echo n/a)"
  grep PRETTY_NAME /etc/os-release
  echo "kernel: $(uname -r)"
  echo "cpu: $(nproc) cores"
  echo "mem_total_kb: $(grep MemTotal /proc/meminfo | awk '{print $2}')"
  echo "reps: $REPS"
} > "$OUT/environment.txt"

# ---- helpers --------------------------------------------------------------
LOG=/dev/null
pt() { prooftrail "$@" </dev/null >>"$LOG" 2>&1; }
pt_out() { prooftrail "$@" </dev/null 2>&1 | tee -a "$LOG"; }
evid() { grep -oE 'ev-[0-9a-f]{16}(-[0-9]+)?' | head -1; }
field() { awk -F'|' -v n="$2" '{print $n}' <<<"$1"; }

csv_desc() { awk -F, -v id="$1" '{sub(/\r$/,"")} $1==id{print $2"|"$4"|"$5}' "$HERE/cases.csv"; }   # tolerate CRLF (Windows checkout)

decision_from_exit() {
  case "$1" in
    0) echo Accept ;;
    1|2) echo Reject ;;
    *) echo Error ;;
  esac
}

# record REP CASE PT_RESULT EXIT WARN FAIL SKIP WALL RSS BYTES NOTES
record() {
  local meta cat exp step
  meta=$(csv_desc "$2"); cat=$(field "$meta" 1); exp=$(field "$meta" 2); step=$(field "$meta" 3)
  echo "$1,$2,$cat,$exp,$step,$3,$4,$(decision_from_exit "$4"),$5,$6,$7,$8,$9,${10},\"${11}\"" >> "$CSV"
}

# verify_case REP CASE PACKAGE NOTES [extra pt-verify args...]
verify_case() {
  local rep=$1 cid=$2 pkg=$3 notes=$4; shift 4
  local jf="$OUT/json/rep${rep}_${cid}.json" tf ec res warn fail skip wall rss bytes t0 t1
  tf=$(mktemp)
  t0=$(date +%s%N)
  /usr/bin/time -f "%M" -o "$tf" pt-verify "$pkg" "$@" --json >"$jf" 2>"$jf.err"; ec=$?
  t1=$(date +%s%N)
  if [ -s "$jf" ] && jq -e .result "$jf" >/dev/null 2>&1; then
    res=$(jq -r .result "$jf")
    warn=$(jq '[.checks[]|select(.status=="warn")]|length' "$jf")
    fail=$(jq '[.checks[]|select(.status=="fail")]|length' "$jf")
    skip=$(jq '[.checks[]|select(.status=="skip")]|length' "$jf")
  else
    res=refused; warn=; fail=; skip=
  fi
  [ "$res" = passed ] && [ "${warn:-0}" -gt 0 ] && res="passed_with_warnings"
  [ "$res" = passed ] && [ "${skip:-0}" -gt 0 ] && res="passed_with_skips"
  rss=$(tail -n1 "$tf"); rm -f "$tf"; wall=$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.3f",(b-a)/1e9}')
  bytes=$(stat -c %s "$pkg" 2>/dev/null || echo "")
  record "$rep" "$cid" "$res" "$ec" "$warn" "$fail" "$skip" "$wall" "$rss" "$bytes" "$notes"
  if [ "$rep" = 1 ]; then  # readable copy for the appendix (not timed)
    { echo "\$ pt-verify $pkg $*"; pt-verify "$pkg" "$@" 2>&1; echo "exit code: $?"; } > "$OUT/logs/${cid}.txt"
  fi
}

# export_case REP CASE NOTES prooftrail-export-args...   (case measured at export)
export_case() {
  local rep=$1 cid=$2 notes=$3; shift 3
  local tf ec wall rss t0 t1
  tf=$(mktemp)
  t0=$(date +%s%N)
  /usr/bin/time -f "%M" -o "$tf" prooftrail export "$@" </dev/null >"$OUT/logs/rep${rep}_${cid}_export.txt" 2>&1; ec=$?
  t1=$(date +%s%N)
  rss=$(tail -n1 "$tf"); rm -f "$tf"; wall=$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.3f",(b-a)/1e9}')
  local res=exported; [ "$ec" = 2 ] && res=blocked; [ "$ec" != 0 ] && [ "$ec" != 2 ] && res=error
  record "$rep" "$cid" "$res" "$ec" "" "" "" "$wall" "$rss" "" "$notes"
  [ "$rep" = 1 ] && cp "$OUT/logs/rep${rep}_${cid}_export.txt" "$OUT/logs/${cid}.txt"
}

make_ext4() {  # make_ext4 IMAGE SRC_DIR
  truncate -s 8M "$1" && mkfs.ext4 -q -d "$2" "$1"
}

# ---- one repetition -------------------------------------------------------
run_rep() {
  local r=$1 W="$OUT/work/rep$r"
  rm -rf "$W"; mkdir -p "$W"; cd "$W" || exit 1
  LOG="$OUT/logs/rep${r}_setup.log"; : > "$LOG"
  local K=vault/keys
  pt init
  for k in examiner-01 examiner-02 leader-01 investigator-02 intruder-03; do
    pt keys generate --id "$k" --alg ed25519
  done

  # N1 and tampering cases T1-T7
  printf 'Original evidence for case N1\n' > n1.txt
  pt case create case-n1 --actor examiner-01
  pt acquire case-n1 n1.txt --actor examiner-01 --sign
  pt export case-n1 --out N1.zip --sign examiner-01 --actor examiner-01
  verify_case "$r" N1 N1.zip "" --pubkey $K/examiner-01.pub.pem
  $TAMPER modify-exhibit N1.zip T1.zip
  verify_case "$r" T1 T1.zip "" --pubkey $K/examiner-01.pub.pem
  $TAMPER remove-file N1.zip T2.zip cover.md
  verify_case "$r" T2 T2.zip "cover.md removed" --pubkey $K/examiner-01.pub.pem
  verify_case "$r" T3 N1.zip "examiner-02 key supplied" --pubkey $K/examiner-02.pub.pem
  verify_case "$r" T4 N1.zip "no --pubkey"
  pt export case-n1 --out T5.zip --sign examiner-02 --actor examiner-02
  verify_case "$r" T5 T5.zip "signed by examiner-02, verified with examiner-01" --pubkey $K/examiner-01.pub.pem
  $TAMPER set-case N1.zip T6.zip case-zz
  verify_case "$r" T6 T6.zip "case-n1 changed to case-zz" --pubkey $K/examiner-01.pub.pem
  $TAMPER drop-last-event N1.zip T7.zip
  verify_case "$r" T7 T7.zip "export event removed" --pubkey $K/examiner-01.pub.pem

  # P1: later ledger activity in another case
  printf 'Original evidence for case P1\n' > p1.txt
  pt case create case-p1 --actor examiner-01
  pt acquire case-p1 p1.txt --actor examiner-01 --sign
  pt export case-p1 --out P1.zip --sign examiner-01 --actor examiner-01
  printf 'Unrelated later activity\n' > other.txt
  pt case create case-other --actor examiner-01
  pt acquire case-other other.txt --actor examiner-01 --sign
  pt export case-other --out other.zip --sign examiner-01 --actor examiner-01   # creates a newer ledger entry
  local cp; cp=$(prooftrail ledger checkpoint </dev/null 2>>"$LOG")
  verify_case "$r" P1 P1.zip "checkpoint $cp" --pubkey $K/examiner-01.pub.pem --ledger-checkpoint "$cp"

  # P2 (older version) and N2 (current version)
  printf 'Original evidence for case P2\n' > p2.txt
  pt case create case-p2 --actor examiner-01
  pt acquire case-p2 p2.txt --actor examiner-01 --sign
  pt export case-p2 --out P2-v1.zip --sign examiner-01 --actor examiner-01
  pt custody append case-p2 --event analysis --actor examiner-01 --detail note=newer --sign
  pt export case-p2 --out P2-v2.zip --sign examiner-01 --actor examiner-01
  cp=$(prooftrail ledger checkpoint </dev/null 2>>"$LOG")
  verify_case "$r" P2 P2-v1.zip "older version; checkpoint $cp" --pubkey $K/examiner-01.pub.pem --ledger-checkpoint "$cp"
  verify_case "$r" N2 P2-v2.zip "current version; checkpoint $cp" --pubkey $K/examiner-01.pub.pem --ledger-checkpoint "$cp"

  # P3: offline ledger
  printf 'Original evidence for case P3\n' > p3.txt
  pt --offline case create case-p3 --actor examiner-01
  pt --offline acquire case-p3 p3.txt --actor examiner-01 --sign
  pt --offline export case-p3 --out P3.zip --sign examiner-01 --actor examiner-01
  verify_case "$r" P3 P3.zip "exported with --offline" --pubkey $K/examiner-01.pub.pem

  # P4: valid package from another case (receiver expected case-n1)
  printf 'Original evidence for case P4\n' > p4.txt
  pt case create case-p4 --actor examiner-01
  pt acquire case-p4 p4.txt --actor examiner-01 --sign
  pt export case-p4 --out P4.zip --sign examiner-01 --actor examiner-01
  verify_case "$r" P4 P4.zip "receiver expected case-n1, package is case-p4" --pubkey $K/examiner-01.pub.pem

  # P5: unsigned intake event
  printf 'Original evidence for case P5\n' > p5.txt
  pt case create case-p5 --actor examiner-01
  pt acquire case-p5 p5.txt --actor examiner-01
  pt export case-p5 --out P5.zip --sign examiner-01 --actor examiner-01
  verify_case "$r" P5 P5.zip "intake without --sign" --pubkey $K/examiner-01.pub.pem

  # P6: external exhibits not supplied
  printf 'Original evidence for case P6\n' > p6.txt
  pt case create case-p6 --actor examiner-01
  pt acquire case-p6 p6.txt --actor examiner-01 --sign
  pt export case-p6 --out P6.zip --sign examiner-01 --actor examiner-01 --exhibits external
  verify_case "$r" P6 P6.zip "exported with --exhibits external; no --exhibits-dir" --pubkey $K/examiner-01.pub.pem

  # A1: grant actor and signing key differ
  printf 'Original evidence for case A1\n' > a1.txt
  pt case create case-a1 --actor leader-01
  pt acquire case-a1 a1.txt --actor leader-01 --sign
  pt warrant add case-a1 --reference W-A1 --holder investigator-02 --actions access,export \
     --not-after 2027-12-31T23:59:59Z --actor leader-01 --key intruder-03 --sign
  pt export case-a1 --out A1.zip --sign investigator-02
  verify_case "$r" A1 A1.zip "grant actor leader-01, signed by intruder-03" --pubkey $K/investigator-02.pub.pem

  # A2: grant covers one item, export contains two
  printf 'Original case notes for A2\n' > a2-notes.txt
  head -c 200000 /dev/urandom > a2-disk.bin
  pt case create case-a2 --actor leader-01
  local idA; idA=$(pt_out acquire case-a2 a2-notes.txt --actor leader-01 --sign | evid)
  pt acquire case-a2 a2-disk.bin --actor leader-01 --sign
  pt warrant add case-a2 --reference W-A2 --holder investigator-02 --actions access,export \
     --evidence "$idA" --not-after 2027-12-31T23:59:59Z --actor leader-01 --sign
  pt export case-a2 --out A2.zip --sign investigator-02
  verify_case "$r" A2 A2.zip "grant on $idA only; export has 2 exhibits" --pubkey $K/investigator-02.pub.pem

  # A3: access-only grant, export attempted (measured at export)
  printf 'Original evidence for case A3\n' > a3.txt
  pt case create case-a3 --actor leader-01
  pt acquire case-a3 a3.txt --actor leader-01 --sign
  pt warrant add case-a3 --reference W-A3 --holder investigator-02 --actions access \
     --not-after 2027-12-31T23:59:59Z --actor leader-01 --sign
  export_case "$r" A3 "grant allows access only" case-a3 --out A3.zip --sign investigator-02

  # A4: holder issues the grant to themselves
  printf 'Original evidence for case A4\n' > a4.txt
  pt case create case-a4 --actor leader-01
  pt acquire case-a4 a4.txt --actor leader-01 --sign
  pt warrant add case-a4 --reference W-A4 --holder investigator-02 --actions access,export \
     --not-after 2027-12-31T23:59:59Z --actor investigator-02 --sign
  pt export case-a4 --out A4.zip --sign investigator-02
  verify_case "$r" A4 A4.zip "grant recorded and signed by investigator-02" --pubkey $K/investigator-02.pub.pem

  # N3 and I1: ext4 images with genuine and fake extractions
  local GT="$OUT/groundtruth/rep$r"; mkdir -p "$GT" src3 srcI
  printf 'file A\n' > src3/a.txt; printf 'file B\n' > src3/b.txt
  cp src3/* srcI/
  make_ext4 n3.img src3; make_ext4 i1.img srcI
  debugfs -R "ls -l /" n3.img > "$GT/n3_listing.txt" 2>/dev/null
  debugfs -R "ls -l /" i1.img > "$GT/i1_listing.txt" 2>/dev/null
  debugfs -R "dump /a.txt dumped-a.txt" n3.img 2>/dev/null
  sha256sum src3/* dumped-a.txt n3.img i1.img > "$GT/hashes.txt"
  printf 'This text was never inside the image\n' > fake.txt
  sha256sum fake.txt >> "$GT/hashes.txt"

  pt case create case-n3 --actor examiner-01
  local img; img=$(pt_out acquire case-n3 n3.img --actor examiner-01 --sign | evid)
  pt derive case-n3 "$img" --as extracted:/a.txt --file dumped-a.txt --actor examiner-01 --sign
  pt export case-n3 --out N3.zip --sign examiner-01 --actor examiner-01
  verify_case "$r" N3 N3.zip "a.txt dumped with debugfs; matches ground truth" --pubkey $K/examiner-01.pub.pem

  pt case create case-i1 --actor examiner-01
  img=$(pt_out acquire case-i1 i1.img --actor examiner-01 --sign | evid)
  pt derive case-i1 "$img" --as extracted:/fake.txt --file fake.txt --actor examiner-01 --sign
  pt export case-i1 --out I1.zip --sign examiner-01 --actor examiner-01
  verify_case "$r" I1 I1.zip "fake.txt not in debugfs listing" --pubkey $K/examiner-01.pub.pem

  cd "$ROOT" || exit 1
}

for r in $(seq 1 "$REPS"); do
  echo "== repetition $r of $REPS"
  run_rep "$r"
done

python3 "$HERE/summarize.py" "$OUT"
echo "Done. See $OUT/results.csv and $OUT/summary.md"
