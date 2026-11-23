#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Services managed:
#   Infra (Docker):
#     - arda-postgres (5432), arda-vault (8200), arda-temporal (7233),
#       arda-temporal-ui (8233)
#     - arda-reliability-postgres (5433), arda-reliability-redpanda (19092/8082)
#   Applications:
#     - mcp-server   (8085)  - Simulated Transaction MCP Server
#     - registry     (8080 / gRPC 50051) - Agent Registry Service
#     - reliability  (gRPC 50053 + Redpanda consumer) - Reliability Service
#     - worker       (Temporal task queue: arda-v1-task-queue) - Temporal Worker
#     - gateway      (8000)  - API Gateway + Embedded Review Service
#     - frontend     (5174)  - Vite React UI
# ==============================================================================

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARDA_DIR="$ROOT_DIR/arda"
REL_DIR="$ROOT_DIR/arda-reliability-service"
UI_DIR="$ROOT_DIR/arda-frontend"

ARDA_COMPOSE="$ARDA_DIR/deployments/local/docker-compose.yml"
REL_COMPOSE="$REL_DIR/docker-compose.yml"

RUNTIME_DIR="$ROOT_DIR/.arda-runtime"
PID_DIR="$RUNTIME_DIR/pids"
LOG_DIR="$RUNTIME_DIR/logs"

# Ports (override via environment if needed)
MCP_PORT="${MCP_PORT:-8085}"
REGISTRY_HTTP_PORT="${REGISTRY_HTTP_PORT:-8089}"
REGISTRY_GRPC_PORT="${REGISTRY_GRPC_PORT:-50051}"
RELIABILITY_GRPC_PORT="${RELIABILITY_GRPC_PORT:-50053}"
GATEWAY_PORT="${GATEWAY_PORT:-8000}"
FRONTEND_PORT="${FRONTEND_PORT:-5174}"

# Colors
if [[ -t 1 ]]; then
  C_RESET='\033[0m'
  C_BOLD='\033[1m'
  C_GREEN='\033[0;32m'
  C_YELLOW='\033[0;33m'
  C_RED='\033[0;31m'
  C_BLUE='\033[0;34m'
  C_CYAN='\033[0;36m'
  C_DIM='\033[2m'
else
  C_RESET='' C_BOLD='' C_GREEN='' C_YELLOW='' C_RED='' C_BLUE='' C_CYAN='' C_DIM=''
fi

info()    { printf "${C_BLUE}[INFO]${C_RESET}  %s\n" "$*"; }
success() { printf "${C_GREEN}[OK]${C_RESET}    %s\n" "$*"; }
warn()    { printf "${C_YELLOW}[WARN]${C_RESET}  %s\n" "$*"; }
error()   { printf "${C_RED}[ERR]${C_RESET}   %s\n" "$*" >&2; }

ensure_dirs() {
  mkdir -p "$PID_DIR" "$LOG_DIR"
}

