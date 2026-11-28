# T05 — ext4 file inventory (optional)

This test compares whole-image verification with logical-file inventory coverage. Run it inside the Linux container from `/workspace/work`, using the synthetic fixtures.

1. Refuse to reuse a prior image. Create an 8 MiB image containing the two supplied files:

    test ! -e /workspace/inputs/T05-ext4.img && \
      truncate -s 8M /workspace/inputs/T05-ext4.img && \
      mkfs.ext4 -F -d /workspace/fixtures/ext4-root /workspace/inputs/T05-ext4.img

The conditional sequence stops if the image already exists or creation fails. Creation may also add filesystem metadata and lost+found. Do not claim that these are the only objects on the entire filesystem.

2. Record the filesystem-tool version, image hash and independent read-only inventory:

    mkfs.ext4 -V
    sha256sum /workspace/inputs/T05-ext4.img
    debugfs -R "ls -l /" /workspace/inputs/T05-ext4.img
    debugfs -R "cat /a.txt" /workspace/inputs/T05-ext4.img
    debugfs -R "cat /b.txt" /workspace/inputs/T05-ext4.img

Save command outputs under evidence/T05/ground-truth/. Verify the two regular-file contents against the supplied fixtures and record paths, lengths and hashes. This independent fixture record is ground truth; the baseline verifier's output must not define it. Filesystem image bytes may vary across newly created images, so freeze one generated image and record its actual SHA-256.

3. Acquire/export the image as an ordinary exhibit in a synthetic case, then use scripts/capture_verify.py on that archive. Record the exact producer commands used. Inspect the package inventory to determine whether internal image files are independently enumerated or the image is represented as one exhibit. A whole-image hash pass does not by itself demonstrate logical-file inventory coverage.

Do not execute evidence contents, mount untrusted images, or use real case data for this optional fixture.
