# Run Locally with Docker & ngrok on Linux (Automated + Manual Guide)

Complete Linux guide for **BMI Health Tracker** (Module 1 of *AI Native DevOps*). PostgreSQL 15 runs in Docker, the Express API and React/Vite frontend run with Node.js, and **ngrok v3** publishes the frontend on a public HTTPS URL.

```mermaid
flowchart LR
    P["Public Browser / Phone"] -->|"https://<random>.ngrok-free.app"| N["ngrok Cloud"]
    N -->|"TLS tunnel"| A["ngrok v3 Agent"]
    A -->|"127.0.0.1:5173"| F["Frontend: React + Vite :5173"]
    F -->|"/api proxy"| B["Backend: Node.js + Express :3000"]
    B -->|"127.0.0.1:5432 / :5433"| D["PostgreSQL 15 in Docker (bmi-db)"]
```

---

## Option A — Automated One-Command Linux Script (`start-bmi-app.sh`)

[`start-bmi-app.sh`](./start-bmi-app.sh) is the full Linux Bash counterpart to `Start-BmiApp.ps1`. It is **idempotent** (safe to run repeatedly), automatically avoids port `5432` collisions if another PostgreSQL container is already running, tracks background PIDs in `.run/state.json`, verifies the 3-tier stack end to end, and manages your `ngrok` tunnel.

### 1. One-time ngrok setup (for public HTTPS link)

If `ngrok` is not installed yet, the script installs `ngrok v3` into `~/.local/bin/ngrok` automatically:

```bash
chmod +x ./start-bmi-app.sh
./start-bmi-app.sh --install-ngrok
```

Sign in at [dashboard.ngrok.com/get-started/your-authtoken](https://dashboard.ngrok.com/get-started/your-authtoken), copy your authtoken, and save it once:

```bash
ngrok config add-authtoken <YOUR_NGROK_AUTHTOKEN>
```

> **Security rule:** Never commit your authtoken or `app/backend/.env` to Git, and never paste real tokens into chat or screenshots.

### 2. Start locally

```bash
# First run (prompts invisibly for DB password if --password is omitted, then saves to app/backend/.env):
./start-bmi-app.sh --seed-demo
```

### 3. Start locally + publish public ngrok HTTPS link

```bash
./start-bmi-app.sh --expose
```

If you have not run `ngrok config add-authtoken` yet, `./start-bmi-app.sh --expose` will prompt invisibly in your terminal (`Paste ngrok authtoken`), save it with `0600` permissions in `~/.config/ngrok/ngrok.yml`, start `ngrok http 5173`, and print your live public URL:

```text
The application is running.
  Frontend   http://localhost:5173
  API        http://localhost:3000/health
  Database   127.0.0.1:5433  (container 'bmi-db', db 'bmi_health')
  Public URL https://<random-name>.ngrok-free.app  (inspector: http://127.0.0.1:4040)
```

### 4. Everyday Linux commands

| Goal | Command |
| :--- | :--- |
| Start local stack (reuses password in `app/backend/.env`) | `./start-bmi-app.sh` |
| Start or attach public `ngrok` HTTPS link | `./start-bmi-app.sh --expose` |
| Start instant zero-account HTTPS Quick Tunnel (`*.trycloudflare.com`) | `./start-bmi-app.sh --quick-tunnel` |
| Check live status of DB, backend, frontend & public URL | `./start-bmi-app.sh --status` |
| Stop `ngrok`, frontend, and backend | `./start-bmi-app.sh --stop` |
| Stop apps **and** PostgreSQL container (keeps data) | `./start-bmi-app.sh --stop --stop-database` |
| Stop everything and delete DB volume (asks confirmation) | `./start-bmi-app.sh --stop --remove-data` |
| Reset database from scratch | `./start-bmi-app.sh --reset-database` |
| Use a specific host port for PostgreSQL | `./start-bmi-app.sh --db-port 5433` |

---

## Option B — Manual Step-by-Step Linux Commands

Use 4 terminal tabs starting in the repository root (`bmi-three-tier-local`).

### Step 1 — Start PostgreSQL 15 in Docker (Terminal 1)

```bash
read -rsp "Choose DB password: " DB_PASSWORD && echo
# Use 5432 if free, or 5433 if another local PostgreSQL already uses 5432:
DB_PORT=5433

POSTGRES_PASSWORD="$DB_PASSWORD" docker run --name bmi-db \
  --restart unless-stopped \
  -e POSTGRES_USER=bmi_user \
  -e POSTGRES_PASSWORD \
  -e POSTGRES_DB=bmi_health \
  -p "127.0.0.1:${DB_PORT}:5432" \
  -v bmi-db-data:/var/lib/postgresql/data \
  -v "$PWD/app/database/migrations:/docker-entrypoint-initdb.d:ro" \
  -d postgres:15

# Verify table creation after ~5 seconds:
docker exec bmi-db psql -U bmi_user -d bmi_health -c "\dt"
```

### Step 2 — Create `app/backend/.env` (Terminal 1)

```bash
umask 077
cat > app/backend/.env <<EOF
PORT=3000
NODE_ENV=development
DATABASE_URL=postgresql://bmi_user:${DB_PASSWORD}@127.0.0.1:${DB_PORT}/bmi_health
FRONTEND_URL=http://localhost:5173
EOF
unset DB_PASSWORD
```

### Step 3 — Start Backend `:3000` (Terminal 2)

```bash
cd app/backend
npm ci
npm run dev
```

Verify health & create a test measurement from Terminal 1:

```bash
curl -s http://localhost:3000/health
curl -s -X POST http://localhost:3000/api/measurements \
  -H "Content-Type: application/json" \
  -d '{"weightKg":70,"heightCm":175,"age":30,"sex":"male","activity":"moderate"}'
```

Expected: `"bmi":"22.9"`, `"bmi_category":"Normal"`, `"bmr":1649`, `"daily_calories":2556`.

### Step 4 — Start Frontend `:5173` (Terminal 3)

```bash
cd app/frontend
npm ci
npm run dev -- --host 127.0.0.1 --strictPort
```

Open `http://localhost:5173` in your browser and confirm measurements and the trend chart load.

### Step 5 — Install & Expose with `ngrok` (Terminal 4)

```bash
# Install ngrok v3 into ~/.local/bin (no sudo required):
mkdir -p ~/.local/bin
curl -fsSL https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-linux-amd64.tgz \
  | tar -xz -C ~/.local/bin ngrok
chmod +x ~/.local/bin/ngrok

# One-time authtoken registration:
ngrok config add-authtoken <YOUR_NGROK_AUTHTOKEN>

# Start public HTTPS tunnel to Vite frontend (:5173):
ngrok http 5173
```

Copy the `https://<random-name>.ngrok-free.app` URL shown on the `Forwarding` line (or inspect live requests at `http://127.0.0.1:4040`). Stop the tunnel (`Ctrl+C` or `./start-bmi-app.sh --stop`) as soon as your demo is finished.
