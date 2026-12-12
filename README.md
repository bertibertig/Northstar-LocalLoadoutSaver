# Northstar LocalLoadoutSaver

Ein [Northstar](https://northstar.tf)-Mod für Titanfall 2, der sich die **Pilot- und
Titan-Loadouts deiner Freunde pro Account merkt**, wenn ihr lokal bzw. per `connect <ip>`
zusammen spielt. Optional übernimmt er beim Joinen die Loadouts von ihrem echten
Northstar-Account.

## Das Problem

Damit Freunde per `connect <ip>` auf deinen Server kommen, muss `ns_auth_allow_insecure 1`
gesetzt sein. Solche Spieler werden nicht über den Northstar-Masterserver angemeldet und
bekommen deshalb nur **Platzhalter-Spielerdaten**. Northstar speichert diese Daten nie
(im Launcher steht an der Stelle nur `// todo: write pdata to disk here`). Folge:

- Die Loadouts vom eigenen Account werden nicht übernommen.
- Alles, was die Freunde auf deinem Server einstellen, ist beim nächsten Joinen weg.

## Was der Mod macht

```
 Freund (optional mit Mod)                     Host (mit Mod)
 ─────────────────────────                     ──────────────
 Hauptmenü: lokaler Lobby-Server
 mit echten Account-Daten
   │ exportiert Loadouts
   ▼
 account_<uid>.json
   │ beim Joinen per ClientCommand ──────────▶ übernimmt sie, wenn sie sich
   │                                            seit dem letzten Mal geändert haben
                                                │
                                                ▼
                                        loadouts_<uid>.json
                                        (alle paar Sekunden gespeichert,
                                         beim nächsten Joinen wiederhergestellt)
```

1. **Auf dem Host** speichert der Mod alle paar Sekunden die Loadouts jedes Gastes in
   `R2Northstar/save_data/LocalLoadoutSaver/loadouts_<uid>.json` und stellt sie beim
   nächsten Joinen wieder her. Das funktioniert in der Private-Match-Lobby und im Match.
2. **Beim Freund** (optional) exportiert der Mod im Hauptmenü die Loadouts seines echten
   Accounts. Beim Joinen schickt er sie an den Host. Der Host übernimmt sie nur, wenn sie
   sich seit dem letzten Mal geändert haben. Sonst bleiben die Änderungen, die der Freund
   auf dem Host gemacht hat.

Gespeichert werden alle 10 Pilot- und 10 Titan-Loadouts (Waffen, Mods, Fähigkeiten,
Passives, Skins, Tarnungen, Exekutionen), die ausgewählten Loadouts, Fraktion, Callsign-Karte
und -Icon sowie der Burn-Card-Slot.

## Wer braucht den Mod?

| Wer | Pflicht? | Wozu |
|---|---|---|
| Host | **ja** | Speichert und stellt die Loadouts der Gäste wieder her |
| Freunde | nein | Nur nötig, damit die Loadouts vom eigenen Account übernommen werden |

Freunde ohne Mod können ganz normal joinen (`RequiredOnClient: false`). Sie starten dann
beim ersten Mal mit Standard-Loadouts; ab dann bleibt ihr Stand auf dem Host erhalten.

## Installation

1. `LocalLoadoutSaver-<version>.zip` aus den
   [Releases](https://github.com/bertibertig/Northstar-LocalLoadoutSaver/releases) laden.
2. Nach `Titanfall2/R2Northstar/mods/` entpacken, sodass dort der Ordner
   `LocalLoadoutSaver` liegt.
3. Northstar starten. Neue Mods sind automatisch aktiv (sonst im Mod-Menü einschalten).

Der Host braucht außerdem `ns_auth_allow_insecure 1`, damit Freunde per `connect` joinen können.

## Wichtig: Progression ausschalten

Gäste sollten im Northstar-Menü **Progression ausschalten**. Mit den Platzhalter-Daten sind
sie Level 1, und Progression würde alle „gesperrten“ Items zurücksetzen. Der Mod speichert
in diesem Fall nichts und schickt dem Gast eine Warnung im Chat.

## Einstellungen (ConVars)

| ConVar | Standard | Bedeutung |
|---|---|---|
| `ns_loadoutsaver_mode` | `1` | Host: `0` aus, `1` Gäste immer wiederherstellen, `2` nur bei frischen Daten (xp 0) |
| `ns_loadoutsaver_interval` | `3` | Host: Sekunden zwischen den Speicher-Prüfungen |
| `ns_loadoutsaver_accept_account` | `1` | Host: Account-Loadouts von Gästen annehmen |
| `ns_loadoutsaver_export` | `1` | Eigener Account: Loadouts im Hauptmenü exportieren |

## Hinweise und Grenzen

- Die UID meldet der Client beim Insecure-Join selbst; der Host prüft sie nicht. Für eine
  Runde unter Freunden ist das egal, für öffentliche Server ist der Mod nicht gedacht.
- In der Lobby gibt es keine Disconnect-Callbacks. Änderungen in den letzten Sekunden vor
  dem Verlassen der Lobby können deshalb verloren gehen (Intervall: `ns_loadoutsaver_interval`).
- Die Account-Übernahme klappt nur, wenn der Freund vorher einmal mit Mod im eigenen
  Hauptmenü war (dort wird exportiert).
- Getestet mit Northstar 1.31.16.

## Ordnerstruktur

```
Northstar-LocalLoadoutSaver/
├── LocalLoadoutSaver/                 der Mod (kommt nach R2Northstar/mods/)
│   ├── mod.json                       Mod-Beschreibung, ConVars, Skript-Registrierung
│   ├── README.md                      Kurzanleitung, liegt mit im Release-ZIP
│   └── mod/scripts/vscripts/
│       └── local_loadout_saver.nut    Server- und Client-Logik (Squirrel)
├── tools/
│   └── package.sh                     baut dist/LocalLoadoutSaver-<version>.zip
├── PLAYTEST.md                        Playtest-Prüfliste
├── LICENSE                            MIT
└── README.md                          diese Datei
```

## Release bauen

```bash
tools/package.sh
```

## Lizenz

MIT, siehe [LICENSE](LICENSE).
