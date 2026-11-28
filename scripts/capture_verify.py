#!/usr/bin/env python3
"""Capture one ordinary Rust pt-verify run without interpreting acceptance policy."""
import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time

def sha256(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()

def utc_now():
    return dt.datetime.now(dt.timezone.utc).isoformat()

def write_json(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--test-id", required=True)
    parser.add_argument("--run-id", required=True)
    parser.add_argument("--observer", required=True)
    parser.add_argument("--environment-id", required=True)
    parser.add_argument("--archive", required=True, type=Path)
    parser.add_argument("--public-key", required=True, type=Path)
    parser.add_argument("--checkpoint-file", type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--verifier", default="pt-verify")
    parser.add_argument("--timeout-seconds", type=int, default=120)
    parser.add_argument("--max-archive-mib", type=int, default=64)
    args = parser.parse_args()

    if os.name != "posix":
        parser.error("Run this helper inside the supplied Linux container.")
    if not 1 <= args.timeout_seconds <= 600:
        parser.error("--timeout-seconds must be between 1 and 600.")
    if not 1 <= args.max_archive_mib <= 512:
        parser.error("--max-archive-mib must be between 1 and 512.")
    for name, path in (("archive", args.archive), ("public key", args.public_key)):
        if not path.is_file():
            parser.error(f"{name} is not an existing regular file: {path}")
    archive = args.archive.resolve()
    public_key = args.public_key.resolve()
    if archive.stat().st_size > args.max_archive_mib * 1024 * 1024:
        parser.error("Archive exceeds the configured small-fixture size limit.")
    executable = shutil.which(args.verifier)
    if not executable:
        parser.error("pt-verify executable not found; build/inspect the baseline first.")
    executable = str(Path(executable).resolve())

    checkpoint = None
    checkpoint_hash = None
    if args.checkpoint_file:
        if not args.checkpoint_file.is_file():
            parser.error("Checkpoint file does not exist.")
        if args.checkpoint_file.stat().st_size > 4096:
            parser.error("Checkpoint file is unexpectedly large.")
        checkpoint = args.checkpoint_file.read_text(encoding="utf-8").strip()
        if not re.fullmatch(r"\d+:[0-9a-fA-F]{64}", checkpoint):
            parser.error("Checkpoint must contain one real NUMBER:64_HEX_DIGEST value.")
        checkpoint_hash = sha256(args.checkpoint_file)

    output = args.out.resolve()
    if output.exists():
        parser.error("Output directory already exists; choose a new run directory.")

    command = [executable, str(archive), "--pubkey", str(public_key), "--json"]
    if checkpoint:
        command += ["--ledger-checkpoint", checkpoint]

    gnu_time = False
    time_path = Path("/usr/bin/time")
    if time_path.is_file():
        try:
            probe = subprocess.run([str(time_path), "--version"], capture_output=True,
                                   text=True, timeout=5, check=False)
            gnu_time = probe.returncode == 0 and "GNU" in (probe.stdout + probe.stderr)
        except (OSError, subprocess.TimeoutExpired):
            pass

    output.mkdir(parents=True, exist_ok=False)
    write_json(output / "command.json", {"argv": command})
    archive_hash_before = sha256(archive)
    archive_size = archive.stat().st_size
    launch = command
    if gnu_time:
        launch = [str(time_path), "-f",
                  "elapsed_seconds=%e\nmax_rss_kib=%M\nprocess_exit=%x",
                  "-o", str(output / "metrics.txt")] + command

    started = utc_now()
    clock_start = time.perf_counter()
    timed_out = False
    launch_error = None
    returncode = None
    with (output / "report.json").open("wb") as stdout, \
         (output / "stderr.txt").open("wb") as stderr:
        try:
            process = subprocess.Popen(launch, stdout=stdout, stderr=stderr,
                                       start_new_session=True)
            try:
                returncode = process.wait(timeout=args.timeout_seconds)
            except subprocess.TimeoutExpired:
                timed_out = True
                os.killpg(process.pid, signal.SIGTERM)
                try:
                    returncode = process.wait(timeout=2)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid, signal.SIGKILL)
                    returncode = process.wait()
        except OSError as exc:
            launch_error = str(exc)
    elapsed = time.perf_counter() - clock_start
    finished = utc_now()

    metrics = {}
    metrics_path = output / "metrics.txt"
    if metrics_path.is_file():
        for line in metrics_path.read_text(encoding="utf-8", errors="replace").splitlines():
            if "=" in line:
                key, value = line.split("=", 1)
                if key in {"elapsed_seconds", "max_rss_kib", "process_exit"}:
                    metrics[key] = value

    report_result = None
    valid_json = False
    try:
        report = json.loads((output / "report.json").read_text(encoding="utf-8"))
        valid_json = True
        if isinstance(report, dict):
            report_result = report.get("result")
    except (UnicodeError, json.JSONDecodeError):
        pass

    archive_hash_after = sha256(archive) if archive.is_file() else None
    status = ("LAUNCH_ERROR" if launch_error else "TIMEOUT" if timed_out else
              "INPUT_CHANGED" if archive_hash_after != archive_hash_before else "COMPLETED")
    write_json(output / "metadata.json", {
        "test_id": args.test_id, "run_id": args.run_id,
        "observer": args.observer, "environment_id": args.environment_id,
        "capture_status": status, "started_at_utc": started, "finished_at_utc": finished,
        "archive_path": str(archive), "archive_bytes": archive_size,
        "archive_sha256_before": archive_hash_before,
        "archive_sha256_after": archive_hash_after,
        "public_key_sha256": sha256(public_key),
        "checkpoint_value": checkpoint, "checkpoint_file_sha256": checkpoint_hash,
        "verifier_path": executable, "verifier_binary_sha256": sha256(Path(executable)),
        "timeout_seconds": args.timeout_seconds, "timed_out": timed_out,
        "launch_error": launch_error, "process_returncode": returncode,
        "baseline_exit_code": returncode if not timed_out and not launch_error else None,
        "raw_report_is_valid_json": valid_json, "baseline_report_result": report_result,
        "gnu_time_used": gnu_time, "gnu_time_metrics": metrics,
        "capture_wall_seconds": round(elapsed, 6),
        "metric_scope": "Verifier process inside container; excludes build/startup and input hashing.",
        "manual_review_required": "Read individual checks, warnings and skips; do not infer acceptance from exit 0."
    })
    print(f"Captured {args.test_id}/{args.run_id}: {status}; process return code {returncode}.")
    print(f"Evidence: {output}")
    if timed_out:
        return 124
    if launch_error or status == "INPUT_CHANGED":
        return 2
    return returncode if returncode is not None and 0 <= returncode <= 255 else 1

if __name__ == "__main__":
    sys.exit(main())
