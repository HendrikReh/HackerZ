# HackerZ: instructions for coding agents

The one source of truth for every coding agent. `CLAUDE.md` only imports this file, so edit here.

HackerZ is a native Mac game in Swift. [README.md](README.md) says how to play it, change its content and check it. Read it before your first change.

## Settled

Hendrik decided these. Ask him before you depart from one.

- **Apple frameworks only.** SwiftUI, RealityKit, AVFAudio and GameController on macOS 27. Tools like Blender and Kokoro stay outside: the game ships what they produce.
- **A Swift package and `scripts/bundle.py`** build the app. An Xcode project comes when the App Store, iCloud or Game Center needs one.
- **An original world, in English.** Gibson gives the mood, the names and places are our own. The title is "HackerZ", alone.
- **The player finds the solution.** The vault phrase, the badge that holds, what Record 026 really is and what happened in Vesper Nine belong inside the game. README, start screen, tutorial, spoken lines and commit messages stay free of them.
- **Signed on this Mac only.** Developer ID, notarization and publishing wait until he asks.

The memories that `bd prime` prints hold the rest: hardware rules, story, and what was learned the hard way. Read them before you touch the 3D view, sound, dialogs, the build, or anything about hardware and the shop.

## How it fits together

- **`HackerZCore`** is the rules: `Game.apply(Action)` returns `[Event]`, and the same seed always gives the same game. UI, files and the clock stay outside. A new rule goes here, with a test.
- **`HackerZContent`** is everything that knows a contract: the texts and networks of Record 026, the small jobs and the dark networks (`Leads`), the scripted players (`Route`), the commands of the terminal (`Shell`), what to do next at the desk (`Agenda`), the tutorial (`Lesson`, `Course`), the voice of the deck (`Adviser` decides what is said, `Phrasebook` has the words) and that of the enemy (`House`, silent until you are noticed).
- **`HackerZControls`** knows no game: what the player can do (`Command`), which key, mouse button or controller button does it (`Bindings`), and how to say so (`Hints`).
- **Every key and button becomes a `Command`.** `Controls` in the app takes them all, and nothing else listens for keys. So no `.keyboardShortcut` or `.onKeyPress`,
  except in the menu bar, and Return and Esc for the buttons of dialogs and pages. A text that names a key takes it from `controls.hints`, as in `{waitOn}`.
- **A controller finds its way by itself.** `Navigator` reads the buttons of a window from what a screen reader gets, so every button needs a name and nothing works by tapping a plain view.
  `Navigator.first` marks where a page begins, `Navigator.aside` what takes something away.
- **`HackerZ`** is the app. `Stage` holds the real game and the practice job. `Game.scenario` is the job you are on, `Session.main` always Record 026. `Session` sends the actions and plays the events back one at a time, so the screen lags behind the rules: views show `shownPhase`, `shownTrace` and `shownCredits`, not `state`.
- **One `RealityView`** (`NetworkView`) serves every screen, the desk too. A second one sometimes stays black.
  While another app is in front, it stands still after 3 seconds (`Rest`). So a test copy in the background shows a photograph, not the live view.
- **Shapes cost, triangles don't.** Every separate shape in the 3D view is work for the processor in every picture, however simple it is.
  So `gather` joins the parts of a model that share a material, and a `Swarm` draws one shape at many places. Add to these instead of adding entities.
- **The room is a picture.** `Flat` knows where everything on the desk is, `GlowShader` paints Blender's photographs onto a plain black shape, and what you read on the screens is SwiftUI in perspective (`HomeView`). The network stands behind the large screen, which is a hole.
- **The desk gives nothing away.** Of a dark network it shows only what the player has seen.
- **The app target is on the main actor by default.** Code that the audio or render thread calls has to be `nonisolated`.
- **Saved games outlive versions.** A new field in `GameState`, `Run`, `Echo` or `Career` needs a default for saves that lack it.
- **Hints know what the player knows.** Seeing the ICE's next steps is a skill (`.foresight`) that can be lost, and every hint, widget and spoken line loses it too.

## Check

Run `source scripts/use-xcode.sh` in every shell before `swift` or `xcrun`. It finds Xcode on the external drive and leaves `xcode-select` as it is.

A change is done when:

1. `scripts/check-local.sh` exits with 0. It builds, runs all tests and has scripted players prove that every job is still winnable and Record 026 still tense. `swift test --filter "Advice/"` runs a single suite meanwhile.
2. You have seen it in the running app, if it can be seen. Look at 1240×740, the smallest window, and at 2490×1801, Hendrik's own. Stay in the 3D view for at least 6 seconds: its faults come late.
3. The README still tells the truth.

If you changed a phrase, a lesson, a line of the enemy, or the name of a node or of ICE, the recorded voices lack it and a test says so. `voices/venv/bin/python voices/make_voices.py voices/model` records what is missing. The speech model and its Python stay in those two folders, which git ignores. If they are gone, they are a download of about 1.2 GB, so ask first.

## Hendrik's Mac

He plays while you work.

- **His save** is `~/Library/Application Support/HackerZ/save.json`. Test with `HackerZ --save <copy>`. Settings are shared by all copies of the app (`com.hendrikreh.hackerz`), so put back what a test changed.
- **His running game** comes from `dist`. Look with `pgrep -fl HackerZ.app/Contents` before you run `scripts/bundle.py`. If it is open, build with `swift build -c release` and give him the command for later.
- **Stop only what you started**, by process id.
- **Shell commands must not ask back**: `cp -f`, `mv -f`, `rm -f`, `ssh -o BatchMode=yes`. Some are aliased to ask.

## Commit and push

Commit, push and `bd dolt push` each wait for his request, and one request covers one action. Finish by reporting what changed, what you checked and what is open.

<!-- BEGIN BEADS CODEX SETUP: generated by bd setup codex -->
## Beads Issue Tracker

Use Beads (`bd`) for durable task tracking in repositories that include it. Use the `beads` skill at `.agents/skills/beads/SKILL.md` (project install) or `~/.agents/skills/beads/SKILL.md` (global install) for Beads workflow guidance, then use the `bd` CLI for issue operations.

### Quick Reference

```bash
bd ready                # Find available work
bd show <id>            # View issue details
bd update <id> --claim  # Claim work
bd close <id>           # Complete work
bd prime                # Refresh Beads context
```

### Rules

- Use `bd` for all task tracking; do not create markdown TODO lists.
- Run `bd prime` when Beads context is missing or stale. Codex 0.129.0+ can load Beads context automatically through native hooks; use `/hooks` to inspect or toggle them.
- Keep durable project facts in Beads via `bd remember` rather than in per-tool memory files, which fragment across accounts; per-operator preferences belong in your harness's own memory.

**Architecture in one line:** issues live in a local Dolt DB; sync uses `refs/dolt/data` on your git remote; `.beads/issues.jsonl` is a passive export. See https://github.com/gastownhall/beads/blob/main/docs/core-concepts/sync-concepts.md for details and anti-patterns.
<!-- END BEADS CODEX SETUP -->
