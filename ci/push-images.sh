#!/bin/sh
set -eu

: "${CI_REGISTRY:?Container Registry must be enabled in HamGit}"
: "${CI_REGISTRY_IMAGE:?Container Registry must be enabled in HamGit}"
: "${CI_REGISTRY_USER:?Registry user is unavailable}"
: "${CI_JOB_TOKEN:?Job token is unavailable}"

out=ci-build
backend="selab-ci-${CI_PROJECT_ID}/backend:${CI_COMMIT_SHA}"
nginx="selab-ci-${CI_PROJECT_ID}/nginx:${CI_COMMIT_SHA}"

# For a different Docker daemon, load the portable artifact. Otherwise the dedicated
# Runner shares the same Docker socket and the exact built images are already present.
case "$(cat "$out/transfer-mode")" in
    local) echo 'Using images from the shared Docker daemon.' ;;
    archive)
        (cd "$out" && sha256sum -c images.tar.gz.sha256)
        docker image load --input "$out/images.tar.gz"
        ;;
    *) echo 'Unknown image transfer mode' >&2; exit 1 ;;
esac
for name in backend nginx; do
    local_image="selab-ci-${CI_PROJECT_ID}/${name}:${CI_COMMIT_SHA}"
    expected_id=$(cat "$out/$name.id")
    actual_id=$(docker image inspect --format '{{.Id}}' "$local_image") || {
        echo "Image missing: $local_image. Use the same Docker daemon or archive mode." >&2
        exit 1
    }
    if [ "$expected_id" != "$actual_id" ]; then
        echo "Image identity mismatch for $name; refusing to publish." >&2
        exit 1
    fi
done
echo 'Both image IDs match the build artifacts.'

# Use the automatically issued GitLab job token, not a PAT or committed secret.
printf '%s' "$CI_JOB_TOKEN" | docker login "$CI_REGISTRY" -u "$CI_REGISTRY_USER" --password-stdin

for name in backend nginx; do
    local_image="selab-ci-${CI_PROJECT_ID}/${name}:${CI_COMMIT_SHA}"
    remote_image="$CI_REGISTRY_IMAGE/$name"
    docker image tag "$local_image" "$remote_image:$CI_COMMIT_SHA"
    docker image tag "$local_image" "$remote_image:latest"
    docker image push "$remote_image:$CI_COMMIT_SHA"
    docker image push "$remote_image:latest"
done

docker logout "$CI_REGISTRY"
