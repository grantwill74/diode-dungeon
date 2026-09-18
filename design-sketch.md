# Main Idea

Diode dungeon is a top-down puzzle game for the Tic-80 inspired by the gameboy game Pyramids of Ra. Levels are grids of tiles, which can be either pits, diodes, or platforms. The goal is to turn on all the diodes, without breaking any of them.

A diode starts "off". When the player steps on it, it turns on. If the player steps on a fully-on diode, it breaks. I'm not sure yet whether a broken diode just prevents 100%ing the level unless the player respawns, or if it shatters and ends the level right then.

Some diodes are required to be pressed multiple times.

Once some percentage of diodes are active, the exit teleporter becomes active.

# Algorithm
The main algorithm is a hamiltonian path generator:
- Set the player's start tile as the current tile, and choose a current direction
- Have a set of weights assigned to going forward, left, right, back (much lower). Use these to random walk.
- Anywhere the random walk touches is assigned a number. The number increments each touch.
- A 1 is a normal diode. A 2 is a two-touch diode, etc. Anything > 3 becomes a platform or something. I'm not sure yet.
- Once a certain number of steps have elapsed, that's the end, drop a teleporter.
- We can use the already-laid tiles to influence the odds of future random walk choices, wave-function-collapse style (though it's influencing policy rather than the actual tiles)

# Ideas for experimentation
- I'd like to have jumping: it's a way to make the game easier while still encouraging 100% play. You still want to avoid it normally. It can also be used to make harder puzzles.
- Grappling hook? Could make for some cooler puzzles.
- Rescuing other adventurers from the dungeon who give you items.
- Maybe items you can pick up, like RAM DIMMs?

# Story
Computer friend is an archeologist who learns of the legend of a great computer wizard who created a giant underground palace with his treasure horde. Among the horde were thousands of RAM chips.

Many archeologists have tried to seek the treasure, never to return (note: maybe have rescuing them be a key goal that lets you go deeper into the dungeon)

With the price of RAM skyrocketing, computer friend can no longer sit idle. Guided by his hopes for riches, he sets of in search of the Wizard's palace, now a dungeon, to seek his fortune.

With the help of you, the player, perhaps he will succeed!

# Scope
Ideally, this game will take 3 months. That might be hillariously optimistic in retrospect, we'll see. My last game took 7 months, so it feels just inside of believable, now that I have more experience with the TIC-80.

# Roadmap
- MVP:
    - a simple room, like 15*15, leaving room for a status bar on the left.
    - Maybe we'll experiment with going interface free, and having a bigger room. but for now...
    - simple dungeon generation: use the algorithm above but no jumps.

Extra features to be placed into releases later:
- An intro with a few stills I draw to introduce the plot above.
- Music. I plan to compose a few minutes every day. This was enough for about 7 songs for my last game, which I finished about halfway in, so it should be doable.
- SFX, to be done as and when needed.
- Tuning: We want the dungeons to be fun. Maybe experiment with making some tutorial dungeons so the player has to learn the key mechanics?

# AI
I want to write the game code myself. However, I'm experimenting with using an AI for project management, testing, and proofs/debugging.

Magispells ended up with like, over 100 tasks and roughly 450 hours or so of estimated tasks (overestimated about 2 to 1, which is good IMO). I spent a non-trivial amount of time managing the Kanban board, and it wasn't super fun. I feel like an LLM could break my feature ideas down into small tasks for me that I can knock fast, and it might actually be a fun way to develop. I don't think anyone has tried this before--inverting the relationship between human and LLM so that the LLM is a PM. 

I tend to work in small sessions of 30mins to 1 hours every day, which will hopefully allow me to check off at least one task per day. Could be very enjoyable.

I also want the LLM to generated unit tests based on key invariants I will add. Normally, I resist using lots of automated testing when I make games because the software design changes so frequently they end up consuming too much bandwidth to rework. I feel like AI could be useful here.

Lastly, I like software proofs. I like invariants, contracts, and formal proofs. I feel like alerting me when my functions fail key invariants or contracts could be useful. This might be dangerous, because AI is often extremely cautious, and games are not life-critical, so I might need to carefully skill them out for it.