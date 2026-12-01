#!/usr/bin/env bash
# ==============================================================================
# start-bmi-app.sh — Linux runner & ngrok publisher for BMI Health Tracker
#
# Linux counterpart to Start-BmiApp.ps1 (Module 1: AI Native DevOps).
# Idempotent: safe to run repeatedly; validates prerequisites and only performs
# work that is missing.
#
# Usage:
#   ./start-bmi-app.sh                          # Start DB, backend (:3000) & frontend (:5173)
#   ./start-bmi-app.sh --expose                 # Also publish frontend via ngrok HTTPS tunnel
#   ./start-bmi-app.sh --authtoken <TOKEN> -e   # Save ngrok authtoken & start public tunnel
#   ./start-bmi-app.sh --status                 # Show live status of all tiers + ngrok URL
#   ./start-bmi-app.sh --stop                   # Stop ngrok, frontend, and backend
#   ./start-bmi-app.sh --stop --stop-database   # Also stop PostgreSQL container (keeps data)
#   ./start-bmi-app.sh --stop --remove-data     # Stop everything & delete DB container + volume
# ==============================================================================

set -Eeuo pipefail

# -------------------------------------------------------------------- constants
readonly CONTAINER_NAME="bmi-db"
readonly VOLUME_NAME="bmi-db-data"
readonly DB_USER="bmi_user"
readonly DB_NAME="bmi_health"
readonly POSTGRES_IMAGE="postgres:15"
readonly BACKEND_PORT=3000    # fixed: Vite proxy in vite.config.js targets :3000
readonly FRONTEND_PORT=5173   # fixed: vite.config.js and ngrok tunnel target :5173

# ------------------------------------------------------------------- CLI params
MODE="start"
EXPOSE=0
QUICK_TUNNEL=0
RESET_DATABASE=0
STOP_DATABASE=0
REMOVE_DATA=0
ASSUME_YES=0
INSTALL_NGROK_ONLY=0
SEED_DEMO=0
DB_PORT_ARG=""
DB_PORT=5432
PASSWORD_ARG=""
NGROK_TOKEN_ARG=""
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

STARTED_THIS_RUN=()
COMPLETED=0

# --------------------------------------------------------------- output helpers
if [[ -t 1 ]]; then
  C_CYAN=$'\033[1;36m'
  C_GREEN=$'\033[1;32m'
  C_GRAY=$'\033[0;37m'
  C_YELLOW=$'\033[1;33m'
  C_RED=$'\033[1;31m'
  C_WHITE=$'\033[1;37m'
  C_RESET=$'\033[0m'
else
  C_CYAN="" C_GREEN="" C_GRAY="" C_YELLOW="" C_RED="" C_WHITE="" C_RESET=""
fi

write_step() { printf "\n%s==> %s%s\n" "$C_CYAN" "$1" "$C_RESET"; }
write_ok()   { printf "    %s[OK]%s   %s\n" "$C_GREEN" "$C_RESET" "$1"; }
write_info() { printf "    %s[..]%s   %s\n" "$C_GRAY" "$C_RESET" "$1"; }
write_warn() { printf "    %s[WARN]%s %s\n" "$C_YELLOW" "$C_RESET" "$1"; }
write_fail() { printf "    %s[FAIL]%s %s\n" "$C_RED" "$C_RESET" "$1" >&2; }

die() {
  printf "\n%s[ERROR] %s%s\n" "$C_RED" "$1" "$C_RESET" >&2
  exit 1
}

usage() {
  cat <<'EOF'
BMI Health Tracker — Linux Runner & ngrok Tunnel Manager

Usage:
  ./start-bmi-app.sh [options]

Start Options:
  -e, --expose                Publish frontend (:5173) via ngrok (or Quick Tunnel fallback)
      --quick-tunnel          Publish frontend (:5173) instantly via Cloudflare HTTPS Quick Tunnel
  -p, --password <PASSWORD>   PostgreSQL password for 'bmi_user' (8-128 ASCII chars, no spaces)
      --db-port <PORT>        Host port for PostgreSQL (default: auto-reuse or 5432, fallback 5433+)
      --authtoken <TOKEN>     Register ngrok authtoken (ngrok config add-authtoken)
      --install-ngrok         Install ngrok v3 to ~/.local/bin/ngrok if missing
      --reset-database        Delete existing 'bmi-db' container and 'bmi-db-data' volume first
      --seed-demo             Insert a sample BMI measurement if table is empty
      --project-root <DIR>    Folder containing 'app/' (defaults to script directory)

Lifecycle Options:
      --status                Show current status of database, backend, frontend, and ngrok
      --stop                  Stop tracked ngrok, frontend, and backend processes
      --stop-database         With --stop: also stop 'bmi-db' Docker container (keeps data)
      --remove-data           With --stop: also delete 'bmi-db' container and 'bmi-db-data' volume
  -y, --yes                   Skip confirmation prompts for destructive database flags
  -h, --help                  Show this help message

Examples:
  ./start-bmi-app.sh --password 'StrongPassword123'
  ./start-bmi-app.sh --expose
  ./start-bmi-app.sh --status
  ./start-bmi-app.sh --stop --stop-database
EOF
}

# --------------------------------------------------------------- argument parse
while [[ $# -gt 0 ]]; do
  case "$1" in
    -e|--expose)
      EXPOSE=1
      shift
      ;;
    --quick-tunnel)
      QUICK_TUNNEL=1
      shift
      ;;
    -p|--password)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      PASSWORD_ARG="$2"
      shift 2
      ;;
    --db-port)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      DB_PORT_ARG="$2"
      shift 2
      ;;
    --authtoken)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      NGROK_TOKEN_ARG="$2"
      shift 2
      ;;
    --install-ngrok)
      INSTALL_NGROK_ONLY=1
      shift
      ;;
    --reset-database)
      RESET_DATABASE=1
      shift
      ;;
    --seed-demo)
      SEED_DEMO=1
      shift
      ;;
    --project-root)
      [[ $# -ge 2 ]] || die "Missing value for $1"
      PROJECT_ROOT="$2"
      shift 2
      ;;
    --status)
      MODE="status"
      shift
      ;;
    --stop)
      MODE="stop"
      shift
      ;;
    --stop-database)
      STOP_DATABASE=1
      shift
      ;;
    --remove-data)
      REMOVE_DATA=1
      shift
      ;;
    -y|--yes)
      ASSUME_YES=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      die "Unknown option: $1 (run ./start-bmi-app.sh --help)"
      ;;
  esac
done

# Ensure ~/.local/bin is in PATH so user-space ngrok is always found
if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
  export PATH="$HOME/.local/bin:$PATH"
fi

# -------------------------------------------------------------- cleanup on exit
kill_process_group() {
  local pid="$1"
  [[ -n "$pid" && "$pid" =~ ^[0-9]+$ ]] || return 0
  if kill -0 "$pid" 2>/dev/null; then
    kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
    local i
    for i in 1 2 3 4 5 6; do
      kill -0 "$pid" 2>/dev/null || break
      sleep 0.5
    done
    if kill -0 "$pid" 2>/dev/null; then
      kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
    fi
  fi
}

