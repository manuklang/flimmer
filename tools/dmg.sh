#!/bin/bash
# Packt build/Flimmer.app in build/Flimmer.dmg und prüft das Ergebnis. Vorher ./build.sh ausführen.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -f build/Flimmer.dmg; D=$(mktemp -d)     # nicht im Projekt: In „Dokumente“ hängt macOS Angaben an, die die Signatur stören
ditto --norsrc --noextattr build/Flimmer.app "$D/Flimmer.app"
ln -s /Applications "$D/Programme"
cat > "$D/Zuerst lesen.txt" <<'T'
Flimmer installieren

1. Flimmer auf den Ordner „Programme“ ziehen.
2. Flimmer im Ordner „Programme“ öffnen. Der Mac meldet, dass er die App nicht überprüfen kann. „Fertig“ drücken.
3. Systemeinstellungen > Datenschutz & Sicherheit öffnen, nach unten scrollen und bei Flimmer „Dennoch öffnen“ drücken.

Schritt 3 ist nur beim ersten Mal nötig: Flimmer ist nicht mit einem kostenpflichtigen Apple-Entwicklerkonto signiert.
T
hdiutil create -volname Flimmer -srcfolder "$D" -fs HFS+ -format UDZO -ov build/Flimmer.dmg >/dev/null
rm -rf "$D"
M=$(mktemp -d); hdiutil attach build/Flimmer.dmg -nobrowse -readonly -mountpoint "$M" >/dev/null
trap 'hdiutil detach "$M" -force >/dev/null' EXIT
codesign --verify --deep --strict "$M/Flimmer.app"
A=$(lipo -archs "$M/Flimmer.app/Contents/MacOS/Flimmer"); [[ $A == *arm64* && $A == *x86_64* ]]
[ "$(readlink "$M/Programme")" = /Applications ]
"$M/Flimmer.app/Contents/MacOS/Flimmer" --icon /tmp/dmg-icon.png     # startet auch aus dem Abbild
echo "Fertig: build/Flimmer.dmg ($(du -h build/Flimmer.dmg | cut -f1 | tr -d ' '))"
