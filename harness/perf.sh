#!/usr/bin/env bash
# eviSeal A3 - ProofTrail performance baseline.
# Times acquire, export and verify for several input sizes, REPS times each,
# in a fresh vault per run. Writes results/perf.csv.
#
# Usage (inside the container, from /workspace):  bash harness/perf.sh
# Optional:  REPS=3 SIZES="1K 8M 128M" CFREDS=/workspace/data/cfreds/dfr-15-ext.dd bash harness/perf.sh
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
REPS=${REPS:-3}
OUT=${OUT:-$ROOT/results}
SIZES=${SIZES:-"1K 8M 128M"}
CFREDS=${CFREDS:-}

export PROOFTRAIL_PASSPHRASE='eviseal-test-vault'   # test-only passphrases
export PROOFTRAIL_KEY_PASSPHRASE='eviseal-test-key'
unset PROOFTRAIL_OFFLINE PROOFTRAIL_VAULT

mkdir -p "$OUT/perf-inputs"
CSV="$OUT/perf.csv"
echo "size_label,bytes,rep,step,exit_code,wall_s,max_rss_kb,package_bytes" > "$CSV"

timed() {  # timed LABEL BYTES REP STEP PACKAGE command...
  local label=$1 bytes=$2 rep=$3 step=$4 pkg=$5; shift 5
  local tf t0 t1 ec rss wall size=""
  tf=$(mktemp); t0=$(date +%s%N)
  /usr/bin/time -f "%M" -o "$tf" "$@" </dev/null >>"$OUT/logs/perf.log" 2>&1; ec=$?
  t1=$(date +%s%N); rss=$(tail -n1 "$tf"); rm -f "$tf"
  wall=$(awk -v a="$t0" -v b="$t1" 'BEGIN{printf "%.3f",(b-a)/1e9}')
  [ -n "$pkg" ] && [ -f "$pkg" ] && size=$(stat -c %s "$pkg")
  echo "$label,$bytes,$rep,$step,$ec,$wall,$rss,$size" >> "$CSV"
}

inputs=()
for s in $SIZES; do
  f="$OUT/perf-inputs/input-$s.bin"
  [ -f "$f" ] || head -c "$(numfmt --from=iec "$s")" /dev/urandom > "$f"
  inputs+=("$s|$f")
done
[ -n "$CFREDS" ] && [ -f "$CFREDS" ] && inputs+=("cfreds|$CFREDS")
sha256sum "${inputs[@]#*|}" > "$OUT/perf-inputs/sha256.txt" 2>/dev/null || true

mkdir -p "$OUT/logs"; : > "$OUT/logs/perf.log"
for entry in "${inputs[@]}"; do
  label=${entry%%|*}; file=${entry#*|}; bytes=$(stat -c %s "$file")
  for r in $(seq 1 "$REPS"); do
    echo "== $label rep $r"
    W="$OUT/work/perf-$label-$r"; rm -rf "$W"; mkdir -p "$W"; cd "$W" || exit 1
    prooftrail init </dev/null >>"$OUT/logs/perf.log" 2>&1
    prooftrail keys generate --id examiner-01 --alg ed25519 </dev/null >>"$OUT/logs/perf.log" 2>&1
    prooftrail case create case-perf --actor examiner-01 </dev/null >>"$OUT/logs/perf.log" 2>&1
    timed "$label" "$bytes" "$r" acquire "" prooftrail acquire case-perf "$file" --actor examiner-01 --sign
    timed "$label" "$bytes" "$r" export pkg.zip prooftrail export case-perf --out pkg.zip --sign examiner-01 --actor examiner-01
    timed "$label" "$bytes" "$r" verify pkg.zip pt-verify pkg.zip --pubkey vault/keys/examiner-01.pub.pem
    cd "$ROOT" || exit 1
    rm -rf "$W"   # inputs are large; keep only measurements and logs
  done
done

python3 "$HERE/summarize.py" "$OUT" >/dev/null
echo "Done. See $OUT/perf.csv and the Performance section of $OUT/summary.md"
