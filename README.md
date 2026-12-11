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

1. In Mudlet, open the Script Editor, add a new Script, paste in [`script.lua`](script.lua) and save. Saving again reloads it safely.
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

## More

- 📖 [`DESIGN.md`](DESIGN.md) has the full rules, the order the night resolves in, every host command, and the messages players see.
- 🌱 The script saves its state as it goes, so a reloaded game comes back with its timer held until you type `nf resume`.

Happy cuddling, little fawns! 🌸
