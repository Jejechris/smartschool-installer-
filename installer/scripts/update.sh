#!/usr/bin/env sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
SMARTPROFILE_ROOT="$(CDPATH= cd -- "$INSTALLER_DIR/.." && pwd)"

BRANCH="${BRANCH:-main}"
REMOTE="${REMOTE:-origin}"
LOW_RESOURCE="${LOW_RESOURCE:-1}"
SKIP_BACKUP="${SKIP_BACKUP:-0}"
ALLOW_DIRTY="${ALLOW_DIRTY:-0}"
DRY_RUN="${DRY_RUN:-0}"
YES="${YES:-0}"
NO_CACHE="${NO_CACHE:-0}"
TARGET_APP="${TARGET_APP:-all}"

log() {
  printf '\n[SmartSchool Update] %s\n' "$1"
}

die() {
  echo "ERROR: $1" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || die "$1 is required."
}

is_selected() {
  [ "$TARGET_APP" = "all" ] || [ "$TARGET_APP" = "$1" ]
}

validate_target() {
  case "$TARGET_APP" in
    all|smartprofile|smartassessment|smartexam) ;;
    *) die "TARGET_APP must be one of: all, smartprofile, smartassessment, smartexam." ;;
  esac
}

load_env() {
  [ -f "$INSTALLER_DIR/.env" ] || return
  SMARTASSESSMENT_PATH="${SMARTASSESSMENT_PATH:-$(grep '^SMARTASSESSMENT_PATH=' "$INSTALLER_DIR/.env" | tail -n 1 | cut -d= -f2- || true)}"
  SMARTEXAM_PATH="${SMARTEXAM_PATH:-$(grep '^SMARTEXAM_PATH=' "$INSTALLER_DIR/.env" | tail -n 1 | cut -d= -f2- || true)}"
  SMARTASSESSMENT_PATH="$(printf '%s' "$SMARTASSESSMENT_PATH" | sed 's/^"//;s/"$//')"
  SMARTEXAM_PATH="$(printf '%s' "$SMARTEXAM_PATH" | sed 's/^"//;s/"$//')"
}

resolve_repo() {
  label="$1"
  env_path="$2"
  fallback_a="$3"
  fallback_b="$4"
  if [ -n "$env_path" ] && [ -d "$env_path/.git" ]; then
    CDPATH= cd -- "$env_path" && pwd
    return
  fi
  if [ -d "$SMARTPROFILE_ROOT/../$fallback_a/.git" ]; then
    CDPATH= cd -- "$SMARTPROFILE_ROOT/../$fallback_a" && pwd
    return
  fi
  if [ -d "$SMARTPROFILE_ROOT/../$fallback_b/.git" ]; then
    CDPATH= cd -- "$SMARTPROFILE_ROOT/../$fallback_b" && pwd
    return
  fi
  die "$label repository not found. Set its path in installer/.env."
}

repo_head() {
  git_repo "$1" rev-parse --short HEAD
}

key_for_repo() {
  repo="$1"
  label=""
  case "$repo" in
    "$SMARTPROFILE_ROOT") label="smartprofile" ;;
    "$SMARTASSESSMENT_ROOT") label="smartassessment" ;;
    "$SMARTEXAM_ROOT") label="smartexam" ;;
  esac
  [ -n "$label" ] || return
  for dir in "$INSTALLER_DIR/../../.ssh" "$SMARTPROFILE_ROOT/../.ssh" "/srv/.ssh" "/opt/smartschool/.ssh"; do
    if [ -f "$dir/${label}_deploy_key" ]; then
      printf '%s' "$dir/${label}_deploy_key"
      return
    fi
  done
}

git_repo() {
  repo="$1"
  shift
  key_path="$(key_for_repo "$repo" || true)"
  if [ -n "$key_path" ]; then
    GIT_SSH_COMMAND="ssh -i $key_path -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new" git -C "$repo" "$@"
  else
    git -C "$repo" "$@"
  fi
}

assert_clean() {
  repo="$1"
  if [ "$ALLOW_DIRTY" = "1" ]; then
    return
  fi
  dirty="$(git_repo "$repo" status --porcelain)"
  [ -z "$dirty" ] || die "Local changes found in $repo. Commit/stash first, or rerun with ALLOW_DIRTY=1 after manual review."
}

fetch_repo() {
  repo="$1"
  git_repo "$repo" fetch "$REMOTE" "$BRANCH"
}

diff_summary() {
  label="$1"
  repo="$2"
  current="$(git_repo "$repo" rev-parse HEAD)"
  target="$(git_repo "$repo" rev-parse "$REMOTE/$BRANCH")"
  if [ "$current" = "$target" ]; then
    echo "$label: already up to date ($(repo_head "$repo"))"
    return
  fi

  echo "$label: $(repo_head "$repo") -> $(git_repo "$repo" rev-parse --short "$REMOTE/$BRANCH")"
  git_repo "$repo" diff --name-status "$current..$target" | sed 's/^/  /'
}

classify_changes() {
  repo="$1"
  current="$(git_repo "$repo" rev-parse HEAD)"
  target="$(git_repo "$repo" rev-parse "$REMOTE/$BRANCH")"
  git_repo "$repo" diff --name-only "$current..$target" | awk '
    /(^|\/)(\.env|\.env\.example|\.env\.production\.example)$/ { env=1 }
    /(Dockerfile|compose\.|docker-compose|deploy\/docker|deploy\/nginx)/ { docker=1 }
    /(package-lock\.json|package\.json|composer\.lock|composer\.json|pnpm-lock|yarn\.lock)/ { deps=1 }
    /(prisma\/migrations|database\/migrations)/ { migrations=1 }
    END {
      if (env) print "env"
      if (docker) print "docker"
      if (deps) print "deps"
      if (migrations) print "migrations"
    }
  '
}