check_prereqs() {
  local missing=()
  for cmd in docker go node npm; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  if [[ ${#missing[@]} -gt 0 ]]; then
    error "Missing required tool(s): ${missing[*]}"
    exit 1
  fi
  if ! docker info >/dev/null 2>&1; then
    error "Docker daemon is not running or not accessible."
    exit 1
  fi
  if [[ ! -x "$REL_DIR/.venv/bin/python" ]]; then
    error "Reliability service virtualenv not found at $REL_DIR/.venv/bin/python"
    error "Run: cd \"$REL_DIR\" && uv sync (or create .venv and install dependencies)"
    exit 1
  fi
}

port_open() {
  local port="$1"
  (echo >/dev/tcp/127.0.0.1/"$port") >/dev/null 2>&1
}

wait_for_port() {
  local name="$1"
  local port="$2"
  local timeout="${3:-45}"
  local elapsed=0

  while ! port_open "$port"; do
    if (( elapsed >= timeout )); then
      error "Timed out waiting for $name on port $port after ${timeout}s."
      return 1
    fi
    sleep 1
    elapsed=$((elapsed + 1))
  done
  return 0
}

wait_for_container_healthy() {
  local container="$1"
  local timeout="${2:-90}"
  local elapsed=0

  while true; do
    local status
    status="$(docker inspect --format='{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$container" 2>/dev/null || echo "missing")"
    if [[ "$status" == "healthy" || "$status" == "running" ]]; then
      # If the container has a healthcheck, wait specifically for "healthy"
      local has_health
      has_health="$(docker inspect --format='{{if .State.Health}}yes{{else}}no{{end}}' "$container" 2>/dev/null || echo "no")"
      if [[ "$has_health" == "no" || "$status" == "healthy" ]]; then
        success "Container $container is $status"
        return 0
      fi
    fi
    if (( elapsed >= timeout )); then
      error "Container $container did not become healthy within ${timeout}s (status: $status)"
      return 1
    fi
    sleep 2
    elapsed=$((elapsed + 2))
  done
}

pid_alive() {
  local pid_file="$1"
  if [[ -f "$pid_file" ]]; then
    local pid
    pid="$(cat "$pid_file" 2>/dev/null || true)"
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      return 0
    fi
  fi
  return 1
}

# ------------------------------------------------------------------------------
# Docker Infrastructure
# ------------------------------------------------------------------------------
start_infra() {
  info "Starting ARDA Docker infrastructure (Postgres, Vault, Temporal, Temporal UI)..."
  docker compose -f "$ARDA_COMPOSE" up -d

  info "Starting Reliability Service Docker infrastructure (pgvector Postgres, Redpanda)..."
  docker compose -f "$REL_COMPOSE" up -d

  info "Waiting for Docker services to become healthy..."
  wait_for_container_healthy "arda-postgres" 60
  wait_for_container_healthy "arda-vault" 60
  wait_for_container_healthy "arda-temporal" 120
  wait_for_container_healthy "arda-temporal-ui" 60
  wait_for_container_healthy "arda-reliability-postgres" 60
  wait_for_container_healthy "arda-reliability-redpanda" 90
  wait_for_container_healthy "arda-prometheus" 60
  wait_for_container_healthy "arda-loki" 60
  wait_for_container_healthy "arda-tempo" 60
  wait_for_container_healthy "arda-grafana" 60
}

stop_infra() {
  info "Stopping Reliability Service Docker infrastructure..."
  docker compose -f "$REL_COMPOSE" down
  info "Stopping ARDA Docker infrastructure..."
  docker compose -f "$ARDA_COMPOSE" down
  success "All Docker infrastructure stopped (volumes preserved)."
}

run_migrations() {
  info "Running ARDA PostgreSQL migrations..."
  docker compose -f "$ARDA_COMPOSE" --profile tools run --rm migrate up || warn "ARDA migrations reported no change or warning."

  info "Running Reliability Service Alembic migrations..."
  (cd "$REL_DIR" && .venv/bin/alembic upgrade head)
  success "Database migrations completed."
}

# ------------------------------------------------------------------------------
# Build Binaries & Frontend Dependencies
# ------------------------------------------------------------------------------
build_go_binaries() {
  local force_build="${1:-false}"
  mkdir -p "$ARDA_DIR/bin"

  local targets=(
    "mcp-server:./cmd/mcp-server"
    "registry:./cmd/registry"
    "worker:./cmd/worker"
    "gateway:./cmd/gateway"
  )

  for entry in "${targets[@]}"; do
    local bin="${entry%%:*}"
    local pkg="${entry#*:}"
    if [[ "$force_build" == "true" || ! -x "$ARDA_DIR/bin/$bin" ]]; then
      info "Building $bin ($pkg)..."
      (cd "$ARDA_DIR" && go build -o "./bin/$bin" "$pkg")
      success "Built arda/bin/$bin"
    fi
  done
}

ensure_frontend_deps() {
  if [[ ! -d "$UI_DIR/node_modules" ]]; then
    info "Installing frontend dependencies in arda-frontend..."
    (cd "$UI_DIR" && npm install)
    success "Frontend dependencies installed."
  fi
}

# ------------------------------------------------------------------------------
# Start Individual App Services
# ------------------------------------------------------------------------------
start_service() {
  local name="$1"
  local port="$2"   # pass "0" if service does not bind a TCP port (e.g. worker)
  local workdir="$3"
  local cmd="$4"

  local pid_file="$PID_DIR/$name.pid"
  local log_file="$LOG_DIR/$name.log"

  if pid_alive "$pid_file"; then
    warn "$name is already running (PID $(cat "$pid_file"))."
    return 0
  fi

  if [[ "$port" != "0" ]] && port_open "$port"; then
    warn "$name port $port is already in use by an existing process — skipping launch."
    return 0
  fi

  info "Starting $name..."
  (
    cd "$workdir"
    setsid bash -c "$cmd" >>"$log_file" 2>&1 &
    echo $! > "$pid_file"
  )

  local pid
  pid="$(cat "$pid_file")"

  if [[ "$port" != "0" ]]; then
    if wait_for_port "$name" "$port" 60; then
      success "$name started (PID $pid, port $port)"
    else
      error "$name failed to listen on port $port. Last 25 log lines:"
      tail -n 25 "$log_file" >&2 || true
      return 1
    fi
  else
    sleep 2
    if kill -0 "$pid" 2>/dev/null; then
      success "$name started (PID $pid)"
    else
      error "$name exited immediately. Last 25 log lines:"
      tail -n 25 "$log_file" >&2 || true
      return 1
    fi
  fi
}

start_all() {
  local force_build="false"
  local do_migrate="false"

  for arg in "$@"; do
    case "$arg" in
      --build)   force_build="true" ;;
      --migrate) do_migrate="true" ;;
      *)
        error "Unknown option for start: $arg"
        exit 1
        ;;
    esac
  done

  ensure_dirs
  check_prereqs

  [[ -f "$ARDA_DIR/.env" ]] || warn "Missing $ARDA_DIR/.env (services will use defaults; copy from .env.example if needed)"
  [[ -f "$REL_DIR/.env" ]]  || warn "Missing $REL_DIR/.env (reliability service will use defaults)"

  start_infra

  if [[ "$do_migrate" == "true" ]]; then
    run_migrations
  fi

  build_go_binaries "$force_build"
  ensure_frontend_deps

  export OTEL_EXPORTER_OTLP_ENDPOINT="${OTEL_EXPORTER_OTLP_ENDPOINT:-http://127.0.0.1:4318}"

  # 1. MCP Server
  start_service "mcp-server" "$MCP_PORT" "$ARDA_DIR" \
    "MCP_PORT=$MCP_PORT exec ./bin/mcp-server"

  # 2. Agent Registry (HTTP 8089 + gRPC 50051)
  start_service "registry" "$REGISTRY_GRPC_PORT" "$ARDA_DIR" \
    "PORT=$REGISTRY_HTTP_PORT GRPC_PORT=$REGISTRY_GRPC_PORT exec ./bin/registry"

  # 3. Reliability Service (gRPC 50053 + Redpanda Feedback Consumer)
  start_service "reliability" "$RELIABILITY_GRPC_PORT" "$REL_DIR" \
    "GRPC_PORT=$RELIABILITY_GRPC_PORT exec .venv/bin/python -m arda_reliability_service"

  # 4. Temporal Worker
  if pgrep -f "(^|/)bin/worker(\$| )" >/dev/null 2>&1 && ! pid_alive "$PID_DIR/worker.pid"; then
    warn "worker is already running outside this script — skipping launch."
  else
    start_service "worker" "0" "$ARDA_DIR" \
      "RELIABILITY_SERVICE_ADDR=127.0.0.1:$RELIABILITY_GRPC_PORT exec ./bin/worker"
  fi

  # 5. API Gateway (HTTP 8000)
  start_service "gateway" "$GATEWAY_PORT" "$ARDA_DIR" \
    "PORT=$GATEWAY_PORT RELIABILITY_SERVICE_ADDR=127.0.0.1:$RELIABILITY_GRPC_PORT exec ./bin/gateway"

  # 6. Frontend Vite Dev Server (HTTP 5174)
  start_service "frontend" "$FRONTEND_PORT" "$UI_DIR" \
    "exec npx vite --host 0.0.0.0 --port $FRONTEND_PORT"

  echo ""
  printf "${C_BOLD}${C_GREEN}ARDA stack is up and running!${C_RESET}\n"
  echo "----------------------------------------------------------------------"
  printf "  %-24s %s\n" "Frontend UI:"          "http://localhost:$FRONTEND_PORT"
  printf "  %-24s %s\n" "API Gateway:"          "http://127.0.0.1:$GATEWAY_PORT"
  printf "  %-24s %s\n" "Agent Registry:"       "http://127.0.0.1:$REGISTRY_HTTP_PORT (gRPC :$REGISTRY_GRPC_PORT)"
  printf "  %-24s %s\n" "Reliability Service:"  "gRPC 127.0.0.1:$RELIABILITY_GRPC_PORT (Redpanda consumer active)"
  printf "  %-24s %s\n" "MCP Server:"           "http://127.0.0.1:$MCP_PORT"
  printf "  %-24s %s\n" "Temporal UI:"          "http://127.0.0.1:8233"
  printf "  %-24s %s\n" "Vault UI:"             "http://127.0.0.1:8200"
  printf "  %-24s %s\n" "Grafana UI:"           "http://127.0.0.1:3001 (admin/admin)"
  printf "  %-24s %s\n" "Prometheus:"           "http://127.0.0.1:9090"
  printf "  %-24s %s\n" "Loki API:"             "http://127.0.0.1:3100"
  printf "  %-24s %s\n" "Tempo UI/API:"         "http://127.0.0.1:3200"
  printf "  %-24s %s\n" "Logs Directory:"       "$LOG_DIR"
  echo "----------------------------------------------------------------------"
  printf "${C_DIM}Tip: ./run-arda.sh status | ./run-arda.sh logs [service] | ./run-arda.sh stop${C_RESET}\n"
}

