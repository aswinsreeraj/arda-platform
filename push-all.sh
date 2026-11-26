#!/usr/bin/env bash
# ==============================================================================
# ARDA Platform — Multi-Repository Simultaneous Push Script
# Pushes commits across all submodules (arda, arda-reliability-service, arda-frontend)
# and then updates the root superproject (arda-platform).
# ==============================================================================

set -euo pipefail

# ANSI Color Codes
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BRANCH="${1:-main}"

echo -e "${BLUE}======================================================================${NC}"
echo -e "${BLUE}  ARDA Platform: Multi-Repository Simultaneous Push (${BRANCH})${NC}"
echo -e "${BLUE}======================================================================${NC}"

# Temporary log files for concurrent pushes
TMP_DIR="$(mktemp -d /tmp/arda-push-XXXXXX)"
trap 'rm -rf "${TMP_DIR}"' EXIT

# Function to push a single repository
push_repo() {
    local name="$1"
    local path="$2"
    local log_file="${TMP_DIR}/${name}.log"

    echo -e "${YELLOW}[START]${NC} Pushing ${name} on branch '${BRANCH}'..."
    if (cd "${path}" && git push origin "${BRANCH}") > "${log_file}" 2>&1; then
        echo -e "${GREEN}[DONE]${NC}  Successfully pushed ${name}!"
        return 0
    else
        echo -e "${RED}[FAIL]${NC}  Failed to push ${name}. Log output:"
        cat "${log_file}"
        return 1
    fi
}

echo -e "\n${YELLOW}Step 1: Pushing all 3 submodule repositories simultaneously...${NC}"

# Launch submodule pushes in parallel
push_repo "arda" "${ROOT_DIR}/arda" &
PID_ARDA=$!

push_repo "arda-reliability-service" "${ROOT_DIR}/arda-reliability-service" &
PID_RELIABILITY=$!

push_repo "arda-frontend" "${ROOT_DIR}/arda-frontend" &
PID_FRONTEND=$!

# Wait for all 3 submodules to finish and capture exit codes
FAILURES=0
wait ${PID_ARDA} || FAILURES=$((FAILURES + 1))
wait ${PID_RELIABILITY} || FAILURES=$((FAILURES + 1))
wait ${PID_FRONTEND} || FAILURES=$((FAILURES + 1))

if [ ${FAILURES} -gt 0 ]; then
    echo -e "\n${RED}Error: One or more submodules failed to push. Halting before root push.${NC}"
    exit 1
fi

echo -e "\n${GREEN}Step 2: Submodules pushed successfully. Pushing root arda-platform repository...${NC}"
if push_repo "arda-platform (root)" "${ROOT_DIR}"; then
    echo -e "\n${GREEN}======================================================================${NC}"
    echo -e "${GREEN}  All ARDA repositories were successfully pushed to remote!${NC}"
    echo -e "${GREEN}======================================================================${NC}"
else
    echo -e "\n${RED}Error: Failed to push root superproject.${NC}"
    exit 1
fi
