# HackerZ

**[Project page](https://hendrikreh.github.io/HackerZ/)** · **[Player’s guide](https://hendrikreh.github.io/HackerZ/guide.html)** · **[Help](https://hendrikreh.github.io/HackerZ/help.html)**

A cyberpunk hacking game for the Mac. You are Z, the last of 26 copies of the same person.
This is a prototype: one big break-in, **Record 026**, from contract to escape, three smaller jobs, a shop to spend what they bring in,
and **Vesper Nine**, a network nobody pays you for and nobody has a map of.

## Play

```bash
python3 scripts/bundle.py
```

builds `dist/HackerZ.app`. Double-click it. Needs macOS 27 and Xcode 27.

New here? Take the **Tutorial** on the start screen: a small practice job with Marrow, who tells you out loud what to do and why.
Your real game waits as it is, and every step can be taken back.

Everything starts at your desk. Click what you want to use, or lean over with `←` and `→`. `Esc` sits back. A controller does all of it too, see below.

| At the desk | |
|---|---|
| Left screen | mail and papers, jobs, the news |
| Right screen | the workbench, your case book, the shop |
| Large screen | where the next run goes. **Enter**, or `⌘↩` from anywhere, takes you through it. Any key skips the flight |
| Notebook | what to do next, and what you have found out |
| Deck | your machine, and what the shop has for it |
| Lamp | sleep a day |

| Inside the network | Keyboard and mouse | PlayStation controller |
|---|---|---|
| Go somewhere | click a platform, building or name, or arrow keys and Return | left stick, `✕` |
| Start a program | `1` to `9` or click its card, then pick a target. It works while you do other things | `L1` `R1`, left stick, `✕` |
| Put it away again | `Esc` | `○` |
| Stop a program | the small square in the System widget, or `X` for the last one | D-pad `←` |
| Read files here | `B` | D-pad `↑` |
| Read what you have | `F`, costs no time | D-pad `↓` |
| Inspect or assemble an instrument | `I` | D-pad `→` |
| Delay a local machine's B pulse | `D` | its button among the widgets |
| Wait one tick | Space | `□` |
| Wait until something happens | `W` | `△` |
| Leave through an exit | `J` | Create |
| Type commands instead | `T`, then `help` | the line in the Terminal widget |
| Look around | drag, scroll or pinch, `C` goes back | right stick, `R2` `L2`, `R3` goes back |
| Move a widget | drag its heading | |
| Hide and show widgets | the Widgets menu, `H` clears the view. The network takes the space they leave | `L3` |
| Choose among the widgets | click, or `Tab` | press the touchpad |

A PlayStation 5 controller works as soon as macOS knows it: pair it in System Settings under Bluetooth. You can connect it in the middle of a run.
Everywhere outside the network the D-pad or the left stick goes from one thing to the next, `✕` presses it, `○` goes back and the right stick scrolls.
At the desk `L1` and `R1` lean over, `△` jacks in and `□` opens the Workshop. Options shows the start screen.
Where there is something to write, letters appear on the screen. Other controllers with two sticks work the same way, with their own names on the hints.
Only choosing a file in **Exchange**, moving a widget and taking a key or button off a command need the mouse or the keyboard.

**Settings → Controls** changes every key, mouse button and controller button. Each command can have two, a clash is marked, and everything can go back
to how it came. The hints on the screen always name what is set, and the controller while you hold it. Marrow says only the usual keys out loud,
and leaves a sentence out if yours are different.

Open **Workshop** at the desk with `⌘I`. Look under the CPU cover, build a circuit or connect a home network.
Everything there is optional. The **Undertow** quotes prices by the day. A pass or a borrowed map can expire while you sleep or after a death.

In **City**, take a commission, check the community log or offer Rill a saved circuit. Watch the mail after a visit to Ottoline’s.
The desk keeps your old map until you enter again. After the story, **Return to city** keeps your career. **City** lets you revisit the ending.
**Ask Wick** gives written suggestions. Inside a network, try `ask map`, `ask signal`, `ask danger` or `ask work`.

Compare a seeded family in **Designs**. A trial is a simulation. Fit a graphics core from the Chandlery to wake one design.
In a network open **I → Nib** to teach from a recording, follow a mentor or watch a local machine.
One task takes two memory. Close the workshop and spend ticks. Leaving cancels the task.
Back up lessons at home before a risky visit. Repair, transfers and visits from an independent traveller are in **Nib**.

In **Workshop → Living Archive**, compare field evidence from different jobs and choose a habitat.
The **Sanctuary** follows individual pupils and distant settlements. Seasons advance on city days, even when you work elsewhere.
Projecting a possible future costs no time. The **Museum** also opens from the case book.

**Careers** offers a fresh start, inheritance from a settlement and reopening a private snapshot.
An inherited career starts with its own deck, resources, knowledge and relationships. Follow **Ancestry** to investigate what survived.
**Exchange** previews a local `.hzshore` file before you choose whether to keep a single item or start a separate career.
Try **Open for preview** with [The Chimes](Examples/The-Chimes.hzshore), an example from a simulated career.
Use a new filename for each export. A capsule can contain up to 16 branches and 16 KiB. Only an explicit opt-in includes the regulator.
The visitor book holds eight contacts. A second visit from the same branch can be previewed without replacing the first entry.

Some jobs have a machine you can watch. Walk on if you like. Spend a tick beside it to take a reading, and jack out to keep it.
The timeline marks a quiet channel with a dot and a missing reading with a question mark. The first visit and the latest return stay on disk.
A scope can keep listening while you move within reach. **Wait On** stops for a match or trouble. The terminal understands `inspect`, `delay`,
`wire`, `plant` and `pass`. Use `help` with a command for details. A station draws one charge a day, even when you are on a different job.

Smaller jobs pay credits and reputation. A Leech can also copy whatever else is worth money. What you carry is the haul in the top bar,
and it is yours once you are out. If you die, it stays with your body until the next copy fetches it.
Credits buy disk space, cores, memory and a few programs that take no disk space. None of it makes you quieter.
Reputation opens new jobs and better shelves in the shop. The machine, the credits and the reputation outlive you, programs don't.

In a dark network you see only what you have seen yourself. A **Surveyor** looks into a place before you go there, ICE is only a noise until it is close,
and the map you draw stays with you, even if you die. What you read ends up in the case book on your desk. Once you know what happened, tell somebody.
Who you tell, and whether you were right, turns out the next morning.

Your deck talks to you during a run: what comes close, how the trace stands, where the way out is. Everything it says is on the screen too.
The clinic has a voice of its own. As long as it is silent, nobody has noticed you.
Five speakers can lend it their voice, or it only writes.

**Settings** (`⌘,`) has the controls, the volume of effects and voices, the difficulty, which you can change at any time, and the size of the window: as large as on a Mac
or an Apple display from 14 to 38 inches, or the whole screen. If the system reduces motion, so does the game, and you change places without flying.

The game saves after every move in `~/Library/Application Support/HackerZ/save.json`. `widgets.json` next to it remembers your widgets,
and `endings.json` the endings you have seen. File > Start Screen takes you back to the beginning without losing anything.
Switching careers keeps the previous save in the private `save.careers` folder next to the active save.
Share only exported capsules. Full saves and shelf copies include private progress.
The game asks before it closes. Only the tutorial has to start over after that.

## Change things

- **Texts, network, ICE, endings:** `Sources/HackerZContent/Record026`. `scenario.json` holds the network, `Documents` the texts.
  The game checks them when it starts and names what is wrong.
- **Small jobs:** one folder each in `Sources/HackerZContent/Jobs`, made like Record 026. The game finds them by itself.
  `terms` in `scenario.json` says what a job pays and how much reputation it needs, `loot` what else is worth taking.
  Names of jobs, texts and loot have to be unique in the whole game.
- **Networks in the dark:** one folder each in `Sources/HackerZContent/Leads`. `inquiry` in `scenario.json` has the facts, the statement with its gaps
  and the people who listen. The rules are in `Darkness.swift` and `Inquiry.swift` in `Sources/HackerZCore`, the commands of the terminal in `Shell.swift`.
- **Ecology and history** live in `Sanctuary.swift` and `History.swift` in `HackerZCore`. `HistoryFile.swift` checks the portable format.
  `SaveFile.swift` keeps full local careers separate. `HistoryTests` plays through restoration, migration and three-player exchange.
- **What to do next:** `Agenda.swift` in `Sources/HackerZContent`. The notebook and the line below the desk follow it.
- **Shop:** prices, sizes and who may buy what are in `Sources/HackerZCore/Shop.swift`, the ranks in `Career.swift` next to it.
- **Tutorial:** the practice job is in `Sources/HackerZContent/Practice`, and what Marrow says in `Lesson.swift` next to it.
  A lesson knows what lights up and when it is done. The tests play through all of them.
- **Voices:** `Adviser.swift` in `Sources/HackerZContent` decides when your deck speaks, `Phrasebook.swift` next to it has the words.
  `House.swift` has both for the clinic.
  `hackerz-sim --voice quiet` (or `loud`, `doomed`) prints everything they say during a whole game.
  Heart, Emma, Michael and George were generated with the open speech model [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) (Apache 2.0).
  Marrow in the tutorial is George too, Hologram is Emma with effects from `voices/make_hologram.py`,
  and the clinic is Michael, lower and with hardly any melody (`voices/device.py`).
  After changing words or names, run `voices/make_voices.py` again. It says what it needs, and records only what is missing.
- **Version and copyright:** at the top and in `Info.plist` of `scripts/bundle.py`. **About** on the start
  screen and in the HackerZ menu shows them, and copies what a bug report needs: the commit it was built from and the Mac it runs on.
- **3D models:** edit the `.blend` files in `blender`, then export them:

  ```bash
  /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P blender/export_models.py
  ```

  Colours come from object names: `edge…` and `pane…` glow in the colour of their state, `spin…` glows and turns, `core…` is dark metal,
  `warm…` is lamplight, `beacon…` is red, `light…` is white. `create_models.py` made them. It keeps every `.blend` that is there, so delete one to make it again.
  The surfaces come from `create_textures.py`.
- **Sky, water and mood:** `Look.swift` in `Sources/HackerZ/Matrix` has one entry for each network. `GlowShader.swift` next to it paints the water, the haze,
  the glow and the room.
- **Your room:** `blender/create_flat.py` builds it and takes one photograph for every light: the lamp, the screens, the city and the neon signs.
  The game puts them onto a plain shape of the desk, so that you can move in it. The large screen is a hole with the network behind it.
  All of it takes about four minutes, `-- preview` makes one small picture, `-- shape` only the shape. Then export `flat` as above.
- **Controls:** `Bindings.swift` in `Sources/HackerZControls` says which key, mouse button and controller button means what to begin with, `Command.swift`
  next to it what there is to do. Texts name a command, as in `{waitOn}`, and `Hints` fills in what is set. What the player changes is in the settings, not in the saved game.
- **Difficulty:** the numbers in `Balance` in `Sources/HackerZCore/Program.swift`, and what the levels change in `Difficulty.swift` next to it.
- **Project page:** the folder `pages`. Every push to `master` that changes it publishes it. The guide and the small workbench in `site.js`
  repeat numbers from `Balance`, the shop and the jobs, so change them together. Keep it free of solutions.

## Check

```bash
scripts/check-local.sh
```

builds everything, runs the tests and lets a scripted player try Record 026 many times:
quiet play must win, loud play must win narrowly, the same trick twice must fail, and nobody may get stuck.
It also does every small job, solves every dark network, fetches everything that sells, and plays a whole career, which must never buy out the shop.
Then it does the most important parts again on the other two difficulties.
`hackerz-sim --loot premiums` tries a single piece, for when you move things around. `--living` plays ten expeditions on each difficulty. `--leads`, `--career` and `--difficulty` run only that part.

`HackerZ --demo quiet` (or `loud`, `doomed`) plays by itself. `--save file.json` uses another save file, `--window 1240x740` starts with another size.

## Parts

| | |
|---|---|
| `HackerZCore` | the rules, without any interface |
| `HackerZContent` | Record 026, the small jobs, Vesper Nine, the tutorial and the scripted players |
| `HackerZControls` | keyboard, mouse and controller: the commands, what they are bound to, and what the hints say |
| `HackerZ` | the app: home, desk, matrix, story, sound |
| `hackerz-sim` | the balance check |

## Licence

© 2026 Hendrik Reh. The source is public, and the game is free for noncommercial use under the
[PolyForm Noncommercial License 1.0.0](LICENSE.md). You may play it, read it, change it and share it, with or without your
changes, as long as nobody makes money with it. Pass the licence and its "Required Notice" line on with every copy. This
covers everything in this repository: code, models, pictures, sounds, voices and texts.

The voices were generated with [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M), which has its own licence, Apache 2.0,
and is not part of this repository. The folders `.agents`, `.beads`, `.claude` and `.codex` and the Beads section of `AGENTS.md`
come from the issue tracker [Beads](https://github.com/gastownhall/beads) and are under its MIT licence.
