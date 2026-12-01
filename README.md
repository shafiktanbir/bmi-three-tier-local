# Module 1, Live Class 1: Course Overview, Lab and AI Workspace Setup

A complete, self-contained guide to the first live class of the *AI Native DevOps* course. It covers the course roadmap and the single three-tier project, cloud and Git onboarding, the AI workspace, safe AI usage rules, and running the demo application locally with ngrok.

**Goal:** run the project locally, expose it over ngrok, and commit a personal AI usage rules file to the repository.

## Topics

1. [Course roadmap and the single three-tier project thread](#1-course-roadmap-and-the-single-three-tier-project-thread)
2. [Cloud account and Git repository onboarding](#2-cloud-account-and-git-repository-onboarding)
3. [AI coding assistant in the IDE and an AI agent in the terminal](#3-ai-coding-assistant-in-the-ide-and-an-ai-agent-in-the-terminal)
4. [Safe AI usage rules](#4-safe-ai-usage-rules)
5. [Running the demo application locally and exposing it with ngrok](#5-running-the-demo-application-locally-and-exposing-it-with-ngrok)

Also: [Completion checklist](#completion-checklist) and [What comes next](#what-comes-next).

## Files in this folder

| File | Purpose |
|---|---|
| [README.md](README.md) | This guide |
| [RoadMap.png](RoadMap.png) | Course roadmap and project journey image |
| [AI-USAGE-RULES.md](AI-USAGE-RULES.md) | Template for the personal AI usage rules file |
| [RUN-LOCAL-DOCKER-NGROK.md](RUN-LOCAL-DOCKER-NGROK.md) | Manual, step-by-step: run locally and expose with ngrok (Windows) |
| [RUN-LOCAL-DOCKER-NGROK-LINUX.md](RUN-LOCAL-DOCKER-NGROK-LINUX.md) | Automated + manual guide for Linux (`start-bmi-app.sh` + Docker + ngrok) |
| [NGROK-IMPLEMENTATION.md](NGROK-IMPLEMENTATION.md) | Automated flow with `Start-BmiApp.ps1` / `start-bmi-app.sh` |
| [Start-BmiApp.ps1](Start-BmiApp.ps1) | Windows PowerShell script that validates, starts and verifies the app |
| [start-bmi-app.sh](start-bmi-app.sh) | Linux Bash script that validates, starts, verifies and exposes the app |
| `app/` | The BMI Health Tracker (frontend, backend, database migration) |

---

## 1. Course roadmap and the single three-tier project thread

![Course roadmap: one application, three homes](RoadMap.png)

### 1.1 Course at a glance

| Item | Detail |
|---|---|
| Modules | 22 (one module per week) |
| Live classes | 44 (two per module) |
| Exam weeks | 4 (after Modules 4, 9, 14 and 19) |
| Duration | 26 weeks (about 6 months) |
| Per module | 2 live classes, 1 quiz, 1 assignment |
| Projects | 10 real-life projects plus a capstone |

How the course works:

- **One project, end to end.** A single three-tier application is deployed on a VM, automated, containerized and run on Kubernetes. In Module 19 it gains an AI feature.
- **AI in every module.** Each use of AI is paired with a verification step.
- **Tool-agnostic AI.** The workflow (generate, review, verify, gate) matters more than any one vendor.
- **Judgment over typing.** Reviewing plans and catching bad AI output earns more than typing speed.
- **Cost-safe labs.** Learners manage their own AWS accounts. Budgets and billing alarms are mandatory from Module 2, and every lab ends with a teardown step.

### 1.2 Five milestones

| Milestone | Modules | Focus |
|---|---|---|
| 1. Foundations | M1 to M4 | AI workspace, Linux, AWS, Git, three-tier deployment on one instance |
| 2. Automate and Observe | M5 to M9 | CI/CD, observability, VPC, Terraform, auto scaling |
| 3. Containers, Kubernetes and Platform | M10 to M14 | Docker, Kubernetes (EKS), Helm, GitOps, platform engineering |
| 4. Secure, Reliable and AI-Native Operations | M15 to M19 | DevSecOps, SRE, FinOps, agentic DevOps, LLMOps |
| 5. Cloud Mastery and Capstone | M20 to M22 | AWS deep dive, capstone build, demo day |

### 1.3 The project thread: one application, three homes

The same application travels through the whole course. The code stays the same; the platform around it changes.

| Stage | Modules | Where the application runs | What is learned |
|---|---|---|---|
| Local | M1 | A developer machine | Run the app, set up the lab and AI tools |
| Virtual machines on AWS EC2 | M2 to M4 | EC2 with Nginx, Node.js and PostgreSQL | Linux, security groups, IAM, DNS, HTTPS, three-tier deployment |
| Automated and hardened | M5 to M9 | EC2 in a VPC behind a load balancer | CI/CD, monitoring, Terraform, auto scaling |
| Docker | M10 | Containers on EC2 | Dockerfiles, Compose, image scanning |
| Kubernetes | M11 to M13 | Amazon EKS | Deployments, StatefulSets, Ingress, Helm, GitOps |
| Secure, reliable and AI-enabled | M15 to M19 | EKS | Security gates, SLOs, cost control, an AI feature |
| Capstone | M20 to M22 | Production | End-to-end, production-ready delivery |

### 1.4 The application: BMI Health Tracker

The user enters weight, height, age, sex and activity level. The app calculates BMI, BMI category, basal metabolic rate (BMR) and daily calorie needs, stores each measurement, and charts the BMI trend.

```mermaid
flowchart LR
    B["Browser"] --> F["Tier 1: Frontend<br/>React + Vite :5173"]
    F -->|"/api proxy"| A["Tier 2: Backend<br/>Node.js + Express :3000"]
    A -->|"pg pool :5432"| D["Tier 3: PostgreSQL<br/>measurements table"]
```

| Tier | Technology | Local port | Role |
|---|---|---|---|
| Frontend | React 18, Vite 5, Axios, Chart.js | 5173 | User interface; calls the API through relative `/api` URLs |
| Backend | Node.js, Express 4, `pg`, `cors`, `dotenv` | 3000 | Validation, BMI/BMR/calorie calculation, REST API |
| Database | PostgreSQL | 5432 | Stores measurements |

| Method | Path | Purpose |
|---|---|---|
| GET | `/health` | Liveness check |
| POST | `/api/measurements` | Create a measurement (BMI, BMR and calories are calculated) |
| GET | `/api/measurements` | List measurements, newest first |
| GET | `/api/measurements/trends` | Daily average BMI |

Source layout:

```text
app/
  backend/    Express API (server.js, routes.js, calculations.js, db.js), .env.example
  database/   migrations/001_create_measurements.sql
  frontend/   React app (App.jsx, components/MeasurementForm.jsx, components/TrendChart.jsx)
```

---

## 2. Cloud account and Git repository onboarding

### 2.1 AWS account

AWS is the cloud used from Module 2 onward. Each learner manages their own account, and nothing in this class launches billable resources. The account and its guardrails are prepared now.

**Create the account**

1. Open the AWS sign-up page and choose **Create an AWS account**.
2. Enter a root user email address and an account name, then verify the email with the code AWS sends.
3. Set a strong, unique root password.
4. Choose the **Personal** account type and fill in the contact details.
5. Add a payment method (a card is required for identity verification) and confirm the phone number.
6. Choose the **Basic (free) support** plan. If AWS offers a free plan with credits at sign-up, read its conditions, including what happens when the credits or the free period end.
7. Sign in to the AWS Management Console.

**Secure the root user.** The root user has unrestricted access and is used only for account-level tasks.

1. In the console, open the account menu (top right), then **Security credentials**.
2. Under **Multi-factor authentication (MFA)**, choose **Assign MFA device**, and register an authenticator app or a security key.
3. Do not create access keys for the root user.

**Create an administrative IAM user.** Daily work uses an IAM identity, never root.

1. Open **IAM**, then **Users**, then **Create user**.
2. Enable **Provide user access to the AWS Management Console** and set a strong password.
3. On the permissions step, choose **Attach policies directly** and select `AdministratorAccess`. This is acceptable for the learning environment and is narrowed in Module 2.
4. Create the user, then register an MFA device for it as well (**Security credentials** of that user).
5. Sign out of root and sign in with the IAM user, using the account sign-in URL shown on the IAM dashboard.

> To let the IAM user see billing pages, sign in once as root, open **Account**, and enable **IAM user and role access to Billing information**.

**Choose one region.** Pick a region (top right of the console), write it down, and use it for the whole course. Mixing regions is a common cause of "resource not found" errors.

### 2.2 Budget setup

Budgets and billing alarms are mandatory from Module 2. Create the first budget now.

1. Open **Billing and Cost Management**, then **Budgets**, then **Create budget**.
2. Choose **Use a template (simplified)**.
3. Create a **Zero spend budget** to be notified as soon as any charge appears, or a **Monthly cost budget** with a small amount (for example 5 to 10 USD).
4. Enter the email addresses to notify, then choose **Create budget**.
5. Open **Billing preferences** and enable alerts for Free Tier usage.

Confirm that the confirmation email arrives. Budgets alert after spending happens; they do not stop resources. Resources are stopped or deleted by hand at the end of every lab.

Never store AWS access keys in the repository, in prompts or in screenshots.

### 2.3 Git and GitHub basics

Git records the history of a project. GitHub hosts Git repositories online and is used for pull requests, reviews and, from Module 5, CI/CD.

**Create a GitHub account**

1. Open github.com and choose **Sign up**. Use an email address that is kept long-term.
2. Verify the email address.
3. Enable two-factor authentication under **Settings**, then **Password and authentication**.

**Install Git** (Windows PowerShell):

```powershell
winget install --id Git.Git -e
git --version
```

Close and reopen the terminal afterward.

**Set the identity.** Every commit carries this name and email. Use the email that matches the GitHub account (or the `noreply` address shown under GitHub **Settings**, then **Emails**, to keep the real address private).

```powershell
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
git config --global init.defaultBranch main
git config --global --list
```

**Authenticate to GitHub.** Use one of the two options.

| Option | Steps |
|---|---|
| HTTPS (simplest on Windows) | Clone with an `https://` URL. Git for Windows includes Git Credential Manager, which opens a browser sign-in on the first push |
| SSH | `ssh-keygen -t ed25519 -C "you@example.com"`, add the contents of `~\.ssh\id_ed25519.pub` under GitHub **Settings**, then **SSH and GPG keys**, then `ssh -T git@github.com` |

Never share the private key (the file without `.pub`).

**Create a repository and clone it**

1. On GitHub choose **New repository**. Enter a name (for example `bmi-three-tier-local`), choose **Private**, and add a README if the repository starts empty.
2. Copy the repository URL.
3. Clone it:

```powershell
cd C:\path\to\workspace
git clone https://github.com/<your-username>/<repo-name>.git
cd <repo-name>
```

**Everyday workflow**

| Command | Purpose |
|---|---|
| `git status` | Show changed and untracked files |
| `git add <file>` or `git add .` | Stage changes |
| `git commit -m "message"` | Save the staged changes as a commit |
| `git push` | Send commits to GitHub |
| `git pull` | Fetch and merge changes from GitHub |
| `git log --oneline` | Show commit history |
| `git diff` | Show unstaged changes |
| `git switch -c <branch>` | Create and switch to a branch |

Use short, descriptive commit messages, for example `docs: add personal AI usage rules`. Module 3 covers branching strategies, pull requests and conventional commits in depth.

**Add a `.gitignore` before the first commit** so secrets and dependencies never reach the repository:

```gitignore
node_modules/
dist/
.env
.env.*
!.env.example
.run/
*.pem
*.key
.DS_Store
```

**First commit**

```powershell
git add .
git status
git commit -m "chore: add BMI health tracker application"
git push -u origin main
```

Always run `git status` before committing and confirm that no `.env` file is staged.

---

## 3. AI coding assistant in the IDE and an AI agent in the terminal

### 3.1 What gets installed

| Tool | Where it runs | Role |
|---|---|---|
| VS Code with **GitHub Copilot** | IDE | Chat, inline suggestions, edits across files, agent mode |
| VS Code with **Claude Code** extension | IDE | Chat panel with diffs, plan review and @-mentions |
| **Claude Code** in the terminal | Terminal | Agent that reads the repository, runs commands and proposes changes |
| **Claude desktop app** (Code tab) | Desktop | Claude Code with a graphical interface, no terminal needed |
| **GitHub Copilot app** | Desktop | Agent sessions across repositories, issues and pull requests in one workspace |

The course teaches the workflow (generate, review, verify, gate), so any tool above can be used. The rules in [section 4](#4-safe-ai-usage-rules) apply to all of them.

### 3.2 Accounts and licences

| Account | Requirement |
|---|---|
| GitHub Copilot | A GitHub account and a Copilot plan: Copilot Free to start, or a paid individual plan. Students, teachers and open source maintainers may qualify for free access. A work or school seat assigned by an organization also works |
| Claude (individual) | A paid individual Claude plan (**Pro** or **Max**). The free claude.ai plan does not include Claude Code |

Use personal accounts for this course. Where an employer manages a Copilot or Claude seat, that organization's AI policy applies.

### 3.3 Install and prepare VS Code

**Install**

```powershell
winget install --id Microsoft.VisualStudioCode -e
```

**Prepare the workspace**

1. Start VS Code from the Start menu.
2. Check the version under **Help**, then **About**. Version 1.94 or later is required for the Claude Code extension. Update with **Help**, then **Check for Updates** if it is older.
3. Choose **File**, then **Open Folder**, and select the project folder (the folder that contains `app\`).
4. Choose **Yes, I trust the authors** when VS Code asks about trust. Extensions are limited in Restricted Mode.
5. Open the integrated terminal with `` Ctrl+` ``. The prompt must end in the project folder.

**Success:** the Explorer on the left shows `app`, and the terminal opens in the project folder.

Sections 3.4 to 3.6 install the three tools one at a time. Verify each one before starting the next.

### 3.4 VS Code with GitHub Copilot (IDE assistant)

**Before starting:** a GitHub account with an active Copilot plan (see [section 3.2](#32-accounts-and-licences)). Check at github.com/settings/copilot.

**Install and sign in**

1. Open the Extensions view with `Ctrl+Shift+X`.
2. Search for **GitHub Copilot** and choose **Install**.
3. Search for **GitHub Copilot Chat** and install it too, unless VS Code already includes it.
4. Choose **Sign in to use Copilot** (or the account icon at the bottom left, then **Sign in with GitHub**).
5. In the browser, choose **Continue** and **Authorize Visual Studio Code**, then return to VS Code.

**Success:** the Copilot icon in the status bar (bottom right) shows no warning, and the account icon lists the GitHub account.

**Use the chat**

1. Open the Chat view with `Ctrl+Alt+I`.
2. Open the **model picker** in the chat box and select a model. Claude models appear here when the plan and the organization policy allow them.
3. Open the **mode selector** and choose **Ask**. Ask mode answers questions and does not change files. Edit and Agent modes change files and are used only after the working rules in [section 3.9](#39-working-rules-for-every-tool).
4. Open `app/backend/src/calculations.js` in the editor.
5. Send this prompt:

```text
Explain what calculateMetrics does in this file. Do not change anything.
```

6. Compare the answer with the file. A correct answer describes BMI, the Mifflin-St Jeor BMR formula and the activity multipliers (`sedentary` 1.2 up to `very_active` 1.9).

**Try inline suggestions**

1. In a scratch file, type a comment such as `// function that converts pounds to kilograms`, then press `Enter`.
2. Grey suggested code appears. Press `Tab` to accept it or `Esc` to reject it.
3. Read the suggestion before accepting it, then run or test it.

**Success:** chat answers about the open file, and inline suggestions appear while typing.

### 3.5 VS Code with Claude Code (individual license)

**Before starting:** a paid individual Claude plan (**Pro** or **Max**). The free claude.ai plan does not include Claude Code. Sign in at claude.ai once to confirm the plan.

**Install and sign in**

1. Open the Extensions view with `Ctrl+Shift+X`.
2. Search for **Claude Code** (publisher **Anthropic**) and choose **Install**.
3. If the extension does not appear, press `Ctrl+Shift+P` and run **Developer: Reload Window**.
4. Open any file in the editor. Click the **Spark icon** at the top right of the editor. Without an open file, click **Claude Code** in the status bar (bottom right) instead.
5. In the panel, choose **Sign in** and finish authorization in the browser with the Claude account.
6. Return to VS Code. A short onboarding checklist may appear; it can be dismissed.

**Success:** the Claude panel shows a prompt box with the account signed in.

**Set the permission mode before the first prompt**

1. Look at the **mode indicator** at the bottom of the prompt box.
2. Select **Manual**. Claude then shows a before-and-after diff and waits for approval before every file edit, and asks before running most shell commands.
3. Use **Plan** when a larger change is needed. Claude describes the steps and waits for approval before changing anything.

**First prompts**

1. Send a read-only prompt:

```text
Read app/backend/src/routes.js and list the API endpoints with their HTTP methods. Do not modify any file.
```

2. Compare the answer with `routes.js`. It should list `POST /api/measurements`, `GET /api/measurements` and `GET /api/measurements/trends`.
3. Select a few lines in the editor and press `Alt+K`. This adds the file and line numbers to the prompt as an @-mention, so the question points at exact code.
4. Type `/` in the prompt box to see the available commands.

**Review a change (practice)**

1. Ask: `Add a comment above calculateMetrics that explains the BMR formula.`
2. In **Manual** mode a diff opens. Read it line by line.
3. Choose **Reject** to discard it, or accept it and then undo with `git restore app/backend/src/calculations.js`.

**Success:** the answers match the code, and file edits only happen after approval.

The extension includes its own copy of Claude Code for the chat panel. It does not put `claude` on the terminal `PATH`; the terminal install in [section 3.6](#36-claude-code-in-the-terminal) does that.

### 3.6 Claude Code in the terminal (AI agent)

The terminal agent reads the repository, proposes changes, and runs commands after approval. It uses the same Claude account as section 3.5.

**Install**

1. Open PowerShell (administrator rights are not needed).
2. Run the native installer. It prints no progress while it downloads:

```powershell
irm https://claude.ai/install.ps1 | iex
```

Alternative with WinGet:

```powershell
winget install Anthropic.ClaudeCode
```

3. Close the terminal and open a new one, so the new command is on `PATH`.
4. Verify:

```powershell
claude --version
claude doctor
```

`claude --version` prints a version number. `claude doctor` prints read-only diagnostics about the installation.

**Start and sign in**

1. Go to the project folder:

```powershell
cd "<project folder>"
```

2. Start the agent:

```powershell
claude
```

3. On the first start a browser window opens. Sign in with the Claude account and return to the terminal.
4. If the agent asks whether to trust the folder, read the message and confirm.

**First prompts**

```text
Summarize the architecture of this repository in five bullet points. Do not modify any file.
```

Compare the answer with the code. It should name React, Express and PostgreSQL, and the `/api` proxy.

Then ask for a task that needs a command, and watch the approval step:

```text
List the files in app/backend/src and tell me what each one does.
```

The agent asks before running a command. Read the exact command before allowing it. Decline anything unfamiliar and ask for an explanation instead.

**Useful commands inside the session**

| Command | Purpose |
|---|---|
| `/help` | List the commands |
| `/status` | Show the version, account and model |
| `/model` | Change the model |
| `/login` | Sign in again |
| `/exit` | Leave the session |

**Run it inside VS Code**

Open the integrated terminal with `` Ctrl+` `` and run `claude` there. VS Code and the agent then work on the same folder.

**Notes**

- Installing Git for Windows is recommended. Claude Code then uses Git Bash for shell commands, and falls back to PowerShell otherwise.
- If `claude` is not recognized after installing, close and reopen the terminal.

**Success:** `claude --version` prints a version, and the agent answers about the repository and asks before running commands.

### 3.7 Desktop apps

**Claude desktop app**

1. Download the Windows installer from claude.com/download and run it. (There is also a Microsoft Store listing.)
2. Launch Claude from the Start menu and sign in with the same Claude account.
3. Open the **Code** tab, choose a **Local** environment, and use **Open folder** to select the repository.
4. Pick a model, keep the permission mode on **Manual**, and send a read-only prompt such as the one above.

The desktop app includes Claude Code, so Node.js and the terminal install are not needed for the Code tab.

**GitHub Copilot app**

1. Download the Windows installer from the GitHub Copilot app page (github.com/features/ai/github-app).
2. Open the app and choose **Sign in to GitHub**. Git must be installed.
3. Connect the repository or local folder (**Open local folder**, **Add GitHub repository** or **Clone repository**).
4. Start a session in **Interactive** mode, so the agent works with confirmation, and ask for an explanation of the repository first.

Where an organization manages Copilot, the GitHub Copilot app policy must be enabled by the administrator.

**Optional: GitHub Copilot CLI** (a terminal agent from GitHub)

```powershell
winget install GitHub.Copilot
copilot
```

Enter `/login` on first use and confirm that the folder is trusted.

### 3.8 Choosing a tool

| Need | Good fit |
|---|---|
| Quick question about the open file, inline suggestions | VS Code with GitHub Copilot |
| Reviewing diffs and plans next to the code | VS Code with Claude Code |
| Multi-step task: read files, run commands, propose changes | Claude Code in the terminal |
| A graphical workspace without a terminal | Claude desktop app |
| Coordinating agent work across repositories, issues and pull requests | GitHub Copilot app |

Most days a single IDE assistant and the terminal agent are enough. Tools change quickly, so the working rules matter more than the product.

### 3.9 Working rules for every tool

- Start read-only (explain, summarize, review) before allowing edits.
- Keep the tool in **ask-before-acting** mode: it must request confirmation before running commands or editing files.
- Open only the files needed. Keep `.env`, key files and state files out of the tool's context ([section 4.3](#43-keep-secrets-out-of-the-tools-context)).
- Read every proposed command and diff before approving it.
- Check every answer against the code and the real output.

### 3.10 Practice: compare the tools on the same question

This exercise shows why answers are checked before they are trusted.

1. Open `app/backend/src/routes.js`.
2. Ask each installed tool the same read-only question:

```text
Which validation checks does POST /api/measurements perform, and which status codes can it return? Do not modify any file.
```

3. Open `routes.js` and write down the real answer: missing-field check, positive-number check, `calculateMetrics` validation (400), database errors (500), success (201).
4. For each tool, mark each statement as correct, wrong or missing.
5. Note which tool was wrong and how the error was detected.

Keep the notes. The same habit is used in the break-fix lab in Module 3, where AI suggestions are verified against logs and documentation.

### 3.11 Troubleshooting

| Problem | Likely cause | Fix |
|---|---|---|
| Copilot shows a sign-in prompt or warning icon | Not signed in, or no active plan | Sign in from the account icon; check github.com/settings/copilot |
| No Claude models in the Copilot model picker | Plan or organization policy does not allow them | Use the Claude Code extension or the terminal agent instead |
| No inline suggestions | Copilot disabled for the file type, or not signed in | Check the Copilot icon in the status bar |
| Spark icon not visible | No file open, or VS Code older than 1.94 | Open a file, update VS Code, or run **Developer: Reload Window** |
| Claude extension does not appear after install | Window not reloaded | Run **Developer: Reload Window** |
| Claude says the plan does not include Claude Code | Free claude.ai plan | Upgrade to Pro or Max |
| Claude asks to sign in again | Session expired | Click **Sign in** in the panel, or run `/login` in the terminal |
| `claude` is not recognized | Terminal opened before the install | Close and reopen the terminal; run `claude doctor` |
| Install command fails with `403` or a syntax error | Network, proxy or wrong shell | Use PowerShell (the prompt starts with `PS`), or install with `winget install Anthropic.ClaudeCode` |
| Agent changes files without asking | Permission mode is not Manual | Set the mode to **Manual** or **Plan** |

---

## 4. Safe AI usage rules

Three rules apply every time AI is used.

| Rule | Meaning |
|---|---|
| 1. Never paste secrets or credentials into prompts | No passwords, tokens, keys, `.env` contents, AWS credentials or personal data in any prompt, chat or screenshot |
| 2. Verify every command | Read it fully, check it against documentation or `--help`, look for destructive flags, confirm the target, prefer a dry run |
| 3. Review every change before applying it | Read the full diff, check for secrets and over-broad permissions, run the app and tests, commit in small steps |

**Why this matters.** AI output is untrusted until reviewed. A confident but wrong command can delete data, open a security group to the internet or leak a credential. The engineer who applies the output is accountable for it.

### 4.1 Examples

| Unsafe | Safe |
|---|---|
| Pasting the full `.env` into chat | Pasting the variable names with values replaced by `<PASSWORD>` |
| Running a suggested `rm -rf` or `DROP TABLE` as is | Reading it, confirming the path or object, trying it on a copy first |
| Accepting a 300-line change without reading it | Asking for a smaller change and reading the diff |
| Granting `AdministratorAccess` because AI suggested it | Asking for the minimum permissions and checking them against AWS documentation |
| Pasting an AWS access key to "debug" an error | Pasting the error text only, with account IDs and keys removed |

### 4.2 Checklists

**Before running a command**

- [ ] I read the whole command and understand each flag.
- [ ] I checked it against official documentation or `--help`.
- [ ] It contains nothing destructive (`rm -rf`, `DROP`, `--force`, `terraform destroy`, `kubectl delete`), or I understand exactly what it removes.
- [ ] I confirmed the target: folder, AWS account and region, cluster.
- [ ] I ran a dry run first where one exists.

**Before accepting a change**

- [ ] I read the full diff.
- [ ] There are no hardcoded secrets, no `0.0.0.0/0` rules, no broad IAM permissions and no unpinned versions.
- [ ] The application and tests still work.
- [ ] The change is small enough to revert as one commit.

### 4.3 Keep secrets out of the tool's context

- Keep `.env` and key files in `.gitignore` (see [section 2.3](#23-git-and-github-basics)).
- In Claude Code, add deny rules for secret files in `.claude/settings.json` in the repository:

```json
{
  "permissions": {
    "deny": ["Read(./.env)", "Read(./.env.*)"]
  }
}
```

- Keep both tools in ask-before-acting mode.
- Review the tool's privacy and data-sharing settings for each account.

### 4.4 Commit a personal AI usage rules file

A ready-to-adapt template is provided in [AI-USAGE-RULES.md](AI-USAGE-RULES.md).

1. Copy it into the root of the repository.
2. Edit it so it reflects personal tools and habits.
3. Commit and push it:

```powershell
git add AI-USAGE-RULES.md
git commit -m "docs: add personal AI usage rules"
git push
```

Committing this file is part of the Live Class 1 goal.

---

## 5. Running the demo application locally and exposing it with ngrok

The BMI Health Tracker runs on the local machine with three parts: PostgreSQL in Docker, the Express backend and the React/Vite frontend. ngrok then publishes the frontend on a temporary public HTTPS URL.

```mermaid
flowchart LR
    P["Public browser"] -->|"https://random.ngrok-free.app"| N["ngrok"]
    N -->|"tunnel"| F["Frontend :5173"]
    F -->|"/api proxy"| B["Backend :3000"]
    B -->|":5432"| D["PostgreSQL in Docker"]
```

### 5.1 Choose a path

| Path | Use it when | Guide |
|---|---|---|
| Manual | Learning each step; typing every command | [RUN-LOCAL-DOCKER-NGROK.md](RUN-LOCAL-DOCKER-NGROK.md) |
| Automated | One command that validates, starts and verifies everything | [NGROK-IMPLEMENTATION.md](NGROK-IMPLEMENTATION.md) |

Both need Docker Desktop, Node.js and (for the public URL) ngrok with a free account.

### 5.2 Quick reference

**Manual path:** follow [RUN-LOCAL-DOCKER-NGROK.md](RUN-LOCAL-DOCKER-NGROK.md). Part 1 starts the database, creates the backend settings file, starts the backend and frontend, and tests them. Part 2 registers the ngrok authtoken and runs `ngrok http 5173`.

**Automated path — Linux** (from the project folder):

```bash
./start-bmi-app.sh --expose
```

Stop everything on Linux:

```bash
./start-bmi-app.sh --stop --stop-database
```

**Automated path — Windows PowerShell** (from the project folder):

```powershell
.\Start-BmiApp.ps1 -Password (Read-Host -AsSecureString 'DB password') -Expose
```

Stop everything:

```powershell
.\Start-BmiApp.ps1 -Stop -StopDatabase
```

### 5.3 What success looks like

| Check | Expected result |
|---|---|
| `http://localhost:3000/health` | `{"status":"ok", ...}` |
| `http://localhost:5173` | The BMI Health Tracker dashboard loads |
| Save a measurement (70 kg, 175 cm, age 30, male, moderate) | BMI 22.9, Normal, BMR 1649, 2556 daily calories |
| Public `https://...ngrok-free.app` URL | The same dashboard, opened from another device |

### 5.4 Notes

- The ngrok URL is public and the app has no login. Share it only while demonstrating, then stop the tunnel.
- The ngrok authtoken and `app\backend\.env` are secrets. Keep them out of Git, prompts and screenshots.
- ngrok is used here only to show the running app. From Module 2 the same app is deployed on AWS.

---

## Completion checklist

**Roadmap and project**

- [ ] The five milestones and the three homes of the application are understood.
- [ ] The three tiers, ports and API endpoints of the BMI Health Tracker are understood.

**Cloud and Git**

- [ ] AWS account created, root user protected with MFA.
- [ ] Administrative IAM user created with MFA.
- [ ] Budget with an email alert created, and one region chosen.
- [ ] GitHub account created with two-factor authentication.
- [ ] Git installed, identity configured, repository created and cloned.
- [ ] `.gitignore` committed before any `.env` file existed.

**AI workspace**

- [ ] VS Code with GitHub Copilot signed in and answering.
- [ ] VS Code with Claude Code signed in and answering.
- [ ] Claude Code works in the terminal (`claude --version`).
- [ ] Claude desktop app and GitHub Copilot app installed and signed in.
- [ ] Permission modes set to ask before acting.

**Safe AI usage**

- [ ] The three rules are understood.
- [ ] `AI-USAGE-RULES.md` customized, committed and pushed.

**Running the application**

- [ ] Database, backend and frontend run locally; a measurement can be saved.
- [ ] The public ngrok URL opens the application.
- [ ] The tunnel is stopped after the check.

**Assignment:** set up the AI workspace and write a one-page reflection that maps a target role from the 2026 role map (introduced in Live Class 2).

---

## What comes next

| Next | Topic |
|---|---|
| Module 1, Live Class 2 | DevOps in 2026: roles, skills and how AI changes the job |
| Module 2 | Linux and AWS fundamentals: EC2, SSH, IAM, Nginx, Route53, HTTPS |
| Module 3 | Git workflows for teams and AI-assisted troubleshooting |
| Module 4 | The three-tier application deployed on AWS, the project thread for the rest of the course |

The code run locally here is deployed to EC2 in Module 4, containerized in Module 10 and moved to Kubernetes in Modules 11 to 13.
