#!/usr/bin/env bash
# Met à jour la version d'essai sur l'hébergement Infomaniak (à lancer en SSH, dans le dossier du site).
# Puis : Manager Infomaniak > le site Node.js > Redémarrer.
set -euo pipefail
cd "$(dirname "$0")/.."
git fetch -q origin phase1/squelette-astro
git checkout -q phase1/squelette-astro
git reset -q --hard origin/phase1/squelette-astro
npm ci --no-audit --no-fund
npm run build
echo "Construit. Redémarrez le site dans le Manager Infomaniak."
