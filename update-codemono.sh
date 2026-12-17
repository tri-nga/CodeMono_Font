#!/bin/bash

set -euo pipefail

# ============================================================
# CodeMono Font Updater
# Repository: https://github.com/tri-nga/CodeMono_Font
# ============================================================

REPO="tri-nga/CodeMono_Font"
FONT_DIR="$HOME/Library/Fonts"

PLANS=(
    "CodeMono"
    "CodeMonoTerm"
    "CodeMonoExtended"
    "CodeMonoTermExtended"
)

NORMAL_STYLES=(
    "Regular"
    "Bold"
    "Italic"
    "BoldItalic"
)

EXTENDED_STYLES=(
    "Extended"
    "ExtendedBold"
    "ExtendedItalic"
    "ExtendedBoldItalic"
)

# Restituisce la lista dei file TTF attesi per il piano indicato
plan_font_files() {
    local plan="$1"
    local style
    if [[ "$plan" == *Extended ]]; then
        for style in "${EXTENDED_STYLES[@]}"; do
            printf '%s\n' "${plan}-${style}.ttf"
        done
    else
        for style in "${NORMAL_STYLES[@]}"; do
            printf '%s\n' "${plan}-${style}.ttf"
        done
    fi
}

# ------------------------------------------------------------
# Utility
# ------------------------------------------------------------

notify() {
    osascript -e "display notification \"$1\" with title \"CodeMono\""
}

error_exit() {
    notify "Aggiornamento fallito: $1"
    echo "ERRORE: $1" >&2
    exit 1
}

# ------------------------------------------------------------
# Controllo dipendenze
# ------------------------------------------------------------

if ! command -v curl >/dev/null 2>&1; then
    error_exit "curl non disponibile."
fi

if ! command -v unzip >/dev/null 2>&1; then
    error_exit "unzip non disponibile."
fi

# ------------------------------------------------------------
# Directory temporanea
# ------------------------------------------------------------

TMP_DIR="$(mktemp -d)"

cleanup() {
    rm -rf "$TMP_DIR"
}

trap cleanup EXIT

# ------------------------------------------------------------
# Recupera informazioni ultima release
# ------------------------------------------------------------

echo "Controllo ultima release..."

RELEASE_JSON="$TMP_DIR/release.json"

if ! curl -fsSL \
    -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/$REPO/releases/latest" \
    -o "$RELEASE_JSON"; then

    error_exit "impossibile raggiungere GitHub."
fi

VERSION="$(python3 -c '
import json
import sys

with open(sys.argv[1]) as f:
    data = json.load(f)

print(data["tag_name"])
' "$RELEASE_JSON")"

echo "Ultima versione disponibile: $VERSION"

# ------------------------------------------------------------
# Trova gli asset, scarica, estrae e verifica
# ------------------------------------------------------------

for plan in "${PLANS[@]}"; do
    ASSET_URL="$(python3 -c '
import json
import sys

plan = sys.argv[2]
with open(sys.argv[1]) as f:
    data = json.load(f)

for asset in data["assets"]:
    name = asset["name"]
    if name.startswith(f"{plan}-") and name.endswith("-unhinted.zip"):
        print(asset["browser_download_url"])
        break
' "$RELEASE_JSON" "$plan")"

    if [[ -z "$ASSET_URL" ]]; then
        error_exit "ZIP di $plan non trovato nella release $VERSION."
    fi

    ZIP_PATH="$TMP_DIR/${plan}.zip"
    EXTRACT_DIR="$TMP_DIR/${plan}"

    echo "Scarico $plan..."
    curl -fL "$ASSET_URL" -o "$ZIP_PATH"

    echo "Verifico ed estraggo $plan..."
    unzip -t "$ZIP_PATH" >/dev/null
    mkdir -p "$EXTRACT_DIR"
    unzip -q "$ZIP_PATH" -d "$EXTRACT_DIR"

    while IFS= read -r FONT_FILE; do
        if [[ ! -f "$EXTRACT_DIR/$plan/TTF-Unhinted/$FONT_FILE" ]]; then
            error_exit "font mancante nell'archivio $plan: $FONT_FILE"
        fi
    done < <(plan_font_files "$plan")
done

# ------------------------------------------------------------
# Crea directory font
# ------------------------------------------------------------

mkdir -p "$FONT_DIR"

# ------------------------------------------------------------
# Rimuove vecchie versioni e installa nuovi font
# ------------------------------------------------------------

echo "Rimuovo vecchie versioni..."
for plan in "${PLANS[@]}"; do
    while IFS= read -r FONT_FILE; do
        rm -f "$FONT_DIR/$FONT_FILE"
    done < <(plan_font_files "$plan")
done

for plan in "${PLANS[@]}"; do
    echo "Installo $plan..."
    while IFS= read -r FONT_FILE; do
        cp \
            "$TMP_DIR/$plan/$plan/TTF-Unhinted/$FONT_FILE" \
            "$FONT_DIR/$FONT_FILE"
    done < <(plan_font_files "$plan")
done

# ------------------------------------------------------------
# Notifica
# ------------------------------------------------------------

echo
echo "CodeMono $VERSION installato correttamente."

notify "Versione $VERSION installata."
