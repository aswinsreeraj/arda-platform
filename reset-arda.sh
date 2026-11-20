#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# ARDA Full Environment Reset Script
# Located outside all git repositories.
#
# Clears all tenant, user, agent, MCP/tool, credential, review, audit, and
# reliability vector data across:
#   1. arda-postgres (arda DB) — preserves super_admin accounts,
#      platform_configs, and schema_migrations
#   2. arda-reliability-postgres (arda_reliability DB) — preserves alembic_version
#   3. arda-vault — restarts dev Vault to wipe in-memory LLM/MCP secrets
#   4. App services — restarts via ./run-arda.sh to clear in-memory state
# ==============================================================================

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_SCRIPT="$ROOT_DIR/run-arda.sh"
REL_DIR="$ROOT_DIR/arda-reliability-service"

ARDA_DB_USER="${POSTGRES_USER:-arda_user}"
ARDA_DB_NAME="${POSTGRES_DB:-arda}"
REL_DB_USER="${REL_POSTGRES_USER:-arda_user}"
REL_DB_NAME="${REL_POSTGRES_DB:-arda_reliability}"

AUTO_CONFIRM="false"
DO_RESTART="true"
SEED_DEMO="false"

# Colors
if [[ -t 1 ]]; then
  C_RESET='\033[0m'
  C_BOLD='\033[1m'
  C_GREEN='\033[0;32m'
  C_YELLOW='\033[0;33m'
  C_RED='\033[0;31m'
  C_BLUE='\033[0;34m'
else
  C_RESET='' C_BOLD='' C_GREEN='' C_YELLOW='' C_RED='' C_BLUE=''
fi

info()    { printf "${C_BLUE}[INFO]${C_RESET}  %s\n" "$*"; }
success() { printf "${C_GREEN}[OK]${C_RESET}    %s\n" "$*"; }
warn()    { printf "${C_YELLOW}[WARN]${C_RESET}  %s\n" "$*"; }
error()   { printf "${C_RED}[ERR]${C_RESET}   %s\n" "$*" >&2; }

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Clears all ARDA & Reliability Service database tables (preserving super_admin
accounts, platform_configs, and schema migrations), resets in-memory Vault
secrets, and restarts ARDA application services cleanly.

Options:
  -y, --yes         Skip confirmation prompt
  --no-restart      Do not restart application services after clearing DBs/Vault
  --seed-demo       Re-seed Reliability Service demo precedents after clearing
                    (for scripts/demonstrate_workflow.py)
  -h, --help        Show this help message
EOF
}

for arg in "$@"; do
  case "$arg" in
    -y|--yes)       AUTO_CONFIRM="true" ;;
    --no-restart)   DO_RESTART="false" ;;
    --seed-demo)    SEED_DEMO="true" ;;
    -h|--help)      usage; exit 0 ;;
    *)
      error "Unknown option: $arg"
      usage
      exit 1
      ;;
  esac
done

require_container_running() {
  local name="$1"
  local status
  status="$(docker inspect --format='{{.State.Status}}' "$name" 2>/dev/null || echo "missing")"
  if [[ "$status" != "running" ]]; then
    error "Docker container '$name' is not running (status: $status)."
    error "Start infrastructure first with: $RUN_SCRIPT start"
    exit 1
  fi
}

if [[ "$AUTO_CONFIRM" != "true" ]]; then
  printf "${C_YELLOW}${C_BOLD}WARNING:${C_RESET} This will wipe ALL tenants, non-super-admin users, agents, MCP tools,\n"
  printf "credentials, reviews, audit logs, reliability vectors, and Vault secrets.\n"
  printf "(Super admin accounts and platform_configs will be preserved.)\n\n"
  read -r -p "Proceed with reset? [y/N] " reply
  if [[ ! "$reply" =~ ^[Yy]$ ]]; then
    info "Aborted."
    exit 0
  fi
fi

require_container_running "arda-postgres"
require_container_running "arda-reliability-postgres"
require_container_running "arda-vault"

info "Clearing ARDA PostgreSQL database ($ARDA_DB_NAME) while preserving super_admin accounts..."
docker exec arda-postgres psql -U "$ARDA_DB_USER" -d "$ARDA_DB_NAME" -v ON_ERROR_STOP=1 -c "
BEGIN;
ALTER TABLE agent_versions DISABLE TRIGGER trg_agent_versions_immutability;
TRUNCATE TABLE
  agent_versions,
  agents,
  audit_events,
  credentials,
  email_verifications,
  invitations,
  outbox_events,
  platform_audit_logs,
  review_cases,
  tenant_memberships,
  tenants,
  tool_definitions,
  tool_invocations
CASCADE;
DELETE FROM app_users WHERE is_super_admin = false;
ALTER TABLE agent_versions ENABLE TRIGGER trg_agent_versions_immutability;
COMMIT;
" >/dev/null
success "ARDA PostgreSQL cleared."

info "Clearing Reliability Service PostgreSQL database ($REL_DB_NAME)..."
docker exec arda-reliability-postgres psql -U "$REL_DB_USER" -d "$REL_DB_NAME" -v ON_ERROR_STOP=1 -c "
TRUNCATE TABLE human_feedback_events, reference_examples RESTART IDENTITY CASCADE;
" >/dev/null
success "Reliability Service PostgreSQL cleared."

if [[ "$SEED_DEMO" == "true" ]]; then
  if [[ -x "$REL_DIR/.venv/bin/python" && -f "$REL_DIR/scripts/ingest_seed_examples.py" ]]; then
    info "Re-seeding Reliability Service demo precedents..."
    (cd "$REL_DIR" && .venv/bin/python scripts/ingest_seed_examples.py)
    success "Demo precedents re-seeded."
  else
    warn "Could not find Reliability Service venv or ingest_seed_examples.py; skipping demo seed."
  fi
fi

info "Restarting arda-vault to clear in-memory LLM & MCP secrets..."
docker restart arda-vault >/dev/null
success "Vault reset."

if [[ "$DO_RESTART" == "true" ]]; then
  if [[ -x "$RUN_SCRIPT" ]]; then
    info "Restarting ARDA application services via $(basename "$RUN_SCRIPT")..."
    "$RUN_SCRIPT" restart
  else
    warn "run-arda.sh not found at $RUN_SCRIPT; skipping service restart."
  fi
fi

echo ""
printf "${C_BOLD}Verification Summary:${C_RESET}\n"
docker exec arda-postgres psql -U "$ARDA_DB_USER" -d "$ARDA_DB_NAME" \
  -c "SELECT email, display_name, is_super_admin FROM app_users ORDER BY email;" \
  -c "SELECT
        (SELECT count(*) FROM tenants)          AS tenants,
        (SELECT count(*) FROM agents)           AS agents,
        (SELECT count(*) FROM credentials)      AS creds,
        (SELECT count(*) FROM tool_definitions) AS tools,
        (SELECT count(*) FROM review_cases)     AS reviews,
        (SELECT count(*) FROM audit_events)     AS audits,
        (SELECT count(*) FROM platform_configs) AS platform_configs;"

docker exec arda-reliability-postgres psql -U "$REL_DB_USER" -d "$REL_DB_NAME" \
  -c "SELECT
        (SELECT count(*) FROM reference_examples)    AS ref_examples,
        (SELECT count(*) FROM human_feedback_events) AS fb_events;"

printf "${C_GREEN}${C_BOLD}Reset complete.${C_RESET} Tip: Sign out or clear browser localStorage before logging in fresh.\n"
