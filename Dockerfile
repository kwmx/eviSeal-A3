# Fedora cross-check image (built and run on 30 Nov 2026 for the five A3 checks).
# The base tag is mutable; record the resolved digest with `docker image inspect` when rebuilding.
# The Windows 21-scenario suite uses harness/Dockerfile (same base and pins, plus jq and sleuthkit).
FROM rust:1.100-bookworm

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       build-essential pkg-config libssl-dev ca-certificates \
       python3 time e2fsprogs unzip \
    && rm -rf /var/lib/apt/lists/*

# Explicit published release pins; preserve the successful image and package inventory.
RUN cargo install --locked --version 0.2.0 prooftrail \
    && cargo install --locked --version 0.2.0 prooftrail-verify

WORKDIR /workspace/work
CMD ["bash"]