cleanup_on_exit() {
  unset PGPASSWORD POSTGRES_PASSWORD 2>/dev/null || true
  if [[ "$COMPLETED" -eq 0 && "${#STARTED_THIS_RUN[@]}" -gt 0 ]]; then
    local pid
    for pid in "${STARTED_THIS_RUN[@]}"; do
      kill_process_group "$pid"
    done
    write_warn "Stopped processes started during this incomplete run."
    prune_dead_state || true
  fi
}
trap cleanup_on_exit EXIT

# --------------------------------------------------------------- generic checks
confirm_action() {
  local prompt_msg="$1"
  if [[ "$ASSUME_YES" -eq 1 ]]; then
    return 0
  fi
  if [[ ! -t 0 ]]; then
    die "$prompt_msg — pass --yes to confirm in non-interactive mode."
  fi
  local reply=""
  read -r -p "    [CONFIRM] $prompt_msg [y/N]: " reply
  [[ "$reply" =~ ^[Yy]([Ee][Ss])?$ ]] || die "Operation cancelled."
}

version_ge() {
  # Returns 0 if $1 >= $2 (semver major.minor.patch)
  [[ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n1)" == "$2" ]]
}

extract_semver() {
  grep -Eo '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n1 || true
}

install_ngrok_binary() {
  if command -v ngrok >/dev/null 2>&1; then
    local ver
    ver="$("$(command -v ngrok)" version 2>/dev/null | extract_semver)"
    write_ok "ngrok ${ver:-installed} already available at $(command -v ngrok)"
    return 0
  fi

  write_step "Installing ngrok v3 to $HOME/.local/bin/ngrok"
  local arch url
  arch="$(uname -m)"
  case "$arch" in
    x86_64|amd64)  url="https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-amd64.tgz" ;;
    aarch64|arm64) url="https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-arm64.tgz" ;;
    *) die "Unsupported CPU architecture '$arch' for automatic ngrok install." ;;
  esac

  mkdir -p "$HOME/.local/bin"
  curl -fsSL "$url" | tar -xz -C "$HOME/.local/bin" ngrok \
    || die "Failed to download/extract ngrok from $url"
  chmod 0755 "$HOME/.local/bin/ngrok"
  write_ok "Installed $("$HOME/.local/bin/ngrok" version)"
}

configure_ngrok_token() {
  local token="$1"
  [[ -n "$token" ]] || die "Empty ngrok authtoken supplied."
  ngrok config add-authtoken "$token" >/dev/null
  if [[ -f "$HOME/.config/ngrok/ngrok.yml" ]]; then
    chmod 0600 "$HOME/.config/ngrok/ngrok.yml" || true
  fi
  write_ok "Saved ngrok authtoken to ~/.config/ngrok/ngrok.yml (0600)"
}

# ------------------------------------------------------- layout & state helpers
validate_project_layout() {
  [[ -d "$PROJECT_ROOT" ]] || die "Project root '$PROJECT_ROOT' does not exist."
  ROOT="$(cd "$PROJECT_ROOT" && pwd)"
  BACKEND_DIR="$ROOT/app/backend"
  FRONTEND_DIR="$ROOT/app/frontend"
  MIGRATION_SQL="$ROOT/app/database/migrations/001_create_measurements.sql"
  ENV_FILE="$BACKEND_DIR/.env"
  RUN_DIR="$ROOT/.run"
  STATE_FILE="$RUN_DIR/state.json"
  PUBLIC_URL_FILE="$RUN_DIR/public_url.txt"

  local req missing=()
  for req in \
    "$BACKEND_DIR/package.json" \
    "$BACKEND_DIR/src/server.js" \
    "$FRONTEND_DIR/package.json" \
    "$FRONTEND_DIR/vite.config.js" \
    "$MIGRATION_SQL"; do
    [[ -f "$req" ]] || missing+=("$req")
  done
  if [[ "${#missing[@]}" -gt 0 ]]; then
    die "Project root '$ROOT' is missing required files: ${missing[*]}"
  fi
}

get_proc_start_ticks() {
  local pid="$1"
  [[ -r "/proc/$pid/stat" ]] || return 1
  local stat_line after_comm
  stat_line="$(cat "/proc/$pid/stat" 2>/dev/null)" || return 1
  after_comm="${stat_line##*) }"
  awk '{print $20}' <<<"$after_comm"
}

read_state_entry() {
  local name="$1"
  [[ -f "$STATE_FILE" ]] || return 1
  node -e '
    const fs = require("fs");
    try {
      const s = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
      const e = s[process.argv[2]];
      if (e && e.pid) console.log(`${e.pid} ${e.startTicks || ""}`);
    } catch {}
  ' "$STATE_FILE" "$name"
}

write_state_entry() {
  local name="$1" pid="$2" ticks="$3"
  mkdir -p "$RUN_DIR"
  node -e '
    const fs = require("fs");
    const [file, name, pid, startTicks] = process.argv.slice(1);
    let s = {};
    try { s = JSON.parse(fs.readFileSync(file, "utf8")); } catch {}
    s[name] = { pid: Number(pid), startTicks: String(startTicks) };
    fs.writeFileSync(file, JSON.stringify(s, null, 2) + "\n", { mode: 0o600 });
  ' "$STATE_FILE" "$name" "$pid" "$ticks"
}

remove_state_entry() {
  local name="$1"
  [[ -f "$STATE_FILE" ]] || return 0
  node -e '
    const fs = require("fs");
    const [file, name] = process.argv.slice(1);
    try {
      const s = JSON.parse(fs.readFileSync(file, "utf8"));
      delete s[name];
      fs.writeFileSync(file, JSON.stringify(s, null, 2) + "\n", { mode: 0o600 });
    } catch {}
  ' "$STATE_FILE" "$name"
}

is_tracked_alive() {
  local name="$1" entry pid saved_ticks actual_ticks
  entry="$(read_state_entry "$name" || true)"
  [[ -n "$entry" ]] || return 1
  read -r pid saved_ticks <<<"$entry"
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null || return 1
  actual_ticks="$(get_proc_start_ticks "$pid" || true)"
  [[ -n "$actual_ticks" && "$actual_ticks" == "$saved_ticks" ]]
}

tracked_pid() {
  local name="$1" entry pid _ticks
  entry="$(read_state_entry "$name" || true)"
  [[ -n "$entry" ]] || return 1
  read -r pid _ticks <<<"$entry"
  printf '%s' "$pid"
}

prune_dead_state() {
  [[ -f "$STATE_FILE" ]] || return 0
  local svc
  for svc in backend frontend ngrok quicktunnel; do
    if ! is_tracked_alive "$svc"; then
      remove_state_entry "$svc"
    fi
  done
}

stop_tracked() {
  local name="$1" pid
  if is_tracked_alive "$name"; then
    pid="$(tracked_pid "$name")"
    kill_process_group "$pid"
    write_ok "Stopped $name (PID $pid)"
  fi
  remove_state_entry "$name"
  if [[ "$name" == "ngrok" || "$name" == "quicktunnel" ]]; then
    rm -f "$PUBLIC_URL_FILE"
  fi
}

HAS_SYSTEMD_USER_SCOPE=""
can_use_systemd_scope() {
  if [[ -z "$HAS_SYSTEMD_USER_SCOPE" ]]; then
    if command -v systemd-run >/dev/null 2>&1 && systemd-run --user --scope --quiet true >/dev/null 2>&1; then
      HAS_SYSTEMD_USER_SCOPE="yes"
    else
      HAS_SYSTEMD_USER_SCOPE="no"
    fi
  fi
  [[ "$HAS_SYSTEMD_USER_SCOPE" == "yes" ]]
}

