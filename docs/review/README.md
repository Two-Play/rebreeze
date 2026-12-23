# Review Dezember 2026: Prüfliste

Ergebnis des vollständigen Reviews vom 23.12.2026. Jeder Bereich hat eine
eigene Datei mit einer Tabelle; jede Zeile ist ein Fund. Eine Sitzung je
Bereich arbeitet ihre Datei ab und hakt dort ab.

## Zeichen in der ersten Spalte

| Zeichen | Bedeutung |
|---|---|
| `[ ]` | offen |
| `[x]` | umgesetzt (Notiz sagt, wie geprüft) |
| `[~]` | teilweise umgesetzt oder blockiert (Notiz sagt, was fehlt) |
| `[-]` | bewusst nicht umgesetzt: kein Fehler, oder braucht eine Entscheidung (Notiz sagt, warum) |

Stand zählen:

```bash
grep -c '^| \[x\]' docs/review/*.md
```

```bash
grep -c '^| \[ \]' docs/review/*.md
```

## Stand (23.12.2026, abends)

| Datei | `[x]` | `[~]` | `[-]` | `[ ]` | Tests |
|---|---|---|---|---|---|
| [common.md](common.md) | 26 | 4 | 0 | 0 | laut Sitzung bestanden |
| [settings-backend.md](settings-backend.md) | 28 | 5 | 1 | 0 | Seitentest 269/269 (laut Sitzung) |
| [settings-ui.md](settings-ui.md) | 37 | 10 | 1 | 0 | Seitentest 269/269 (laut Sitzung; Seiten nur geladen) |
| [files.md](files.md) | 28 | 3 | 0 | 0 | Haupttest 111/111 (nachgeprüft), Dialogtest 37/37 (laut Sitzung) |
| [editor-calculator.md](editor-calculator.md) | 26 | 5 | 0 | 0 | Rechner 16 + 60/60/61 (nachgeprüft), Editor 25 + 90 (laut Sitzung) |
| [clock-media.md](clock-media.md) | 19 | 16 | 2 | 0 | alle vier Testskripte bestanden (laut Sitzung) |
| [taskmanager-terminal.md](taskmanager-terminal.md) | 4 | 26 | 0 | 0 | Terminal 18 + 5 Unit, Fenster 46; Task-Manager 67 Unit, Fenster 105 (nachgeprüft) |
| [shell.md](shell.md) | 13 | 16 | 5 | 0 | Benachrichtigungen 64, Startmenü 26 (laut Sitzung) |
| [system.md](system.md) | 22 | 12 | 0 | 0 | Store 93, Polkit 31, Installer 54 (laut Sitzung); Skripte nur `bash -n` |
| **Summe (309)** | **203** | **97** | **9** | **0** | |

Task-Manager und Terminal: Die Sitzung durfte nicht bauen; nachträglich
gebaut und getestet. Dabei behoben: doppelte Eigenschaft `sigTerm`
(Fenster startete nicht), Auswahl-Verwerfen (T-04) eingegrenzt, Tippfehler
im neuen Einfüge-Test, Zeitgrenze des Fenstertests 120 → 240 s. Die 23
`[~]`-Zeilen sind gebaut und brechen keinen Test, aber nicht einzeln
durchgespielt. Die sechs zunächst offenen Funde (T-03, T-09, T-11, X-03,
X-10, X-11) sind danach hier umgesetzt worden.

Nichts ist committet.

## Bereiche

| Datei | Kürzel | Dateien, die die Sitzung ändern darf |
|---|---|---|
| [common.md](common.md) | C | `apps/common`, `apps/widgetstyle`, `apps/gallery`, `translations/`, `colors/`, `gallery.sh`, `widgetstyle.sh` |
| [settings-backend.md](settings-backend.md) | SB | `apps/settings/src`, `apps/settings/tests`, `apps/settings/CMakeLists.txt`, `settings.sh` |
| [settings-ui.md](settings-ui.md) | SU | `apps/settings/qml` |
| [files.md](files.md) | F | `apps/files`, `files.sh`, `docs/files.md` |
| [editor-calculator.md](editor-calculator.md) | E, R | `apps/editor`, `apps/calculator`, `editor.sh`, `calculator.sh` |
| [clock-media.md](clock-media.md) | U, M, B, D | `apps/clock`, `apps/mediaplayer`, `apps/imageviewer`, `apps/modelviewer` und deren `*.sh` |
| [taskmanager-terminal.md](taskmanager-terminal.md) | T, X | `apps/taskmanager`, `apps/terminal`, `taskmanager.sh`, `terminal.sh` |
| [shell.md](shell.md) | P | `plasmoid/`, `apps/notifications`, `kwin/`, `osd/`, `look-and-feel/`, `startmenu.sh`, `taskbar.sh`, `tray.sh`, `notifications.sh` |
| [system.md](system.md) | S | `apps/store`, `apps/polkitagent`, `apps/installer`, `sddm/`, `install.sh`, `uninstall.sh`, `setup.sh`, `sddm.sh`, `icons.sh`, `polkitagent.sh`, `store.sh`, `tools/`, `.github/`, `README.md` |

## Regeln für die Sitzungen

- `CLAUDE.md` im Wurzelordner gilt wörtlich. Zuerst lesen.
- Nur Dateien des eigenen Bereichs ändern. Braucht ein Fund eine Änderung
  in einem anderen Bereich: `[~]` setzen und in der Notiz sagen, welche
  Datei und welche Änderung.
- Nichts committen, keinen Branch wechseln, nichts installieren, kein
  `./<app>.sh run` oder `install`. Bauen und Testen nur über
  `apps/<app>/tests/run.sh` (isolierte Sitzung).
- Nach jedem Testlauf: `findmnt /run/user/1000/doc` muss `fuse.portal` zeigen.
- Reihenfolge: hoch, dann mittel, dann niedrig. Nach jedem Fund die Zeile
  abhaken und in der Notiz kurz sagen, was geändert und wie es geprüft wurde.
- Neue übersetzbare Texte nicht in `translations/` eintragen (das macht
  der Bereich C); in der Notiz nennen.
- Stellt sich ein Fund als falsch heraus: `[-]` mit Begründung.

## Übergreifend, braucht eine Entscheidung

| Status | Thema | Frage |
|---|---|---|
| `[ ]` | Test-Schalter in Release-Builds (`REBREEZE_<APP>_TEST`, `REBREEZE_TASKMANAGER_ELEVATE` und weitere) | Nur in einem Test-Build einkompilieren? Die Testskripte nutzen heute das normale Programm. |
| `[ ]` | Dreifaches `TabStrip.qml` (Editor, Dateien, Terminal), doppeltes `BarButton.qml`, `TitleBar.qml` | Nach `apps/common` verschieben? Größerer Umbau über drei Bereiche. |
| `[ ]` | Blockierende Aufrufe im UI-Thread (Einstellungs-Backends, Store, Mediathek, Task-Manager) | Gemeinsamer asynchroner Helfer? In den Listen sind nur die schlimmsten Stellen einzeln aufgeführt. |
