# New Fawn: game spec

*Design document for the game as it stands in `script.lua`, December 2026.*

## Overview

New Fawn is a cozy Mafia-style game played in Achaea and run by a host through Mudlet. Fawns and wolves share a meadow; nobody is killed. Each night the wolves kidnap a fawn to cuddle, and each day the fawns vote to chase someone out of the meadow.

- **Wolves win** when every fawn still in the meadow has been cuddled at least once.
- **Fawns win** when every wolf has been chased out of the meadow.
- **The host does not play.** The host runs the game with Mudlet aliases, and a win check runs at the end of every turn.
- **Optional role:** the Doe, on the fawns' side, can be switched on at setup.

A fawn chased out of the meadow no longer needs to be cuddled, so chasing out the last uncuddled fawn hands the wolves the win. The game is implemented in `script.lua` in the new-fawn repository; where this spec gives times, the script's settings decide.

## Roles

The base game uses Fawns and Wolves at a ratio of 1 wolf to 4 fawns. The Doe is optional and counts as a fawn for the ratio and for every win check. There is no investigative role: wolves cannot remove a player at night, so a role that reveals wolves could expose itself with no risk.

| Role | Side | Night action | Limit |
| --- | --- | --- | --- |
| Fawn | Fawns | None; votes by day | Any number |
| Wolf | Wolves | Votes with the other wolves on a fawn to cuddle | 1 per 4 fawns |
| Doe | Fawns | Protects one player from being cuddled | At most 1; optional; only with 2 or more wolves |

Doe rules:

- She may protect any player, including the same player on consecutive nights.
- She may protect herself only once per game.
- She gets a friendly tell every night, whether or not wolves came for the player she protected.

Roles are assigned by the host, manually or by auto-roll. Auto-roll respects the optional-role switch and the limits above.

## Game flow

The game alternates Night and Day until a side wins. Timers drive both phases.

1. **Night (2 minutes).** All night actors act at the same time: the wolves discuss and vote, and the Doe picks who to protect. Players who do not act simply skip. If the wolves do not decide in time, nobody is cuddled that night.
2. **Night resolution.** When the timer ends, the host resolves the night in the order set out in the next section.
3. **Win check.**
4. **Day (5 minutes).** The host announces what happened. The fawns talk in party chat and vote publicly to chase someone out of the meadow. The day always lasts the full 5 minutes unless the host moves it on.
5. **Day resolution.** The player with the most votes is chased out and their role is revealed. Chased-out players are out of the game and stay quiet.
6. **Win check,** then the next night begins.

The host can hold a phase or force it to end at any time.

## Night resolution

When the night timer ends, the host resolves everything in this order, using each player's last pick.

1. **Wolf target.** The wolves' vote picks one fawn. A tie is broken at random among the tied fawns. With no votes, there is no target.
2. **Doe.** If a Doe is in play, she always gets her friendly tell, whether or not her pick matches the wolves' target. A self-protection pick uses up her one allowed self-protection.
3. **Cuddle or block.**
   - If the Doe's pick is the wolves' target, the cuddle is blocked. Nobody is cuddled, and the host posts a cute line in party chat.
   - Otherwise the target is cuddled and recorded, and the host sends that fawn a themed tell. The fawn may announce it by day.
   - With no target, nothing happens and nothing is announced.
4. **Win check.**

The Doe's pick matters only if it equals the wolves' target, so picking a wolf or a player nobody targets does nothing. Wolves may cuddle the same fawn more than once, and a repeat cuddle does not change the win check.

## Voting rules

| Rule | Night (wolves) | Day (fawns and wolves) |
| --- | --- | --- |
| Who votes | Wolves only | Everyone still in the meadow |
| Visibility | Private, through the host | Public, in party chat |
| Changing a vote | Allowed; the last vote counts | Allowed; the last vote counts |
| Tie | Random pick among the tied players | Random pick among the tied players |
| No votes | Nobody is cuddled | Nobody is chased out |
| Result | One fawn is the target | The top vote getter is chased out and their role is revealed |

Wolves may vote to chase other wolves they know. This is allowed, though unlikely in practice.