# ------------------------------------------------------------------------------
# Stop Services
# ------------------------------------------------------------------------------
stop_service() {
  local name="$1"
  local pattern="$2"
  local pid_file="$PID_DIR/$name.pid"

  if [[ -f "$pid_file" ]]; then
    local pid
    pid="$(cat "$pid_file" 2>/dev/null || true)"
    if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
      info "Stopping $name (PID $pid)..."
      kill "$pid" 2>/dev/null || true
      for _ in $(seq 1 10); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.5
      done
      if kill -0 "$pid" 2>/dev/null; then
        kill -9 "$pid" 2>/dev/null || true
      fi
      success "Stopped $name"
    fi
    rm -f "$pid_file"
  elif [[ -n "$pattern" ]] && pgrep -f "$pattern" >/dev/null 2>&1; then
    info "Stopping external $name process matching '$pattern'..."
    pkill -f "$pattern" 2>/dev/null || true
    success "Stopped $name"
  fi
}

stop_all() {
  local stop_docker="false"
  for arg in "$@"; do
    case "$arg" in
      --docker) stop_docker="true" ;;
      *)
        error "Unknown option for stop: $arg"
        exit 1
        ;;
    esac
  done

  ensure_dirs
  stop_service "frontend"    "vite.*--port $FRONTEND_PORT"
  stop_service "gateway"     "(^|/)bin/gateway(\$| )"
  stop_service "worker"      "(^|/)bin/worker(\$| )"
  stop_service "reliability" "arda_reliability_service"
  stop_service "registry"    "(^|/)bin/registry(\$| )"
  stop_service "mcp-server"  "(^|/)bin/mcp-server(\$| )"

  if [[ "$stop_docker" == "true" ]]; then
    stop_infra
  else
    info "Docker containers left running (pass --docker to stop them too)."
  fi
}

