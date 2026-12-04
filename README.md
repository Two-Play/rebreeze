# ReBreeze

Modernes, neutrales Dark Theme für KDE Plasma 6, basierend auf Breeze und
[Klassy](https://github.com/paulmcauley/klassy). Statt Breeze-Blaugrau gibt es
neutrales Anthrazit, dazu runde Ecken, Blur hinter Panel und Popups und klar abgestufte
Kontraste.

| Teil | Umsetzung |
|---|---|
| Farbschema | `colors/ReBreeze{Platin,Petrol,Bernstein,Eisblau}.colors`, erzeugt von `tools/gen-colors.py` |
| Fenster | Klassy-Deko, Preset „ReBreeze“ (Basis „Defenestrated 11“): Buttons mit voller Höhe rechts, Schließen beim Hover rot, 12 px Fensterradius, halbtransparente Titelleiste mit Blur |
| Auswahl und Ordner | Auswahl als gedämpfte Akzentfläche mit heller Schrift; Icon-Theme `ReBreeze` (Breeze Dark mit Ordnern in kräftiger Akzentfarbe, `tools/gen-icons.py`) |
| Bedienelemente | Klassy-Anwendungsstil, Radius 5 px (Checkboxen leicht abgerundet wie bei Windows 11, nicht rund), flache Buttons, Menüs mit 72 % Deckkraft und Blur |
| Panel und Popups | Plasma-Theme `rebreeze`: 14 px (Panel), 12 px (Popups), 8 px (Tooltips), Haarlinie, Schatten. Erzeugt von `tools/gen-plasma-svgs.py` |
| Layout (optional) | schwebendes Panel unten, Starter und Taskleiste mittig, Systemabschnitt rechts |
| Taskleiste | Windows-11-Indikatoren: aktive App mit abgerundetem Hintergrund und Akzent-Pille, laufende Apps mit grauer Pille (`tools/gen-plasma-widgets.py`) |
| Tray und Listen | Hover-Fläche abgerundet wie in der Taskleiste, geöffnetes Tray-Popup mit Akzent-Pille (`widgets/viewitem`, `widgets/tabbar`) |
| Ladeanzeige | kreisende Punkte statt Ring im Panel, hüpfendes App-Icon statt Lade-Cursor |
| Acryl-Blur | Panel, Startmenü und Popups durchscheinend mit dunkler Unterlage: über hellen Fenstern bleibt alles dunkel und lesbar |
| Lautstärke-Anzeige | eigenes OSD-QML (`osd/`, über einen QML-Suchpfad nur für den plasmashell-Dienst): Balken gleitet weich, Zahl zählt mit, Symbol federt. KWin-Skript setzt sie knapp über das Panel (mit Blur), KWin-Effekt `kwin/rebreeze-osd` blendet sie weich ein und aus |
| Klänge | drei Sound-Themes, komplett synthetisiert von `tools/gen-sounds.py` (numpy, ffmpeg), D-Dur-pentatonisch: `ReBreeze` (glas: weich, gläsern, kurz), `ReBreeze Tiefe` (tiefe: eine Oktave tiefer, warmer Mallet-Anschlag, Sub-Bass, breiter Chorus) und `ReBreeze Aura` (aura: im Stil der Windows-11-Klänge – weicher E-Piano-/Kalimba-Ton, eigene Melodien mit offenen Akkorden, luftige Fläche beim Anmelden). Auswahl mit `--sound glas\|tiefe\|aura` |
| Menü-Animation | KWin-Effekt `kwin/rebreeze-menus`: Kontext- und Aufklappmenüs (in allen Apps) rollen sich wie bei Windows 11 von der Kante am Mauszeiger aus auf (aus der Taskleiste nach oben, sonst nach unten); beim Schließen schnelles Ausblenden |
| Starter zentrieren | KWin-Skript `kwin/rebreeze-center-launcher`: schiebt das Startmenü beim Öffnen exakt in die horizontale Bildschirmmitte |

## Voraussetzungen

Plasma 6 und Klassy (`klassy-settings` muss vorhanden sein). Für das Sound-Theme
zusätzlich `python3-numpy` und `ffmpeg` (sonst wird es übersprungen). Kein Kompilieren, kein sudo.

## Installieren

```bash
./install.sh                    # Platin-Akzent, Panels bleiben wie sie sind
./install.sh --accent Petrol    # Platin | Petrol | Bernstein | Eisblau
./install.sh --layout           # zusätzlich zentriertes Panel – ersetzt ALLE Panels, angeheftete Apps und Widgets!
```

Beim ersten Lauf werden `kdeglobals`, `kwinrc`, `plasmarc`, `klassyrc` und die
Panel-Konfiguration nach `~/.local/share/rebreeze/backup` gesichert.

## Animierte Taskleiste (optional)

`plasmoid/org.kde.rebreeze.tasks` ist eine eigene Taskleiste auf Basis von KDEs
Task-Modell, komplett in QML (kein Kompilieren, übersteht Plasma-Updates):

- Aktiv-Pille gleitet zum benachbarten Icon (dehnt sich wie bei Windows 11),
  bei weiter entfernten Icons schrumpft sie und wächst unter dem neuen wieder
- beim App-Start fliegt eine kleine Pille unter dem Icon hin und her
- nicht angeheftete Apps fliegen von unten ein und beim Schließen wieder hinaus,
  die Leiste passt ihre Breite weich an
- Hover-/Klick-Animationen, Pulsieren bei „Aufmerksamkeit“
- Anheften, Gruppieren, Umsortieren per Ziehen
- Fortschritt (Installation, Download, Kopieren) als Leiste unter dem Icon, wie
  bei Windows farbig: grün läuft, orange angehalten oder wartet auf dich, rot
  fehlgeschlagen (Angehalten/Fehler kommen aus KDEs Job-Anzeige, z. B. Dolphin,
  Discover). Zähler (ungelesene Nachrichten, Mails) als Badge
- der Startmenü-Knopf bekommt dieselbe Hover-Fläche wie die App-Symbole
- Tooltip mit Live-Vorschau jedes Fensters (Klick holt es nach vorn, × oder
  Mittelklick schließt es) und Mediensteuerung, wenn die App etwas abspielt
- Rechtsklick: Sprungliste der App (z. B. „Neues privates Fenster“), Orte,
  zuletzt verwendete Dateien, Anheften, „Mehr“ (Verschieben, Größe, im
  Vordergrund, Vollbild, alle Arbeitsflächen), Minimieren, Maximieren, Schließen
- Mittelklick startet ein neues Fenster, Mausrad wechselt zwischen den Fenstern
  einer App, eine Datei kurz über das Icon halten holt das Fenster nach vorn

Fortschritt, Zähler und Sprunglisten nutzt die Taskleiste direkt aus KDEs eigener
Taskleisten-Bibliothek (`taskbar.sh` verknüpft sie). Fehlt diese, läuft die
Taskleiste ohne diese drei Extras. Nicht enthalten: Anzeige und Stummschalten
von laufendem Ton.

```bash
./taskbar.sh enable     # KDE-Taskleiste im Panel ersetzen (angeheftete Apps bleiben)
./taskbar.sh disable    # zurück zur KDE-Taskleiste
```

## Tray aufräumen (optional)

```bash
./tray.sh group    # nur Netzwerk, Lautstärke, Akku, Benachrichtigungen fest; Rest ins ^-Menü
./tray.sh reset    # KDE-Standard
```

## Anmeldebildschirm (optional)

SDDM-Theme `sddm/rebreeze`: große, fette Uhr, Glas-Karte mit Benutzerbild
und rundem Passwortfeld. Hintergrund ist das aktuelle Plasma-Hintergrundbild,
stark weichgezeichnet wie bei macOS/Windows (`--no-wallpaper`: dunkler
Hintergrund mit langsam wanderndem Farbschimmer in Akzentfarbe). Karte gleitet
herein, schüttelt sich bei falschem Passwort, bei Erfolg Ausblenden ins Schwarze.
Unten links Sitzung und Tastaturlayout, unten rechts Bereitschaft/Neustart/Aus.

SDDM-Themes liegen systemweit, deshalb fragt das Skript einmal nach sudo:

```bash
./sddm.sh --test                # nur ansehen, im Fenster
./sddm.sh                       # installieren, Akzent wie das aktive Farbschema
./sddm.sh --wallpaper ~/Bilder/berg.jpg   # anderes Bild
./sddm.sh --no-wallpaper        # ohne Bild
./sddm.sh --remove              # zurück zum vorherigen Anmeldebildschirm
```

## Entfernen

```bash
./uninstall.sh
```

Stellt die Sicherung wieder her und löscht alle Theme-Dateien.

## Anpassen

- Farben: Werte in `tools/gen-colors.py` ändern, `python3 tools/gen-colors.py`, dann `./install.sh`
- Radius, Deckkraft, Abdunklung und Schatten von Panel und Popups: `tools/gen-plasma-svgs.py`
- Task-Indikatoren und Ladeanzeige: `tools/gen-plasma-widgets.py`
- Fensterdeko: Werte in `tools/gen-klassy.py` ändern und mit einem Klassy-Checkout der installierten Version neu erzeugen (Anleitung im Skript). Schlüsselnamen unterscheiden sich zwischen Klassy-Versionen.
- Radius der Bedienelemente: `FrameCustomCornerRadius` in `klassy/rebreeze.klassyrc`
