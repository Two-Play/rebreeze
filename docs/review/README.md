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

## Stand (28.12.2026, nach dem Probelauf in der VM)

| Datei | `[x]` | `[~]` | `[-]` | `[ ]` | Tests (aus dem Test-Build, Gesamtlauf laut Agent) |
|---|---|---|---|---|---|
| [common.md](common.md) | 30 | 0 | 0 | 0 | Glas 11, Async 14, Galerie 40 |
| [settings-backend.md](settings-backend.md) | 32 | 1 | 1 | 0 | Seitentest 293, Updates 39 |
| [settings-ui.md](settings-ui.md) | 41 | 6 | 1 | 0 | Seitentest 293, Updates 40 |
| [files.md](files.md) | 31 | 0 | 0 | 0 | Haupttest 119, Dialogtest 37 |
| [editor-calculator.md](editor-calculator.md) | 30 | 1 | 0 | 0 | Rechner 16 + 67/67/68, Editor 26 + 102 |
| [clock-media.md](clock-media.md) | 34 | 3 | 0 | 0 | Uhr 23 + 86/86/87, Bildbetrachter 70, Medienplayer 62, 3D-Betrachter 83 |
| [taskmanager-terminal.md](taskmanager-terminal.md) | 23 | 7 | 0 | 0 | Terminal 19 + 6 + 4 Unit, Fenster 86; Task-Manager 28/10/12/9/14 Unit, Fenster 145 (Fenster und zwei Unit-Tests zuletzt nachgeprüft) |
| [shell.md](shell.md) | 31 | 3 | 0 | 0 | Benachrichtigungen 112, Startmenü 36, Schnelleinstellungen 54, Aussehen 15, Startknopf 8, Datum 61, Taskleiste 30 |
| [system.md](system.md) | 29 | 5 | 0 | 0 | Store 101, Polkit 32/32, Installer 55, Skripte 53 |
| **Summe (309)** | **281** | **26** | **2** | **0** | |

Zweiter Durchgang (24.12.): Entscheidungen des Nutzers umgesetzt (U-13,
B-03, P-10, P-12 bis P-15, die drei übergreifenden Punkte unten), die
teilweisen Funde fertiggestellt und mit Tests belegt, soweit das ohne
echtes System geht. Was `[~]` bleibt, braucht ein echtes Panel, SDDM,
Hardware oder einen größeren Umbau; die Notiz der Zeile sagt, was fehlt.
Tests laufen nur noch aus dem Test-Build (`~/.cache/rebreeze/<app>-test-build`).

Nicht ausgeführt: `tools/tests/scripts.sh` in der Hauptsitzung (ein Agent
meldet 19 bestanden), Plasmoide im echten Panel, SDDM, echte Hardware.

Dritter Durchgang (26.–28.12.): Probelauf auf einem echten System in einer
virtuellen Maschine (Fedora 45 KDE, Plasma 6.8.4), siehe
[vm-trial.md](vm-trial.md). 14 Zeilen, die ein echtes Panel, KWin oder
echte Dienste brauchten, sind damit `[x]` (C-11, C-23, U-07, P-10, P-12,
P-14, P-15, P-18 bis P-21, P-27, P-34, SU-25); bei zehn weiteren sagt die
Notiz, warum die VM sie nicht prüfen konnte (kein SDDM, kein WLAN, kein
Drucker, kein Ton). Der Probelauf fand elf Fehler, die behoben sind, und
eine Liste größerer Punkte (dort unter „Larger findings“).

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
| `[x]` | Test-Schalter in Release-Builds (`REBREEZE_<APP>_TEST`, `REBREEZE_TASKMANAGER_ELEVATE` und weitere) | Nur in einem Test-Build einkompilieren? Die Testskripte nutzen heute das normale Programm. **Erledigt:** CMake-Option `REBREEZE_TEST_HOOKS` (Standard aus, `apps/common/rebreeze-ui.cmake`); die Schalter werden nur über `apps/common/src/testhooks.h` (`TEST_ENV`, `#ifdef REBREEZE_TEST_HOOKS`) gelesen, TestTools und Test-Stand-ins sind nur im Test-Build. Tests nutzen `~/.cache/rebreeze/<app>-test-build` (`tools/build.sh`: `rebreeze_test_build`), `tests/run.sh` verweigert Programme ohne Schalter (`--has-test-hooks`), `rebreeze_install` verweigert Test-Builds, CI prüft die normalen Programme mit `grep`. Alle Fenster- und Unit-Tests im Test-Build wie zuvor bestanden. Offen: `apps/taskmanager/src/processmodel.cpp` (`REBREEZE_TASKMANAGER_TEST`/`_ELEVATE`) liest noch direkt, dort arbeitete gleichzeitig ein anderer Auftrag. |
| `[x]` | Dreifaches `TabStrip.qml` (Editor, Dateien, Terminal), doppeltes `BarButton.qml`, `TitleBar.qml` | Nach `apps/common` verschieben? Größerer Umbau über drei Bereiche. **Erledigt:** `TabStrip`, `BarButton`, `TitleBar` und `WindowButtons` liegen in `ReBreeze.Ui` (README, Galerie mit Proben und Test); Unterschiede der Apps sind Eigenschaften (`tabInfo`, Breiten, `animateClose`, `detachable`, `outline`, ⌄-Menü über `moreEntries`). Editor, Dateien, Terminal und Rechner nutzen sie, ihre Kopien sind gelöscht. Getestet: Terminal 46/0 (Unit 18+5), Dateien 111/0, Editor 90/0 (Unit 25), Rechner 60/60/61 ohne Fehler, Galerie 35/0, `apps/common/tests` 11/0. Uhr, Bildbetrachter und 3D-Betrachter haben noch eigene Kopien, die von den gemeinsamen verdeckt werden. |
| `[x]` | Blockierende Aufrufe im UI-Thread (Einstellungs-Backends, Store, Mediathek, Task-Manager) | Gemeinsamer asynchroner Helfer? In den Listen sind nur die schlimmsten Stellen einzeln aufgeführt. **Erledigt:** ein kleiner gemeinsamer Helfer `apps/common/src/async.h` (`Async::run` für Programme, `Async::call` für D-Bus, `Async::onWorker` für Funktionen im Thread-Pool; Ergebnis im Thread des Aufrufers, nichts mehr nach dem Ende des Kontextobjekts; README von `apps/common`, Unit-Test 14/0). Umgestellt nur die schlimmsten Stellen: SB-14 (`setPropAsync`), SU-31 (GTK-Thema, Brieftaschen), S-17 (Store: GetPrepared, Prüfungsende, Metered, `flatpak ps`), M-06 (Cover im Worker). Der Task-Manager wurde bewusst nicht angefasst (dort arbeitete gleichzeitig ein anderer Auftrag); kurze lokale Aufrufe bleiben synchron. |
