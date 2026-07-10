#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
COMPOSE_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
SMARTPROFILE_ROOT="$(CDPATH= cd -- "$COMPOSE_DIR/.." && pwd)"
if [ -n "${SMARTASSESSMENT_PATH:-}" ] && [ -d "$SMARTASSESSMENT_PATH" ]; then
  SMARTASSESSMENT_ROOT="$(CDPATH= cd -- "$SMARTASSESSMENT_PATH" && pwd)"
elif [ -d "$SMARTPROFILE_ROOT/../SmartAssessment" ]; then
  SMARTASSESSMENT_ROOT="$(CDPATH= cd -- "$SMARTPROFILE_ROOT/../SmartAssessment" && pwd)"
elif [ -d "$SMARTPROFILE_ROOT/../smartassestment" ]; then
  SMARTASSESSMENT_ROOT="$(CDPATH= cd -- "$SMARTPROFILE_ROOT/../smartassestment" && pwd)"
else
  echo "SmartAssessment path not found. Set SMARTASSESSMENT_PATH. Expected one of: ../SmartAssessment, ../smartassestment." >&2
  exit 1
fi
export SMARTASSESSMENT_PATH="$SMARTASSESSMENT_ROOT"

if [ -n "${SMARTEXAM_PATH:-}" ] && [ -d "$SMARTEXAM_PATH" ]; then
  SMARTEXAM_ROOT="$(CDPATH= cd -- "$SMARTEXAM_PATH" && pwd)"
elif [ -d "$SMARTPROFILE_ROOT/../SmartExam" ]; then
  SMARTEXAM_ROOT="$(CDPATH= cd -- "$SMARTPROFILE_ROOT/../SmartExam" && pwd)"
elif [ -d "$SMARTPROFILE_ROOT/../smartexam" ]; then
  SMARTEXAM_ROOT="$(CDPATH= cd -- "$SMARTPROFILE_ROOT/../smartexam" && pwd)"
else
  echo "SmartExam path not found. Set SMARTEXAM_PATH. Expected one of: ../SmartExam, ../smartexam." >&2
  exit 1
fi
export SMARTEXAM_PATH="$SMARTEXAM_ROOT"

if [ -n "${SMARTCHAT_PATH:-}" ] && [ -d "$SMARTCHAT_PATH" ]; then
  SMARTCHAT_ROOT="$(CDPATH= cd -- "$SMARTCHAT_PATH" && pwd)"
elif [ -d "$SMARTPROFILE_ROOT/../SmartChat" ]; then
  SMARTCHAT_ROOT="$(CDPATH= cd -- "$SMARTPROFILE_ROOT/../SmartChat" && pwd)"
elif [ -d "$SMARTPROFILE_ROOT/../smartchat" ]; then
  SMARTCHAT_ROOT="$(CDPATH= cd -- "$SMARTPROFILE_ROOT/../smartchat" && pwd)"
else
  echo "SmartChat path not found. Set SMARTCHAT_PATH. Expected one of: ../SmartChat, ../smartchat." >&2
  exit 1
fi
export SMARTCHAT_PATH="$SMARTCHAT_ROOT"

copy_example() {
  src="$1"
  dst="$2"
  if [ ! -f "$dst" ]; then
    cp "$src" "$dst"
    echo "Created $dst from example. Review secrets before production."
  fi
}

copy_example "$COMPOSE_DIR/.env.school.example" "$COMPOSE_DIR/school.env"
sh "$SCRIPT_DIR/render-env.sh" "$COMPOSE_DIR/school.env"
if grep -q '^SMARTASSESSMENT_PATH=' "$COMPOSE_DIR/.env"; then
  sed -i.bak "s|^SMARTASSESSMENT_PATH=.*|SMARTASSESSMENT_PATH=$SMARTASSESSMENT_ROOT|" "$COMPOSE_DIR/.env"
else
  printf '\nSMARTASSESSMENT_PATH=%s\n' "$SMARTASSESSMENT_ROOT" >> "$COMPOSE_DIR/.env"
fi
if grep -q '^SMARTEXAM_PATH=' "$COMPOSE_DIR/.env"; then
  sed -i.bak "s|^SMARTEXAM_PATH=.*|SMARTEXAM_PATH=$SMARTEXAM_ROOT|" "$COMPOSE_DIR/.env"
else
  printf '\nSMARTEXAM_PATH=%s\n' "$SMARTEXAM_ROOT" >> "$COMPOSE_DIR/.env"
fi
if grep -q '^SMARTCHAT_PATH=' "$COMPOSE_DIR/.env"; then
  sed -i.bak "s|^SMARTCHAT_PATH=.*|SMARTCHAT_PATH=$SMARTCHAT_ROOT|" "$COMPOSE_DIR/.env"
else
  printf '\nSMARTCHAT_PATH=%s\n' "$SMARTCHAT_ROOT" >> "$COMPOSE_DIR/.env"
fi

copy_example "$SMARTCHAT_ROOT/.env.example" "$SMARTCHAT_ROOT/apps/server/.env"
copy_example "$SMARTCHAT_ROOT/.env.example" "$SMARTCHAT_ROOT/apps/web/.env.local"

cd "$COMPOSE_DIR"
docker compose up -d --build
docker compose exec -T smartassessment-app php artisan migrate --force
docker compose exec -T smartassessment-app php artisan db:seed --force || true
docker compose exec -T smartassessment-app php artisan storage:link || true
docker compose exec -T smartassessment-app php artisan optimize
docker compose exec -T smartexam-web npx prisma db seed || true
docker compose exec -T smartprofile-api node prisma/seed.mjs || true
docker compose ps
