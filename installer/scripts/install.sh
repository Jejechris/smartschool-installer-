#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
COMPOSE_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
WORKSPACE_ROOT="$(CDPATH= cd -- "$COMPOSE_DIR/../.." && pwd)"
COMPOSE_PROFILE="${COMPOSE_PROFILE:-all}"

resolve_repo() {
  env_val="$1"
  name_a="$2"
  name_b="$3"
  if [ -n "$env_val" ] && [ -d "$env_val" ]; then
    CDPATH= cd -- "$env_val" && pwd
  elif [ -d "$WORKSPACE_ROOT/$name_a" ]; then
    CDPATH= cd -- "$WORKSPACE_ROOT/$name_a" && pwd
  elif [ -d "$WORKSPACE_ROOT/$name_b" ]; then
    CDPATH= cd -- "$WORKSPACE_ROOT/$name_b" && pwd
  else
    echo "$name_a path not found under $WORKSPACE_ROOT (expected $name_a or $name_b)" >&2
    exit 1
  fi
}

SMARTPROFILE_ROOT="$(resolve_repo "${SMARTPROFILE_PATH:-}" "SmartHub" "SmartProfile")"
SMARTASSESSMENT_ROOT="$(resolve_repo "${SMARTASSESSMENT_PATH:-}" "SmartAssessment" "smartassestment")"
SMARTEXAM_ROOT="$(resolve_repo "${SMARTEXAM_PATH:-}" "SmartExam" "smartexam")"
SMARTCHAT_ROOT="$(resolve_repo "${SMARTCHAT_PATH:-}" "SmartChat" "smartchat")"
SMARTTRINITY_ROOT="$(resolve_repo "${SMARTTRINITY_PATH:-}" "SmartTrinity" "SmartAttendance")"

export SMARTPROFILE_PATH="$SMARTPROFILE_ROOT"
export SMARTASSESSMENT_PATH="$SMARTASSESSMENT_ROOT"
export SMARTEXAM_PATH="$SMARTEXAM_ROOT"
export SMARTCHAT_PATH="$SMARTCHAT_ROOT"
export SMARTTRINITY_PATH="$SMARTTRINITY_ROOT"

copy_example() {
  src="$1"
  dst="$2"
  if [ -f "$src" ] && [ ! -f "$dst" ]; then
    cp "$src" "$dst"
    echo "Created $dst from example. Review secrets before production."
  fi
}

set_env_line() {
  file="$1"
  key="$2"
  val="$3"
  if grep -q "^${key}=" "$file"; then
    sed -i.bak "s|^${key}=.*|${key}=${val}|" "$file"
    rm -f "${file}.bak"
  else
    printf '\n%s=%s\n' "$key" "$val" >> "$file"
  fi
}

copy_example "$COMPOSE_DIR/.env.school.example" "$COMPOSE_DIR/school.env"
sh "$SCRIPT_DIR/render-env.sh" "$COMPOSE_DIR/school.env"

set_env_line "$COMPOSE_DIR/.env" "COMPOSE_PROFILE" "$COMPOSE_PROFILE"
set_env_line "$COMPOSE_DIR/.env" "SMARTPROFILE_PATH" "$SMARTPROFILE_ROOT"
set_env_line "$COMPOSE_DIR/.env" "SMARTASSESSMENT_PATH" "$SMARTASSESSMENT_ROOT"
set_env_line "$COMPOSE_DIR/.env" "SMARTEXAM_PATH" "$SMARTEXAM_ROOT"
set_env_line "$COMPOSE_DIR/.env" "SMARTCHAT_PATH" "$SMARTCHAT_ROOT"
set_env_line "$COMPOSE_DIR/.env" "SMARTTRINITY_PATH" "$SMARTTRINITY_ROOT"

compose_files="-f compose.yaml"
if [ "$COMPOSE_PROFILE" = "cbt-db" ]; then
  compose_files="$compose_files -f compose.split-cbt.yaml -f compose.tls.yaml"
elif [ "$COMPOSE_PROFILE" = "lms-profile" ]; then
  compose_files="$compose_files -f compose.split-lms.yaml -f compose.tls.yaml"
fi

cd "$COMPOSE_DIR"
# shellcheck disable=SC2086
docker compose $compose_files --profile "$COMPOSE_PROFILE" up -d --build

if [ "$COMPOSE_PROFILE" = "all" ] || [ "$COMPOSE_PROFILE" = "lms-profile" ]; then
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartassessment-app php artisan migrate --force
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartassessment-app php artisan db:seed --force || true
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartassessment-app php artisan storage:link || true
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartassessment-app php artisan optimize
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartprofile-api node prisma/seed.mjs || true
fi

if [ "$COMPOSE_PROFILE" = "all" ] || [ "$COMPOSE_PROFILE" = "cbt-db" ]; then
  # shellcheck disable=SC2086
  docker compose $compose_files exec -T smartexam-web npx prisma db seed || true
fi

# shellcheck disable=SC2086
docker compose $compose_files --profile "$COMPOSE_PROFILE" ps
