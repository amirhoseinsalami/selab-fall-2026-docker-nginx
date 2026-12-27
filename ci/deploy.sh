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

probe_pid=""
probe_stop="$evidence/probe.stop"

start_probe() {
    rm -f "$probe_stop"
    python3 ci/measure-downtime.py --url "$base_url/api/whoami" --rate 2 --timeout 1 \
      --stop-file "$probe_stop" --requests "$evidence/requests.csv" \
      --summary "$evidence/downtime-summary.json" > "$evidence/probe.log" 2>&1 &
    probe_pid=$!
    log 'Downtime probe started: fixed 2 requests/s, timeout 1s.'
    sleep 2
    kill -0 "$probe_pid"
}

stop_probe() {
    if [[ -n "$probe_pid" ]]; then
        local rc=0
        touch "$probe_stop"
        wait "$probe_pid" || rc=$?
        probe_pid=""
        cat "$evidence/probe.log"
        return "$rc"
    fi
}

record_duration() {
    local result=$1 end seconds
    end=$(date +%s%3N)
    seconds=$(awk -v ms="$((end - candidate_start))" 'BEGIN { printf "%.3f", ms/1000 }')
    jq -n --arg result "$result" --argjson seconds "$seconds" \
      '{candidate_result:$result,deployment_duration_seconds:$seconds}' > "$evidence/deployment-duration.json"
    log "Candidate deployment $result; duration=$seconds seconds (includes image pulls and smoke checks)."
}

