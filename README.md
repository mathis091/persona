# Persona

**Persona** is an AI-powered news aggregator **with no graphical interface**: users talk to a chatbot to sign up, choose their topics and delivery time, then receive **a personalized newsletter by email** every day.

It is built with **N8N**, **PostgreSQL** and two AI models (Groq with gpt-oss-120b for the chat, Gemini to select the articles and write the newsletter introduction).

---

## Table of contents

1. [Features](#features)
2. [Architecture](#architecture)
3. [Installation](#installation)
4. [Configuration](#configuration)
5. [Usage](#usage)
6. [Testing a newsletter delivery](#testing-a-newsletter-delivery)
7. [Security](#security)
8. [GDPR](#gdpr)
9. [Troubleshooting](#troubleshooting)
10. [Project structure](#project-structure)

---

## Features

| | |
|---|---|
| **Chatbot** | Sign-up, login and settings in natural language |
| **Passwordless login** | 6-digit code sent by email, valid for 10 minutes |
| **Personalization** | Topics of interest (1 to 10), optional free-text preferences ("more technical, no crypto") and delivery time in the user's own time zone |
| **Automatic news collection** | 19 RSS/Atom feeds (world, business, tech, science, environment, sport, culture, cybersecurity) fetched every 30 minutes, without duplicates |
| **Daily newsletter** | Up to 10 articles matching the user's topics, selected by AI (every topic represented, one article per event), with an AI-written introduction |
| **GDPR** | Explicit consent, data export, unsubscription, account deletion, automatic purge |

---

## Architecture

```
                  ┌──────────────────────────── N8N ────────────────────────────┐
 User ──────────► │ 01 Chat          code login, AI agent (Groq) + SQL tools     │
   (chat)         │ 02 Fetch         RSS/Atom feeds → articles (every 30 min)    │
                  │ 03 Dispatcher    AI-selected newsletter at the chosen time   │ ───► Email
 Email link ────► │ 04 Unsubscribe   signed unsubscribe link (webhook)           │      (Mailpit)
                  │ 05 Maintenance   GDPR purge (every night at 3 am)            │
                  └──────────────────────────────┬──────────────────────────────┘
                                                 │
                                           PostgreSQL
                         users · sessions · articles · send_log · rate_events · chat memory
```

| Service | Role | Access |
|---|---|---|
| **N8N** 2.46.4 | Workflow engine | http://localhost:5678 |
| **PostgreSQL** 16 | Application data | `localhost:5432` |
| **Mailpit** | Fake mailbox: catches every email sent | http://localhost:8025 |

All ports are bound to `127.0.0.1`: nothing is exposed to the network.

---

## Installation

### Prerequisites

- **Docker** with **Docker Compose v2** (`docker compose version`)
- A **Groq** API key (free): https://console.groq.com/keys
- A **Gemini** API key (free): https://aistudio.google.com/apikey

### One-command install

```bash
git clone -b main https://github.com/EpitechBachelorPromo2028/B-AIA-300-MPL-3-1-persona-7.git persona && cd persona
./install.sh
```

> The delivered version is on the **`main`** branch (`-b main`): the repository's default branch is not used.

The script:

1. checks Docker;
2. creates the `.env`: **generates every secret automatically** and only asks for the Groq and Gemini keys (hidden input);
3. starts the containers;
4. imports the credentials and the 5 workflows, then publishes them;
5. restarts N8N to activate them, and prints the useful URLs.

Then open http://localhost:5678 and **create your N8N account**: the workflows and credentials are already there, linked and active.

> **Windows**: run the script from **WSL** or **Git Bash** (Docker Desktop already runs on WSL).
> An existing `.env` is never overwritten; running the script again re-imports the workflows (it asks for confirmation first).

<details>
<summary><b>Manual installation (without the script)</b></summary>

```bash
cp .env.example .env        # then replace every CHANGE_ME (secrets: openssl rand -hex 32)
docker compose up -d

docker compose exec n8n n8n import:credentials --input=/import/credentials.json
docker compose exec n8n n8n import:workflow --separate --input=/import/workflows
for id in PiMOOTcF8sijnEKG j08b5Z6KGjzpzgIN rMNOJbl5Y1v02is0 dMoQ24K825ea65oo ZwlePvjEhHxKQyyF; do
  docker compose exec n8n n8n publish:workflow --id=$id
done
docker compose restart n8n
```

</details>

---

## Configuration

All configuration lives in the **`.env`** file (never committed). N8N credentials are imported **empty** and receive their values from the `.env` at startup (`CREDENTIALS_OVERWRITE_DATA`): no secret is typed into the interface or stored in the exported workflows.

| Variable | Role |
|---|---|
| `TZ` | Server time zone |
| `N8N_ENCRYPTION_KEY` | Encrypts the credentials stored by N8N. **Never change it after the first start** |
| `PERSONA_SIGNING_SECRET` | Signs (HMAC) the login codes |
| `PERSONA_LINK_SECRET` | Signs (HMAC) the unsubscribe links |
| `WEBHOOK_URL` | Public URL of N8N, used in the links inside emails |
| `GROQ_API_KEY` | Chatbot model (`openai/gpt-oss-120b` through Groq) |
| `GEMINI_API_KEY` | Article selection and newsletter introduction (`Gemini 3.5 Flash-Lite`) |
| `POSTGRES_USER` / `POSTGRES_PASSWORD` / `POSTGRES_DB` | Database |

> **Important:** after any change to the `.env`, run **`docker compose up -d`**. A plain `restart` does not reload the file.

**Using a real SMTP server** instead of Mailpit: edit the `"smtp"` block of `CREDENTIALS_OVERWRITE_DATA` in `docker-compose.yml` (`host`, `port`, `secure`, `user`, `password`).

---

## Usage

### The chat

Open the public chat: **http://localhost:5678/webhook/e4da49cb-1dd5-44af-af4a-5bcf6eb4d2e9/chat**

> A showcase page is also available at **http://localhost:8080** (animated background). It is only a different look for the same chat: it sends the messages to the same N8N webhook and contains no logic.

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

The agent replies in the user's language. Once logged in, it can:

| Request (examples) | Effect |
|---|---|
| "what are my settings?" | Shows topics, delivery time and time zone |
| "add artificial intelligence", "remove ransomware" | Updates the topics |
| "send it at 6:30pm instead" | Updates the time (and the time zone if a city is given) |
| "I prefer technical articles, no crypto" / "clear my preferences" | Updates the content preferences (300 characters max) |
| "unsubscribe me" / "subscribe me again" | Stops / resumes deliveries, the account is kept |
| "send me my data" | Full export by email (right of access) |
| "supprimer mon compte" | Deletes the account and all its data (this exact phrase is required) |
| "log me out" | Ends the session |

> The consent keyword (`J'ACCEPTE`) and the deletion phrase (`supprimer mon compte`) are fixed and checked by the workflow, not by the AI.
>
> Topics are stored as **English keywords** (the agent translates them): `ai`, `climate`, `football`, `ransomware`, `space`... They are searched as whole words, plurals included, in the title and summary of articles.

### How the newsletter is built

1. **Collection** (every 30 minutes): the feeds are downloaded, HTML is removed, only `http(s)` links are kept, duplicates are ignored.
2. **Candidates** (SQL): articles from the last 48 hours that the user has not received yet and that contain at least one of their topics, ranked by number of matched topics, then by date (max 5 per source, 30 candidates).
3. **Selection** (AI): Gemini picks 6 to 10 articles among the candidates, following the user's preferences, with every topic represented and one article per event, and writes a 2-3 sentence introduction. It only returns the **numbers** of the chosen candidates: it cannot invent an article or a link.
4. **Fallback**: if the AI fails or returns an invalid answer, the 10 first candidates are sent, without introduction.

### Unsubscribing from an email

Every newsletter contains an **"unsubscribe"** link. It opens a confirmation page: the unsubscription only happens when the button is clicked (so antivirus and mail filters that open links automatically never unsubscribe anyone).

---

## Testing a newsletter delivery

No need to wait until tomorrow: set the delivery time **2 minutes from now**.

1. **Fill the articles**: open the **02 Fetch** workflow and click *Execute workflow* (otherwise it runs by itself every 30 minutes).
2. **In the chat**, log in, then set:
   - topics: a few English keywords, e.g. `ai, climate, football`;
   - time: **current time + 2 minutes**, e.g. "send it at 2:32pm".
3. **Wait**: the dispatcher checks every minute. The newsletter arrives in **Mailpit** (http://localhost:8025).
4. **Click "unsubscribe"** in the email to test the unsubscription.

To **test again right away** (normally one newsletter per day, and an article is never sent twice), reset the delivery history and set the delivery time to now:

```bash
docker compose exec postgres psql -U persona -d persona -c "UPDATE users SET last_sent_on = NULL, send_time = (now() AT TIME ZONE timezone)::time; DELETE FROM send_log;"
```

The dispatcher sends it within a minute (or click *Execute workflow* in **03 Dispatcher**).

> No newsletter? Check that at least one article from the last 48 hours contains one of your topics and was not already sent to you, that the chosen time passed less than 15 minutes ago, and that you are not unsubscribed. In **03 Dispatcher** > *Executions*, the `selection` field of *Build email* shows whether the AI (`ia`) or the fallback (`sql`) chose the articles.

---

## Security

**Authentication**
- State machine in the database (`anonymous → awaiting_code → awaiting_consent → authenticated`): the **workflow** decides who is logged in, never the AI.
- 6-digit code drawn with `crypto.randomInt`, stored only as an **HMAC-SHA256**, valid for **10 minutes**, **5 attempts** max, constant-time comparison.
- Same reply whether or not the email has an account: nobody can find out who is registered.

**Abuse protection**
- 10 messages per minute per session, 3 codes per 15 minutes per email.
- Sanitized input (control characters, max length, session id format).

**AI agent**
- The AI only acts through **fixed SQL tools**: the user id comes from the session, **never from the AI**. It therefore cannot read or modify another account, nor grant itself privileges.
- Values proposed by the AI (topics, preferences, time, time zone) are **validated in SQL**.
- Preferences only guide the article selection: they cannot change the rules or the format of the newsletter.
- Account deletion requires the exact phrase, checked in SQL against the user's own message.
- User messages and article titles are treated as **data**, not instructions (prompt injection resistance).
- Conversation memory isolated per account **and** per session, erased on logout.

**Emails and links**
- Unsubscribe link signed (HMAC of the account id), checked in constant time; changes only through **POST**.
- Article content escaped in the email HTML (no script injection).
- The AI that selects articles only returns candidate numbers, checked by the workflow: it cannot add an article or a link. Article content is passed as data between tags, never as instructions.

**Secrets**
- All in the `.env`, randomly generated by the script, **one secret per purpose**.
- No secret in the repository, in the N8N interface or in the exported workflows.

---

## GDPR

### Stored data

| Data | Purpose | Retention |
|---|---|---|
| Email | Identify the account, send the newsletter | Until the account is deleted |
| Topics, preferences, time, time zone | Personalize the newsletter | Until the account is deleted |
| Consent date | Proof of consent | Until the account is deleted |
| Login code (hashed) | Login | 10 minutes |
| Session | Know who is talking in the chat | 24 hours, then purged |
| Chat messages (memory) | Conversation context | For the duration of the session |
| Abuse-protection events | Rate limiting | 1 day |
| Delivery history | Delivery tracking | Anonymized when the account is deleted |
| N8N execution history | Debugging | 72 hours |
| Incomplete account (no topics or no time) | - | Deleted after 7 days |

The purge runs every night in the **05 Maintenance** workflow.

### User rights (all from the chat)

| Right | How |
|---|---|
| Consent | Explicit ("J'ACCEPTE") before any account creation, timestamped |
| Access / portability | "send me my data" → JSON export by email |
| Rectification | Change topics, preferences, delivery time, time zone |
| Objection | Unsubscribe (chat or link in every email) |
| Erasure | "supprimer mon compte" → account, sessions, memory and events deleted |

### Sub-processors

| Service | Data sent |
|---|---|
| **Groq** (United States) | Chat messages and profile (topics, preferences, time, time zone). **Never the email** |
| **Google Gemini** | Article titles and summaries, and the user's topics and preferences. **Never the email** or any identifier |

> For a deployment in Europe: inform users of these transfers outside the EU (standard contractual clauses) or switch to models hosted in the EU.

---

## Troubleshooting

| Problem | Solution |
|---|---|
| A change in the `.env` is ignored | `docker compose up -d` (not `restart`) |
| *Workflow is not active and cannot be executed* | The modified workflow was not republished: click **Publish** |
| A change in N8N does not apply to the chat or the webhook | Automatic executions use the **published** version: republish |
| Port already in use (5678, 5432, 8025, 8080) | Stop the service using it, or change the port in `docker-compose.yml` |
| No email received | Every email is caught by Mailpit: http://localhost:8025 |
| Start from scratch | `docker compose down -v` then `./install.sh` (**erases all data**) |

---

## Project structure

```
.
├── install.sh              # one-command installation
├── docker-compose.yml      # N8N + PostgreSQL + Mailpit
├── .env.example            # configuration template (no secrets)
├── db/
│   └── init.sql            # database schema (created on first start)
├── n8n/
│   └── credentials.json    # empty credentials with fixed IDs (filled from the .env)
└── workflows/
    ├── 01-chat.json        # chatbot, authentication, AI agent, GDPR tools
    ├── 02-fetch.json       # RSS feed collection
    ├── 03-dispatcher.json  # newsletter delivery
    ├── 04-unsubscribe.json # unsubscribe link
    └── 05-maintenance.json # daily GDPR purge
```
