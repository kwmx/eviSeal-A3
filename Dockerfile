# Reconstructed A2 environment: not a verified build artifact.
# After a successful build, replace this mutable tag with its recorded digest.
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
