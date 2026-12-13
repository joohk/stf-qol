# Changelog

## Conflict Watch 0.1.0 (2026-12-12)

First version.

- Toasts when a faction conflict or alliance starts, ends, or (optionally) has its end pushed back: the factions, the kind, days left, the quadrant (and whether you're in it), a tied contact, the winner and final scores, how long it lasted, your part in it, your rank, permit, edict, reputation and wanted status with each side, and the game's own log line.
- Options: how long toasts stay up or until clicked, position, sound, how many on screen, full or compact, which changes, all factions or only those you have ties to, quoting the log line.
- Menu: status, active conflicts with days left, recent changes (re-showable), mute, test toast, save folder, diagnostics for bug reports.
- Names each conflict's kind from the game's own numbering, checked against the game's log lines (including the save's older history, and the log's short faction names).
- Reads copies of the Mods build's saves; never writes to the game or its files. macOS 13 or later, Apple silicon and Intel.
