#!/bin/bash
# Schreibt ein Bild als Base64 in GitHub-Anmerkungen: annotate.sh bild breite
for Q in 70 55 40 30 20 10; do
  sips -Z "$2" -s format jpeg -s formatOptions $Q "$1" --out /tmp/a.jpg >/dev/null
  [ "$(stat -f %z /tmp/a.jpg)" -lt 59000 ] && break
done
# höchstens 10 Anmerkungen je Art und Schritt
base64 -i /tmp/a.jpg | tr -d '\n' | fold -w 4000 | awk -v n="$(basename "${1%.*}").jpg" '{ k = "notice"; if (NR > 10) k = "warning"; printf("::%s title=%s.%d::%s\n", k, n, NR, $0) }'
