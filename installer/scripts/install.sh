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

cd "$COMPOSE_DIR"
docker compose up -d --build
docker compose exec -T smartassessment-app php artisan migrate --force
docker compose exec -T smartassessment-app php artisan storage:link
docker compose exec -T smartassessment-app php artisan optimize
docker compose ps
