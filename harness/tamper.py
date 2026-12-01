#!/usr/bin/env python3
"""Create modified copies of a ProofTrail package for negative tests.

Usage:
  tamper.py modify-exhibit SRC DST      change one word in the first exhibit
  tamper.py remove-file    SRC DST NAME remove one file from the package
  tamper.py set-case       SRC DST CASE change case_id in manifest.json
  tamper.py drop-last-event SRC DST     remove the last custody event
"""
import sys
import zipfile


def rewrite(src, dst, change):
    with zipfile.ZipFile(src, "r") as zin, zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as zout:
        for item in zin.infolist():
            data = change(item.filename, zin.read(item.filename))
            if data is not None:
                zout.writestr(item, data)


def main():
    mode, src, dst = sys.argv[1], sys.argv[2], sys.argv[3]
    if mode == "modify-exhibit":
        done = {"n": 0}

        def change(name, data):
            if name.startswith("exhibits/") and done["n"] == 0:
                done["n"] = 1
                return data.replace(b"Original", b"Modified", 1) if b"Original" in data else b"X" + data[1:]
            return data
        rewrite(src, dst, change)
    elif mode == "remove-file":
        target = sys.argv[4]
        rewrite(src, dst, lambda name, data: None if name == target else data)
    elif mode == "set-case":
        new_case = sys.argv[4].encode()

        def change(name, data):
            if name == "manifest.json":
                import json
                doc = json.loads(data)
                old = doc["case_id"].encode()
                return data.replace(b'"case_id": "' + old + b'"', b'"case_id": "' + new_case + b'"')
            return data
        rewrite(src, dst, change)
    elif mode == "drop-last-event":
        def change(name, data):
            if name == "custody/events.jsonl":
                lines = data.splitlines()
                return b"\n".join(lines[:-1]) + b"\n"
            return data
        rewrite(src, dst, change)
    else:
        sys.exit("unknown mode: " + mode)


if __name__ == "__main__":
    main()