start_managed() {
  local name="$1" workdir="$2"
  shift 2
  mkdir -p "$RUN_DIR"
  local out_log="$RUN_DIR/$name.out.log"
  local err_log="$RUN_DIR/$name.err.log"
  rm -f "$out_log" "$err_log"

  local pid ticks
  if can_use_systemd_scope; then
    (
      cd "$workdir"
      exec systemd-run --user --scope --quiet setsid "$@" >"$out_log" 2>"$err_log" </dev/null
    ) &
  else
    (
      cd "$workdir"
      exec setsid "$@" >"$out_log" 2>"$err_log" </dev/null
    ) &
  fi
  pid=$!
  disown "$pid" 2>/dev/null || true

  ticks="$(get_proc_start_ticks "$pid" || echo "")"
  STARTED_THIS_RUN+=("$pid")
  write_state_entry "$name" "$pid" "$ticks"
  MANAGED_PID="$pid"
  MANAGED_OUT="$out_log"
  MANAGED_ERR="$err_log"
}

log_tail() {
  local f
  for f in "$@"; do
    if [[ -s "$f" ]]; then
      printf -- "--- %s ---\n" "$(basename "$f")"
      tail -n 15 "$f"
    fi
  done
}

# ----------------------------------------------------------- port & HTTP probes
is_port_listening() {
  local port="$1"
  ss -H -tln "sport = :$port" 2>/dev/null | grep -q .
}