# ------------------------------------------------------------------------------
# Status & Logs
# ------------------------------------------------------------------------------
print_service_status() {
  local name="$1"
  local port="$2"
  local pattern="$3"
  local pid_file="$PID_DIR/$name.pid"

  local state="${C_RED}STOPPED${C_RESET}"
  local detail="-"

  if pid_alive "$pid_file"; then
    local pid
    pid="$(cat "$pid_file")"
    state="${C_GREEN}RUNNING${C_RESET}"
    detail="PID $pid (managed)"
  elif [[ "$port" != "0" ]] && port_open "$port"; then
    state="${C_GREEN}RUNNING${C_RESET}"
    detail="port :$port open (external)"
  elif [[ -n "$pattern" ]] && pgrep -f "$pattern" >/dev/null 2>&1; then
    local ext_pid
    ext_pid="$(pgrep -f "$pattern" | head -n 1)"
    state="${C_GREEN}RUNNING${C_RESET}"
    detail="PID $ext_pid (external)"
  fi

  local port_label="n/a"
  [[ "$port" != "0" ]] && port_label=":$port"
  printf "  %-14s %-8s %b   %s\n" "$name" "$port_label" "$state" "$detail"
}

show_status() {
  printf "${C_BOLD}Docker Infrastructure:${C_RESET}\n"
  local containers=(
    "arda-postgres"
    "arda-vault"
    "arda-temporal"
    "arda-temporal-ui"
    "arda-reliability-postgres"
    "arda-reliability-redpanda"
  )
  for c in "${containers[@]}"; do
    local st
    st="$(docker inspect --format='{{.State.Status}}{{if .State.Health}} ({{.State.Health.Status}}){{end}}' "$c" 2>/dev/null || echo "not found")"
    if [[ "$st" == running* ]]; then
      printf "  %-28s ${C_GREEN}%s${C_RESET}\n" "$c" "$st"
    else
      printf "  %-28s ${C_RED}%s${C_RESET}\n" "$c" "$st"
    fi
  done

  echo ""
  printf "${C_BOLD}Application Services:${C_RESET}\n"
  print_service_status "mcp-server"  "$MCP_PORT"              "(^|/)bin/mcp-server(\$| )"
  print_service_status "registry"    "$REGISTRY_GRPC_PORT"    "(^|/)bin/registry(\$| )"
  print_service_status "reliability" "$RELIABILITY_GRPC_PORT" "arda_reliability_service"
  print_service_status "worker"      "0"                      "(^|/)bin/worker(\$| )"
  print_service_status "gateway"     "$GATEWAY_PORT"          "(^|/)bin/gateway(\$| )"
  print_service_status "frontend"    "$FRONTEND_PORT"         "vite.*--port $FRONTEND_PORT"
}

