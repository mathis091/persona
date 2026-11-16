-- Persona : schema de la base de donnees (execute automatiquement au 1er demarrage de Postgres)
-- RGPD : on ne stocke que le minimum (email, sujets, preferences, creneau, fuseau). Pas de compte sans consentement.

CREATE TABLE users (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email           TEXT NOT NULL,
    topics          TEXT[] NOT NULL DEFAULT '{}',
    -- souhaits libres sur le contenu (ex : "plutot technique, pas de crypto"), facultatif
    preferences     TEXT NOT NULL DEFAULT '' CHECK (char_length(preferences) <= 300),
    send_time       TIME,                           -- heure d'envoi souhaitee (heure locale du user)
    timezone        TEXT NOT NULL DEFAULT 'Europe/Paris',
    role            TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'admin')),
    consent_at      TIMESTAMPTZ NOT NULL,           -- preuve du consentement (RGPD)
    unsubscribed_at TIMESTAMPTZ,                    -- non NULL = plus aucun envoi
    last_sent_on    DATE,                           -- evite le double envoi le meme jour
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Un email = un compte, sans tenir compte des majuscules
CREATE UNIQUE INDEX users_email_unique ON users (lower(email));

-- Une ligne par conversation de chat = machine a etats de l'authentification.
-- Le statut n'est modifie QUE par le workflow, jamais par l'IA. C'est CETTE table qui dit qui parle.
CREATE TABLE sessions (
    session_id      TEXT PRIMARY KEY,               -- sessionId du Chat Trigger
    status          TEXT NOT NULL DEFAULT 'anonymous'
                    CHECK (status IN ('anonymous', 'awaiting_code', 'awaiting_consent', 'authenticated')),
    email           TEXT,                           -- email en cours de verification
    code_hash       TEXT,                           -- HMAC du code, jamais le code en clair
    code_expires_at TIMESTAMPTZ,
    attempts        INT NOT NULL DEFAULT 0,         -- bloque apres 5 essais
    user_id         UUID REFERENCES users(id) ON DELETE CASCADE,
    expires_at      TIMESTAMPTZ NOT NULL DEFAULT now() + interval '24 hours',
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- Garde-fou : impossible d'etre "authenticated" sans user
    CHECK (status <> 'authenticated' OR user_id IS NOT NULL)
);

CREATE TABLE articles (
    id           BIGSERIAL PRIMARY KEY,
    url_hash     TEXT NOT NULL UNIQUE,              -- sha256 de l'URL : dedoublonnage
    url          TEXT NOT NULL,
    title        TEXT NOT NULL,
    source       TEXT NOT NULL,
    description  TEXT,
    published_at TIMESTAMPTZ NOT NULL,
    fetched_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX articles_published ON articles (published_at DESC);

CREATE TABLE send_log (
    id            BIGSERIAL PRIMARY KEY,
    user_id       UUID REFERENCES users(id) ON DELETE SET NULL,
    sent_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    article_count INT NOT NULL,
    status        TEXT NOT NULL CHECK (status IN ('sent', 'error'))
);

-- Anti-abus : une ligne par action sensible (message de chat, demande de code...)
CREATE TABLE rate_events (
    id    BIGSERIAL PRIMARY KEY,
    key   TEXT NOT NULL,                            -- ex : 'chat:<session_id>' ou 'code:<email>'
    at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX rate_events_key_at ON rate_events (key, at DESC);
