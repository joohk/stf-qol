# Roadmap

What's planned, roughly in order. Ideas are welcome on the [issue tracker](https://github.com/joohk/stf-qol/issues/new/choose).

## Done in 0.2.0

- **[An event log you can scroll](Event-Log.md)**, with colours, kinds, filters, views, search and "new since you last looked".
- **[Zone details](Zone-Details.md)**: every rating of every zone, which the game's tooltip doesn't show.

## Conflicts pane

Every active conflict and alliance on screen at a glance, as a third tab of the companion panel: the two sides, the kind, both scores, days left, the quadrant, and your standing with each side. Sortable, and filterable to the factions you have ties to. Today the same list is under the menu's **Active conflicts**, and each conflict has a card in the event log.

## Event log, next steps

- A **"near me"** filter (lines about the quadrant you're in).
- **Saved views** of your own, next to the built-in ones.
- A full **archive** of the log kept by Conflict Watch, in case the game ever trims old lines, and to keep lines a restored save rolled back.
- Folding a contact's move and the influence line that comes with it into one line.

## The event log's data

The save keeps every line the game has logged (in a 650-day test campaign, none had been trimmed), in two logs, each line tagged with its day and a category number. The categories seen so far:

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

More categories will turn up as campaigns go on; the log shows them labelled with their number until they're named.

## Later

- Windows support (the save reading is portable; the windows aren't yet).
