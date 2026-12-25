# HackerZ

A cyberpunk hacking game for the Mac. You are Z, the last of 26 copies of the same person.
This is the first prototype: one break-in, **Record 026**, from contract to escape.

## Play

```bash
python3 scripts/bundle.py
```

builds `dist/HackerZ.app`. Double-click it. Needs macOS 27 and Xcode 27.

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

The game saves after every move in `~/Library/Application Support/HackerZ/save.json`. `widgets.json` next to it remembers your widgets.

## Change things

- **Texts, network, ICE, endings:** `Sources/HackerZContent/Record026`. `scenario.json` holds the network, `Documents` the texts.
  The game checks them when it starts and names what is wrong.
- **3D models:** edit the `.blend` files in `blender`, then export them:

  ```bash
  /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P blender/export_models.py
  ```

  Colours come from object names: `edge…` glows in the colour of its state, `spin…` glows and turns, `core…` is dark, `light…` is white.
- **Difficulty:** the numbers in `Balance` in `Sources/HackerZCore/Program.swift`.

## Check

```bash
scripts/check-local.sh
```

builds everything, runs the tests and lets a scripted player try Record 026 many times:
quiet play must win, loud play must win narrowly, the same trick twice must fail, and nobody may get stuck.

`HackerZ --demo quiet` (or `loud`, `doomed`) plays by itself. `--save file.json` uses another save file.

## Parts

| | |
|---|---|
| `HackerZCore` | the rules, without any interface |
| `HackerZContent` | Record 026 and the scripted players |
| `HackerZ` | the app: desk, matrix, story, sound |
| `hackerz-sim` | the balance check |
