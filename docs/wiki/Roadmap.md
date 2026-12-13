# Roadmap

What's planned, roughly in order. Ideas are welcome on the [issue tracker](https://github.com/joohk/stf-qol/issues/new/choose).

## Conflicts pane

Every active conflict and alliance on screen at a glance, instead of behind the game's menus: the two sides, the kind, both scores, days left, the quadrant, and your standing with each side. Sortable, and filterable to the factions you have ties to. It builds on what [Conflict Watch](Conflict-Watch.md) already reads; today the same list is under its menu's **Active conflicts**.

## An event log you can scroll

The game's event log in the bottom right shows only its latest lines and can't be scrolled back, so anything that scrolled off is gone. The plan is a log window next to the game with the whole history:

- scroll back to day one, and jump to the newest line;
- search the text;
- filter by kind (galaxy news, conflicts, rumors, contacts, your own captain's log), by faction and by day;
- highlight lines about factions you have ties to.

Why it's doable: the save keeps every line the game has logged (in a 650-day test campaign, none had been trimmed), in two logs, each line tagged with its day and a category number. The categories seen so far:

| Log | Category | What it holds |
|---|---|---|
| Galaxy news | 1 | A rumor has ended |
| Galaxy news | 3 | A conflict has begun |
| Galaxy news | 4 | A conflict has ended, and who won |
| Galaxy news | 5 | A contact's influence grows |
| Galaxy news | 7 | Contacts' moves: festivals, embargoes and the like |
| Galaxy news | 8 | Galaxy-wide story events |
| Captain's log | 4 | Exploration firsts |
| Captain's log | 6 | Trade permits |
| Captain's log | 7 | Military promotions |
| Captain's log | 8 | Recruits |
| Captain's log | 9 | Crew traits |
| Captain's log | 10 | Story meetings |

More categories will turn up as campaigns go on. The window will keep its own copy of every line it sees, so nothing is lost if the game ever trims old lines.

## Later

- Windows support (the save reading is portable; the windows aren't yet).
