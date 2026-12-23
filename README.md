# Coffee Art Lover

A cosy, hand-painted coffee shop game. You make each drink from bean to cup, one calm step at a time, and pour your own latte art.

![A customer at the wooden counter of the shop, with a fresh latte in front of her and a heart in its foam](screenshots/counter.webp)

## The game

A customer comes in and orders. Some know exactly what they want. Others only give you hints, such as "I put lemon in everything", and you find the bean that fits.

Then you make the drink. There are eleven different steps, and each one is a small puzzle: choose the bean, weigh the coffee, grind, break the clumps, tamp, pull the shot, steam the milk, pour latte art, pour the water by hand, add the ice, and build the drink in the glass. Each drink uses four to eight of them.

At the end you serve the cup. The customer tastes it, and you get one to three stars, with a tip for the next cup. There is no hurry, and even a poor cup gets a kind word.

| Drink | What it is |
|---|---|
| Espresso | Small and strong, with golden crema |
| Americano | An espresso with hot water, longer and gentler |
| Cappuccino | Espresso and steamed milk under thick, soft foam |
| Latte | Espresso with a lot of milk and a thin layer of foam |
| V60 | Filter coffee, poured by hand through a paper cone |
| Iced latte | Espresso with cold milk over ice |

![Steaming milk in a metal jug: a thermometer shows 62 °C, inside the green zone](screenshots/steam-milk.webp)

## Install and run

There is no ready-made download yet. You run the game with Godot, a free game engine. You do not need to write any code.

1. **Get Godot 4.7.1** from [godotengine.org](https://godotengine.org/download/archive/4.7.1-stable/). Take the standard version for your computer, not the .NET one. Unzip it. On a Mac, move it to your Applications folder.
2. **Get the game.** On [its GitHub page](https://github.com/linostar/coffee-art-lover), press the green **Code** button, then **Download ZIP**, and unzip the file. If you use git, you can clone it instead: `git clone https://github.com/linostar/coffee-art-lover.git`
3. **Open the game in Godot.** Start Godot, press **Import**, and choose the file `project.godot` in the `game` folder.
4. **Wait for the first import.** Godot prepares the pictures and fonts, and shows a progress bar. Red messages are normal this one time.
5. **Press the play button** ▶ at the top right of the Godot window.

If the game does not start or looks wrong the first time, close Godot, open the project again, and press play again.

Next time, open Godot, double-click the game in the list, and press play.

<details>
<summary>Start it from a terminal instead</summary>

In the folder of the game, on a Mac:

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --path game --import   # only the first time
/Applications/Godot.app/Contents/MacOS/Godot --path game
```

On Windows and Linux, use the same two lines with the path of your Godot file instead.

</details>

## How to play

- **Mouse or finger:** press buttons and cards, and hold and drag to pour, steam, comb and tamp. The line at the top always says what to do.
- **Latte art:** hold the jug to pour. Follow the guide for a heart, a tulip or a rosetta, or hide it and pour what you like. A new pour is free.
- **Recipe book** (top right): all drinks, beans and milks, and what each taste means. The game waits while you read.
- **Menu** (top left, or Esc): take a break, change the settings, or leave a drink and start it again.
- **On a phone** (in the browser version): hold it sideways, in landscape.

![A finished heart in a latte, seen from above, with the milk jug beside the cup](screenshots/latte-art.webp)

You can change these settings at any time:

| Setting | What it does |
|---|---|
| Assist | One button does each step for you, with a good result |
| Gentle | Small mistakes count less |
| Left-handed | For latte art, the milk jug is on the left |
| Calm motion | Less movement on the screen |
| Sounds, Music | Off, Low, Medium or High, each on its own |

**With the keyboard only:** turn on Assist. Then Tab or the arrow keys move between the buttons, and Enter or Space presses them.

The game keeps your settings, but it does not save your progress yet.

![The customer laughs with joy: three stars for a balanced latte](screenshots/reaction.webp)

## Licence

The game is free under the MIT licence, see [LICENSE](LICENSE). The two fonts have their own licence, the SIL Open Font License 1.1: [Averia Serif Libre](game/fonts/averiaseriflibre.OFL.txt) and [Caveat Brush](game/fonts/caveatbrush.OFL.txt). All pictures, sounds and music are made by the game's own code.

Do you want to change the game, or build the browser version? See [CONTRIBUTING.md](CONTRIBUTING.md).
