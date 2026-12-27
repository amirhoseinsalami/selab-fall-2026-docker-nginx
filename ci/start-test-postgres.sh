#!/usr/bin/env bash
set -euo pipefail

# A fresh, disposable database password per GitHub Actions job.
export CI_POSTGRES_PASSWORD="$(openssl rand -hex 24)"
echo "::add-mask::$CI_POSTGRES_PASSWORD"
printf 'CI_POSTGRES_PASSWORD=%s\n' "$CI_POSTGRES_PASSWORD" >> "$GITHUB_ENV"

docker compose -p selab-ci -f ci/compose-postgres.yml up -d --wait --wait-timeout 120
echo 'PostgreSQL is ready (authenticated SELECT 1 passed).'
