#!/usr/bin/env bash
# Persona - installation en une commande : ./install.sh
# Linux, macOS, et Windows (WSL ou Git Bash). Relancable sans risque pour le .env.
set -euo pipefail
cd "$(dirname "$0")"

step() { printf '\n\033[1;34m[%s/5] %s\033[0m\n' "$1" "$2"; }
ok()   { printf '  \033[32m✔\033[0m %s\n' "$1"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$1"; }
fail() { printf '\n  \033[31m✘ %s\033[0m\n\n' "$1"; exit 1; }

# 32 octets aleatoires en hexadecimal (64 caracteres)
secret() { head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n'; }

# Attend que N8N reponde (max ~2 min)
wait_n8n() {
  for _ in $(seq 1 60); do
    docker compose exec -T n8n wget -qO- http://localhost:5678/healthz >/dev/null 2>&1 && return 0
    sleep 2
  done
  fail "N8N ne repond pas. Regarde les logs : docker compose logs n8n"
}

printf '\n\033[1m🧠 Persona - installation\033[0m\n'

# ---------------------------------------------------------------------------
step 1 "Vérification de Docker"
command -v docker >/dev/null || fail "Docker n'est pas installé : https://docs.docker.com/get-docker/"
docker compose version >/dev/null 2>&1 || fail "Docker Compose v2 est introuvable (commande 'docker compose')."
docker info >/dev/null 2>&1 || fail "Docker est installé mais ne tourne pas. Lance Docker Desktop / le service docker."
ok "Docker et Docker Compose sont prêts"

# ---------------------------------------------------------------------------
step 2 "Fichier .env (secrets)"
if [ ! -f .env ]; then
  echo "  Pas de .env : on le crée et on génère les secrets pour toi."
  echo "  Il ne reste que les deux clés d'API à coller (la saisie est masquée)."
  read -r -s -p "  🔑 Clé Groq   (https://console.groq.com/keys)     : " GROQ_API_KEY; echo
  read -r -s -p "  🔑 Clé Gemini (https://aistudio.google.com/apikey) : " GEMINI_API_KEY; echo
  [ -n "$GROQ_API_KEY" ] && [ -n "$GEMINI_API_KEY" ] || fail "Les deux clés sont nécessaires (le chat utilise Groq, la newsletter Gemini)."

  N8N_ENCRYPTION_KEY=$(secret) PERSONA_SIGNING_SECRET=$(secret) PERSONA_LINK_SECRET=$(secret) \
  POSTGRES_PASSWORD=$(secret) GROQ_API_KEY=$GROQ_API_KEY GEMINI_API_KEY=$GEMINI_API_KEY \
  awk -F= '$2 == "CHANGE_ME" && ENVIRON[$1] != "" { print $1 "=" ENVIRON[$1]; next } { print }' \
    .env.example > .env
  chmod 600 .env
  ok ".env créé (4 secrets générés, clés d'API enregistrées)"
else
  ok ".env existant conservé"
fi
if grep -q '=CHANGE_ME' .env; then
  fail "Il reste des valeurs à remplir dans .env : $(grep '=CHANGE_ME' .env | cut -d= -f1 | tr '\n' ' ')"
fi

# ---------------------------------------------------------------------------
step 3 "Démarrage des conteneurs (N8N, Postgres, Mailpit)"
docker compose up -d
wait_n8n
ok "Tout tourne"

# ---------------------------------------------------------------------------
step 4 "Import des credentials et des workflows"
if [ -n "$(docker compose exec -T n8n n8n list:workflow 2>/dev/null | grep '|' || true)" ]; then
  warn "Des workflows existent déjà dans N8N : ceux du projet vont être réimportés"
  warn "et les modifications faites dans l'interface sur ces workflows seront écrasées."
  read -r -p "  Continuer ? [o/N] " answer
  [ "$answer" = "o" ] || [ "$answer" = "O" ] || fail "Installation annulée, rien n'a été importé."
fi
docker compose exec -T n8n n8n import:credentials --input=/import/credentials.json >/dev/null
ok "Credentials importées (vides : leurs secrets viennent du .env)"
docker compose exec -T n8n n8n import:workflow --separate --input=/import/workflows >/dev/null
ok "Workflows importés"

# Les IDs sont lus dans les JSON, rien n'est en dur ici
ids=$(docker compose exec -T n8n node -e '
  const fs = require("fs"), dir = "/import/workflows/";
  for (const f of fs.readdirSync(dir).filter(f => f.endsWith(".json")))
    console.log(JSON.parse(fs.readFileSync(dir + f)).id);')
for id in $ids; do
  docker compose exec -T n8n n8n publish:workflow --id="$id" >/dev/null
done
ok "Workflows publiés"

# ---------------------------------------------------------------------------
step 5 "Activation (redémarrage de N8N)"
docker compose restart n8n >/dev/null
wait_n8n
ok "Workflows actifs"

chat_id=$(docker compose exec -T n8n node -e '
  const w = JSON.parse(require("fs").readFileSync("/import/workflows/01-chat.json"));
  console.log(w.nodes.find(n => n.type.endsWith("chatTrigger")).webhookId);')

printf '\n\033[1;32m✅ Persona est installé !\033[0m\n\n'
echo "  1. Crée ton compte N8N  : http://localhost:5678"
echo "  2. Parle au chat        : http://localhost:5678/webhook/${chat_id}/chat"
echo "  3. Lis tes emails       : http://localhost:8025  (Mailpit, fausse boîte mail)"
echo "    (Page de démo du chat : http://localhost:8080)"
echo