## Communication and host messages

Daytime chatter and votes happen in party chat. Night actions are private tells to the host. Achaea has no flood protection on tells or party chat, so the host can send as many messages as needed.

| Who | Where | What they send |
| --- | --- | --- |
| Anyone in the meadow by day | Party chat | `chase <name>` to vote; anything else is chatter |
| Wolf by night | Tell to host | `cuddle <name>` to vote for a target; any other tell is relayed to the other wolves as den chat |
| Doe by night | Tell to host | `protect <name>` to choose who to protect |

A mistyped or out-of-meadow name gets a friendly tell asking the player to try again. The Doe cannot protect herself a second time.

Host messages, with the themed wording kept in one place in the script so it is easy to change:

| Moment | Recipient | Message |
| --- | --- | --- |
| Fawn cuddled | That fawn, by tell | One of several cozy cuddle messages, picked at random. The fawn may announce it by day. |
| Doe, every night | Doe, by tell | One of two friendly messages when she picked someone; a quieter one if she did not pick. |
| Cuddle blocked | Party chat | The wolves came creeping, but the meadow stayed cozy tonight. |
| Second self-protection | Doe, by tell | You have already tucked yourself in once. Please pick someone else. |
| Pick not accepted | The sender, by tell | I don't see that friend in the meadow. Try again! |

The host rejects a pick that names a player who is not in the meadow, or a second self-protection by the Doe, and asks the player to pick again within the night timer.

## Host controls

The host runs the game from Mudlet with these aliases.

| Alias | What it does |
| --- | --- |
| `nf add <name> [<name> ...]` | Adds players (setup only) |
| `nf remove <name>` | Removes a player (setup only) |
| `nf role <name> <wolf\|fawn\|doe>` | Assigns a role by hand |
| `nf roll` | Auto-assigns roles to everyone |
| `nf doe on\|off` | Includes or leaves out the optional Doe in the next `nf roll` |
| `nf start` | Checks the setup, sends roles by tell and begins the first night |
| `nf stop` | Ends the game early and reveals the wolves |
| `nf skip` | Resolves the current night or day right now |
| `nf hold` / `nf resume` | Pauses and resumes the phase timer |
| `nf kick <name> [<other>\|random]` | Removes a player mid-game; optionally hands their role to a new player, to a fawn (for a wolf), or to a random fawn |
| `nf votes` | Day only: announces the chase vote counts in party chat |
| `nf status` | Shows phase, time left, roles, cuddles and votes to the host only |
| `nf reset` | Wipes everything and returns to setup |
| `nf help` | Shows a short how-to to the host |
| `nf board` | Leaderboard add-on: shows the leaderboard to the host only |
| `nf board party` | Leaderboard add-on: posts the leaderboard in party chat |
| `nf stats <name>` | Leaderboard add-on: shows one player's record to the host only |
| `nf export [<folder>]` | Leaderboard add-on: saves every result to `newfawn-results-<date>-<time>.lua` in a folder (a folder picker opens unless a path is given) |
| `nf import [<file>]` | Leaderboard add-on: adds the results from an export file (a file picker opens unless a path is given); results already in the database are skipped |

Auto-roll gives about 1 wolf per 5 players, rounded to the nearest whole number, with at least 2 wolves. The Doe, when switched on, is taken from the fawns' side. The script saves its state after every change and restores a saved game, with the timer held until `nf resume`, when it is reloaded.

`nf start` refuses to begin if a player has no role, there is no wolf or no fawn-side player, there is more than one Doe, or a Doe is in a game with fewer than 2 wolves. Day votes count only for players still in the meadow, and nobody may vote for themselves.

## Leaderboard (optional add-on)

`stats.lua` is a second Mudlet script that keeps score. Without it the game plays exactly the same, and `script.lua` only calls into it when it is installed. A mistake in the add-on is shown to the host and skipped, so it can never break a game.

### What is recorded

When a game ends in a win for one side, one row per player is appended to a Mudlet database (`Database_newfawn.db`, sheet `results`). Nothing is stored as a rate: every stat is worked out from the rows, so the way players are ranked can change without losing any history.

