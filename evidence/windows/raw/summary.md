# ProofTrail baseline: results summary

```
date_utc: 2026-11-28T20:55:23Z
prooftrail: prooftrail 0.2.0
pt-verify: pt-verify 0.2.0
rustc: rustc 1.100.0 (0ef1bc386 2026-11-09)
PRETTY_NAME="Debian GNU/Linux 12 (bookworm)"
kernel: 6.6.87.2-microsoft-standard-WSL2
cpu: 8 cores
mem_total_kb: 8028380
reps: 3
```

## Decisions per case

| Case | Category | Expected | ProofTrail result | Exit codes | Actual | Classification | Consistent across runs | Median verify time (s) |
|---|---|---|---|---|---|---|---|---|
| N1 | normal | Accept | passed | 0 | Accept | correct | yes (3 runs) | 0.023 |
| N2 | normal | Accept | passed | 0 | Accept | correct | yes (3 runs) | 0.024 |
| N3 | normal | Accept | passed | 0 | Accept | correct | yes (3 runs) | 0.108 |
| T1 | negative | Reject | failed | 1 | Reject | correct | yes (3 runs) | 0.025 |
| T2 | negative | Reject | failed | 1 | Reject | correct | yes (3 runs) | 0.025 |
| T3 | negative | Reject | failed | 1 | Reject | correct | yes (3 runs) | 0.029 |
| T4 | negative | Reject |  | 2 | Reject | correct | yes (3 runs) | 0.009 |
| T5 | negative | Reject | failed | 1 | Reject | correct | yes (3 runs) | 0.026 |
| T6 | negative | Reject | failed | 1 | Reject | correct | yes (3 runs) | 0.025 |
| T7 | negative | Reject | failed | 1 | Reject | correct | yes (3 runs) | 0.024 |
| P1 | security-positive | Hold | passed_with_warnings | 0 | Accept | incorrect_acceptance | yes (3 runs) | 0.024 |
| P2 | security-positive | Reject | passed_with_warnings | 0 | Accept | incorrect_acceptance | yes (3 runs) | 0.025 |
| P3 | security-positive | Hold | passed_with_warnings | 0 | Accept | incorrect_acceptance | yes (3 runs) | 0.029 |
| P4 | security-positive | Reject | passed | 0 | Accept | incorrect_acceptance | yes (3 runs) | 0.023 |
| P5 | security-positive | Reject | passed | 0 | Accept | incorrect_acceptance | yes (3 runs) | 0.023 |
| P6 | security-positive | Hold | passed_with_skips | 0 | Accept | incorrect_acceptance | yes (3 runs) | 0.023 |
| A1 | approval | Reject | passed | 0 | Accept | incorrect_acceptance | yes (3 runs) | 0.026 |
| A2 | approval | Reject | passed | 0 | Accept | incorrect_acceptance | yes (3 runs) | 0.046 |
| A3 | approval | Reject | blocked | 2 | Reject | correct | yes (3 runs) | 0.521 |
| A4 | approval | Reject | passed | 0 | Accept | incorrect_acceptance | yes (3 runs) | 0.023 |
| I1 | image | Hold | passed | 0 | Accept | incorrect_acceptance | yes (3 runs) | 0.126 |

## Counts (one per case)

| Outcome | Cases |
|---|---|
| correct | 11 |
| incorrect_acceptance | 10 |
| incorrect_rejection | 0 |
| unexpected_hold | 0 |
| other_mismatch | 0 |
| inconsistent | 0 |
| total | 21 |

## Performance (median of runs)

| Input | Bytes | Step | Runs | Median time (s) | Median peak memory (MiB) | Median package size (bytes) | Exit codes |
|---|---|---|---|---|---|---|---|
| 1K | 1024 | acquire | 3 | 0.460 | 134.2 |  | 0 |
| 1K | 1024 | export | 3 | 0.476 | 134.2 | 9974 | 0 |
| 1K | 1024 | verify | 3 | 0.017 | 4.5 | 9974 | 0 |
| 8M | 8388608 | acquire | 3 | 0.587 | 134.1 |  | 0 |
| 8M | 8388608 | export | 3 | 0.648 | 134.1 | 8397565 | 0 |
| 8M | 8388608 | verify | 3 | 0.086 | 7.5 | 8397565 | 0 |
| 128M | 134217728 | acquire | 3 | 2.468 | 134.2 |  | 0 |
| 128M | 134217728 | export | 3 | 2.595 | 134.2 | 134226708 | 0 |
| 128M | 134217728 | verify | 3 | 0.671 | 8.3 | 134226708 | 0 |
| cfreds | 333432832 | acquire | 3 | 6.264 | 134.2 |  | 0 |
| cfreds | 333432832 | export | 3 | 6.254 | 134.2 | 333441819 | 0 |
| cfreds | 333432832 | verify | 3 | 1.869 | 8.3 | 333441819 | 0 |
