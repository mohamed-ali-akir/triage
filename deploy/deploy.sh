#!/usr/bin/env bash
# Runs ON THE SERVER of the public demo, after the commit was pushed to ~/triage-demo.git and the
# assets were copied to ~/triage-demo/public/build (see .github/workflows/deploy-demo.yml and
# docs/DEPLOIEMENT_DEMO.md). It only ever installs the demo: it refuses a .env without
# DEMO_MODE=true, and the reset refuses any database but the one named by DEMO_DATABASE.
set -euo pipefail

app="$HOME/triage-demo"
cd "$app"

git --git-dir="$HOME/triage-demo.git" --work-tree="$app" checkout -f main

if [ ! -f .env ]; then
    cp deploy/env.demo .env
    echo ">> .env créé depuis deploy/env.demo : remplissez-le (docs/DEPLOIEMENT_DEMO.md, étape 4), puis relancez." >&2
    exit 1
fi

# This script erases the database below: never on anything but the demo.
if ! grep -qE '^DEMO_MODE=(true|1|on|yes)$' .env; then
    echo ">> Refusé : le .env du serveur n'a pas DEMO_MODE=true. Ce script ne déploie que la démo." >&2
    exit 1
fi

mkdir -p storage/framework/{cache,sessions,views} storage/logs bootstrap/cache

composer install --no-dev --optimize-autoloader --no-interaction --no-progress

# Only once: a new key would log every visitor out, nothing more (the demo stores no secret).
grep -qE "^APP_KEY=[\"']?base64:" .env || php artisan key:generate --force

# Checked BEFORE anything is erased: debug off, HTTPS, secure cookie, no known password, nothing
# sent, simulated AI. A wrong .env stops the script while the database is still intact.
php artisan config:clear && php artisan triage:check-deployment
# Fresh tables and fictional data at each deployment: the demo keeps nothing, and its schema always
# matches the code. Refused unless DEMO_MODE is on and the database is the one of DEMO_DATABASE.
php artisan triage:demo-reset
php artisan optimize

# Final check, on the cached configuration.
php artisan triage:check-deployment

echo ">> Démo à jour"
