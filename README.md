# Persona

**A personalized daily news digest you set up by chatting: no app, no form, just a conversation and an email every morning.**

![n8n](https://img.shields.io/badge/n8n-2.46.4-EA4B71?logo=n8n&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)
![Docker](https://img.shields.io/badge/Docker_Compose-v2-2496ED?logo=docker&logoColor=white)
![Groq](https://img.shields.io/badge/Groq-gpt--oss--120b-F55036)
![Gemini](https://img.shields.io/badge/Google_Gemini-API-8E75B2?logo=googlegemini&logoColor=white)
![Mailpit](https://img.shields.io/badge/SMTP-Mailpit-0F7DC2)
![Shell](https://img.shields.io/badge/Bash-install_script-4EAA25?logo=gnubash&logoColor=white)

![Persona showcase chat page](docs/assets/web-chat.png)

---

## Table of contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
- [Tech stack](#tech-stack)
- [Project structure](#project-structure)
- [Getting started](#getting-started)
- [Usage](#usage)
- [Security and GDPR](#security-and-gdpr)
- [Troubleshooting](#troubleshooting)
- [Screenshots](#screenshots)
- [Team](#team)
- [Context](#context)

---

## Overview

Persona is an AI-powered news aggregator **without a classic graphical interface**. Users talk to a chatbot to sign up, pick their topics and delivery time, and then receive **a personalized newsletter by email** every day.

Everything runs as **n8n workflows** backed by **PostgreSQL**:

- a conversational agent (Groq, `openai/gpt-oss-120b`) that manages the account through fixed SQL tools;
- a collector that pulls 19 RSS/Atom feeds every 30 minutes;
- a dispatcher that uses Gemini to pick the most relevant articles for each user and write a short introduction;
- GDPR tooling (consent, export, unsubscribe, deletion, nightly purge).

> **Branches.** The complete, delivered project lives on the **`main`** branch (development happens on `dev` through feature branches). The default branch `Wally` only holds the initial scaffolding (database schema, Docker Compose, `.env` template).

---

## Features

| | |
|---|---|
| **Chatbot** | Sign-up, login and settings in natural language; replies in the user's language |
| **Passwordless login** | 6-digit code sent by email, valid 10 minutes, 5 attempts max |
| **Personalization** | 1 to 10 topics, optional free-text preferences (e.g. "more technical, no crypto"), delivery time in the user's own time zone |
| **News collection** | 19 RSS/Atom feeds (world, business, tech, science, environment, sport, culture, cybersecurity), every 30 minutes, deduplicated |
| **Daily newsletter** | Up to 10 articles per user, selected by AI (every topic represented, one article per event) with an AI-written intro; SQL fallback if the AI fails |
| **Signed unsubscribe link** | HMAC-signed link in every email, with a confirmation page (POST only) |
| **GDPR** | Explicit consent, data export by email, unsubscription, account deletion, automatic nightly purge |
| **Showcase page** | Optional web page with an animated ASCII lagoon background, talking to the same chat webhook |

---

## Architecture

```
                  ┌──────────────────────────── n8n ────────────────────────────┐
 User ──────────► │ 01 Chat          code login, AI agent (Groq) + SQL tools     │
   (chat)         │ 02 Fetch         RSS/Atom feeds → articles (every 30 min)    │
                  │ 03 Dispatcher    AI-selected newsletter at the chosen time   │ ───► Email
 Email link ────► │ 04 Unsubscribe   signed unsubscribe link (webhook)           │      (SMTP / Mailpit)
                  │ 05 Maintenance   GDPR purge (every night at 3 am)            │
                  └──────────────────────────────┬──────────────────────────────┘
                                                 │
                                            PostgreSQL
                         users · sessions · articles · send_log · rate_events · chat memory
```

**How a newsletter is built**

1. **Collection**: feeds are downloaded, HTML stripped, only `http(s)` links kept, duplicates ignored.
2. **Candidates (SQL)**: articles from the last 48 hours not yet sent to the user and matching at least one topic, ranked by matched topics then date (max 5 per source, 30 candidates).
3. **Selection (AI)**: Gemini picks 6 to 10 candidates following the user's preferences and writes a 2-3 sentence intro. It only returns candidate **numbers**, so it cannot invent an article or a link.
4. **Fallback**: on an AI error or invalid answer, the first 10 candidates are sent without an intro.

---

## Tech stack

| Layer | Technology |
|---|---|
| Workflow engine | [n8n](https://n8n.io) 2.46.4 (Code nodes in JavaScript, AI Agent node) |
| Database | PostgreSQL 16 (Alpine) |
| Chat model | Groq API, `openai/gpt-oss-120b` |
| Article selection and intro | Google Gemini API |
| Email | SMTP; [Mailpit](https://mailpit.axllent.org) as a local catch-all mailbox |
| Showcase page | Static HTML/CSS/JS served by nginx 1.27 |
| Packaging | Docker Compose, Bash install script |

| Service | Role | Local address |
|---|---|---|
| n8n | Workflows | http://localhost:5678 |
| PostgreSQL | Application data | `localhost:5432` |
| Mailpit | Catches every email sent | http://localhost:8025 |
| web (nginx) | Showcase chat page | http://localhost:8080 |

All ports are bound to `127.0.0.1`: nothing is exposed to the network.

---

## Project structure

```
.
├── install.sh              # one-command installation
├── docker-compose.yml      # n8n + PostgreSQL + Mailpit + nginx
├── .env.example            # configuration template (no secrets)
├── SECURITY.md             # security audit: attack tests and results
├── db/
│   └── init.sql            # database schema (created on first start)
├── n8n/
│   └── credentials.json    # empty credentials with fixed IDs (filled from the .env)
├── web/
│   ├── index.html          # showcase chat page (animated ASCII background)
│   └── nginx.conf
└── workflows/
    ├── 01-chat.json        # chatbot, authentication, AI agent, GDPR tools
    ├── 02-fetch.json       # RSS/Atom feed collection
    ├── 03-dispatcher.json  # newsletter delivery
    ├── 04-unsubscribe.json # unsubscribe link
    └── 05-maintenance.json # daily GDPR purge
```

*(Structure of the `main` branch.)*

---

## Getting started

### Prerequisites

- **Docker** with **Docker Compose v2** (`docker compose version`)
- A **Groq** API key: https://console.groq.com/keys
- A **Gemini** API key: https://aistudio.google.com/apikey
- On Windows: run the script from **WSL** or **Git Bash**

### One-command install

```bash
git clone -b main https://github.com/mathis091/persona.git persona && cd persona
./install.sh
```

The script:

1. checks Docker;
2. creates `.env`, **generates every secret automatically** and only asks for the Groq and Gemini keys (hidden input);
3. starts the containers;
4. imports the credentials and the 5 workflows, then publishes them;
5. restarts n8n to activate them and prints the useful URLs.

Then open http://localhost:5678 and create your n8n owner account: workflows and credentials are already imported, linked and active.

> An existing `.env` is never overwritten. Running the script again re-imports the workflows (it asks for confirmation first).

<details>
<summary><b>Manual installation</b></summary>

```bash
cp .env.example .env        # replace every CHANGE_ME (secrets: openssl rand -hex 32)
docker compose up -d

docker compose exec n8n n8n import:credentials --input=/import/credentials.json
docker compose exec n8n n8n import:workflow --separate --input=/import/workflows
for id in PiMOOTcF8sijnEKG j08b5Z6KGjzpzgIN rMNOJbl5Y1v02is0 dMoQ24K825ea65oo ZwlePvjEhHxKQyyF; do
  docker compose exec n8n n8n publish:workflow --id=$id
done
docker compose restart n8n
```

</details>

### Configuration

All configuration lives in `.env` (never committed). n8n credentials are imported **empty** and receive their values from `.env` at startup through `CREDENTIALS_OVERWRITE_DATA`, so no secret is typed in the UI or stored in the exported workflows.

| Variable | Role |
|---|---|
| `TZ` | Server time zone |
| `N8N_ENCRYPTION_KEY` | Encrypts credentials stored by n8n (never change it after the first start) |
| `PERSONA_SIGNING_SECRET` | HMAC key for login codes |
| `PERSONA_LINK_SECRET` | HMAC key for unsubscribe links |
| `WEBHOOK_URL` | Public n8n URL used in email links |
| `GROQ_API_KEY` | Chat model |
| `GEMINI_API_KEY` | Article selection and newsletter intro |
| `POSTGRES_USER` / `POSTGRES_PASSWORD` / `POSTGRES_DB` | Database |

Example (placeholders only):

```env
GROQ_API_KEY=your_groq_api_key
GEMINI_API_KEY=your_gemini_api_key
POSTGRES_PASSWORD=your_password
```

> After any change to `.env`, run `docker compose up -d` (a plain `restart` does not reload it).
> To use a real SMTP server instead of Mailpit, edit the `"smtp"` block of `CREDENTIALS_OVERWRITE_DATA` in `docker-compose.yml`.

---

## Usage

Open the chat at `http://localhost:5678/webhook/<chat-webhook-id>/chat` (the exact URL is printed at the end of `install.sh`), or the showcase page at http://localhost:8080.

```
User   hello
Bot    Welcome to Persona! Give me your email address to log in.
User   alice@example.com
Bot    I sent you a 6-digit code.                   → visible in Mailpit (http://localhost:8025)
User   482913
Bot    [first login] To create your account, we store your email, your topics
       and your delivery time... Reply "J'ACCEPTE" to continue.
User   J'ACCEPTE
Bot    Your account is created! Which topics interest you, and when do you want your newsletter?
User   ransomware and vulnerabilities, every day at 8am, I live in Montreal
Bot    Done: ransomware, vulnerability - every day at 08:00 (America/Toronto).
```

Once logged in:

| Request (examples) | Effect |
|---|---|
| "what are my settings?" | Shows topics, delivery time and time zone |
| "add artificial intelligence", "remove ransomware" | Updates topics (stored as English keywords) |
| "send it at 6:30pm instead" | Updates the time (and time zone if a city is given) |
| "I prefer technical articles, no crypto" | Updates content preferences (300 characters max) |
| "unsubscribe me" / "subscribe me again" | Stops / resumes deliveries |
| "send me my data" | Full JSON export by email |
| "supprimer mon compte" | Deletes the account and all its data (exact phrase required) |
| "log me out" | Ends the session |

### Testing a delivery right away

1. Run **02 Fetch** once in n8n (*Execute workflow*) to fill the articles table.
2. In the chat, set a few topics (e.g. `ai, climate, football`) and a delivery time **2 minutes from now**.
3. The dispatcher checks every minute; the newsletter shows up in Mailpit.

To send again immediately (normally one newsletter per day, no article sent twice):

```bash
docker compose exec postgres psql -U persona -d persona -c "UPDATE users SET last_sent_on = NULL, send_time = (now() AT TIME ZONE timezone)::time; DELETE FROM send_log;"
```

---

## Security and GDPR

**Highlights**

- Authentication handled by a **state machine in the database** (`anonymous → awaiting_code → awaiting_consent → authenticated`): the workflow decides who is logged in, never the AI.
- Login codes drawn with `crypto.randomInt`, stored only as HMAC-SHA256, compared in constant time; same reply whether or not an email is registered.
- Rate limiting: 10 messages per minute per session, 3 codes per 15 minutes per email.
- The AI only acts through **fixed SQL tools** whose user id comes from the session; values it proposes are validated in SQL. User messages and article content are treated as data (prompt-injection resistance).
- Article content escaped in the email HTML; unsubscribe link HMAC-signed and POST-only.
- One random secret per purpose, all in `.env`; n8n execution history pruned after 72 hours.

**Data retention** (purged nightly by *05 Maintenance*): login codes 10 minutes, sessions 24 hours, rate-limit events 1 day, incomplete accounts 7 days; chat memory is cleared at logout; account data is kept until deletion and the delivery history is anonymized on deletion.

**Sub-processors**: Groq receives chat messages and profile settings, Gemini receives article titles/summaries and the user's topics and preferences. **The email address is never sent to either.**

The full security audit (30 attack tests across authentication, AI agent, unsubscribe link, untrusted article content and infrastructure, plus known weaknesses) is in [`SECURITY.md`](https://github.com/mathis091/persona/blob/main/SECURITY.md) on the `main` branch.

---

## Troubleshooting

| Problem | Solution |
|---|---|
| A `.env` change is ignored | `docker compose up -d` (not `restart`) |
| *Workflow is not active and cannot be executed* | Republish the modified workflow (**Publish**) |
| Port already in use (5678, 5432, 8025, 8080) | Stop the conflicting service or change the port in `docker-compose.yml` |
| No email received | All emails are caught by Mailpit: http://localhost:8025 |
| Start from scratch | `docker compose down -v` then `./install.sh` (**erases all data**) |

---

## Screenshots

**Showcase chat page** (`web/index.html`, served on port 8080): an animated ASCII lagoon behind a minimal chat box that talks to the n8n chat webhook.

![Showcase chat page](docs/assets/web-chat.png)

---

## Team

| Contributor | GitHub |
|---|---|
| Mathis Monnin | [@mathis091](https://github.com/mathis091) |
| Wally Koussa | Wallygator |

**Timeline (November 2026)**

- **Nov 3-4**: project scaffolding (database schema, Docker Compose, `.env` template), news fetch workflow, first newsletter dispatcher with signed unsubscribe link and AI-generated intro.
- **Nov 5-12**: chat workflow (session state machine, email code login, GDPR consent), AI agent with profile tools, GDPR tools (export, unsubscribe, deletion), unsubscribe webhook, nightly maintenance purge.
- **Nov 13-14**: one-command install script, credentials from `.env`, HTML email templates, README and security audit, generalist feeds and AI article selection.
- **Nov 15-16**: graceful reply when the AI is unavailable, language harmonization, free-text content preferences, showcase web chat page.

---

## Context

Persona is a student project built at **Epitech Montpellier** (Bachelor, promotion 2028) for the third-year AI module. It is an educational project and is not intended for production use as is.
