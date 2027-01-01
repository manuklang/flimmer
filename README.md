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

## Alles, was Flimmer kann

| Anschluss | rein | raus |
|---|:-:|:-:|
| Videos und Bilder | ● |  |
| Syphon | ● | ● |
| NDI® | ● | ● |
| Beamer, LED-Prozessor, zweiter Bildschirm |  | ● |
| RTMP und RTMPS (Livestream) |  | ● |
| Audioeingang (für den Stream) | ● |  |
| DMX über Art-Net |  | ● |
| DMX über USB-Adapter |  | ● |

### Mischen

| | |
|--:|---|
| **32** | Clip-Felder: 4 Ebenen mit je 8 Plätzen, dazu eine Mediathek ohne feste Grenze |
| **50** | Live-Effekte in 8 Gruppen, mit Suche. Jeder mit eigenen Farben, Stärke, Tempo und Größe. Den Rauch malst du mit der Maus |
| **7** | Farbpaletten: Neon, Feuer, Ozean, Grün, Magenta, Gold, Weiß |
| **5** | Textstile: LED, Neon, Titel, Welle, Glitch |
| **6** | Bewegungen für Bilder und Videos: Puls, Schweben, Drehen 2D, Drehen 3D, Abprallen, Glitch |
| **11** | Mischmodi: Normal, Addieren, Multiplizieren, Negativ multiplizieren, Überlagern, Abdunkeln, Aufhellen, Differenz, Ausschluss, Weiches Licht, Subtrahieren |
| **3** | Effekte je Ebene: Neon, Glitch und Strobo mit ½, 1, 2 oder 4 Blitzen je Taktschlag |
| **20–400** | BPM, eingetippt oder über „Tap“ mitgeklopft |
| **0–3** | faches Tempo je Clip, dazu Größe, Lautstärke und Bild füllen |
| **4K** | Livebild mit 3840 × 2160, wahlweise 1440p, 1080p oder 720p |
| **60** | Bilder je Sekunde, in 4K je nach Mac und Zahl der Ebenen. Vorschau und Livebild getrennt, A/B-Regler, Blackout |

### Alle 50 Live-Effekte

| | |
|--:|---|
| **Natur** | Rauch, Feuer, Wasser, Blasen, Blitze, Polarlicht, Schnee |
| **Tunnel** | Tunnel, Dreieck-Tunnel, Sechseck-Tunnel, Stern-Tunnel, Würfel-Tunnel, Wurmloch, Spirale, Neon-Korridor |
| **Geometrie** | Dreiecke, Waben, Würfelmuster, Moiré, Schleifen, Schachbrett, Spirograph, Drahtgitter |
| **Psychedelisch** | Kaleidoskop, Mandala, Plasma, Flüssige Farbe, Fraktal, Blüte, Hypnose, Lavalampe |
| **Licht** | Laser, Scheinwerfer, Discokugel, Bokeh, Lichtröhren, Strahlen |
| **Weltraum und Teilchen** | Sternenflug, Galaxie, Konfetti, Feuerwerk, Netzwerk, Herzen |
| **Retro und Technik** | Matrix-Regen, Synthwave, Equalizer, Oszilloskop, Bildstörung, Pixel |
| **Text und Logo** | Text |

### LED-Wand und Projektion

| | |
|--:|---|
| **13** | Pixelabstände von P1.25 bis P10, das Modulmaß ist frei einstellbar |
| **4096** | Module höchstens, als Raster von bis zu 64 × 64 |
| **8** | Kabelwege: Start in jeder der 4 Ecken, reihen- oder spaltenweise. Plan als PNG sichern |
| **650.000** | Pixel je Datenport als Richtwert, änderbar. Flimmer teilt die Ketten danach ein |
| **80 %** | der Sicherung werden je Stromkreis verplant, gerechnet mit 230 V |
| **4** | Signalgrößen: 1920 × 1080, 1920 × 1200, 2560 × 1440, 3840 × 2160 |
| **4** | Ecken je Schnitt frei verziehbar, mit Maus oder auf den Pixel genau. So viele Schnitte, wie du brauchst |
| **4** | Drehungen je Schnitt: 0°, 90°, 180° und 270°, mit eigenem Bildausschnitt |
| **1** | Testbild mit Modulnummern, Farben und Kreis, passend zu Aufteilung und Ecken |

### Senden und empfangen

| | |
|--:|---|
| **NDI®** | Livebild mit bis zu 60 Bildern je Sekunde an Geräte im Netzwerk, und NDI-Quellen als Clip herein. Braucht die kostenlose NDI-Laufzeit |
| **Syphon** | Livebild an Programme auf demselben Mac, etwa OBS, Resolume oder MadMapper, und deren Bild als Clip herein. Eingebaut |
| **RTMP** | und RTMPS direkt aus Flimmer: YouTube, Twitch, Facebook oder ein eigener Server |
| **720p–4K** | Bildgröße des Streams, unabhängig vom Livebild |
| **2500–35000** | kbit/s in 7 Stufen, H.264 mit 30 Bildern je Sekunde |
| **48 kHz** | Stereoton als AAC vom Audioeingang des Macs, oder stumm |
| **3 s** | bis zum neuen Versuch, wenn die Verbindung abreißt. Ist die Leitung zu langsam, fallen einzelne Bilder aus |
| **3 Wege** | gleichzeitig, auch ohne angeschlossenen Ausgabe-Bildschirm. Der Streamschlüssel liegt im Schlüsselbund |

