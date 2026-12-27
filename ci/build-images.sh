#!/usr/bin/env bash
set -euo pipefail

: "${GITHUB_SHA:?Commit SHA is required}"
: "${GITHUB_REPOSITORY:?Repository is required}"

out=ci-build
mkdir -p "$out"
printf 'mode,image,seconds\n' > "$out/timings.csv"

docker version
docker buildx version
docker buildx inspect --bootstrap

build_image() {
    local mode=$1 name=$2 file=$3
    local tag="selab-ci/$name:$GITHUB_SHA"
    local start end elapsed
    local options=()

    if [[ "$mode" == no-cache ]]; then
        options+=(--no-cache)
    fi

    if [[ "$name" == backend ]]; then
        options+=(--build-arg "APP_VERSION=$GITHUB_SHA")
    fi

    echo "Build: $name ($mode), commit $GITHUB_SHA, runner ${RUNNER_NAME:-local}"
    start=$(date +%s%3N)
    docker buildx build --progress=plain --load "${options[@]}" \
        --label "org.opencontainers.image.revision=$GITHUB_SHA" \
        --label "org.opencontainers.image.source=${GITHUB_SERVER_URL:-https://github.com}/$GITHUB_REPOSITORY" \
        --file "$file" --tag "$tag" .
    end=$(date +%s%3N)
    elapsed=$(awk -v ms="$((end - start))" 'BEGIN { printf "%.3f", ms/1000 }')
    printf '%s,%s,%s\n' "$mode" "$name" "$elapsed" | tee -a "$out/timings.csv"
}

# Same commit, runner, builder and Dockerfile in both measurements.
# The no-cache build populates the builder's layers for the subsequent cached build.
build_image no-cache backend Dockerfile
build_image cached backend Dockerfile
build_image no-cache nginx nginx/Dockerfile
build_image cached nginx nginx/Dockerfile

awk -F, '
    NR > 1 { if ($1 == "no-cache") cold[$2] = $3; else warm[$2] = $3 }
    END {
        n = split("backend nginx", names, " ")
        for (i = 1; i <= n; i++) {
            name = names[i]
            total_cold += cold[name]; total_warm += warm[name]
            if (cold[name] <= 0) exit 1
            printf "%s: no-cache=%.3fs cached=%.3fs reduction=%.2f%%\n", name, cold[name], warm[name], (cold[name]-warm[name])*100/cold[name]
        }
        printf "TOTAL: no-cache=%.3fs cached=%.3fs reduction=%.2f%%\n", total_cold, total_warm, (total_cold-total_warm)*100/total_cold
    }
' "$out/timings.csv" | tee "$out/cache-summary.txt"

# Keep the identity of the final (cached) builds.
for name in backend nginx; do
    docker image inspect --format '{{.Id}}' "selab-ci/$name:$GITHUB_SHA" > "$out/$name.id"
    printf '%s image ID: %s\n' "$name" "$(cat "$out/$name.id")"
done

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    {
        echo '### Docker Buildx cache benchmark'
        echo 'Same commit and runner; cold and cached measurements include local image loading.'
        echo '~~~text'
        cat "$out/cache-summary.txt"
        echo '~~~'
    } >> "$GITHUB_STEP_SUMMARY"
fi
