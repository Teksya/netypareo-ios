#!/bin/bash
# Les notes de la version en cours (MARKETING_VERSION de project.yml), tirées de Resources/changelog.json.
# Échoue si la version n'a pas d'entrée : chaque envoi doit avoir ses nouveautés écrites pour les utilisateurs.
set -euo pipefail

version=$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)"/\1/p' project.yml)
notes=$(jq -r --arg v "$version" '.[] | select(.version == $v) | .items[] | "- " + .' Resources/changelog.json)
if [ -z "$notes" ]; then
    echo "Pas de nouveautés pour la version $version dans Resources/changelog.json" >&2
    exit 1
fi
echo "VERSION=$version"
printf '%s\n' "$notes"
