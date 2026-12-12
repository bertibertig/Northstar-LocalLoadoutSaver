# LocalLoadoutSaver (Northstar-Mod)

Merkt sich Pilot- und Titan-Loadouts pro Account (UID) für Spieler, die per `connect <ip>`
mit `ns_auth_allow_insecure 1` joinen. Northstar gibt solchen Spielern nur Platzhalter-Daten
und speichert sie nie (`WritePersistentData`: "todo: write pdata to disk here").

## Installation
Ordner `LocalLoadoutSaver` nach `Titanfall2/R2Northstar/mods/` kopieren.
- **Host:** Pflicht. Speichert in `R2Northstar/save_data/LocalLoadoutSaver/loadouts_<uid>.json`.
- **Freunde (optional):** Wenn sie den Mod auch haben, exportiert er im eigenen Hauptmenü ihre
  echten Account-Loadouts (`account_<uid>.json`) und schickt sie beim Joinen an den Host.
  Der Host übernimmt sie, wenn sie sich seit dem letzten Mal geändert haben; sonst bleibt der
  Stand vom Host (inkl. Änderungen, die dort gemacht wurden).

## ConVars
| ConVar | Standard | Bedeutung |
|---|---|---|
| `ns_loadoutsaver_mode` | 1 | 0 aus, 1 immer wiederherstellen, 2 nur bei frischen Daten (xp 0) |
| `ns_loadoutsaver_interval` | 3 | Sekunden zwischen Speicher-Prüfungen |
| `ns_loadoutsaver_accept_account` | 1 | Account-Loadouts von Gästen annehmen |
| `ns_loadoutsaver_export` | 1 | eigene Account-Loadouts exportieren |

## Hinweise
- Gäste sollten **Northstar-Progression ausschalten**: Mit Platzhalter-Daten (Level 1) setzt
  Progression gesperrte Items zurück; der Mod speichert dann nicht und schickt eine Chat-Warnung.
- Die UID wird beim insecure-Join vom Client gemeldet und nicht geprüft.
