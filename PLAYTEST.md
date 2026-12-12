# Playtest-Prüfliste 

- [ ] Host-Log zeigt `[LocalLoadoutSaver] Server geladen, 508 Felder pro Spieler` (auf Testserver bestätigt)
- [ ] Freund (ohne Mod) joint per connect, ändert ein Pilot- und ein Titan-Loadout → Host-Log „gespeichert“, Datei `save_data/LocalLoadoutSaver/loadouts_<uid>.json` entsteht
- [ ] Freund verlässt und joint erneut → Loadouts sind wieder da (Lobby-Menü und erster Spawn)
- [ ] Map-Wechsel im Private Match → Loadouts bleiben erhalten
- [ ] Freund mit Mod: im eigenen Hauptmenü entsteht `account_<uid>.json`; beim Joinen Chat „Loadouts von deinem Account übernommen“
- [ ] Freund mit Mod joint zweimal ohne Account-Änderung → Host-Stand bleibt (Log „unverändert“)
- [ ] Freund mit Progression an → Chat-Warnung, nichts überschrieben
- [ ] Host selbst: eigene Loadouts unverändert
