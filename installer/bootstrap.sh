#!/usr/bin/env sh
set -eu

INSTALL_ROOT="${INSTALL_ROOT:-/opt/smartschool}"
BRANCH="${BRANCH:-main}"
SMARTPROFILE_REPO="${SMARTPROFILE_REPO:-https://github.com/Jejechris/SmartProfile.git}"
SMARTASSESSMENT_REPO="${SMARTASSESSMENT_REPO:-https://github.com/Jejechris/smartassestment.git}"
SMARTEXAM_REPO="${SMARTEXAM_REPO:-https://github.com/Jejechris/smartexam.git}"
SMARTCHAT_REPO="${SMARTCHAT_REPO:-https://github.com/Jejechris/smartchat.git}"
ENVIRONMENT="${ENVIRONMENT:-production}"
ENABLE_TLS="${ENABLE_TLS:-1}"
LOW_RESOURCE="${LOW_RESOURCE:-1}"
NO_INSTALL="${NO_INSTALL:-0}"
ALLOW_INSECURE_PLACEHOLDERS="${ALLOW_INSECURE_PLACEHOLDERS:-0}"

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "$1 is required. Install it first, then rerun this bootstrap." >&2
    exit 1
  fi
}

clone_or_update() {
  repo="$1"
  path="$2"
  branch="$3"
  if [ -d "$path/.git" ]; then
    echo "Updating $path"
    git -C "$path" fetch origin "$branch"
    git -C "$path" checkout "$branch"
    git -C "$path" pull --ff-only origin "$branch"
    return
  fi
  echo "Cloning $repo -> $path"
  git clone --branch "$branch" --single-branch "$repo" "$path"
}

copy_example() {
  src="$1"
  dst="$2"
  if [ ! -f "$dst" ]; then
    cp "$src" "$dst"
    echo "Created $dst"
  fi
}

set_env_value() {
  path="$1"
  key="$2"
  value="$3"
  if grep -q "^${key}=" "$path"; then
    sed -i.bak "s|^${key}=.*|${key}=${value}|" "$path"
  else
    printf '\n%s=%s\n' "$key" "$value" >> "$path"
  fi
}

require_command git
require_command docker

mkdir -p "$INSTALL_ROOT"
root="$(CDPATH= cd -- "$INSTALL_ROOT" && pwd)"
profile_path="$root/SmartProfile"
assessment_path="$root/smartassestment"
exam_path="$root/smartexam"
chat_path="$root/SmartChat"

clone_or_update "$SMARTPROFILE_REPO" "$profile_path" "$BRANCH"
clone_or_update "$SMARTASSESSMENT_REPO" "$assessment_path" "$BRANCH"
clone_or_update "$SMARTEXAM_REPO" "$exam_path" "$BRANCH"
clone_or_update "$SMARTCHAT_REPO" "$chat_path" "$BRANCH"

installer_dir="$profile_path/installer"
installer_env="$installer_dir/.env"
copy_example "$installer_dir/.env.example" "$installer_env"
copy_example "$profile_path/.env.production.example" "$profile_path/.env.production"
copy_example "$assessment_path/.env.production.example" "$assessment_path/.env.production"
copy_example "$exam_path/.env.production.example" "$exam_path/.env.production"
copy_example "$chat_path/.env.example" "$chat_path/apps/server/.env"
copy_example "$chat_path/.env.example" "$chat_path/apps/web/.env.local"

set_env_value "$installer_env" "SMARTASSESSMENT_PATH" "$assessment_path"
set_env_value "$installer_env" "SMARTEXAM_PATH" "$exam_path"
set_env_value "$installer_env" "SMARTCHAT_PATH" "$chat_path"

echo
echo "Bootstrap complete."
echo "Installer env: $installer_env"
echo "Edit installer/.env secrets and hostnames before production install."

if [ "$NO_INSTALL" = "1" ]; then
  echo "NoInstall selected. Next command:"
  echo "  cd \"$installer_dir\""
  echo "  ./scripts/install.sh"
  exit 0
fi

cd "$installer_dir"
if [ "$ENVIRONMENT" = "production" ] && [ "$ENABLE_TLS" != "1" ]; then
  echo "Production bootstrap expects TLS. Set ENABLE_TLS=0 only for local development and run scripts manually." >&2
  exit 1
fi

if [ "$ALLOW_INSECURE_PLACEHOLDERS" != "1" ]; then
  if grep -R -Eiq "change_me|replace_with|re_replace_me" .env "$profile_path/.env.production" "$assessment_path/.env.production" "$exam_path/.env.production"; then
    echo "Placeholder secrets still exist. Edit installer/.env first, or rerun with ALLOW_INSECURE_PLACEHOLDERS=1 for staging." >&2
    exit 1
  fi
fi

compose_files="-f compose.yaml"
if [ "$LOW_RESOURCE" = "1" ]; then
  compose_files="$compose_files -f compose.low-resource.yaml"
fi

docker compose $compose_files up -d --build
docker compose $compose_files exec -T smartassessment-app php artisan migrate --force
docker compose $compose_files exec -T smartassessment-app php artisan storage:link
docker compose $compose_files exec -T smartassessment-app php artisan optimize
docker compose $compose_files ps