show_logs() {
  ensure_dirs
  local svc="${1:-all}"
  if [[ "$svc" == "all" ]]; then
    shopt -s nullglob
    local files=("$LOG_DIR"/*.log)
    shopt -u nullglob
    if [[ ${#files[@]} -eq 0 ]]; then
      warn "No log files found in $LOG_DIR yet."
      exit 0
    fi
    tail -n 40 -f "${files[@]}"
  else
    local log_file="$LOG_DIR/$svc.log"
    if [[ ! -f "$log_file" ]]; then
      error "Log file not found: $log_file"
      info "Available services: mcp-server, registry, reliability, worker, gateway, frontend"
      exit 1
    fi
    tail -n 80 -f "$log_file"
  fi
}

usage() {
  cat <<EOF
Usage: $(basename "$0") <command> [options]

Commands:
  start [--build] [--migrate]   Start Docker infra + all ARDA services (default)
  stop [--docker]               Stop all ARDA app services (and Docker infra with --docker)
  restart [--build] [--migrate] Stop app services and start everything fresh
  status                        Show status of all Docker containers and app services
  logs [service]                Tail logs (mcp-server|registry|reliability|worker|gateway|frontend|all)
  migrate                       Run PostgreSQL and Reliability Service migrations
  help                          Show this help message

Examples:
  ./run-arda.sh                       # Start the entire stack
  ./run-arda.sh start --build         # Rebuild Go binaries and start everything
  ./run-arda.sh start --migrate       # Run DB migrations and start everything
  ./run-arda.sh status                # Check health of all containers & services
  ./run-arda.sh logs worker           # Follow Temporal worker logs
  ./run-arda.sh stop --docker         # Stop all apps and Docker containers
EOF
}

# ------------------------------------------------------------------------------
# Main Entrypoint
# ------------------------------------------------------------------------------
cmd="${1:-start}"
shift || true

case "$cmd" in
  start)
    start_all "$@"
    ;;
  stop)
    stop_all "$@"
    ;;
  restart)
    stop_all
    start_all "$@"
    ;;
  status)
    show_status
    ;;
  logs)
    show_logs "${1:-all}"
    ;;
  migrate)
    check_prereqs
    start_infra
    run_migrations
    ;;
  help|-h|--help)
    usage
    ;;
  *)
    error "Unknown command: $cmd"
    usage
    exit 1
    ;;
esac
