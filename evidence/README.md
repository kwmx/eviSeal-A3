# Evidence

| Folder | Environment | Content |
|---|---|---|
| [`windows/raw/`](windows/raw/) | Windows 11 + Docker Desktop (WSL2), 28–29 Nov 2026 | Raw outputs of the 21-scenario suite (3 repetitions) and the performance runs. See [`windows/README.md`](windows/README.md). |
| [`windows/windows_scenario_summary.csv`](windows/windows_scenario_summary.csv) | Windows | One row per scenario, with links to the raw rows and JSON reports |
| [`fedora/five-checks.zip`](fedora/five-checks.zip) | Fedora + Docker, 30 Nov 2026 | Five packages, per-run reports, public key, checkpoint, ground truth, provenance and `SHA256SUMS`. Indexed by [`../run_results.csv`](../run_results.csv). |

Check the Fedora bundle with `sha256sum evidence/fedora/five-checks.zip`. The value must equal `source_bundle_sha256` in `run_results.csv`. Then unzip it and run `sha256sum -c SHA256SUMS` inside `five-checks/`.

No vault contents, private keys or real investigation evidence are included. Screenshots in the report are supporting material only; the raw files here are the evidence.
