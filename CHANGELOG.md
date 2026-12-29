# Changelog

What is new in HackerZ, for people who play it. No solutions in here.

## Unreleased

The Living Network: reasons to go back into a place you have already been paid for. All of it is optional.

### New

- **Play with a PlayStation 5 controller.** Connect it whenever you like, also in the middle of a run. It gets you through everything, from the start screen
  to the end of a job, and letters appear on the screen where there is something to write. Other controllers with two sticks work too.
- **Your own controls.** Settings has a new page, Controls. Change any key, mouse button or controller button, give a command a second one,
  see what clashes, and put things back to how they came.
- **Machines you can watch.** Some jobs have one. Spend a tick beside it to take a reading, delay it with `D`, and jack out to keep what you recorded. The next visit can look different.
- **A Workshop** at the desk (`⌘I`). Look under the CPU cover, build a circuit that watches a machine for you, and test it on your recordings before you take it along. In a network, `I` opens it.
- **A home network** with an archive, and a guardian you set up yourself. Somebody may knock.
- **The Undertow,** where passes and borrowed maps change their price every day and soon expire.
- **Graphics cores** in the shop. With one you can wake a design you have grown in the Workshop, and teach it during a visit with what you recorded.
- **A city that remembers.** Take small commissions, read the community log and get to know Rill, who also goes into networks. Places change after a visit, so an old map can be wrong.
- **The Living Archive** compares what you brought home from different jobs. There is a sanctuary to look after, and its seasons go on while you work elsewhere.
- **Careers.** Start afresh, inherit from a settlement or reopen a career you put away. You can swap histories with other players as small `.hzshore` files, and look at one before you keep anything. [The Chimes](Examples/The-Chimes.hzshore) is one to try.
- **Ask Wick** what to make of the map, a signal, a danger or your work. Wick knows only what you have seen, and can be wrong.
- **New words for the terminal:** `inspect`, `delay`, `wire`, `plant`, `pass` and `ask`.

### Changed

- **Your career goes on after the story.** Return to the city from the end screen, and look at your ending again whenever you like.
- **A new game no longer erases the old one.** It stays on your Mac under Workshop → Living Archive → Careers.
- **Hints name the keys you have set,** and the buttons of the controller while you hold it. That goes for the tutorial and How to Play as well.
- **The arrow keys go from button to button** on the screens of the desk and in the menus, and Return presses. `Tab` takes you into the widgets of a network.
- **You can click the platforms and buildings** in a network, not only the names.
- Widgets and their text grow with the window.
- **The network uses the free space at the sides.** It is as large as it can be without anything of it getting behind a widget.
  With all widgets open that shows in a large window. In a smaller one there is nothing free until you close or move one, or clear the view with `H`.
- **A new About,** with what the game is made with and its license. One button copies what a bug report needs.
- The 3D view gives the processor less to do while you play. It looks the same.

## 0.3.1: Quiet while you are away (2026-12-26)

[Release notes and build steps](https://github.com/HendrikReh/HackerZ/releases/tag/v0.3.1)

### Fixed

- The game no longer keeps the Mac busy while you work in another app. Its picture stands still then, and goes on when you come back.

## 0.3.0: Nobody has a map (2026-12-26)

A second story, a room to plan it in, and work that pays. [Release notes and build steps](https://github.com/HendrikReh/HackerZ/releases/tag/v0.3.0)

### New

- **Vesper Nine**, a network nobody pays you for and nobody has a map of. You see only what you have seen yourself, and a guard is only a noise until it is close.
  The map you draw is yours for good. What you read ends up in a case book, and in the end you decide who hears what happened.
- **The Surveyor**, a program that looks into a place before you go there.
- **A terminal.** Press `T` in any network and type what you would otherwise click: `go`, `scan`, `run`, `take`. `help` lists the rest.
- **Three smaller jobs:** The Pawn Ticket, The Shopping List and The Switching Plan. They pay credits and reputation, and reputation opens the next one.
- **Things worth taking.** A Leech also copies other data that sells. It is your haul, and it is yours once you are out. If you die, it stays with your body.
- **A shop** for disk space, processor cores, memory and three finished programs. Hardware, credits and reputation outlive you. Nothing in it makes you quieter.
- **Settings** (`⌘,`) with volumes for effects and voices, the size of the window from 14 to 38 inches or the full screen, and three difficulties. You can change them at any time, and Normal is the balance from before.

### Changed

- **The desk is a room now.** Mail, jobs and news are on the left screen, the workbench, the case book and the shop on the right one. The large one shows where the next run goes, and you fly through it into the network. Any key skips the flight.
- **A notebook on the desk** says what to do next.
- **A new look for every network,** with its own sky, water and light. All models are made again.
- The Log widget has become the Terminal.
- With Reduce Motion, you change places without flying.
- The five deck voices are recorded again, with the new names and lines, and they talk in Vesper Nine too.
- The game is free for noncommercial use under the [PolyForm Noncommercial License](LICENSE.md).

### Fixed

- Continuing a game that was saved inside a small job no longer shows a black network. Only copies built from the source after 0.2.0 had this.
- The buttons of the workbench stay in place while you build.

Saved games from 0.2.0 still load.

## 0.2.0: Somebody is listening (2026-12-26)

The first release. [Release notes and build steps](https://github.com/HendrikReh/HackerZ/releases/tag/v0.2.0)

### New

- **The clinic speaks,** but only once something has given you away.
- **Your deck speaks.** It warns you of ICE, trace and closing exits, and never knows more than the screen shows. There are five speakers, and everything can be read without sound.
- **A tutorial,** "The Ferry Ledger", in 24 lessons that Marrow reads to you.
- **Programs run side by side.** They take time, share the processor and need memory. A Lull covers the noise of a Breaker, and a Leech can wait behind one.
- **Widgets around the network:** goal, map, next ticks, system, what they know about you, and a log. You can move and hide them.
- **A start screen, an end screen** and a question before the game closes.
- **Finished programs can be changed** at the workbench.
- **About HackerZ** shows the version, the build and your Mac.
- `W` waits until something happens, `X` stops the last program, `H` clears the view.

### Changed

- The trace grows by one every second tick, to make up for programs that take time. Noise, sleep and work are balanced again.
- The smallest window is 1240 × 740.

### Fixed

- The 3D view no longer stays empty after you come back from the desk.
- The forecast no longer gives away the moves of the ICE to somebody who has forgotten how to see them.

## 0.1.0 (2026-12-25)

The first playable prototype, never released on its own: one complete break-in, **Record 026**, from the contract to one of three endings.
ICE that learns your tricks, a trace that never goes down, and a next copy of you that wakes up a day later.
