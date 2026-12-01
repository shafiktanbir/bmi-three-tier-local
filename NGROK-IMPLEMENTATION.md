# ngrok Implementation (Automated)

Run the BMI Health Tracker locally and publish it on a public HTTPS URL with one script:
- **Linux (Bash):** [`start-bmi-app.sh`](start-bmi-app.sh) — full Linux guide in [RUN-LOCAL-DOCKER-NGROK-LINUX.md](RUN-LOCAL-DOCKER-NGROK-LINUX.md).
- **Windows (PowerShell 7):** [`Start-BmiApp.ps1`](Start-BmiApp.ps1) — documented below.

Both scripts validate the machine, start PostgreSQL in Docker, start the backend and frontend, verify the whole stack, and (with `--expose` / `-Expose`) start the ngrok tunnel.

> Prefer typing every command yourself? Use [RUN-LOCAL-DOCKER-NGROK-LINUX.md](RUN-LOCAL-DOCKER-NGROK-LINUX.md) (Linux) or [RUN-LOCAL-DOCKER-NGROK.md](RUN-LOCAL-DOCKER-NGROK.md) (Windows).

```mermaid
flowchart LR
    P["Any browser"] -->|"https://random.ngrok-free.app"| N["ngrok cloud"]
    N -->|"secure tunnel"| A["ngrok agent"]
    A -->|":5173"| F["Frontend: Vite"]
    F -->|"/api proxy"| B["Backend: Express :3000"]
    B -->|":5432"| D["PostgreSQL in Docker"]
```

The tunnel points at the frontend (5173). Vite forwards `/api` to the backend, so no CORS change is needed.

---

## 1. Requirements

| Requirement | Check |
|---|---|
| PowerShell 7+ | `$PSVersionTable.PSVersion` |
| Docker Desktop (Linux containers) | `docker --version` |
| Node.js 18+ and npm | `node --version` |
| ngrok 3.x and a free ngrok account | `ngrok version` |

The script checks all of these itself and stops before changing anything if one is missing or too old.

---

## 2. One-time setup: register the ngrok authtoken

1. Sign in to the ngrok dashboard and copy the token from **Your Authtoken**.
2. Run this once, with the real token in place of the placeholder:

```powershell
ngrok config add-authtoken <YOUR_NGROK_AUTHTOKEN>
```

The token is a secret. Do not commit it, paste it into chat, or show it in a screenshot.

---

## 3. Run it

Open PowerShell in the project folder (the folder that contains `Start-BmiApp.ps1` and `app\`).

### Local only

```powershell
.\Start-BmiApp.ps1 -Password (Read-Host -AsSecureString 'DB password')
```

### Local and public (ngrok)

```powershell
.\Start-BmiApp.ps1 -Password (Read-Host -AsSecureString 'DB password') -Expose
```

The script prints the public URL at the end:

```text
  Frontend   http://localhost:5173
  API        http://localhost:3000/health
  Public URL https://<random-name>.ngrok-free.app  (inspector: http://127.0.0.1:4040)
```

Choose a password of 8 or more characters with no spaces. It is used for the first run and saved (URL-encoded) in `app\backend\.env`, which is excluded from Git.

---

## 4. What the script does

| Phase | Actions |
|---|---|
| Validate | PowerShell, Docker, Node.js, npm, Git and ngrok versions; project layout; Docker running in Linux mode (Docker Desktop is started if needed); `postgres:15` image; ports 3000, 5173 and 5432; password format; ngrok authtoken and Vite `allowedHosts` (with `-Expose`); npm registry reachability |
| Database | Creates or starts the `bmi-db` container (volume `bmi-db-data`, bound to `127.0.0.1`), waits until it accepts connections, checks the login, applies the migration if the `measurements` table is missing |
| Configure | Writes `app\backend\.env` (`NODE_ENV=development`); other keys already in the file are kept |
| Dependencies | `npm ci` only when `node_modules` is missing or older than `package-lock.json` |
| Start | Backend and frontend as background processes; logs in `.run\` |
| Verify | Backend reads from PostgreSQL; the frontend `/api` proxy reaches the backend |
| Expose | Starts `ngrok http 5173` and prints the public URL, or reuses a tunnel that is already running |

If any check fails, the script stops with a clear message and exit code 1. Processes it started during that run are stopped again.

The script is safe to run repeatedly. A second run changes nothing that is already correct.

---

## 5. Everyday commands

Run these from the project folder.

| Goal | Command |
|---|---|
| Start again (password is read from `.env`) | `.\Start-BmiApp.ps1` |
| Start again with the public URL | `.\Start-BmiApp.ps1 -Expose` |
| Add the public URL to an app that is already running | `.\Start-BmiApp.ps1 -Expose` |
| Stop ngrok, frontend and backend | `.\Start-BmiApp.ps1 -Stop` |
| Also stop the database (data kept) | `.\Start-BmiApp.ps1 -Stop -StopDatabase` |
| Delete the database container and all data | `.\Start-BmiApp.ps1 -Stop -RemoveData` |
| Start with a fresh database (data lost) | `.\Start-BmiApp.ps1 -Password (Read-Host -AsSecureString 'DB password') -ResetDatabase` |
| Use another host port for PostgreSQL | `.\Start-BmiApp.ps1 -DbPort 5433` |

The commands that delete data ask for confirmation. In a non-interactive session add `-Confirm:$false`.

---

## 6. Verify the public URL

1. Open the `https://...ngrok-free.app` address. On the free plan, choose **Visit Site** on the warning page.
2. Save a measurement and confirm it appears in the history.
3. Open `http://127.0.0.1:4040` (ngrok inspector). `/api/measurements` requests should show `200` or `201`.
4. Open the URL on a phone using mobile data for a real outside-the-network test.

---

## 7. Security notes

- The URL is public and the app has no login. Anyone with the link can use it and add rows to the database.
- Share it only while demonstrating, then run `.\Start-BmiApp.ps1 -Stop`.
- The database is bound to `127.0.0.1` and is never exposed through ngrok.
- Do not enter real personal health data in a publicly exposed demo.
- Keep the authtoken and `app\backend\.env` out of Git, prompts and screenshots.

---

## 8. Troubleshooting

| Message or symptom | Meaning | Fix |
|---|---|---|
| `Docker ... could not be located` or `daemon is not reachable` | Docker is not running and Docker Desktop was not found | Start Docker Desktop, wait for **Engine running**, run again |
| `Docker is running in 'windows' container mode` | Wrong container mode | Switch to Linux containers from the Docker Desktop tray menu |
| `Port ... is in use by '<name>'` | Another program holds the port | Stop that program, or use `-DbPort` for the database port |
| `The database volume 'bmi-db-data' was created with a different password` | The saved database has another password | Use the original password, or add `-ResetDatabase` (deletes the data) |
| `Invalid database password` | Password is too short, too long, or has spaces | Use 8 to 128 characters without spaces |
| `ngrok has no authtoken` | Token not registered | Run the command in section 2 |
| `vite.config.js has no server.allowedHosts entry` | Vite will block the ngrok host | Add `'.ngrok-free.app'` and `'.ngrok-free.dev'` to `server.allowedHosts` |
| `Blocked request. This host is not allowed.` | ngrok assigned a domain that is not in the list | Add that domain to `allowedHosts` and run the script again |
| `Only one agent session allowed` | Another ngrok agent is running | Stop it, or end the session in the ngrok dashboard |
| Backend or frontend did not start | Dependency or code error | Read the log tail in the error, or open `.run\backend.err.log` or `.run\frontend.err.log` |

Add `-Debug` to see the stack trace for a failure.
