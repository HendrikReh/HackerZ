# HackerZ

**[Project page](https://hendrikreh.github.io/HackerZ/)** · **[Player’s guide](https://hendrikreh.github.io/HackerZ/guide.html)** · **[Help](https://hendrikreh.github.io/HackerZ/help.html)**

A cyberpunk hacking game for the Mac. You are Z, the last of 26 copies of the same person.
This is a prototype: one big break-in, **Record 026**, from contract to escape, three smaller jobs, and a shop to spend what they bring in.

## Play

```bash
python3 scripts/bundle.py
```

builds `dist/HackerZ.app`. Double-click it. Needs macOS 27 and Xcode 27.

New here? Take the **Tutorial** on the start screen: a small practice job with Marrow, who tells you out loud what to do and why.
Your real game waits as it is, and every step can be taken back.

| Inside the network | |
|---|---|
| Go somewhere | click a node, or arrow keys and Return |
| Start a program | `1` to `9` or click its card, then pick a target. It works while you do other things |
| Stop a program | the small square in the System widget, or `X` for the last one |
| Read files here | `B` |
| Read what you have | `F`, costs no time |
| Wait one tick | Space |
| Wait until something happens | `W` |
| Leave through an exit | `J` |
| Look around | drag, scroll or pinch, `C` goes back |
| Move a widget | drag its heading |
| Hide and show widgets | the Widgets menu, `H` clears the view |

Smaller jobs pay credits and reputation. A Leech can also copy whatever else is worth money. What you carry is the haul in the top bar,
and it is yours once you are out. If you die, it stays with your body until the next copy fetches it.
Credits buy disk space, cores, memory and a few programs that take no disk space. None of it makes you quieter.
Reputation opens new jobs and better shelves in the shop. The machine, the credits and the reputation outlive you, programs don't.

Your deck talks to you during a run: what comes close, how the trace stands, where the way out is. Everything it says is on the screen too.
The clinic has a voice of its own. As long as it is silent, nobody has noticed you.
The Sound menu has five speakers for your deck, text without speech, and the off switch for everybody.

The game saves after every move in `~/Library/Application Support/HackerZ/save.json`. `widgets.json` next to it remembers your widgets,
and `endings.json` the endings you have seen. File > Start Screen takes you back to the beginning without losing anything.
The game asks before it closes. Only the tutorial has to start over after that.

## Change things

- **Texts, network, ICE, endings:** `Sources/HackerZContent/Record026`. `scenario.json` holds the network, `Documents` the texts.
  The game checks them when it starts and names what is wrong.
- **Small jobs:** one folder each in `Sources/HackerZContent/Jobs`, made like Record 026. The game finds them by itself.
  `terms` in `scenario.json` says what a job pays and how much reputation it needs, `loot` what else is worth taking.
  Names of jobs, texts and loot have to be unique in the whole game.
- **Shop:** prices, sizes and who may buy what are in `Sources/HackerZCore/Shop.swift`, the ranks in `Career.swift` next to it.
- **Tutorial:** the practice job is in `Sources/HackerZContent/Practice`, and what Marrow says in `Lesson.swift` next to it.
  A lesson knows what lights up and when it is done. The tests play through all of them.
- **Voices:** `Adviser.swift` in `Sources/HackerZContent` decides when your deck speaks, `Phrasebook.swift` next to it has the words.
  `House.swift` has both for the clinic.
  `hackerz-sim --voice quiet` (or `loud`, `doomed`) prints everything they say during a whole game.
  Heart, Emma, Michael and George were generated with the open speech model [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) (Apache 2.0).
  Marrow in the tutorial is George too, Hologram is Emma with effects from `voices/make_hologram.py`,
  and the clinic is Michael, lower and with hardly any melody (`voices/device.py`).
  After changing words or names, run `voices/make_voices.py` again. It says what it needs.
- **Version and copyright:** at the top and in `Info.plist` of `scripts/bundle.py`. **About** on the start
  screen and in the HackerZ menu shows them, with the commit it was built from and the Mac it runs on.
- **3D models:** edit the `.blend` files in `blender`, then export them:

  ```bash
  /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P blender/export_models.py
  ```

  Colours come from object names: `edge…` glows in the colour of its state, `spin…` glows and turns, `core…` is dark, `light…` is white.
- **Difficulty:** the numbers in `Balance` in `Sources/HackerZCore/Program.swift`.
- **Project page:** the folder `pages`. Every push to `master` that changes it publishes it. The guide and the small workbench in `site.js`
  repeat numbers from `Balance`, the shop and the jobs, so change them together. Keep it free of solutions.

## Check

```bash
scripts/check-local.sh
```

builds everything, runs the tests and lets a scripted player try Record 026 many times:
quiet play must win, loud play must win narrowly, the same trick twice must fail, and nobody may get stuck.
It also does every small job, fetches everything that sells, and plays a whole career, which must never buy out the shop.
`hackerz-sim --loot premiums` tries a single piece, for when you move things around.

`HackerZ --demo quiet` (or `loud`, `doomed`) plays by itself. `--save file.json` uses another save file.

## Parts

| | |
|---|---|
| `HackerZCore` | the rules, without any interface |
| `HackerZContent` | Record 026, the small jobs, the tutorial and the scripted players |
| `HackerZ` | the app: desk, matrix, story, sound |
| `hackerz-sim` | the balance check |

## Licence

© 2026 Hendrik Reh. The source is public, and the game is free for noncommercial use under the
[PolyForm Noncommercial License 1.0.0](LICENSE.md). You may play it, read it, change it and share it, with or without your
changes, as long as nobody makes money with it. Pass the licence and its "Required Notice" line on with every copy. This
covers everything in this repository: code, models, pictures, sounds, voices and texts.

The voices were generated with [Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M), which has its own licence, Apache 2.0,
and is not part of this repository. The folders `.agents`, `.beads`, `.claude` and `.codex` and the Beads section of `AGENTS.md`
come from the issue tracker [Beads](https://github.com/gastownhall/beads) and are under its MIT licence.
