#!/bin/sh
set -eu
set -o pipefail

out=ci-build
mkdir -p "$out"
backend="selab-ci-${CI_PROJECT_ID}/backend:${CI_COMMIT_SHA}"
nginx="selab-ci-${CI_PROJECT_ID}/nginx:${CI_COMMIT_SHA}"
printf 'mode,image,seconds\n' > "$out/timings.csv"

docker version
docker buildx version
docker buildx inspect default

build_image() {
    mode=$1
    name=$2
    file=$3
    tag=$4
    echo "Build: $name ($mode), commit $CI_COMMIT_SHA, runner $CI_RUNNER_ID"
    start=$(date +%s)
    if [ "$mode" = no-cache ]; then
        docker buildx build --builder default --progress=plain --load --no-cache \
            --label "org.opencontainers.image.revision=$CI_COMMIT_SHA" \
            --file "$file" --tag "$tag" .
    else
        docker buildx build --builder default --progress=plain --load \
            --label "org.opencontainers.image.revision=$CI_COMMIT_SHA" \
            --file "$file" --tag "$tag" .
    fi
    elapsed=$(( $(date +%s) - start ))
    printf '%s,%s,%s\n' "$mode" "$name" "$elapsed" | tee -a "$out/timings.csv"
}

# Compare the same commit, Dockerfiles and runner. No global cache is deleted.
if [ "${BUILD_CACHE_BENCHMARK:-0}" = 1 ]; then
    build_image no-cache backend Dockerfile "$backend"
    build_image no-cache nginx nginx/Dockerfile "$nginx"
fi
build_image cached backend Dockerfile "$backend"
build_image cached nginx nginx/Dockerfile "$nginx"

awk -F, '
    NR > 1 { if ($1 == "no-cache") cold[$2] = $3; else warm[$2] = $3 }
    END {
        n = split("backend nginx", names, " ")
        for (i = 1; i <= n; i++) {
            name = names[i]; total_cold += cold[name]; total_warm += warm[name]
            if (cold[name] > 0) printf "%s: no-cache=%ds cached=%ds reduction=%.2f%%\n", name, cold[name], warm[name], (cold[name]-warm[name])*100/cold[name]
            else printf "%s: cached=%ds\n", name, warm[name]
        }
        if (total_cold > 0) printf "TOTAL: no-cache=%ds cached=%ds reduction=%.2f%%\n", total_cold, total_warm, (total_cold-total_warm)*100/total_cold
    }
' "$out/timings.csv" | tee "$out/cache-summary.txt"

# Both jobs can share the dedicated Runner's Docker daemon without uploading an image tarball.
# Retain the portable archive mode for independent Docker daemons when network limits allow it.
transfer_mode=${IMAGE_TRANSFER_MODE:-local}
printf '%s\n' "$transfer_mode" > "$out/transfer-mode"
docker image inspect --format '{{.Id}}' "$backend" > "$out/backend.id"
docker image inspect --format '{{.Id}}' "$nginx" > "$out/nginx.id"
case "$transfer_mode" in
    local)
        echo 'Images remain in the shared Docker daemon; transferring only exact image IDs.'
        ;;
    archive)
        docker image save "$backend" "$nginx" | gzip > "$out/images.tar.gz"
        (cd "$out" && sha256sum images.tar.gz > images.tar.gz.sha256)
        ls -lh "$out/images.tar.gz"
        ;;
    *) echo "Unsupported IMAGE_TRANSFER_MODE: $transfer_mode" >&2; exit 1 ;;
esac
cat "$out/backend.id" "$out/nginx.id"