| Column | Meaning |
| --- | --- |
| `ts` | When the game ended, as UTC epoch seconds. The same for everyone in the game. |
| `name` | The character name, capitalized the way the game stores it. |
| `game` | The three-word name the game was given at the start, such as "Dewy Clover Burrow". |
| `role` | `fawn`, `wolf` or `doe`. |
| `win` | 1 if the player's side won, otherwise 0. |
| `host` | The character that ran the game. Defaults to the character name Achaea sends by GMCP. |
| `ruleset` | A label for the rules in play. Defaults to `standard`. |
| `rowkey` | `host|ts|name`. It is unique, so a result already recorded is skipped. |

Who counts:

- Only games that end in a win are recorded. A game ended with `nf stop` is not.
- Everyone still in the game at the end is recorded, whether they are in the meadow or were chased out. A chased-out fawn shares in their side's result.
- Kicked players are left out.
- A fawn turned into a wolf, or a replacement who joined late, counts under the role they hold at the end.
- The Doe is on the fawns' side, so she wins and loses with the fawns.

Game names are three random words (a soft word, a nature word and a cozy place) that the script checks against the database, so a name is not reused on the same host.

### What players see

At the end of a recorded game the host posts a short board in party chat, and each player gets a private tell with their own result and record.

- **Boards.** One for the fawns' side (plain fawns and the Doe together) and one for wolves, three names each, shown as wins/games.
- **Who is listed.** A player needs at least 3 games on a side to appear on that side's board.
- **Ranking.** Names are ranked by a smoothed score, `(wins + 2) / (games + 4)`, so a lucky 3 for 3 does not beat a long record. Ties go to more games, then to the name.
- **Shout-outs.** The "meadow regular" (most games) and anyone on a "hot streak" of 3 or more wins in a row, when there is one.
- **Personal tell.** The player's result in that game, their record per side, and their winning streak if they have one.

### Rulesets

Wolf win rates depend on the wolf-to-fawn ratio, and the community is free to change the rules, so rows carry a `ruleset` label and the boards count only rows with the host's current label. Anyone who changes the ratio, the roles or the timings should change `nf.stats.cfg.ruleset` too, which starts a fresh board for the new rules. The old rows stay in the database.

### Settings

These live in `nf.stats.cfg` at the top of `stats.lua` and survive a re-save: `ruleset`, `host`, `minGames` (3), `boardSize` (3), `priorWins` and `priorGames` (2 and 4), and `streakMin` (3).

### Sharing results

Every row names its host and the time the game ended, and its key is unique, so logs from different hosts can be merged without double counting. Results are reported by whoever hosted the game, so anything like a central board would need some way to tell trusted hosts from the rest. For now there is no central server; hosts move results around with `nf export` and `nf import`.

**Export.** `nf export` saves every row in the `results` sheet, from all rulesets, so nothing is filtered out. The file is a Lua table written with Mudlet's `table.save`:

| Field | Meaning |
| --- | --- |
| `format` | Always `newfawn-results`. Anything else is refused on import. |
| `version` | The export format version (1). A file from a newer version is refused. |
| `exported` | When the file was made, as UTC epoch seconds. |
| `host` | The exporting host's character name. |
| `rows` | A list of rows with the same eight columns as the sheet. |

**Import.** `nf import` reads the file with `table.load`, checks the header, and adds each row that has all eight columns with sensible values (a number for `ts`, 0 or 1 for `win`, a role of `fawn`, `wolf` or `doe`, and text everywhere else). Rows that fail the check are counted and skipped. A row whose `rowkey` is already in the database is skipped silently by the sheet's `IGNORE` policy, which makes imports safe to repeat. The host sees how many rows were added, how many were already there, and how many were skipped. Imported rows keep their original `host` and `ruleset`, and the boards still count only the current ruleset.

Both commands open a Mudlet file dialog (`invokeFileDialog`): a folder picker for export and a file picker for import. Typing a path after the command, as in `nf export <folder>` or `nf import <file>`, skips the dialog. Only import files from people you trust, since a result file is not signed.