describe_port_owner() {
  local port="$1" line proc_info docker_owner
  line="$(ss -H -tlnp "sport = :$port" 2>/dev/null | head -n1 || true)"
  if [[ -z "$line" ]]; then
    return 1
  fi
  proc_info="$(grep -Eo 'users:\(\("[^"]+",pid=[0-9]+' <<<"$line" | head -n1 || true)"
  if [[ -n "$proc_info" ]]; then
    local pname pid
    pname="$(sed -E 's/users:\(\("([^"]+)",pid=([0-9]+)/\1/' <<<"$proc_info")"
    pid="$(sed -E 's/users:\(\("([^"]+)",pid=([0-9]+)/\2/' <<<"$proc_info")"
    printf "'%s' (PID %s)" "$pname" "$pid"
    return 0
  fi
  docker_owner="$(docker ps --format '{{.Names}}\t{{.Ports}}' 2>/dev/null | awk -F'\t' -v p=":$port->" '$2 ~ p {print $1; exit}' || true)"
  if [[ -n "$docker_owner" ]]; then
    printf "Docker container '%s'" "$docker_owner"
    return 0
  fi
  printf "an active listener on port %s" "$port"
}

http_probe() {
  # Prints "<status_code>\n<body>" or returns 1 if unreachable
  local url="$1" timeout="${2:-3}"
  curl -sS -m "$timeout" -w $'\n%{http_code}' "$url" 2>/dev/null || return 1
}

http_status_ok() {
  local url="$1" pattern="${2:-}" timeout="${3:-3}" resp code body
  resp="$(http_probe "$url" "$timeout")" || return 1
  code="${resp##*$'\n'}"
  body="${resp%$'\n'*}"
  [[ "$code" == "200" ]] || return 1
  if [[ -n "$pattern" ]]; then
    grep -Eq "$pattern" <<<"$body" || return 1
  fi
  return 0
}

wait_until() {
  local timeout_sec="$1" interval_sec="$2" cond_fn="$3" abort_fn="${4:-}"
  local deadline=$((SECONDS + timeout_sec))
  while (( SECONDS < deadline )); do
    if "$cond_fn"; then
      return 0
    fi
    if [[ -n "$abort_fn" ]] && "$abort_fn"; then
      return 1
    fi
    sleep "$interval_sec"
  done
  return 1
}

# --------------------------------------------------------------- prerequisites
validate_prerequisites() {
  write_step "Validating prerequisites (Linux)"
  [[ "$(uname -s)" == "Linux" ]] || die "start-bmi-app.sh targets Linux (detected: $(uname -s))."
  write_ok "Linux ($(uname -sr), $(uname -m))"

  local failures=()

  # Docker CLI
  if ! command -v docker >/dev/null 2>&1; then
    failures+=("Docker not found. Install Docker Engine (https://docs.docker.com/engine/install/).")
    write_fail "Docker not found"
  else
    local dver
    dver="$(docker --version 2>/dev/null | extract_semver)"
    if [[ -n "$dver" ]] && version_ge "$dver" "20.10.0"; then
      write_ok "Docker $dver"
    else
      failures+=("Docker ${dver:-unknown} is older than 20.10.0.")
    fi
  fi

  # Node.js
  if ! command -v node >/dev/null 2>&1; then
    failures+=("Node.js not found. Install Node.js 18+ LTS.")
    write_fail "Node.js not found"
  else
    local nver
    nver="$(node --version 2>/dev/null | extract_semver)"
    if [[ -n "$nver" ]] && version_ge "$nver" "18.0.0"; then
      write_ok "Node.js $nver"
    else
      failures+=("Node.js ${nver:-unknown} is older than 18.0.0.")
    fi
  fi

  # npm
  if ! command -v npm >/dev/null 2>&1; then
    failures+=("npm not found.")
    write_fail "npm not found"
  else
    local npmver
    npmver="$(npm --version 2>/dev/null | extract_semver)"
    if [[ -n "$npmver" ]] && version_ge "$npmver" "7.0.0"; then
      write_ok "npm $npmver"
    else
      failures+=("npm ${npmver:-unknown} is older than 7.0.0.")
    fi
  fi

  # Git (advisory)
  if command -v git >/dev/null 2>&1; then
    write_ok "Git $(git --version 2>/dev/null | extract_semver)"
  else
    write_warn "Git not found (optional for running locally)."
  fi

  # curl & ss
  command -v curl >/dev/null 2>&1 || failures+=("curl not found (sudo apt install curl).")
  command -v ss >/dev/null 2>&1   || failures+=("ss not found (sudo apt install iproute2).")

  # ngrok (auto-install to ~/.local/bin if --expose or token passed)
  if [[ "$EXPOSE" -eq 1 || -n "$NGROK_TOKEN_ARG" ]]; then
    if ! command -v ngrok >/dev/null 2>&1; then
      install_ngrok_binary
    fi
    local ngver
    ngver="$(ngrok version 2>/dev/null | extract_semver)"
    if [[ -n "$ngver" ]] && version_ge "$ngver" "3.0.0"; then
      write_ok "ngrok $ngver ($(command -v ngrok))"
    else
      failures+=("ngrok ${ngver:-unknown} is missing or older than 3.0.0.")
    fi
  elif command -v ngrok >/dev/null 2>&1; then
    write_ok "ngrok $(ngrok version 2>/dev/null | extract_semver)"
  fi

  if [[ "${#failures[@]}" -gt 0 ]]; then
    die "$(printf 'Prerequisites check failed:\n  - %s' "${failures[@]}")"
  fi
}

# ---------------------------------------------------------- Docker & DB helpers
get_container_status() {
  docker inspect -f '{{.State.Status}}' "$CONTAINER_NAME" 2>/dev/null || true
}

get_container_host_port() {
  docker inspect -f '{{with index .HostConfig.PortBindings "5432/tcp"}}{{(index . 0).HostPort}}{{end}}' "$CONTAINER_NAME" 2>/dev/null || true
}

get_container_ip() {
  docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$CONTAINER_NAME" 2>/dev/null || true
}

get_env_db_info() {
  # Prints "<port>\t<decoded_password>" from app/backend/.env if present
  [[ -f "$ENV_FILE" ]] || return 0
  node -e '
    const fs = require("fs");
    const [file, expectedUser] = process.argv.slice(1);
    const lines = fs.readFileSync(file, "utf8").split(/\r?\n/);
    for (const line of lines) {
      const m = line.match(/^\s*DATABASE_URL\s*=\s*(postgres(?:ql)?:\/\/.+?)\s*$/);
      if (!m) continue;
      try {
        const u = new URL(m[1]);
        const user = decodeURIComponent(u.username || "");
        const pass = decodeURIComponent(u.password || "");
        const port = u.port || "5432";
        if (user === expectedUser) {
          console.log(`${port}\t${pass}`);
          process.exit(0);
        }
      } catch {}
    }
  ' "$ENV_FILE" "$DB_USER" 2>/dev/null || true
}

resolve_db_port() {
  if [[ -n "$DB_PORT_ARG" ]]; then
    [[ "$DB_PORT_ARG" =~ ^[0-9]+$ ]] && (( DB_PORT_ARG >= 1024 && DB_PORT_ARG <= 65535 )) \
      || die "Invalid --db-port '$DB_PORT_ARG' (must be 1024..65535)."
    DB_PORT="$DB_PORT_ARG"
    return 0
  fi

  local c_port env_info env_port
  c_port="$(get_container_host_port)"
  if [[ -n "$c_port" ]]; then
    DB_PORT="$c_port"
    return 0
  fi

  env_info="$(get_env_db_info)"
  env_port="${env_info%%$'\t'*}"
  if [[ -n "$env_port" && "$env_port" =~ ^[0-9]+$ ]]; then
    if ! is_port_listening "$env_port"; then
      DB_PORT="$env_port"
      return 0
    fi
  fi

  # Default 5432; if occupied by another local DB/container, auto-pick 5433..5445
  if ! is_port_listening 5432; then
    DB_PORT=5432
    return 0
  fi

  local owner candidate
  owner="$(describe_port_owner 5432 || echo 'another service')"
  for candidate in {5433..5445}; do
    if ! is_port_listening "$candidate"; then
      DB_PORT="$candidate"
      write_warn "Port 5432 is in use by $owner; automatically selecting 127.0.0.1:$DB_PORT for '$CONTAINER_NAME'."
      return 0
    fi
  done
  die "Ports 5432..5445 are all in use. Pass --db-port <free_port>."
}

validate_docker_ready() {
  write_step "Validating Docker Engine"
  if ! docker info --format '{{.ServerVersion}}' >/dev/null 2>&1; then
    die "Docker daemon is not reachable. Ensure Docker is running ('systemctl status docker') and user '$USER' is in the 'docker' group."
  fi
  write_ok "Docker daemon is running"

  if docker image inspect "$POSTGRES_IMAGE" >/dev/null 2>&1; then
    write_ok "Image $POSTGRES_IMAGE is available locally"
  else
    write_info "Pulling image $POSTGRES_IMAGE..."
    docker pull "$POSTGRES_IMAGE" >/dev/null || die "Could not pull '$POSTGRES_IMAGE'."
    write_ok "Image $POSTGRES_IMAGE pulled"
  fi
}

validate_ports_available() {
  write_step "Checking ports"
  resolve_db_port

  # Backend :3000
  if ! is_port_listening "$BACKEND_PORT"; then
    write_ok "Port $BACKEND_PORT (backend) is free"
  elif is_tracked_alive "backend"; then
    write_ok "Port $BACKEND_PORT (backend) is held by the backend started earlier"
  elif http_status_ok "http://127.0.0.1:$BACKEND_PORT/health" '"status"[[:space:]]*:[[:space:]]*"ok"'; then
    write_warn "Port $BACKEND_PORT already serves a healthy BMI backend; it will be reused."
  else
    die "Port $BACKEND_PORT (backend) is in use by $(describe_port_owner "$BACKEND_PORT"). Stop it and run again."
  fi

  # Frontend :5173
  if ! is_port_listening "$FRONTEND_PORT"; then
    write_ok "Port $FRONTEND_PORT (frontend) is free"
  elif is_tracked_alive "frontend"; then
    write_ok "Port $FRONTEND_PORT (frontend) is held by the frontend started earlier"
  elif http_status_ok "http://127.0.0.1:$FRONTEND_PORT/" 'id="root"'; then
    write_warn "Port $FRONTEND_PORT already serves the BMI frontend; it will be reused."
  else
    die "Port $FRONTEND_PORT (frontend) is in use by $(describe_port_owner "$FRONTEND_PORT"). Stop it and run again."
  fi

  # Database :DB_PORT
  local c_port
  c_port="$(get_container_host_port)"
  if ! is_port_listening "$DB_PORT"; then
    write_ok "Port $DB_PORT (database) is free"
  elif [[ "$c_port" == "$DB_PORT" ]]; then
    write_ok "Port $DB_PORT (database) is held by existing container '$CONTAINER_NAME'"
  else
    die "Port $DB_PORT (database) is in use by $(describe_port_owner "$DB_PORT"). Pass --db-port <other_port>."
  fi
}

validate_password_format() {
  local pw="$1"
  local len="${#pw}"
  if (( len < 8 || len > 128 )); then
    printf "must be 8 to 128 characters long"
    return 1
  fi
  if ! LC_ALL=C bash -c '[[ "$1" =~ ^[!-~]+$ ]]' _ "$pw"; then
    printf "may only contain printable ASCII characters with no spaces"
    return 1
  fi
  return 0
}

resolve_db_password() {
  write_step "Resolving database password"
  local plain="" source="" env_info env_pw
  if [[ -n "$PASSWORD_ARG" ]]; then
    plain="$PASSWORD_ARG"
    source="--password flag"
  elif [[ -n "${BMI_DB_PASSWORD:-}" ]]; then
    plain="$BMI_DB_PASSWORD"
    source="BMI_DB_PASSWORD environment variable"
  else
    env_info="$(get_env_db_info)"
    env_pw="${env_info#*$'\t'}"
    if [[ -n "$env_info" && -n "$env_pw" && "$env_pw" != "strongpassword" ]]; then
      plain="$env_pw"
      source="existing app/backend/.env"
    fi
  fi

  if [[ -z "$plain" ]]; then
    if [[ -t 0 ]]; then
      read -r -s -p "    Choose database password (8+ ASCII chars, no spaces): " plain
      echo ""
      source="interactive prompt"
    else
      die "No database password configured yet. Pass --password '<8+_chars>' or set BMI_DB_PASSWORD."
    fi
  fi

  local reason=""
  if ! reason="$(validate_password_format "$plain")"; then
    die "Invalid database password ($source): $reason."
  fi
  write_ok "Database password accepted (source: $source)"
  PLAIN_DB_PASSWORD="$plain"
}

invoke_psql() {
  local host="$1" pw="$2" sql="${3:-}" sql_file="${4:-}"
  if [[ -n "$sql_file" ]]; then
    PGPASSWORD="$pw" docker exec -i -e PGPASSWORD "$CONTAINER_NAME" \
      psql -h "$host" -U "$DB_USER" -d "$DB_NAME" -w -v ON_ERROR_STOP=1 -tA <"$sql_file"
  else
    PGPASSWORD="$pw" docker exec -e PGPASSWORD "$CONTAINER_NAME" \
      psql -h "$host" -U "$DB_USER" -d "$DB_NAME" -w -v ON_ERROR_STOP=1 -tA -c "$sql"
  fi
}

check_existing_db_login() {
  [[ "$RESET_DATABASE" -eq 0 ]] || return 0
  local status ip out
  status="$(get_container_status)"
  [[ "$status" == "running" ]] || return 0
  ip="$(get_container_ip)"
  [[ -n "$ip" ]] || return 0
  if out="$(invoke_psql "$ip" "$PLAIN_DB_PASSWORD" "SELECT 1" "" 2>&1)"; then
    write_ok "Password matches running '$CONTAINER_NAME' database"
  elif grep -qi "password authentication failed" <<<"$out"; then
    die "Volume '$VOLUME_NAME' was initialized with a different password for '$DB_USER'. Supply the original password or pass --reset-database."
  fi
}

initialize_database() {
  write_step "Preparing PostgreSQL 15 in Docker"
  if [[ "$RESET_DATABASE" -eq 1 ]]; then
    confirm_action "Delete container '$CONTAINER_NAME' and volume '$VOLUME_NAME' (ALL DATA LOST)?"
    docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
    docker volume rm -f "$VOLUME_NAME" >/dev/null
    write_ok "Removed existing database container and volume"
  fi

  local status c_port
  status="$(get_container_status)"
  c_port="$(get_container_host_port)"

  if [[ -n "$status" && -n "$c_port" && "$c_port" != "$DB_PORT" ]]; then
    write_warn "Container '$CONTAINER_NAME' publishes port $c_port instead of $DB_PORT; recreating container (volume '$VOLUME_NAME' kept)."
    docker rm -f "$CONTAINER_NAME" >/dev/null
    status=""
  fi

  if [[ -z "$status" ]]; then
    write_info "Creating container '$CONTAINER_NAME' ($POSTGRES_IMAGE) on 127.0.0.1:$DB_PORT"
    POSTGRES_PASSWORD="$PLAIN_DB_PASSWORD" docker run \
      --name "$CONTAINER_NAME" \
      --restart unless-stopped \
      -e POSTGRES_PASSWORD \
      -e "POSTGRES_USER=$DB_USER" \
      -e "POSTGRES_DB=$DB_NAME" \
      -p "127.0.0.1:${DB_PORT}:5432" \
      -v "${VOLUME_NAME}:/var/lib/postgresql/data" \
      -d "$POSTGRES_IMAGE" >/dev/null
    write_ok "Container '$CONTAINER_NAME' created"
  elif [[ "$status" == "running" ]]; then
    write_ok "Container '$CONTAINER_NAME' is already running"
  elif [[ "$status" == "paused" ]]; then
    docker unpause "$CONTAINER_NAME" >/dev/null
    write_ok "Container '$CONTAINER_NAME' unpaused"
  else
    docker start "$CONTAINER_NAME" >/dev/null
    write_ok "Container '$CONTAINER_NAME' started"
  fi

  DB_CONTAINER_IP=""
  db_ready_cond() {
    DB_CONTAINER_IP="$(get_container_ip)"
    [[ -n "$DB_CONTAINER_IP" ]] && docker exec "$CONTAINER_NAME" pg_isready -h "$DB_CONTAINER_IP" -U "$DB_USER" -d "$DB_NAME" >/dev/null 2>&1
  }
  db_abort_cond() {
    local s
    s="$(get_container_status)"
    [[ -z "$s" || "$s" == "exited" || "$s" == "dead" ]]
  }

  write_info "Waiting for PostgreSQL to accept connections..."
  if ! wait_until 90 2 db_ready_cond db_abort_cond; then
    die "PostgreSQL did not become ready:$(printf '\n')$(docker logs --tail 25 "$CONTAINER_NAME" 2>&1 || true)"
  fi
  write_ok "PostgreSQL is accepting connections"

  local auth_out
  if ! auth_out="$(invoke_psql "$DB_CONTAINER_IP" "$PLAIN_DB_PASSWORD" "SELECT 1" "" 2>&1)"; then
    if grep -qi "password authentication failed" <<<"$auth_out"; then
      die "Volume '$VOLUME_NAME' was created with a different password. Use the original password or pass --reset-database."
    fi
    die "Could not authenticate to PostgreSQL: $auth_out"
  fi
  write_ok "Authenticated as '$DB_USER' on database '$DB_NAME'"

  local has_table
  has_table="$(invoke_psql "$DB_CONTAINER_IP" "$PLAIN_DB_PASSWORD" "SELECT to_regclass('public.measurements') IS NOT NULL" "" | tr -d '[:space:]')"
  if [[ "$has_table" != "t" ]]; then
    write_info "Applying migration 001_create_measurements.sql"
    invoke_psql "$DB_CONTAINER_IP" "$PLAIN_DB_PASSWORD" "" "$MIGRATION_SQL" >/dev/null
    has_table="$(invoke_psql "$DB_CONTAINER_IP" "$PLAIN_DB_PASSWORD" "SELECT to_regclass('public.measurements') IS NOT NULL" "" | tr -d '[:space:]')"
    [[ "$has_table" == "t" ]] || die "Migration ran, but table 'measurements' was not found."
    write_ok "Table 'measurements' created"
  else
    write_ok "Table 'measurements' exists"
  fi
}

update_env_file() {
  write_step "Configuring backend (.env)"
  local changed
  changed="$(PLAIN_PW="$PLAIN_DB_PASSWORD" node -e '
    const fs = require("fs");
    const [envFile, backendPort, frontendPort, dbUser, dbPort, dbName] = process.argv.slice(1);
    const encoded = encodeURIComponent(process.env.PLAIN_PW || "");
    const managed = {
      PORT: backendPort,
      NODE_ENV: "development",
      DATABASE_URL: `postgresql://${dbUser}:${encoded}@127.0.0.1:${dbPort}/${dbName}`,
      FRONTEND_URL: `http://localhost:${frontendPort}`
    };
    const seen = new Set();
    let oldText = null;
    const lines = [];
    if (fs.existsSync(envFile)) {
      oldText = fs.readFileSync(envFile, "utf8").replace(/\r\n/g, "\n");
      for (const line of oldText.split("\n")) {
        const m = line.match(/^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=/);
        if (m && Object.prototype.hasOwnProperty.call(managed, m[1])) {
          if (!seen.has(m[1])) {
            lines.push(`${m[1]}=${managed[m[1]]}`);
            seen.add(m[1]);
          }
        } else {
          lines.push(line);
        }
      }
      while (lines.length > 0 && lines[lines.length - 1] === "") lines.pop();
    }
    for (const [k, v] of Object.entries(managed)) {
      if (!seen.has(k)) lines.push(`${k}=${v}`);
    }
    const newText = lines.join("\n") + "\n";
    if (oldText !== newText) {
      fs.writeFileSync(envFile, newText, { mode: 0o600 });
      console.log("changed");
    } else {
      fs.chmodSync(envFile, 0o600);
      console.log("unchanged");
    }
  ' "$ENV_FILE" "$BACKEND_PORT" "$FRONTEND_PORT" "$DB_USER" "$DB_PORT" "$DB_NAME")"

  if [[ "$changed" == "changed" ]]; then
    write_ok "Wrote app/backend/.env (chmod 0600)"
    ENV_CHANGED=1
  else
    write_ok "app/backend/.env is already up to date"
    ENV_CHANGED=0
  fi
}

# ------------------------------------------------------------------ npm & apps
deps_are_stale() {
  local dir="$1"
  local marker="$dir/node_modules/.package-lock.json"
  local lock="$dir/package-lock.json"
  [[ -f "$marker" ]] || return 0
  [[ -f "$lock" && "$lock" -nt "$marker" ]] && return 0
  return 1
}

install_dependencies() {
  local dir="$1" label="$2"
  if ! deps_are_stale "$dir"; then
    write_ok "$label dependencies are up to date"
    return 0
  fi
  write_info "Installing $label dependencies (npm)..."
  (
    cd "$dir"
    if [[ -f package-lock.json ]]; then
      npm ci --no-audit --no-fund >/dev/null 2>&1 || npm install --no-audit --no-fund >/dev/null
    else
      npm install --no-audit --no-fund >/dev/null
    fi
  ) || die "npm install failed for $label."
  write_ok "$label dependencies installed"
}

start_backend() {
  local tracked=0 listening=0
  is_tracked_alive "backend" && tracked=1
  is_port_listening "$BACKEND_PORT" && listening=1

  if [[ "$tracked" -eq 1 && "$listening" -eq 1 && "${ENV_CHANGED:-0}" -eq 0 ]]; then
    write_ok "Backend already running (PID $(tracked_pid backend))"
    return 0
  fi
  if [[ "$tracked" -eq 1 ]]; then
    write_info "Restarting backend to pick up latest configuration..."
    stop_tracked "backend"
    sleep 1
    listening=0
    is_port_listening "$BACKEND_PORT" && listening=1
  fi
  if [[ "$listening" -eq 1 ]]; then
    if http_status_ok "http://127.0.0.1:$BACKEND_PORT/health" '"status"[[:space:]]*:[[:space:]]*"ok"'; then
      write_warn "Reusing existing BMI backend on port $BACKEND_PORT."
      return 0
    fi
    die "Port $BACKEND_PORT is occupied by $(describe_port_owner "$BACKEND_PORT")."
  fi

  write_info "Starting backend (npm run dev) on :$BACKEND_PORT..."
  start_managed "backend" "$BACKEND_DIR" \
    env -u DATABASE_URL -u PORT -u NODE_ENV -u FRONTEND_URL npm run dev

  local b_pid="$MANAGED_PID" b_out="$MANAGED_OUT" b_err="$MANAGED_ERR"
  backend_ready() { http_status_ok "http://127.0.0.1:$BACKEND_PORT/health" '"status"[[:space:]]*:[[:space:]]*"ok"'; }
  backend_dead()  { ! kill -0 "$b_pid" 2>/dev/null; }

  if ! wait_until 60 1 backend_ready backend_dead; then
    die "Backend did not become healthy on port $BACKEND_PORT.$(printf '\n')$(log_tail "$b_err" "$b_out")"
  fi
  write_ok "Backend is up: http://localhost:$BACKEND_PORT/health"
}

start_frontend() {
  local tracked=0 listening=0
  is_tracked_alive "frontend" && tracked=1
  is_port_listening "$FRONTEND_PORT" && listening=1

  if [[ "$tracked" -eq 1 && "$listening" -eq 1 ]]; then
    write_ok "Frontend already running (PID $(tracked_pid frontend))"
    return 0
  fi
  if [[ "$tracked" -eq 1 ]]; then
    stop_tracked "frontend"
    sleep 1
    listening=0
    is_port_listening "$FRONTEND_PORT" && listening=1
  fi
  if [[ "$listening" -eq 1 ]]; then
    if http_status_ok "http://127.0.0.1:$FRONTEND_PORT/" 'id="root"'; then
      write_warn "Reusing existing BMI frontend on port $FRONTEND_PORT."
      return 0
    fi
    die "Port $FRONTEND_PORT is occupied by $(describe_port_owner "$FRONTEND_PORT")."
  fi

  write_info "Starting frontend (Vite) on 127.0.0.1:$FRONTEND_PORT..."
  start_managed "frontend" "$FRONTEND_DIR" \
    npm run dev -- --host 127.0.0.1 --strictPort

  local f_pid="$MANAGED_PID" f_out="$MANAGED_OUT" f_err="$MANAGED_ERR"
  frontend_ready() { http_status_ok "http://127.0.0.1:$FRONTEND_PORT/" 'id="root"'; }
  frontend_dead()  { ! kill -0 "$f_pid" 2>/dev/null; }

  if ! wait_until 90 1 frontend_ready frontend_dead; then
    die "Frontend did not start on port $FRONTEND_PORT.$(printf '\n')$(log_tail "$f_err" "$f_out")"
  fi
  write_ok "Frontend is up: http://localhost:$FRONTEND_PORT"
}

verify_end_to_end() {
  write_step "Verifying three-tier stack end to end"
  if ! http_status_ok "http://127.0.0.1:$BACKEND_PORT/api/measurements" '"rows"' 10; then
    die "Backend -> PostgreSQL check failed (GET /api/measurements).$(printf '\n')$(log_tail "$RUN_DIR/backend.err.log" "$RUN_DIR/backend.out.log")"
  fi
  write_ok "Backend reads from PostgreSQL (GET /api/measurements)"

  if ! http_status_ok "http://127.0.0.1:$FRONTEND_PORT/api/measurements" '"rows"' 10; then
    die "Frontend -> Backend Vite proxy check failed (GET :$FRONTEND_PORT/api/measurements)."
  fi
  write_ok "Frontend Vite proxy reaches backend (/api -> :$BACKEND_PORT)"

  if [[ "$SEED_DEMO" -eq 1 ]]; then
    local count
    count="$(curl -fsS "http://127.0.0.1:$BACKEND_PORT/api/measurements" | node -e '
      let d=""; process.stdin.on("data",c=>d+=c);
      process.stdin.on("end",()=>{ try { console.log((JSON.parse(d).rows||[]).length); } catch { console.log(0); } });
    ')"
    if [[ "${count:-0}" -eq 0 ]]; then
      curl -fsS -X POST "http://127.0.0.1:$BACKEND_PORT/api/measurements" \
        -H "Content-Type: application/json" \
        -d '{"weightKg":70,"heightCm":175,"age":30,"sex":"male","activity":"moderate"}' >/dev/null
      write_ok "Inserted sample BMI verification measurement (70kg, 175cm -> BMI 22.9 Normal)"
    else
      write_ok "Database already has $count measurement(s); skipping --seed-demo insert"
    fi
  fi
}

# ----------------------------------------------------------------------- ngrok
ngrok_has_authtoken() {
  [[ -n "${NGROK_AUTHTOKEN:-}" ]] && return 0
  local cfg_out cfg_file
  cfg_out="$(ngrok config check 2>&1 || true)"
  cfg_file="$(sed -nE 's/.*configuration file at (.+)$/\1/p' <<<"$cfg_out" | head -n1)"
  if [[ -z "$cfg_file" && -f "$HOME/.config/ngrok/ngrok.yml" ]]; then
    cfg_file="$HOME/.config/ngrok/ngrok.yml"
  fi
  [[ -n "$cfg_file" && -f "$cfg_file" ]] && grep -Eq '^[[:space:]]*authtoken:[[:space:]]*[^[:space:]]+' "$cfg_file"
}

validate_ngrok_ready() {
  write_step "Validating ngrok configuration"
  if grep -q "allowedHosts" "$FRONTEND_DIR/vite.config.js"; then
    write_ok "vite.config.js allows ngrok hosts (.ngrok-free.app / .ngrok-free.dev)"
  else
    write_warn "vite.config.js has no server.allowedHosts entry; Vite may block ngrok requests."
  fi

  if [[ -n "$NGROK_TOKEN_ARG" ]]; then
    configure_ngrok_token "$NGROK_TOKEN_ARG"
    NGROK_TOKEN_ARG=""
  fi

  if ngrok_has_authtoken; then
    write_ok "ngrok authtoken is configured"
    return 0
  fi

  if [[ -t 0 ]]; then
    write_warn "No ngrok authtoken found yet."
    write_info "Copy your token from: https://dashboard.ngrok.com/get-started/your-authtoken"
    local prompt_token=""
    read -r -s -p "    Paste ngrok authtoken (input hidden): " prompt_token
    echo ""
    [[ -n "$prompt_token" ]] || die "No ngrok authtoken provided."
    configure_ngrok_token "$prompt_token"
    prompt_token=""
  else
    die "ngrok has no authtoken configured. Run once:
  ngrok config add-authtoken <YOUR_NGROK_AUTHTOKEN>
or run interactively:
  ./start-bmi-app.sh --expose"
  fi
}

get_ngrok_tunnel_url() {
  local resp body code
  resp="$(http_probe "http://127.0.0.1:4040/api/tunnels" 2)" || return 1
  code="${resp##*$'\n'}"
  body="${resp%$'\n'*}"
  [[ "$code" == "200" ]] || return 1
  node -e '
    const [raw, port] = process.argv.slice(1);
    try {
      const tunnels = JSON.parse(raw).tunnels || [];
      const re = new RegExp(`:${port}/?$`);
      const m = tunnels.find(t => t.public_url && t.public_url.startsWith("https://") && t.config && re.test(t.config.addr || ""));
      if (m) console.log(m.public_url);
    } catch {}
  ' "$body" "$FRONTEND_PORT"
}

start_ngrok_tunnel() {
  write_step "Publishing frontend (:5173) with ngrok"
  local existing
  existing="$(get_ngrok_tunnel_url || true)"
  if [[ -n "$existing" ]]; then
    mkdir -p "$RUN_DIR"
    printf '%s\n' "$existing" >"$PUBLIC_URL_FILE"
    write_ok "Tunnel already running: $existing"
    PUBLIC_URL="$existing"
    return 0
  fi

  write_info "Starting ngrok http $FRONTEND_PORT..."
  start_managed "ngrok" "$ROOT" ngrok http "$FRONTEND_PORT" --log=stdout
  local n_pid="$MANAGED_PID" n_out="$MANAGED_OUT" n_err="$MANAGED_ERR"

  PUBLIC_URL=""
  tunnel_ready() {
    PUBLIC_URL="$(get_ngrok_tunnel_url || true)"
    if [[ -z "$PUBLIC_URL" && -f "$n_out" ]]; then
      PUBLIC_URL="$(grep -Eo 'url=https://[^[:space:]]+' "$n_out" | tail -n1 | cut -d= -f2 || true)"
    fi
    [[ -n "$PUBLIC_URL" ]]
  }
  tunnel_dead() { ! kill -0 "$n_pid" 2>/dev/null; }

  if wait_until 30 1 tunnel_ready tunnel_dead; then
    printf '%s\n' "$PUBLIC_URL" >"$PUBLIC_URL_FILE"
    write_ok "Public HTTPS tunnel active: $PUBLIC_URL"
    return 0
  fi

  local logs
  logs="$(log_tail "$n_out" "$n_err")"
  if grep -Eq 'ERR_NGROK_4018|authtoken' <<<"$logs"; then
    die "ngrok authentication failed. Run: ngrok config add-authtoken <YOUR_NGROK_AUTHTOKEN>$(printf '\n')$logs"
  fi
  die "ngrok did not report a public URL.$(printf '\n')$logs"
}

install_cloudflared_binary() {
  if command -v cloudflared >/dev/null 2>&1; then
    return 0
  fi
  write_step "Installing cloudflared to $HOME/.local/bin/cloudflared"
  local arch url
  arch="$(uname -m)"
  case "$arch" in
    x86_64|amd64)  url="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64" ;;
    aarch64|arm64) url="https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-arm64" ;;
    *) die "Unsupported CPU architecture '$arch' for automatic cloudflared install." ;;
  esac
  mkdir -p "$HOME/.local/bin"
  curl -fsSL "$url" -o "$HOME/.local/bin/cloudflared" || die "Failed to download cloudflared."
  chmod 0755 "$HOME/.local/bin/cloudflared"
  write_ok "Installed $("$HOME/.local/bin/cloudflared" --version 2>/dev/null | head -n1)"
}

get_quick_tunnel_url() {
  if is_tracked_alive "quicktunnel" && [[ -f "$PUBLIC_URL_FILE" ]]; then
    local saved
    saved="$(head -n1 "$PUBLIC_URL_FILE" 2>/dev/null | tr -d '[:space:]' || true)"
    if [[ "$saved" == https://*.trycloudflare.com ]]; then
      printf '%s\n' "$saved"
      return 0
    fi
  fi
  return 1
}

start_quick_tunnel() {
  write_step "Publishing frontend (:5173) via HTTPS Quick Tunnel"
  install_cloudflared_binary

  local existing
  existing="$(get_quick_tunnel_url || true)"
  if [[ -n "$existing" ]]; then
    write_ok "Quick Tunnel already running: $existing"
    PUBLIC_URL="$existing"
    return 0
  fi

  stop_tracked "quicktunnel"
  write_info "Starting cloudflared tunnel -> http://127.0.0.1:$FRONTEND_PORT..."
  start_managed "quicktunnel" "$ROOT" \
    cloudflared tunnel --url "http://127.0.0.1:$FRONTEND_PORT" --no-autoupdate
  local q_pid="$MANAGED_PID" q_out="$MANAGED_OUT" q_err="$MANAGED_ERR"

  PUBLIC_URL=""
  qt_ready() {
    PUBLIC_URL="$(grep -Eoh 'https://[a-zA-Z0-9-]+\.trycloudflare\.com' "$q_err" "$q_out" 2>/dev/null | tail -n1 || true)"
    [[ -n "$PUBLIC_URL" ]]
  }
  qt_dead() { ! kill -0 "$q_pid" 2>/dev/null; }

  if wait_until 30 1 qt_ready qt_dead; then
    printf '%s\n' "$PUBLIC_URL" >"$PUBLIC_URL_FILE"
    write_ok "Public HTTPS tunnel active: $PUBLIC_URL"
    return 0
  fi
  die "Quick Tunnel did not report a public URL.$(printf '\n')$(log_tail "$q_err" "$q_out")"
}

# ------------------------------------------------------- status & stop modes
run_status_mode() {
  printf "%sBMI Health Tracker — Live Stack Status%s\n" "$C_WHITE" "$C_RESET"
  local c_status c_port
  c_status="$(get_container_status)"
  c_port="$(get_container_host_port)"
  if [[ "$c_status" == "running" ]]; then
    write_ok "Database   running (container '$CONTAINER_NAME' on 127.0.0.1:${c_port:-5432}, db '$DB_NAME')"
  elif [[ -n "$c_status" ]]; then
    write_warn "Database   $c_status (container '$CONTAINER_NAME')"
  else
    write_info "Database   not created"
  fi

  if http_status_ok "http://127.0.0.1:$BACKEND_PORT/health" '"status"[[:space:]]*:[[:space:]]*"ok"'; then
    write_ok "Backend    healthy at http://localhost:$BACKEND_PORT/health"
  else
    write_info "Backend    stopped"
  fi

  if http_status_ok "http://127.0.0.1:$FRONTEND_PORT/" 'id="root"'; then
    write_ok "Frontend   serving at http://localhost:$FRONTEND_PORT"
  else
    write_info "Frontend   stopped"
  fi

  local url qt_url
  url="$(get_ngrok_tunnel_url || true)"
  qt_url="$(get_quick_tunnel_url || true)"
  if [[ -n "$url" ]]; then
    write_ok "Public URL $url  (ngrok inspector: http://127.0.0.1:4040)"
  elif [[ -n "$qt_url" ]]; then
    write_ok "Public URL $qt_url  (Cloudflare HTTPS Quick Tunnel)"
    if command -v ngrok >/dev/null 2>&1 && ! ngrok_has_authtoken; then
      write_info "ngrok      installed ($(ngrok version 2>/dev/null | extract_semver)); run 'ngrok config add-authtoken <TOKEN>' + './start-bmi-app.sh --expose' for *.ngrok-free.app"
    fi
  elif command -v ngrok >/dev/null 2>&1; then
    if ngrok_has_authtoken; then
      write_info "ngrok      installed & authenticated (tunnel not running — run './start-bmi-app.sh --expose')"
    else
      write_warn "ngrok      installed ($(ngrok version 2>/dev/null | extract_semver)), awaiting authtoken ('ngrok config add-authtoken <TOKEN>')"
    fi
  else
    write_warn "ngrok      not installed (run './start-bmi-app.sh --install-ngrok')"
  fi
}

run_stop_mode() {
  write_step "Stopping local BMI Health Tracker processes"
  local svc
  for svc in ngrok quicktunnel frontend backend; do
    stop_tracked "$svc"
  done
  write_ok "Tracked application processes stopped"

  if [[ "$REMOVE_DATA" -eq 1 ]]; then
    confirm_action "Delete Docker container '$CONTAINER_NAME' and volume '$VOLUME_NAME' (ALL DATA LOST)?"
    docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
    docker volume rm -f "$VOLUME_NAME" >/dev/null 2>&1 || true
    write_ok "Database container and volume removed"
  elif [[ "$STOP_DATABASE" -eq 1 ]]; then
    if ! docker info >/dev/null 2>&1; then
      write_warn "Docker daemon is not running; '$CONTAINER_NAME' is already stopped."
    elif [[ -n "$(get_container_status)" ]]; then
      docker stop "$CONTAINER_NAME" >/dev/null
      write_ok "Container '$CONTAINER_NAME' stopped (data kept in '$VOLUME_NAME')"
    else
      write_info "Container '$CONTAINER_NAME' does not exist"
    fi
  fi
}

# ------------------------------------------------------------------------ main
printf "%sBMI Health Tracker — Linux Runner%s\n" "$C_WHITE" "$C_RESET"

validate_project_layout

if [[ "$INSTALL_NGROK_ONLY" -eq 1 ]]; then
  install_ngrok_binary
  if [[ -n "$NGROK_TOKEN_ARG" ]]; then
    configure_ngrok_token "$NGROK_TOKEN_ARG"
  fi
  COMPLETED=1
  exit 0
fi

if [[ "$MODE" == "status" ]]; then
  run_status_mode
  COMPLETED=1
  exit 0
fi

if [[ "$MODE" == "stop" ]]; then
  run_stop_mode
  COMPLETED=1
  exit 0
fi

validate_prerequisites
validate_docker_ready
validate_ports_available
resolve_db_password
check_existing_db_login

USE_NGROK_TUNNEL=0
USE_QUICK_TUNNEL="$QUICK_TUNNEL"

if [[ "$EXPOSE" -eq 1 ]]; then
  if [[ -n "$NGROK_TOKEN_ARG" ]] || ngrok_has_authtoken || [[ -t 0 ]]; then
    validate_ngrok_ready
    USE_NGROK_TUNNEL=1
  else
    write_warn "ngrok has no authtoken configured in non-interactive mode; falling back to instant HTTPS Quick Tunnel."
    USE_QUICK_TUNNEL=1
  fi
elif [[ -n "$NGROK_TOKEN_ARG" ]]; then
  configure_ngrok_token "$NGROK_TOKEN_ARG"
  NGROK_TOKEN_ARG=""
fi

printf "\n%sAll preflight checks passed. Starting the three-tier stack...%s\n" "$C_GREEN" "$C_RESET"

initialize_database
update_env_file
unset PLAIN_DB_PASSWORD

write_step "Checking npm dependencies"
install_dependencies "$BACKEND_DIR" "backend"
install_dependencies "$FRONTEND_DIR" "frontend"

write_step "Starting application tiers"
start_backend
start_frontend
verify_end_to_end

PUBLIC_URL=""
TUNNEL_LABEL=""
if [[ "$USE_NGROK_TUNNEL" -eq 1 ]]; then
  stop_tracked "quicktunnel"
  start_ngrok_tunnel
  TUNNEL_LABEL="inspector: http://127.0.0.1:4040"
elif [[ "$USE_QUICK_TUNNEL" -eq 1 ]]; then
  start_quick_tunnel
  TUNNEL_LABEL="HTTPS Quick Tunnel"
fi

printf "\n%sThe application is running.%s\n" "$C_GREEN" "$C_RESET"
printf "  Frontend   http://localhost:%s\n" "$FRONTEND_PORT"
printf "  API        http://localhost:%s/health\n" "$BACKEND_PORT"
printf "  Database   127.0.0.1:%s  (container '%s', db '%s')\n" "$DB_PORT" "$CONTAINER_NAME" "$DB_NAME"
if [[ -n "$PUBLIC_URL" ]]; then
  printf "  %sPublic URL %s  (%s)%s\n" "$C_YELLOW" "$PUBLIC_URL" "$TUNNEL_LABEL" "$C_RESET"
else
  printf "  Public URL run './start-bmi-app.sh --expose' (ngrok) or './start-bmi-app.sh --quick-tunnel'\n"
fi
printf "  Logs       %s\n" "$RUN_DIR"
printf "  Stop       ./start-bmi-app.sh --stop   (add --stop-database to stop PostgreSQL too)\n"

COMPLETED=1
