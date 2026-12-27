#!/usr/bin/env bash
set -euo pipefail

: "${GITHUB_SHA:?Commit SHA is required}"
: "${GITHUB_REPOSITORY:?Repository is required}"
: "${GITHUB_ACTOR:?GitHub actor is required}"
: "${GITHUB_TOKEN:?GitHub Actions token is required}"
[[ "$GITHUB_SHA" =~ ^[0-9a-f]{40}$ ]]
if [[ "${GITHUB_EVENT_NAME:-}" != push || "${GITHUB_REF:-}" != refs/heads/experiment/ci-cd ]]; then
    echo 'Deployment is permitted only on pushes to experiment/ci-cd.' >&2
    exit 1
fi

baseline="${DEPLOY_BASELINE_SHA:-}"
if [[ -n "$baseline" && ! "$baseline" =~ ^[0-9a-f]{40}$ ]]; then
    echo 'DEPLOY_BASELINE_SHA must be a full commit SHA.' >&2
    exit 1
fi
if [[ "$baseline" == "$GITHUB_SHA" ]]; then
    baseline=""
fi

export IMAGE_BASE="ghcr.io/${GITHUB_REPOSITORY,,}"
export POSTGRES_DB=selab POSTGRES_USER=selab
POSTGRES_PASSWORD=$(openssl rand -hex 24)
export POSTGRES_PASSWORD
echo "::add-mask::$POSTGRES_PASSWORD"
export BACKEND_TAG="$GITHUB_SHA" NGINX_TAG="$GITHUB_SHA" BACKEND_DB_HOST=db
base_url=http://127.0.0.1:18080
evidence=evidence
mkdir -p "$evidence"

log() {
    printf '%s %s\n' "$(date -u +%FT%TZ)" "$*" | tee -a "$evidence/deploy.log"
}

dc() {
    docker compose -p selab-prod -f docker-compose.prod.yml "$@"
}

cleanup() {
    docker logout ghcr.io >/dev/null 2>&1 || true
    rm -rf -- "$DOCKER_CONFIG"
}
DOCKER_CONFIG=$(mktemp -d)
export DOCKER_CONFIG
trap cleanup EXIT
printf '%s' "$GITHUB_TOKEN" | docker login ghcr.io -u "$GITHUB_ACTOR" --password-stdin

configure_release() {
    export BACKEND_TAG="$1" NGINX_TAG="$2" BACKEND_DB_HOST="$3"
    log "Selected backend=$BACKEND_TAG nginx=$NGINX_TAG database_host=$BACKEND_DB_HOST"
}

wait_backends() {
    local expected=$1 deadline=$((SECONDS + 180)) healthy status id
    local ids=()
    while (( SECONDS < deadline )); do
        mapfile -t ids < <(dc ps -a -q backend)
        healthy=0
        for id in "${ids[@]}"; do
            status=$(docker inspect --format '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$id") || return 1
            log "Backend $id: $status"
            if [[ "$status" == 'running healthy' ]]; then
                healthy=$((healthy + 1))
            elif [[ "$status" == exited* || "$status" == dead* ]]; then
                log 'A backend stopped before becoming healthy.'
                return 1
            fi
        done
        log "Ready backends: $healthy/$expected"
        if (( ${#ids[@]} == expected && healthy == expected )); then
            return 0
        fi
        sleep 3
    done
    log "Readiness deadline exceeded: expected $expected healthy backends."
    return 1
}

wait_seed() {
    local deadline=$((SECONDS + 60)) users
    while (( SECONDS < deadline )); do
        if users=$(dc exec -T backend curl -fsS --max-time 3 http://127.0.0.1:8080/api/users 2>/dev/null) &&
           jq -e 'any(.[]; .role == "INSTRUCTOR")' <<<"$users" >/dev/null; then
            log 'Initial demo data is ready.'
            return 0
        fi
        sleep 2
    done
    log 'Initial database seeding deadline exceeded.'
    return 1
}

wait_public_version() {
    local expected=$1 deadline=$((SECONDS + 30)) code response="$evidence/whoami.json"
    while (( SECONDS < deadline )); do
        code=$(curl -sS --max-time 2 -o "$response" -w '%{http_code}' "$base_url/api/whoami" 2>/dev/null) || code=000
        if [[ "$code" == 200 ]] && jq -e --arg sha "$expected" '.version == $sha and (.instanceId | type == "string")' "$response" >/dev/null; then
            log "Nginx HTTP 200: $(jq -c . "$response")"
            return 0
        fi
        log "Nginx readiness: HTTP $code (expected version $expected)"
        sleep 2
    done
    log "Nginx/version check failed for $expected."
    return 1
}

start_release() {
    local mode=$1
    # Pull by immutable tags before replacing the running application.
    dc pull backend nginx || return 1
    if [[ "$mode" == initial ]]; then
        dc up -d --no-build --wait --wait-timeout 120 db || return 1
        # The starter's demo data seeder is not designed for concurrent empty-DB initialization.
        dc up -d --no-deps --no-build --pull never --scale backend=1 backend || return 1
        wait_backends 1 || return 1
        wait_seed || return 1
    else
        log 'Stopping all old backends before starting the new replicas.'
        dc stop -t 10 backend || return 1
        dc rm -f backend || return 1
    fi
    dc up -d --no-deps --no-build --pull never --scale backend=3 backend || return 1
    wait_backends 3 || return 1
    # The lab-5 Nginx upstream resolves backend DNS on startup.
    dc up -d --no-deps --no-build --pull never --force-recreate nginx || return 1
    wait_public_version "$BACKEND_TAG" || return 1
}

record_healthy() {
    jq -n --arg backend "$BACKEND_TAG" --arg nginx "$NGINX_TAG" --arg host "$BACKEND_DB_HOST" \
      '{backend_tag:$backend,nginx_tag:$nginx,db_host:$host}' > "$evidence/last-good.json"
    log "Recorded healthy release $BACKEND_TAG"
}

diagnostics() {
    dc ps -a || true
    dc logs --no-color --tail=80 backend nginx > "$evidence/failure-containers.log" 2>&1 || true
    cat "$evidence/failure-containers.log"
}

log "Source-free deployment directory: $PWD"
ls -1
if [[ -n "$baseline" ]]; then
    configure_release "$baseline" "$baseline" db
    if ! start_release initial; then
        log 'Initial baseline failed; no verified healthy release exists.'
        diagnostics
        exit 1
    fi
    record_healthy
    cp "$evidence/last-good.json" "$evidence/previous-good.json"
    configure_release "$GITHUB_SHA" "$GITHUB_SHA" db
    if ! start_release update; then
        log 'Candidate deployment failed.'
        diagnostics
        exit 1
    fi
else
    configure_release "$GITHUB_SHA" "$GITHUB_SHA" db
    if ! start_release initial; then
        log 'First deployment failed; no verified healthy release exists.'
        diagnostics
        exit 1
    fi
fi
record_healthy
dc ps -a
log "Deployment succeeded: $GITHUB_SHA"
