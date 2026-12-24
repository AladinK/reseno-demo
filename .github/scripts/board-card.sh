#!/usr/bin/env bash
# Pravi jednu karticu na rešeno boardu za svaki push na main.
# Ulaz (env): BOARD_KEY, REPO, MESSAGE, COUNT, SHA; opciono BOARD_LIST, API.
set -euo pipefail
API="${API:-https://board.reseno.it/api/v1}"
BOARD_LIST="${BOARD_LIST:-Done}"

if [ -z "${BOARD_KEY:-}" ]; then
  echo "::warning::Secret RESENO_BOARD_KEY nije podešen, kartica nije napravljena."
  exit 0
fi

call() { curl -sS --fail-with-body -m 30 -H "Authorization: Bearer $BOARD_KEY" "$@"; }

# Ponavlja samo čitanje; upis se ne ponavlja da ne bi nastale duple kartice.
board=$(call --retry 4 --retry-all-errors "$API/board")
# Nalazi kolonu po imenu, gde god da je u odgovoru.
list_id=$(jq -r --arg n "$BOARD_LIST" '
  [.. | objects | select(has("id"))
   | select(((.name? // .title?) | strings | ascii_downcase) == ($n | ascii_downcase))
   | select(has("list_id") | not) | .id] | first // empty' <<<"$board")
if [ -z "$list_id" ]; then
  echo "::error::Kolona \"$BOARD_LIST\" nije nađena na boardu."
  exit 1
fi

title="${REPO##*/}: ${MESSAGE%%$'\n'*}"
if [ "${COUNT:-1}" -gt 1 ]; then title="$title (+$((COUNT - 1)))"; fi
title="$title [${SHA:0:7}]"

jq -n --arg l "$list_id" --arg t "$title" '{list_id: $l, title: $t}' |
  call -X POST "$API/cards" -H "Content-Type: application/json" --data-binary @- >/dev/null
echo "Kartica napravljena: $title"
