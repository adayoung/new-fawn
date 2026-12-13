# 🦌 New Fawn

A cozy fawns-versus-wolves game for [Achaea](https://www.achaea.com/), run by a host from [Mudlet](https://www.mudlet.org/). 🌷

Nobody gets hurt in the meadow. The wolves sneak around at night to give fawns **cuddles**, and the fawns spend the day trying to figure out who the wolves are and chase them away. 🐺💕

## How the game goes

🌙 **Night (2 minutes).** The wolves quietly vote on a fawn to cuddle. The cuddled fawn is told, with no idea who did it, and can decide whether to share the news.

☀️ **Day (5 minutes).** Everyone left in the meadow chats in party chat and votes to chase someone out. The chased-out player's role is revealed, and they stay quiet from then on.

🏆 **Who wins?**
- The wolves win when every fawn still in the meadow has been cuddled at least once.
- The fawns win when every wolf has been chased out.

🦌 **The Doe** (optional) protects one friend each night from being cuddled. If she guesses right, the party hears that the meadow stayed cozy.

## Playing

| When | Where | What to send |
| --- | --- | --- |
| Day | Party chat | `chase <name>` (your last vote counts) |
| Night, wolves | Tell to the host | `cuddle <name>` (any other tell goes to your pack) |
| Night, Doe | Tell to the host | `protect <name>` (herself only once per game) |

## Hosting

The host runs everything from Mudlet and doesn't play. 🎀

1. Download `NewFawn.mpackage` from the [latest release](https://github.com/adayoung/new-fawn/releases/latest) and drop it onto Mudlet, or use Mudlet's Package Manager to install it. The game and the leaderboard come together. 🎁 You can also install it from the Mudlet command line:

   ```
   lua installPackage("https://github.com/adayoung/new-fawn/releases/latest/download/NewFawn.mpackage")
   ```

   Prefer to tinker? Skip the package: in the Script Editor, add a new Script, paste in [`script.lua`](script.lua) and save (and [`stats.lua`](stats.lua) as a second one for the leaderboard). Saving again reloads it safely. If you pasted the scripts in by hand before, delete those first so you don't end up with two copies.
2. Make sure GMCP is on (Achaea sends it by default).
3. If your party chat command isn't `pt`, change `partySay` at the top of the script.
4. Then:

```
nf add Tashigawa Saelily Willow ...   add everyone playing
nf doe on                             optional: bring in the Doe
nf roll                               hand out roles at random
nf start                              roles go out by tell, night 1 begins
```

Along the way, `nf votes` shares the current chase votes, `nf skip` ends a phase early, `nf hold` and `nf resume` pause the timer, and `nf kick` handles a player who leaves. `nf help` lists everything, and `nf stop` ends the game.

## Leaderboard 🏆

Want bragging rights? It comes with the package, nothing extra to set up. 🎀 (If you pasted the game in by hand, add [`stats.lua`](stats.lua) as a second script next to the first one.)

- Every game gets a cozy three-word name, like "Dewy Clover Burrow".
- When a game ends, everyone's result is saved: their name, role, and whether their side won.
- The host shares a little leaderboard in party chat, and each player gets a private tell with their own record. Hot streaks and meadow regulars get a shout-out. 🔥
- `nf board` shows it to you, `nf board party` shares it with everyone, and `nf stats <name>` shows one player's record.
- `nf export` opens a folder picker and saves every result there as a file. `nf import` opens a file picker and adds the results from an export you already have. 📦 Results you already have are skipped, so it's safe to import the same file twice, or to merge files from other hosts.

Games ended early with `nf stop` aren't counted. If you change the rules, change `nf.stats.cfg.ruleset` so the boards don't mix results from different rules. The details are in `DESIGN.md`.

## More

- 📖 [`DESIGN.md`](DESIGN.md) has the full rules, the order the night resolves in, every host command, the messages players see, and how the leaderboard keeps score.
- 🌱 The script saves its state as it goes, so a reloaded game comes back with its timer held until you type `nf resume`.
- 📦 `./build.sh` builds `NewFawn.mpackage` from `script.lua` and `stats.lua`. To make a release, push a tag like `v1.0.0` and GitHub Actions builds the package and attaches it to a release (a tag with a dash, like `v1.1.0-rc1`, becomes a pre-release). Every pull request builds the package too, and you can download it from the run's artifacts to try it out.

Happy cuddling, little fawns! 🌸
