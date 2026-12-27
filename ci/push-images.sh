#!/usr/bin/env bash
set -euo pipefail

: "${GITHUB_SHA:?Commit SHA is required}"
: "${GITHUB_REPOSITORY:?Repository is required}"
: "${GITHUB_ACTOR:?GitHub actor is required}"
: "${GITHUB_TOKEN:?GitHub Actions token is required}"

out=ci-build
registry=ghcr.io
image_base="$registry/${GITHUB_REPOSITORY,,}"

# The build and push jobs run on separate GitHub-hosted Docker daemons.
(cd "$out" && sha256sum -c images.tar.gz.sha256)
docker image load --input "$out/images.tar.gz"

for name in backend nginx; do
    local_image="selab-ci/$name:$GITHUB_SHA"
    expected_id=$(cat "$out/$name.id")
    actual_id=$(docker image inspect --format '{{.Id}}' "$local_image")
    echo "$name: expected=$expected_id actual=$actual_id"
    if [[ "$expected_id" != "$actual_id" ]]; then
        echo "Image identity mismatch for $name; refusing to publish." >&2
        exit 1
    fi
done
echo 'Both image IDs match the build artifacts.'

# The short-lived token is scoped to this job and never passed as a command argument.
printf '%s' "$GITHUB_TOKEN" | docker login "$registry" -u "$GITHUB_ACTOR" --password-stdin
trap 'docker logout "$registry" >/dev/null 2>&1 || true' EXIT

for name in backend nginx; do
    local_image="selab-ci/$name:$GITHUB_SHA"
    remote_image="$image_base/$name"
    docker image tag "$local_image" "$remote_image:$GITHUB_SHA"
    docker image tag "$local_image" "$remote_image:latest"
    docker image push "$remote_image:$GITHUB_SHA"
done

# Publish latest only after both immutable SHA tags are available.
for name in backend nginx; do
    docker image push "$image_base/$name:latest"
    echo "Published $image_base/$name:$GITHUB_SHA and $image_base/$name:latest"
done
