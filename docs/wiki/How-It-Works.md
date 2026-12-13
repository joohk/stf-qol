# How It Works

Star Traders: Frontiers has no interface modding: Workshop mods change the game's data, not its screens. So Conflict Watch is a separate app that watches the game's save and draws its toasts in its own windows, floating over the game.

## Reading the save

The Mods build keeps each campaign in `~/Library/StarTradersFrontiers_Mods/game_<slot>.db`, an SQLite database, and writes it often as you play. Every second and a half Conflict Watch:

1. finds the `game_<slot>.db` written most recently (backups such as `game_1.db.1` are skipped);
2. if it changed since the last read, waits until the game has finished writing it (the file is unchanged for a moment and SQLite's journal shows no write in progress);
3. copies it to a private temporary folder, and keeps the copy only if the original didn't change during the copy;
4. reads the copy, read-only, and deletes it.

The game's own files are never opened by Conflict Watch, only copied, so it can't lock them or get in the game's way.

## What it reads

| From | What |
|---|---|
| `GameConflict` | Every active conflict: the two factions, the kind, the start and end days, both scores, what your actions added to each score, the quadrant, a tied contact |
| `GameData` | The current day, the quadrant you're in, and which captain this is (so a new campaign in the same slot isn't compared with the old one) |
| `CharacterRank` | Your rank, permit, edict, reputation and wanted status with each faction |
| `GameContact` | Names and factions of contacts the log or a conflict names, and the contacts you know, for zone details |
| `SystemLog`, `CaptainsLog`, `ShipsLog`, `CrewLog` | Every log line, for the event log, the toasts' quotes and the names of conflict kinds |
| `RumorZone`, `RumorPlanet`, `RumorQuadrant` | Rumors you know of (`characterKnows`), for zone details |
| `GameKnownPlanet` | Worlds you've landed on |
| `map_<n>.db` (`MapFaction`, `MapQuadrant`, `MapPlanet`, `MapZone`) | Faction, quadrant, planet and zone names, and every zone's ratings. When the save folder has no map, the one in the Mods build's install is used |
| `data.db` (`Contact`) | The kinds of contact ("Merchant", "Spymaster") |

Nothing else is read, and nothing is sent anywhere. Conflict Watch writes only its own preferences and one small file per campaign in `~/Library/Application Support/Conflict Watch/Campaigns` (where you've read the log up to, and conflict ends it saw), with no log text or names in it.

## Spotting changes

Each read is compared with the last one:

- a conflict in the new read but not the old one has **started**;
- a conflict in the old read but not the new one has **ended** (the game removes a conflict when it's over); its last known scores give the winner;
- a conflict whose end day moved later was **extended**.

The comparison is skipped, and the read becomes the new starting point, when Conflict Watch has just started, when the save belongs to another captain or slot, or when the day went backwards (a new game, or an older save restored). That's why you never get a flood of toasts for conflicts that were already running.

## Names of conflict kinds

The save stores a conflict's kind as a number: 1 Trade Ban, 2 Trade War, 3 Spy War, 4 Solar War, 5 Alliance, 6 Trade Alliance, 7 Duel of Assassins. When a conflict starts, the game logs "X and Y have begun a ... Conflict." on its start day. Conflict Watch matches each such line in the save, old or new, to the conflict between those two factions that started that day, and remembers the name for that number; learned names win over the defaults. The log sometimes shortens a faction's name ("Steel Song" for "Steel Song Clan"), and the matching allows for that.

## Days

The save counts time in days (`turn`). "Ends in about N days" is the conflict's end day minus the current day.
