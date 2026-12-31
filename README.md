# Flimmer

VJ-App für den Mac: Videos und Bilder mischen, Live-Visuals erzeugen, auf Beamer oder LED-Wand ausgeben, live streamen
und das Licht dazu über Art-Net oder USB steuern.
Läuft ab macOS 13 auf Apple Silicon und Intel.

![Effekte](docs/flimmer-effekte.jpg)

**[Webseite](https://manuklang.github.io/flimmer/)** und **[Flimmer.dmg laden](https://github.com/manuklang/flimmer/releases/latest/download/Flimmer.dmg)**

## Installieren

1. `Flimmer.dmg` öffnen und Flimmer auf „Programme“ ziehen.
2. Flimmer starten. Der Mac meldet, dass er die App nicht überprüfen kann: „Fertig“ drücken.
3. Unter *Systemeinstellungen > Datenschutz & Sicherheit* bei Flimmer „Dennoch öffnen“ drücken (nur beim ersten Mal).

## Selbst bauen

Einmalig die Command Line Tools installieren (`xcode-select --install`), dann:

```bash
git clone https://github.com/manuklang/flimmer && cd flimmer
./build.sh
open build/Flimmer.app
```

## Bedienen

- **Clip ansehen:** ein Klick zeigt ihn in der Vorschau.
- **Clip live schalten:** Doppelklick, „Live schalten“ oder ⌘↩. Mit „Direktstart“ reicht ein Klick.
- **Raster füllen:** Effekte, Videos und Bilder auf ein Feld ziehen, auch direkt aus dem Finder. Oder auf „+“ klicken.
- **Ebenen:** Ebene 4 liegt oben, Ebene 1 unten. Rechts stellst du Mischmodus, Deckkraft, Neon, Glitch und Strobo ein.
- **A/B-Regler:** Ebenen einer Seite zuordnen und überblenden. In der Mitte sind beide Seiten voll sichtbar.
- **Rauch malen:** mit gedrückter Maus in Vorschau oder Livebild.
- **Takt:** dreimal oder öfter auf „Tap“ drücken. Tunnel, Puls und Strobo folgen dem Takt.
- **Ausgabe:** oben rechts den Bildschirm wählen. Auf dem Hauptbildschirm beendet Esc die Ausgabe.
  Sie läuft weiter, wenn du das Fenster schließt; über das Menü „Fenster“ holst du es zurück.

## LED-Wand

1. Oben auf **LED-Wand** wechseln, Pitch, Modulmaß, Spalten und Reihen einstellen.
2. **Pixel je Modul mit dem Datenblatt vergleichen**, ebenso Leistung und Gewicht: Die Vorgaben sind nur Platzhalter.
3. **Daten** und **Strom** zeigen die Verkabelung von vorn. „Plan sichern…“ legt sie als PNG ab.
4. Rechts die Größe wählen, die der LED-Prozessor bekommt, und „Wand automatisch aufteilen“ drücken.
5. „Testbild ausgeben“ zeigt auf dem Ausgabe-Bildschirm Modulnummern (Spalte·Reihe), Farben und einen Kreis.

Jeder Port und jeder Stromkreis versorgt ein Rechteck aus Modulen. Richtwerte: 650.000 Pixel je Gigabit-Port
(8 Bit, 60 Hz) und 80 % der Sicherung bei 230 V. Der Plan ersetzt keine Prüfung durch eine Elektrofachkraft.

## Schräge Projektion ausgleichen

1. Unter **LED-Wand** rechts bei „Schnitte“ auf „+“ drücken. Der erste Schnitt füllt das ganze Signal.
2. „Ecken verziehen“ einschalten und die vier Griffe an die Ecken der Leinwand ziehen. Für feine Schritte die Zahlen daneben benutzen.
3. „Testbild ausgeben“ hilft beim Ausrichten: Es wird genauso verzogen wie das Livebild.

Für LED-Wände die Ecken gerade lassen, sonst ist das Bild nicht mehr pixelgenau.

## Senden und empfangen

Unter **Senden** gibst du das Livebild weiter. Alle Wege laufen gleichzeitig und ohne Ausgabe-Bildschirm.

- **Livestream:** YouTube, Twitch, Facebook oder eigener RTMP-Server. Streamschlüssel eintragen, „Stream starten“.
  Ton kommt vom Audioeingang des Macs, sonst ist der Stream stumm. Reißt die Verbindung ab, verbindet Flimmer neu.
- **[Syphon](https://syphon.info):** für andere Programme auf demselben Mac, etwa OBS, Resolume oder MadMapper.
- **NDI®:** für Geräte im Netzwerk. Dafür einmalig die kostenlose [NDI-Laufzeit](https://ndi.link/NDIRedistV6Apple) installieren.

In die andere Richtung geht es auch: „Syphon oder NDI…“ in der Mediathek holt das Bild eines anderen Programms oder Geräts als Clip.

## Licht (DMX)

1. Unter **Licht** Geräte hinzufügen und die vorgeschlagene Startadresse am Scheinwerfer einstellen.
   Passt kein Profil, belegst du die Kanäle rechts einzeln nach der Anleitung des Geräts.
2. Weg wählen und „DMX senden“ einschalten.
   - **Art-Net:** IP-Adresse des Adapters eintragen (leer sendet an alle im Netz).
     Der Mac fragt beim ersten Mal nach dem Zugriff auf das lokale Netzwerk: erlauben.
   - **USB-Adapter:** Adapter einstecken und auswählen. „DMX USB Pro“ passt zu Geräten mit diesem Protokoll,
     „Open DMX“ zu einfachen Kabeln mit FTDI-Chip. Ein Adapter sendet ein Universum.
3. Je Gruppe Farbe, Ablauf, Strobo und Bewegung wählen. „Livebild“ färbt die Lampen passend zum Video.

Universen zählen ab 0, wie bei Art-Net üblich; manche Geräte zählen ab 1.

## Tasten

| Taste | Wirkung |
|---|---|
| ⌘↩ | Vorschau live schalten |
| ⌘1–⌘8 | ganze Spalte starten |
| ⌘B | Blackout (Bild) |
| ⇧⌘B | Licht aus |
| ⌘T | Takt tippen |
| ⇧⌘F | Ausgabe ein/aus |

Projekte sichern als `.flimmer`. Darin stehen nur die Dateipfade: Verschobene Medien ordnest du mit „Datei suchen“ neu zu.
Der aktuelle Stand wird zusätzlich laufend gesichert und beim nächsten Start wiederhergestellt.

**Formate:** Videos MOV, MP4, M4V (H.264, HEVC, ProRes), Bilder PNG, JPG, HEIC, TIFF, GIF (Standbild), BMP, WebP.

**Achtung:** Strobo kann epileptische Anfälle auslösen.

## Prüfen

`build/Flimmer.app/Contents/MacOS/Flimmer --selftest ordner` prüft Logik, Mischformeln, alle Effekte,
Videowiedergabe, Wandplan, Schnitte, vier Ecken, Art-Net, USB-DMX, Syphon und NDI. `--streamtest server schlüssel` sendet zehn Sekunden an einen RTMP-Server. `node tools/preview.js bild.png` zeichnet die Effekte ohne Mac im Browser.

## Veröffentlichen

Neue Versionsnummer in `Info.plist` eintragen und auf `main` bringen: GitHub baut, prüft und veröffentlicht dann `Flimmer.dmg`.
Die Webseite liegt in `docs/`. Nach Änderungen an den Effekten `node tools/webseite.js` ausführen.

## Fremder Code

Flimmer enthält Teile des Syphon-Frameworks (BSD-Lizenz, siehe `Vendor/`). NDI wird nicht mitgeliefert.
NDI® ist eine eingetragene Marke der Vizrt NDI AB, [ndi.video](https://ndi.video).
