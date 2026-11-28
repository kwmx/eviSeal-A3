# A3 submission notes

## Reproducibility record

Complete `environment.json` with the actual host OS, CPU, RAM, Docker version and resource limits. Record the image identity, tool versions, setup time, storage usage, infrastructure cost and blockers. Distinguish existing hardware from new expenditure; only record zero cost if confirmed.

Before submission, agree on repository and dataset permissions, freeze the final commit and record its full hash and repository URL. Confirm evaluator access separately without storing credentials in the repository.

`PACKAGE_SHA256SUMS.txt` records the starting workspace files, not experimental results. It will change as the team updates the repository. Use the recorded input hashes and final commit to identify the submitted experiment.

## Evidence review

- Check that the core tests have independent ground-truth records and actual run results.
- Retain the exact inputs and reference records used for verification.
- Link raw reports and measurements from the CSVs. Index supporting screenshots in `evidence/`.
- Explain unexpected results, unsupported checks and any changes to the baseline.
- Review shared files for private keys, vault contents, personal information and unrelated terminal history.

## Report

The A3 report is separate from this repository: 6–8 body pages, 11-point single-column text and one-inch margins. Include the reproducible setup, at least four controlled test cases, ground truth, observed evidence and feasibility. Discuss the limitations of the small synthetic dataset and distinguish ProofTrail observations from proposed eviSeal behavior.
