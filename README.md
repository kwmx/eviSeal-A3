# eviSeal — A3 evaluation

This repository is our starting point for evaluating digital evidence package verification for A3. We are using ProofTrail 0.2.0 as the baseline from A2 and comparing its verification behavior with the proposed eviSeal acceptance policy.

We want to understand whether a receiver can establish evidence integrity, package completeness and ledger freshness using independently retained reference records. The experiments use synthetic evidence rather than real investigation data.

**Status:** test plan and lab setup. The A3 experiments have not been run yet, the reconstructed Docker environment is unverified, and eviSeal itself is not implemented here.

## Test plan

| Test | Condition | Proposed eviSeal decision |
| --- | --- | --- |
| T01 | Intact signed package | Accept if mandatory checks pass |
| T02 | Modified exhibit | Reject |
| T03 | Missing authenticated member | Reject |
| T04 | Older and current exports against the same checkpoint | Hold / Accept, depending on freshness and other mandatory checks |
| T05 (optional) | Disk image with known file contents | Hold if required inventory checks are unsupported |
| T06 (optional) | Valid package for a different case | Reject |

These are hypotheses and policy expectations, not measured results. T04 requires two verifier runs. The detailed conditions and ground-truth methods are in [ground_truth.csv](ground_truth.csv).

## Getting started

You need Docker and a terminal. Follow the [lab guide](docs/lab.md) to build the baseline, generate the first signed package and capture a verification run. Start with T01 before moving on to the other cases.

## Repository layout

| Path | Purpose |
| --- | --- |
| [Dockerfile](Dockerfile) | Reconstructed A2 environment with pinned ProofTrail releases |
| [docs/lab.md](docs/lab.md) | Setup and experiment procedure |
| [fixtures/](fixtures/) | Synthetic source evidence |
| [fixtures.csv](fixtures.csv) | Fixture inventory and hashes |
| [inputs/](inputs/) | Generated test packages |
| [reference/](reference/) | Public keys, checkpoints and their provenance |
| [scripts/capture_verify.py](scripts/capture_verify.py) | Capture verifier output, hashes and performance measurements |
| [ground_truth.csv](ground_truth.csv) | Test conditions and independent observations |
| [run_results.csv](run_results.csv) | Measured results, one row per run |
| [environment.template.json](environment.template.json) | Environment, setup effort and cost record |
| [evidence/](evidence/) | Raw outputs and supporting screenshots |

## Working on A3

- Agree on the baseline environment and test conditions before collecting results.
- Assign the core tests across the team; record who prepared each input and who observed each run.
- Keep the original fixtures unchanged. Retain the generated packages, independent references and raw outputs needed to reproduce observations.
- Record actual results in the CSVs, including unexpected behavior, warnings and skipped checks. Keep proposed eviSeal decisions separate from ProofTrail results.
- Review the evidence together before freezing the submission commit.

Keep private signing keys and working vaults outside version control. Only use synthetic data in this repository, and review logs, screenshots and generated packages before sharing them.

The team still needs to confirm repository and dataset permissions before publication. See [submission notes](docs/submission.md) for the remaining records and report requirements.