cleanup() {
    stop_probe || true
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
    if [[ "$mode" != rollback ]]; then
        dc pull backend nginx || return 1
    fi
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

create_marker() {
    local users instructor code title body course
    users=$(curl -fsS --max-time 5 "$base_url/api/users") || return 1
    instructor=$(jq -er '[.[] | select(.role == "INSTRUCTOR")][0].id' <<<"$users") || return 1
    code="CD$(openssl rand -hex 5 | tr '[:lower:]' '[:upper:]')" || return 1
    title="Deployment persistence $code"
    body=$(jq -nc --arg code "$code" --arg title "$title" '{code:$code,title:$title}') || return 1
    course=$(curl -fsS --max-time 5 -X POST "$base_url/api/courses" \
      -H "X-Demo-User-Id: $instructor" -H 'Content-Type: application/json' --data "$body") || return 1
    jq -e --arg code "$code" --arg title "$title" '.code == $code and .title == $title and (.id | type == "number")' <<<"$course" >/dev/null || return 1
    jq -n --argjson instructor "$instructor" --argjson course "$course" \
      '{instructor_id:$instructor,id:$course.id,code:$course.code,title:$course.title,status:$course.status}' > "$evidence/marker.json" || return 1
    log "Created public API test data: $(jq -c . "$evidence/marker.json")"
}

verify_marker() {
    local instructor id course
    instructor=$(jq -er '.instructor_id' "$evidence/marker.json") || return 1
    id=$(jq -er '.id' "$evidence/marker.json") || return 1
    course=$(curl -fsS --max-time 5 "$base_url/api/courses/$id" -H "X-Demo-User-Id: $instructor") || return 1
    jq -e --slurpfile marker "$evidence/marker.json" \
      '.id == $marker[0].id and .code == $marker[0].code and .title == $marker[0].title and .status == $marker[0].status' <<<"$course" >/dev/null || return 1
    printf '%s\n' "$course" > "$evidence/course-$BACKEND_TAG.json" || return 1
    log "Persistent data verified via Nginx: $(jq -c . <<<"$course")"
}

smoke_test() {
    local container response db_container volume id
    local ids=()
    log "Smoke test for $BACKEND_TAG"
    wait_backends 3 || return 1
    mapfile -t ids < <(dc ps -q backend)
    for container in "${ids[@]}"; do
        response=$(docker exec "$container" curl -fsS --max-time 3 http://127.0.0.1:8080/api/whoami) || return 1
        jq -e --arg sha "$BACKEND_TAG" '.version == $sha and (.instanceId | type == "string")' <<<"$response" >/dev/null || return 1
        log "Replica version verified: $(jq -c . <<<"$response")"
    done
    # A previous release returning HTTP 200 must not satisfy this check.
    for id in 1 2 3; do
        wait_public_version "$BACKEND_TAG" || return 1
        sleep 0.25
    done
    cp "$evidence/whoami.json" "$evidence/whoami-$BACKEND_TAG.json" || return 1

    db_container=$(dc ps -q db) || return 1
    volume=$(docker inspect --format '{{range .Mounts}}{{if eq .Destination "/var/lib/postgresql/data"}}{{.Name}}{{end}}{{end}}' "$db_container") || return 1
    [[ -n "$volume" ]] || return 1
    if [[ -f "$evidence/db-volume.txt" ]]; then
        [[ "$volume" == "$(cat "$evidence/db-volume.txt")" ]] || { log 'Database volume changed!'; return 1; }
    else
        printf '%s\n' "$volume" > "$evidence/db-volume.txt" || return 1
    fi
    log "Database volume preserved: $volume"

    if [[ ! -f "$evidence/marker.json" ]]; then
        create_marker || return 1
    fi
    verify_marker || return 1
    log "Smoke test PASSED for $BACKEND_TAG"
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

rollback() {
    local old_backend old_nginx old_host
    if [[ ! -f "$evidence/previous-good.json" ]]; then
        log 'No verified healthy previous release; rollback is impossible.'
        return 1
    fi
    old_backend=$(jq -er '.backend_tag' "$evidence/previous-good.json") || return 1
    old_nginx=$(jq -er '.nginx_tag' "$evidence/previous-good.json") || return 1
    old_host=$(jq -er '.db_host' "$evidence/previous-good.json") || return 1
    log "ROLLBACK started: candidate=$GITHUB_SHA previous=$old_backend"
    configure_release "$old_backend" "$old_nginx" "$old_host"
    # Both previous images are already local. Do not build, pull again or touch DB volume.
    if start_release rollback && smoke_test; then
        record_healthy
        jq -n --arg candidate "$GITHUB_SHA" --arg restored "$old_backend" \
          '{result:"success",failed_candidate:$candidate,restored_version:$restored}' > "$evidence/rollback-result.json"
        log "ROLLBACK SUCCEEDED: restored $old_backend and persistent data."
        dc ps -a || true
        return 0
    fi
    jq -n --arg candidate "$GITHUB_SHA" --arg restored "$old_backend" \
      '{result:"failure",failed_candidate:$candidate,attempted_restore:$restored}' > "$evidence/rollback-result.json"
    log "ROLLBACK FAILED for $old_backend."
    dc logs --no-color --tail=80 backend nginx > "$evidence/rollback-containers.log" 2>&1 || true
    return 1
}

log "Source-free deployment directory: $PWD"
ls -1
if [[ -n "$baseline" ]]; then
    configure_release "$baseline" "$baseline" db
    if ! start_release initial || ! smoke_test; then
        log 'Initial baseline failed; no verified healthy release exists.'
        diagnostics
        exit 1
    fi
    record_healthy
    cp "$evidence/last-good.json" "$evidence/previous-good.json"
    candidate_host=db
    if [[ "${DEPLOY_SIMULATE_BAD_DB:-false}" == true ]]; then
        candidate_host=invalid-db.invalid
        log 'Intentional deployment-only fault enabled: invalid database host.'
    fi
    configure_release "$GITHUB_SHA" "$GITHUB_SHA" "$candidate_host"
    start_probe
    candidate_start=$(date +%s%3N)
    if ! start_release update || ! smoke_test; then
        record_duration failed
        log 'Candidate deployment failed.'
        diagnostics
        rollback || log 'Automatic recovery did not pass.'
        # Keep probing until after the rollback result.
        sleep 2
        stop_probe || log 'Downtime probe did not complete.'
        # Even successful recovery must leave the deploy job failed.
        exit 1
    fi
    record_duration success
else
    if [[ "${DEPLOY_SIMULATE_BAD_DB:-false}" == true ]]; then
        log 'Cannot demonstrate rollback without a previously published baseline.'
        exit 1
    fi
    configure_release "$GITHUB_SHA" "$GITHUB_SHA" db
    if ! start_release initial || ! smoke_test; then
        log 'First deployment failed; no verified healthy release exists.'
        diagnostics
        exit 1
    fi
fi
record_healthy
if [[ -n "$probe_pid" ]]; then
    # Retain successful requests after the new version is ready.
    sleep 2
    stop_probe
fi
dc ps -a
log "Deployment succeeded: $GITHUB_SHA"
