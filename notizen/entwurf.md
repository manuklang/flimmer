# Flimmer – VJ-App für macOS

**Wozu:** Ein Programm, das Clips mischt und Live-Visuals erzeugt. Vorbild sind die Poster zu OSVJ und Visual LAB.
Eigener Code, eigener Name; es wird nichts aus den Vorbildern übernommen.

## Stufen
1. **Diese Version:** Mediathek, 8 Live-Effekte (Rauch, Feuer, Wasser, Blasen, Matrix-Regen, Tunnel, Text, Logo),
   Vorschau + Live, Raster 4 Ebenen × 8 Spalten, Deckkraft, 11 Mischmodi, A/B-Regler, BPM-Tap,
   Strobo/Glitch/Neon je Ebene, randlose Vollbild-Ausgabe, speicherbare Projekte.
2. Danach: LED-Wand-Planer (P1.25–P10, Verkabelung, Testbild), Ausgabe-Mapping, DMX über Art-Net.
3. Zuletzt: NDI, Syphon, RTMP, vier Ecken, USB-DMX.

**Nicht geplant:** DXV3. Stattdessen H.264, HEVC und ProRes über AVFoundation.

## Regeln
- macOS 13+, Apple Silicon und Intel, Deutsch, ohne Xcode baubar (Command Line Tools), keine Fremdpakete
  außer dem mitgelieferten Quelltext von Syphon (`Vendor/`).
- Klick auf einen Clip zeigt ihn in der Vorschau, Doppelklick oder „Live schalten“ bringt ihn auf Sendung.
- Ein neuer Clip ersetzt den alten erst, wenn sein erstes Bild da ist (keine schwarzen Lücken).
- A/B-Regler: In der Mitte sind beide Seiten voll sichtbar, an den Enden nur noch eine.
- Fehlende Dateien stoppen nichts: Der Clip wird markiert und lässt sich neu zuordnen.
- Der Stand wird laufend gesichert und nach einem Neustart wiederhergestellt.
- Wird der Ausgabe-Bildschirm abgezogen, schließt die Ausgabe, statt auf den Hauptbildschirm zu springen.

## Wege
- **Swift + Metal, nativ (gewählt):** hardwarebeschleunigte Videos.
- Portierung der Vorbilder (Rust): zwei getrennte Programme, an Windows angepasst.
- Web-App in Hülle: schnell gebaut, aber schwächer bei ProRes, zweitem Bildschirm und Latenz.

## Stufe 2: LED-Wand und Licht
Oben im Fenster wechselt man zwischen **Mischen**, **LED-Wand** und **Licht**. Alles steht im selben Projekt.

- **Wand:** Pitch P1.25–P10, Modulmaß, Pixel je Modul (überschreibbar, maßgeblich ist das Datenblatt), Spalten × Reihen.
  Ergebnis: Maße, Auflösung, Gewicht, Leistung.
- **Verkabelung:** Daten- und Stromketten in Schlangenlinie. Eine Kette bildet immer ein Rechteck, weil Sendekarten die
  Last je Port oft nach dem umschließenden Rechteck rechnen. Richtwert 650.000 Pixel je Gigabit-Port (8 Bit, 60 Hz).
  Strom: 230 V, höchstens 80 % der Sicherung.
- **Schnitte:** Die Wand liegt pixelgenau oben links im Ausgabesignal. Ist sie breiter oder höher als das Signal, wird sie
  an Modulgrenzen geteilt. Schnitte lassen sich von Hand ändern.
- **Testbild:** zeigt Module mit Nummern statt des Livebilds.
- **Licht:** Geräte mit frei belegbaren Kanälen, 4 Gruppen mit Farbe, Ablauf, Bewegung und Strobo. „Livebild“ färbt die
  Lampen nach dem Videobild. Ausgabe über Art-Net (UDP 6454), 40-mal je Sekunde, standardmäßig aus.
- Überlappende oder über Kanal 512 reichende Geräte werden markiert; Letztere werden nicht gesendet.
- Beim Ausschalten und Beenden geht ein Bild mit Nullen hinaus, damit keine Lampe stehen bleibt.
- Projekte aus Stufe 1 lassen sich weiter öffnen.

## Stufe 3: Senden, vier Ecken, USB
- **Vier Ecken:** Jeder Schnitt kann vier Eck-Versätze in Pixeln haben. Umgeklappte Vierecke werden nicht angenommen.
  Ohne Versatz bleibt der Schnitt pixelgenau. Das Testbild wird genauso verzogen.
- **Livebild weitergeben:** Syphon, NDI (alle Bilder) und Stream (30 Bilder je Sekunde) bekommen das Livebild samt Blackout,
  nicht das Testbild. Ein langsamer Empfänger lässt Bilder aus, statt das Bild zu bremsen.
- **Stream:** eigener RTMP-Client, H.264 und AAC über macOS. Ist die Leitung zu langsam, fallen Bilder aus, dann folgt ein
  Vollbild. Nach einem Abriss neuer Versuch alle 3 Sekunden. Der Schlüssel liegt im Schlüsselbund, nie im Projekt.
- **NDI** wird zur Laufzeit geladen und wegen der Lizenz nicht mitgeliefert. **Syphon** ist eingebaut.
- **Eingänge:** Syphon- und NDI-Quellen sind Clips. Verschwindet die Quelle, bleibt das letzte Bild stehen.
- **USB-DMX:** ein Adapter, ein Universum. Adapter, Stream und Sendewege gehören zum Rechner, nicht zum Projekt.
