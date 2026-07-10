#!/usr/bin/env sh
set -eu

# ──────────────────────────────────────────────────────────────────────────────
# SmartSchool Ecosystem — Live Health Probe Utility (Linux/Ubuntu)
# Tests database connections, Redis ping, Keycloak readiness, and apps.
# ──────────────────────────────────────────────────────────────────────────────

GREEN="\033[0;32m"
RED="\033[0;31m"
YELLOW="\033[0;33m"
NC="\033[0m"

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALLER_DIR="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"

COMPOSE_FILES="-f compose.yaml"
if [ -f "$INSTALLER_DIR/compose.low-resource.yaml" ]; then
  COMPOSE_FILES="$COMPOSE_FILES -f compose.low-resource.yaml"
fi

cd "$INSTALLER_DIR"

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo " SmartSchool Ecosystem Live Health Probe"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# 1. Check PostgreSQL
printf " PostgreSQL Database  : "
if docker compose $COMPOSE_FILES exec -T postgres pg_isready -U smartschool >/dev/null 2>&1; then
  printf "${GREEN}[ONLINE / READY]${NC}\n"
else
  printf "${RED}[OFFLINE / ERROR]${NC}\n"
fi

# 2. Check Redis
printf " Redis Session Cache  : "
if docker compose $COMPOSE_FILES exec -T redis redis-cli ping 2>/dev/null | grep -q PONG; then
  printf "${GREEN}[ONLINE / READY]${NC}\n"
else
  printf "${RED}[OFFLINE / ERROR]${NC}\n"
fi

# 3. Check Keycloak
printf " Keycloak Auth Server : "
if docker compose $COMPOSE_FILES exec -T keycloak wget -qO- http://127.0.0.1:8080/health/ready 2>/dev/null | grep -q UP; then
  printf "${GREEN}[ONLINE / READY]${NC}\n"
else
  printf "${YELLOW}[STARTING / CHECKING]${NC}\n"
fi

# 4. Check SmartExam
printf " SmartExam CBT Engine : "
if docker compose $COMPOSE_FILES exec -T smartexam-web node -e "fetch('http://127.0.0.1:3000/api/ecosystem-health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))" 2>/dev/null; then
  printf "${GREEN}[ONLINE / READY]${NC}\n"
else
  printf "${YELLOW}[CHECK LOGS / UNREACHABLE]${NC}\n"
fi

# 5. Check SmartAssessment
printf " SmartAssessment LMS  : "
if docker compose $COMPOSE_FILES exec -T smartassessment-app php artisan about >/dev/null 2>&1; then
  printf "${GREEN}[ONLINE / READY]${NC}\n"
else
  printf "${YELLOW}[CHECK LOGS / UNREACHABLE]${NC}\n"
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
