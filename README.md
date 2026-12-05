# Chordling

Ein Akkord-Synthesizer fürs iPhone (Querformat, iOS 17+), gebaut mit SwiftUI und AVAudioEngine.
Sieben Pads spielen die Akkorde der gewählten Tonart, ein Joystick formt sie um.

## Funktionen

- 7 Akkord-Pads (Stufen I bis VII) in allen 12 Tonarten, Dur oder Moll
- Joystick mit 8 Richtungen: 7, 9, sus4, sus2, Power-Chord, weite Lage, Dur/Moll tauschen, Oktave hoch
- Spielmodi: Akkord, Mono (mit Gleiten) und Arpeggiator (zufällige Reihenfolge, einstellbares Tempo)
- 17 eigene Sounds aus der eingebauten Synth-Engine (Subtraktiv, Supersaw, FM, Karplus-Strong, Orgel), jeder mit eigenem Filter, Hall und Delay
- Looper: 1, 2, 4 oder 8 Takte, Metronom, bis zu 3 Spuren mit eigener Lautstärke, Rückgängig
- Bibliothek: Loops speichern, umbenennen, laden und als WAV teilen
- MIDI-Ausgang: virtuelle Quelle "Chordling" für andere Apps und Ausgabe an alle verbundenen Geräte (z.B. Mac per USB)

## Bauen

1. `Chordling.xcodeproj` in Xcode 16 oder neuer öffnen
2. Unter Signing & Capabilities dein Team auswählen
3. Auf dem iPhone starten (im Simulator geht es auch, MIDI und Haptik aber nur eingeschränkt)

## Aufbau

- `Chordling/Model`: Musiktheorie, Sounds (Patches), Loop-Bibliothek
- `Chordling/Audio`: DSP-Bausteine, Stimmen, `SynthCore` (Takt, Looper, Arp, Metronom), AVAudioEngine-Anbindung, MIDI, WAV-Export
- `Chordling/UI`: SwiftUI-Oberfläche
