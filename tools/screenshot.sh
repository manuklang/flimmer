#!/bin/bash
# Startet die App im Vorführmodus, macht ein Bildschirmfoto und schreibt es in die Anmerkungen: screenshot.sh name breite [optionen…]
cd "$(dirname "$0")/.."
APP=build/Flimmer.app/Contents/MacOS/Flimmer; N=$1; W=$2; shift 2
[ -x $APP ] || exit 0
$APP --demo "$@" >app.log 2>&1 & PID=$!
sleep 8
screencapture -x -t png "/tmp/$N.png" || true
kill -0 $PID || { echo "::error title=App::beendet: $(tail -c 800 app.log | tr '\n' ' ')"; exit 1; }
kill $PID || true
tools/annotate.sh "/tmp/$N.png" "$W"
