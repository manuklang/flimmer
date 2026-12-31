# Flimmer (Stufe 1) – Plan

**Spec:** `notizen/entwurf.md`

**Aufbau:** UI ändert `Project` (Werttyp) → `Engine` bekommt eine Kopie → `FrameRenderer` rendert auf eigenem
Thread → Monitore und Ausgabe zeigen dieselben Texturen. Shader werden beim Start aus Quelltext übersetzt.

- [x] `Model.swift`: Projekt, Ebenen, Clips, Tap-Tempo, A/B-Kurve – ohne UI-Abhängigkeit
- [x] `Resources/*.metal`: Effekte (auch als GLSL prüfbar), Mischen, Flüssigkeit
- [x] `GPU.swift`, `Fluid.swift`, `ClipRuntime.swift`, `FrameRenderer.swift`, `Engine.swift`
- [x] `AppState.swift`, `Views*.swift`, `Output.swift`, `App.swift`
- [x] `SelfTest.swift`: `Flimmer --selftest <ordner>` prüft Logik, Mischformeln, alle Effekte, Bild und Video
- [x] `build.sh`, GitHub-Workflow auf macOS, README

**Besonders prüfen:** fehlende Datei · Clip-Wechsel ohne Lücke · defekte Projektdatei · Tap nach langer Pause ·
Bildschirm abgezogen

## Stufe 2: LED-Wand und Licht

- [x] `Wall.swift`: Wand, Ketten, Schnitte, Testbild · `WallView.swift`: Plan, Ausgabesignal, PNG
- [x] `Light.swift`: Geräte, Gruppen, DMX-Werte, Art-Net-Versand · `LightView.swift`
- [x] Ausgabe zeichnet Schnitte oder Testbild; Projekte aus Version 1 lassen sich weiter öffnen
- [x] Selbsttest: Ketten, Aufteilung, pixelgenaue Lage, Drehung, DMX-Werte, Paket, Versand, Lampen aus beim Beenden

**Noch an echter Technik prüfen:** LED-Prozessor · Art-Net-Adapter · zweiter Bildschirm

## Stufe 3: Senden, vier Ecken, USB

- [x] `LiveOutputs.swift`: Livebild an Syphon, NDI und Stream · `SendView.swift`
- [x] `Stream.swift`: RTMP, H.264, AAC · `NDI.swift` · `Syphon.swift`, `SyphonBridge.m`, `Vendor/Syphon`
- [x] `Wall.swift`: Eck-Versätze, Homographie · Griffe in `WallView.swift`
- [x] `USBDMX.swift`: DMX USB Pro und Open DMX
- [x] Tests: ffmpeg als Server, NDI und Syphon senden und empfangen, USB über einen Pseudo-Anschluss

**Noch an echter Technik prüfen:** USB-Adapter beider Bauarten · YouTube, Twitch, Facebook · Mikrofon · NDI zwischen zwei Rechnern
