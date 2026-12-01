FROM rust:1.100-bookworm
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential pkg-config libssl-dev ca-certificates \
    time expect python3 unzip zip jq \
    e2fsprogs dosfstools mtools sleuthkit \
 && rm -rf /var/lib/apt/lists/*
RUN cargo install prooftrail --version 0.2.0 --locked \
 && cargo install prooftrail-verify --version 0.2.0 --locked
WORKDIR /workspace
CMD ["bash"]
