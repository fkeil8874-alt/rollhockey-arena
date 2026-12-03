# Rollhockey Arena – Godot-Projekt

## Am Handy spielen (Android)
1. `build/RollhockeyArena.apk` aufs Handy schicken (z. B. per Google Drive, Mail oder USB-Kabel).
2. Am Handy antippen → „Installieren“. Beim ersten Mal fragt Android, ob Apps aus dieser Quelle erlaubt sind → erlauben.
3. Spiel öffnen, Handy quer halten.

## Am Mac öffnen / weiterentwickeln
1. `Godot.app` in diesem Ordner öffnen (beim ersten Mal: Rechtsklick → Öffnen).
2. Im Projektmanager **Importieren** → diesen Ordner → `project.godot`.
3. Oben rechts ▶ (oder F5).

## Steuerung
- Handy: links ziehen = Joystick (ganz durchziehen = Sprint), rechts Knöpfe:
  - mit Ball: SCHUSS (halten = aufladen, Doppeltipp = Finte), SCHLENZEN (Doppeltipp = Zieher), PASS, TRICK
  - ohne Ball: STOCHERN, FEGEN (Richtung mit dem Joystick), WECHSEL
- Mac: WASD/Pfeile laufen, Shift Sprint, J/Leertaste Schuss, K Schlenzen, L Pass, U Trick, R Rückhand, Esc Pause

## Was drin ist
- Echte Spielerfiguren (Avatar mit Gesicht) mit Rollhockey-Bewegung: Abdruck, Übersetzen, Hockey-Stopp, Schuss- und Schlenzhaltung, Stochern/Fegen, Torwart-Butterfly, Jubel
- Kader 2026/27 (1. Bundesliga + Liga Placard), Rückennummer und Name auf dem Trikot
- Komplette Spiellogik aus der Web-Version: KI-Taktik (Zone/Mann/Pressing, Raute/Quadrat, Konter), Tricks, Direktabnahme, Fouls, Teamfouls, Penalty, direkter Freistoß, blaue/rote Karte, 45-Sekunden-Regel, Ausdauer und Wechsel, Golden Goal
- Halle mit Tribünen, Werbebanden, Licht und Schatten, Geräusche (Publikum, Pfiff, Schuss, Pfosten, Torhorn)

## Ordner
- `scripts/sim.gd` – Spiellogik · `scripts/player_model.gd` – Figuren/Bewegung · `scripts/rink.gd` – Halle
- `scripts/main.gd` – Kamera & Ablauf · `scripts/ui.gd` – Menüs/HUD · `scripts/touch_controls.gd` – Handy-Steuerung · `scripts/audio.gd` – Geräusche
- `tests/` – automatische Testspiele (nur für die Entwicklung)
