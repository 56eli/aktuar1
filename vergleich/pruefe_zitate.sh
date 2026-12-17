#!/usr/bin/env bash
set -u

md="${1:?Aufruf: $0 MARKDOWN [BASISVERZEICHNIS]}"
base="${2:-.review}"

if [ ! -f "$md" ]; then
  printf 'FEHLER: Markdown-Datei nicht gefunden: %s\n' "$md"
  exit 1
fi
if [ ! -d "$base" ]; then
  printf 'FEHLER: Basisverzeichnis nicht gefunden: %s\n' "$base"
  exit 1
fi

total=0
broken=0

while IFS= read -r token; do
  [ -n "$token" ] || continue

  inner="${token#\`}"
  inner="${inner%\`}"
  file="${inner%:*}"
  spec="${inner##*:}"
  start="${spec%%-*}"
  if [[ "$spec" == *-* ]]; then
    end="${spec#*-}"
  else
    end="$start"
  fi

  total=$((total + 1))
  full="$base/$file"

  if [ ! -f "$full" ]; then
    printf 'FEHLT %s: Datei nicht gefunden\n' "$inner"
    broken=$((broken + 1))
    continue
  fi

  lines=$(wc -l < "$full")
  lines="${lines//[[:space:]]/}"

  if [ "$start" -lt 1 ] || [ "$end" -lt "$start" ] || [ "$start" -gt "$lines" ] || [ "$end" -gt "$lines" ]; then
    printf 'BEREICH %s: Zeile %s-%s, Datei hat %s Zeilen\n' "$inner" "$start" "$end" "$lines"
    broken=$((broken + 1))
  fi
done < <(grep -oE '`[^`]+:[0-9]+(-[0-9]+)?`' "$md")

if [ "$broken" -gt 0 ]; then
  exit 1
fi

printf 'OK %d Zitate\n' "$total"
exit 0
