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

Auto-roll gives about 1 wolf per 5 players, rounded to the nearest whole number, with at least 2 wolves. The Doe, when switched on, is taken from the fawns' side. The script saves its state after every change and restores a saved game, with the timer held until `nf resume`, when it is reloaded.

`nf start` refuses to begin if a player has no role, there is no wolf or no fawn-side player, there is more than one Doe, or a Doe is in a game with fewer than 2 wolves. Day votes count only for players still in the meadow, and nobody may vote for themselves.