pull_repo() {
  repo="$1"
  git_repo "$repo" checkout "$BRANCH"
  git_repo "$repo" pull --ff-only "$REMOTE" "$BRANCH"
}

confirm() {
  if [ "$YES" = "1" ]; then
    return
  fi
  printf '\nProceed with backup, pull, rebuild, migrations, and healthcheck? [y/N] '
  read -r answer || answer=""
  case "$answer" in
    y|Y|yes|YES) ;;
    *) die "Update cancelled." ;;
  esac
}

compose_files() {
  if [ "$LOW_RESOURCE" = "1" ]; then
    printf '%s\n' "-f compose.yaml -f compose.low-resource.yaml"
  else
    printf '%s\n' "-f compose.yaml"
  fi
}

compose_run() {
  files="$(compose_files)"
  if docker compose version >/dev/null 2>&1; then
    # shellcheck disable=SC2086
    docker compose $files "$@"
    return
  fi
  if command -v docker-compose >/dev/null 2>&1; then
    # shellcheck disable=SC2086
    docker-compose $files "$@"
    return
  fi
  die "Docker Compose is required."
}

require_command git
require_command docker
validate_target
load_env

SMARTASSESSMENT_ROOT="$(resolve_repo SmartAssessment "${SMARTASSESSMENT_PATH:-}" SmartAssessment smartassestment)"
SMARTEXAM_ROOT="$(resolve_repo SmartExam "${SMARTEXAM_PATH:-}" SmartExam smartexam)"

log "Checking local repositories"
is_selected smartprofile && assert_clean "$SMARTPROFILE_ROOT"
is_selected smartassessment && assert_clean "$SMARTASSESSMENT_ROOT"
is_selected smartexam && assert_clean "$SMARTEXAM_ROOT"

log "Fetching remote branch $REMOTE/$BRANCH for target $TARGET_APP"
is_selected smartprofile && fetch_repo "$SMARTPROFILE_ROOT"
is_selected smartassessment && fetch_repo "$SMARTASSESSMENT_ROOT"
is_selected smartexam && fetch_repo "$SMARTEXAM_ROOT"

log "Diff preview"
is_selected smartprofile && diff_summary SmartProfile "$SMARTPROFILE_ROOT"
is_selected smartassessment && diff_summary SmartAssessment "$SMARTASSESSMENT_ROOT"
is_selected smartexam && diff_summary SmartExam "$SMARTEXAM_ROOT"

risk="$(mktemp)"
is_selected smartprofile && classify_changes "$SMARTPROFILE_ROOT" >> "$risk"
is_selected smartassessment && classify_changes "$SMARTASSESSMENT_ROOT" >> "$risk"
is_selected smartexam && classify_changes "$SMARTEXAM_ROOT" >> "$risk"
if [ -s "$risk" ]; then
  log "Risk signals"
  sort -u "$risk" | sed 's/^/  - /'
else
  log "Risk signals: code-only update"
fi
rm -f "$risk"

if [ "$DRY_RUN" = "1" ]; then
  log "Dry run complete. No files changed."
  exit 0
fi

confirm

if [ "$SKIP_BACKUP" != "1" ]; then
  log "Creating pre-update backup"
  sh "$SCRIPT_DIR/backup.sh" "pre-update"
else
  log "Backup skipped by SKIP_BACKUP=1"
fi

before_file="$INSTALLER_DIR/update-before-$(date +%Y%m%d-%H%M%S).refs"
{
  echo "SmartProfile $(git_repo "$SMARTPROFILE_ROOT" rev-parse HEAD)"
  echo "SmartAssessment $(git_repo "$SMARTASSESSMENT_ROOT" rev-parse HEAD)"
  echo "SmartExam $(git_repo "$SMARTEXAM_ROOT" rev-parse HEAD)"
} > "$before_file"

log "Applying fast-forward pulls"
is_selected smartprofile && pull_repo "$SMARTPROFILE_ROOT"
is_selected smartassessment && pull_repo "$SMARTASSESSMENT_ROOT"
is_selected smartexam && pull_repo "$SMARTEXAM_ROOT"

if [ -f "$INSTALLER_DIR/school.env" ]; then
  log "Re-rendering generated env files from compact school.env"
  sh "$SCRIPT_DIR/render-env.sh" "$INSTALLER_DIR/school.env"
fi

cd "$INSTALLER_DIR"
log "Validating compose config"
compose_run config --quiet

log "Rebuilding and restarting services"
if [ "$NO_CACHE" = "1" ]; then
  compose_run build --no-cache
  compose_run up -d
else
  compose_run up -d --build
fi

log "Running migrations and application caches"
compose_run exec -T smartassessment-app php artisan migrate --force
compose_run exec -T smartassessment-app php artisan storage:link || true
compose_run exec -T smartassessment-app php artisan optimize

if [ -x "$SCRIPT_DIR/health.sh" ]; then
  sh "$SCRIPT_DIR/health.sh" || true
else
  compose_run ps
fi

cat <<EOF

Update complete.
Previous refs: $before_file

Rollback guide:
1. Restore DB dumps from backups/pre-update-* if needed.
2. Checkout the refs listed in $before_file.
3. Run docker compose again from $INSTALLER_DIR.

EOF