### Licht

| | |
|--:|---|
| **512** | DMX-Kanäle je Universum, bei Art-Net in den Universen 0 bis 32767 |
| **40** | Aktualisierungen je Sekunde, beim Beenden gehen die Lampen aus |
| **2** | Wege: Art-Net übers Netzwerk oder USB-Adapter (DMX USB Pro und Open DMX, je Adapter ein Universum) |
| **6** | Geräteprofile: vier PAR-Arten, Dimmer und Moving Head |
| **14** | Kanalfunktionen zum freien Belegen, von Dimmer und Farben über UV und Strobo bis Pan und Tilt |
| **4** | Gruppen mit eigener Farbe, Helligkeit, Tempo und Strobo, dazu ein Master und „Licht aus“ |
| **6** | Abläufe: Feste Farbe, Livebild, Regenbogen, Lauflicht, Wechsel, Puls |
| **3** | Bewegungen für Moving Heads: Kreis, Acht, Schwenk |

### Dateien und Bedienung

| | |
|--:|---|
| **3** | Videoformate: MOV, MP4, M4V mit H.264, HEVC oder ProRes |
| **7** | Bildformate: PNG, JPG, HEIC, TIFF, GIF (Standbild), BMP, WebP |
| **6** | Seiten Einstellungen in einem Fenster (⌘,): Mischen, Ausgabe, LED-Wand, Licht, Senden, Tasten. Das Wichtigste auch in der Menüleiste |
| **8** | Tasten ⌘1 bis ⌘8 starten ganze Spalten, dazu Tasten für Live, Blackout, Licht aus, Takt und Ausgabe |
| **1** | Projektdatei für alles: Clips, Wand, Schnitte und Licht. Der Stand wird laufend gesichert |
| **macOS 13** | oder neuer, auf Apple Silicon und Intel. Deutsch, kostenlos, offener Quellcode |

## Selbst bauen

Einmalig die Command Line Tools installieren (`xcode-select --install`), dann:

```bash
git clone https://github.com/manuklang/flimmer && cd flimmer
./build.sh
open build/Flimmer.app
```

## Einstellungen

Das Zahnrad oben rechts, *Flimmer > Einstellungen…* oder ⌘, öffnen ein Fenster mit allen Einstellungen: Mischen, Ausgabe, LED-Wand, Licht, Senden und eine Liste der Tasten.
Es zeigt dieselben Werte wie das Hauptfenster; Änderungen gelten sofort. Häufige Schalter stehen auch in den Menüs „Clip“, „Ausgabe“, „Licht“ und „Senden“.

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
| ⌘, | Einstellungen |
| ⌥⌘1–⌥⌘4 | Bereich wechseln: Mischen, LED-Wand, Licht, Senden |
| ⌘↩ | Vorschau live schalten |
| ⌘1–⌘8 | ganze Spalte starten |
| ⌘B | Blackout (Bild) |
| ⇧⌘B | Licht aus |
| ⌘T | Takt tippen |
| ⇧⌘F | Ausgabe ein/aus |

Projekte sichern als `.flimmer`. Darin stehen nur die Dateipfade: Verschobene Medien ordnest du mit „Datei suchen“ neu zu.
Der aktuelle Stand wird zusätzlich laufend gesichert und beim nächsten Start wiederhergestellt.

**Achtung:** Strobo kann epileptische Anfälle auslösen.

## Prüfen

`build/Flimmer.app/Contents/MacOS/Flimmer --selftest ordner` prüft Logik, Mischformeln, alle Effekte,
Videowiedergabe, Wandplan, Schnitte, vier Ecken, Art-Net, USB-DMX, Syphon und NDI. `--streamtest server schlüssel` sendet zehn Sekunden an einen RTMP-Server. `node tools/preview.js bild.png` zeichnet die Effekte ohne Mac im Browser, `--webseite` erneuert das Übersichtsbild.

## Veröffentlichen

Neue Versionsnummer in `Info.plist` eintragen und auf `main` bringen: GitHub baut, prüft und veröffentlicht dann `Flimmer.dmg`.
Die Webseite liegt in `docs/`. Nach Änderungen an den Effekten `node tools/webseite.js` ausführen.

## Fremder Code

Flimmer enthält Teile des Syphon-Frameworks (BSD-Lizenz, siehe `Vendor/`). NDI wird nicht mitgeliefert.
NDI® ist eine eingetragene Marke der Vizrt NDI AB, [ndi.video](https://ndi.video).
