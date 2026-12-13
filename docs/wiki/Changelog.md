# Changelog

## Conflict Watch 0.2.0 (2026-12-13)

- **Event log** (⌃⌥L or the menu): the whole campaign's log in a floating panel over the game. Lines grouped by day, coloured and weighted by kind; conflict lines as cards with the factions, kind, winner, how long it lasted and the live score; starts and ends linked; conflicts the game's log missed filled in. Kind chips (⌥-click for one kind), views (Headlines, Since I last looked, Wars & alliances, My captain, My factions, Everything), faction and day filters, search, a "new since you last looked" divider, and a "↓ N new" button that never moves the view.
- **Zone details**: every planet in the quadrant you're in, or any you pick or search for, with every zone rating in the game's own words, coloured by how it compares across the galaxy, plus your standing with the owner, the owner's conflicts, and the rumors and contacts you know there.
- The panel never takes the keyboard from the game except for search (Return or Esc gives it back), hides when you switch away from the game, remembers its place, and has an opacity option.
- Conflict kinds use the game's exact numbering; faction names match the log's flipped and short forms.

## Conflict Watch 0.1.0 (2026-12-12)

First version.

- Toasts when a faction conflict or alliance starts, ends, or (optionally) has its end pushed back: the factions, the kind, days left, the quadrant (and whether you're in it), a tied contact, the winner and final scores, how long it lasted, your part in it, your rank, permit, edict, reputation and wanted status with each side, and the game's own log line.
- Options: how long toasts stay up or until clicked, position, sound, how many on screen, full or compact, which changes, all factions or only those you have ties to, quoting the log line.
- Menu: status, active conflicts with days left, recent changes (re-showable), mute, test toast, save folder, diagnostics for bug reports.
- Names each conflict's kind from the game's own numbering, checked against the game's log lines (including the save's older history, and the log's short faction names).
- Reads copies of the Mods build's saves; never writes to the game or its files. macOS 13 or later, Apple silicon and Intel.
