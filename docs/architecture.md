# HackerZ · Architectural development plan

[Game design and playtest](game-design.md) · [Package](../Package.swift) · [Local checks](../scripts/check-local.sh)

The Living Network starts with one optional encounter and ends its first milestone when a player has a reason to return, can improve an instrument and sees a lasting response at home. Keep the Swift package, the native Mac app and the existing content. Make each phase playable on its own. This document proposes implementation choices for the approved direction. Beads owns the work order, status and acceptance criteria.

## Delivery sequence

| Phase | Beads epic | Playable outcome | Architectural change to justify at that point |
| --- | --- | --- | --- |
| 1 | `HackerZ-uwb` | Observe, experiment and revisit The Pawn Ticket | An optional authored machine, tick-based events and retained evidence |
| 2 | `HackerZ-a2z` | Repair Pip and revise an instrument, then expand the workshop | Companion state, bounded component evaluation, evidence replay and saved designs |
| 3 | `HackerZ-bft` | Place machines, create a guardian and defend home | Editable home layouts, individual histories and local simulations |
| 4 | `HackerZ-2ma` | See a rival or company respond to a past choice | Explicit world advances, stable identities, trade and playable continuation after an ending |
| 5 | `HackerZ-4iq` | Train an agent and meet it again after independence | Deterministic evaluations, inherited designs and individual memories |
| 6 | `HackerZ-i9f` | Establish a sanctuary, observe teaching and follow a community | Habitat resources, social learning, population summaries and subjective clocks |
| 7 | `HackerZ-4g6` | Investigate a historical branch and recognise a descendant | Provenance, separate archives, evidence-based reconstruction and local exchange |

**Two decisions govern the first milestone.** At `HackerZ-uwb.6`, watch a player revisit a machine before expanding the equipment. At `HackerZ-a2z.5`, run the first-hour and ten-expedition checks before committing to an expansive programming environment. The two remaining phase 2 tasks are outside the first hour. Later issues describe outcomes that can be split when the previous playtest supplies evidence.

## Keep the existing boundaries

| Owner | Existing entry points | Extension |
| --- | --- | --- |
| HackerZCore | [Game](../Sources/HackerZCore/Game.swift), [state and actions](../Sources/HackerZCore/GameState.swift), [Scenario](../Sources/HackerZCore/Scenario.swift) | Validate definitions, resolve actions, simulate one tick, filter observations, retain knowledge. No files, UI or wall clock. |
| HackerZContent | [Loader](../Sources/HackerZContent/Loader.swift), [pawnshop](../Sources/HackerZContent/Jobs/pawnshop/scenario.json), [Shell](../Sources/HackerZContent/Shell.swift), [Agenda](../Sources/HackerZContent/Agenda.swift) | Authored parameters and words, context-aware command parsing, hints and evidence-based desk suggestions. Keep job IDs out of rule branches. |
| HackerZ | [Stage](../Sources/HackerZ/Tutorial/Stage.swift), [Session](../Sources/HackerZ/System/Session.swift), [Workbench](../Sources/HackerZ/Desk/WorkbenchPanel.swift), [Case book](../Sources/HackerZ/Desk/CasePanel.swift) | Draft edits and presentation. Submit actions once and play events back in order. Separate practice, career and temporary simulations. |
| 3D and sound | [NetworkView](../Sources/HackerZ/Matrix/NetworkView.swift), [MatrixScene](../Sources/HackerZ/Matrix/MatrixScene.swift), [Sound](../Sources/HackerZ/System/Sound.swift) | Present the same observed events with motion, text and optional audio. A rendered frame never advances a rule. |
| Tests and simulation | [Core tests](../Tests/HackerZCoreTests), [Content tests](../Tests/HackerZContentTests), [Player](../Sources/HackerZContent/Player.swift), [hackerz-sim](../Sources/hackerz-sim/main.swift) | Verify rules on a minimal fixture, authored paths through real actions and the unchanged career balance. |

Keep a single flow from a click, keyboard action or shell command through `Game.apply` to an ordered array of events. Inspection queries are pure. Every state-changing action goes through `objection(to:)`. A refusal returns a reason without changing time, randomness, resources or state. The rules judge observed results, so the player can use a solution the authored example didn't anticipate.

## Phase 1 · One machine, two visits

### Start with a synthetic clock

The first task is `HackerZ-uwb.1`. Build a tiny fixture next to [Small.swift](../Tests/HackerZCoreTests/Small.swift). Use an optional list of machine definitions on `Scenario`. Each has a stable local ID, node, two positive integer periods and initial offsets in range. Bound the periods and list length. Extend `Scenario.problems()` so `Contract` can report malformed data before play. Absent definitions mean no machinery. A single behaviour is enough to test the timing.

Use a pure transition over previous state and tick inputs. A synthetic example exercises the boundary between the two visits without committing to puzzle values for the shipped job.

| Fixture | Channel A fires | Channel B fires | First simultaneous reading |
| --- | --- | --- | --- |
| First six ticks | 2, 4, 6 | 3, 6 | 6 |
| B shifted one tick later | 2, 4, 6 | 1, 4 | 4 |

For the shifted cycle, tick 1 is the continuation of a periodic signal. Start counting at tick 1. Check both the pulses and quiet ticks. Split the replay at tick 3, round-trip through the save codec, then compare the remaining events and final state to uninterrupted play. The ordinary and shifted cases must be distinguishable without random guesses.

### Timing and observation contracts

1. Preserve existing pre-tick rules, including arrival contact. `Game.tick` advances the counter, applies trace, emits the tick and calls `compute`.
2. Run the new machine step after computing programs and before `moveIce`. A sensor that finishes starting this tick can record this tick. Evaluate machines in stable ID order against the same snapshot. Stage outputs before applying them. Keep the existing order of ICE, traps, contact, trace checks and exit closure. A scenario without machines does no extra work that changes events or the random stream.
3. For the proposed intervention, a valid local action delays the next eligible pulse once. Consume the activation tick, mark the intervention in evidence and clear it after use. Limit pending changes and reject duplicate requests. Waiting remains a viable alternative. Use existing trace and patrol pressure first. Tune extra noise only after testing.
4. Use [Darkness](../Sources/HackerZCore/Darkness.swift) for visibility, then require local observation or a valid deployed sensor for a live reading. A known node alone gives no current reading. Represent an unobserved interval separately from a measured zero. Send only observable samples to presentation. Never expose the hidden definition through forecasts, hints or command completion.
5. For a first prototype, keep a small rolling buffer per active instrument and retain only selected, bounded evidence per machine at the desk. A reading identifies its job, machine, tick, channel, value and any intervention. On extraction promote recorded evidence before `jackOut` can call `choose(nil)` or `startNewDay`. Key persistent data by job and machine. A later successful observation can add evidence without paying the contract again.
6. Move to the changed condition once after evidence is banked. Hold it stable across sleep, failure and retry. Make both observation and intervention paths available. Derive success from demonstrated machine behaviour. Ignore the exact program, route and tick number. Ensure the player can always return after a normal paid exit.

Use an explicit route for the optional experiment. `Player.reach` currently groups search states by position, ICE, locks, processes and a few progress fields. That can discard a meaningful wait. Prefer `Player.perform` for the synthetic timing sequence and experiment. If a later goal needs search, extend its key with a bounded cycle phase and relevant progress only for those goals. Including the absolute tick or full recording in every key makes unrelated searches much more expensive.

## Phase 2 · Give the experiment a purpose

### State and compatibility

These are proposed responsibilities. Introduce fields only as their first consumer arrives.

| Lifetime | Minimum data | On failure or reload |
| --- | --- | --- |
| Scenario | Machine ID, host node, behaviour parameters | Validate when loading content. Never copy a mutable scenario into the save. |
| Run | Machine phase if not derivable, pending intervention, active instrument, recent readings | Restore exactly mid-run. Clear pending work on exit or reboot. Unbanked readings can be measured again. |
| GameState | Evidence by job and machine, condition reached, companion identity, repair, learned gestures and home designs | Default absent fields for old desk, run, echo and epilogue saves. Keep home work through death. |
| Deck and Echo | Deployable program and the design needed to reconstruct its behaviour | Preserve the existing loss, recovery and replacement rules for the latest echo. Keep home blueprints independent of executable copies. |
| Session | Uncommitted draft, focus, animation and displayed observations | Recreate from the last settled state. Never persist an animation as a rule outcome. |

[SaveFile](../Sources/HackerZ/System/SaveFile.swift) continues to own file operations. A Swift stored-property default alone does not handle missing nonoptional keys in synthesised decoding. Follow the keyed decoding patterns in [Machine.swift](../Sources/HackerZCore/Machine.swift) and Darkness.swift, or use explicit optional decoding. Test genuinely missing JSON keys. Avoid silent resets for malformed data. On content change ignore unavailable optional machinery safely and protect the rest of the career. Preserve the existing fallback for a removed job.

The smallest companion is a named persistent individual with a repair choice and a learned response. Use a simple CPU state machine. Let the player inspect the home deck without consuming a run, changing jobs or entering practice. When both repair and qualifying evidence exist, unlock the gesture once regardless of order. Avoid random rolls, real-time animations or a chosen name determining progress. Save the outcome at the usual action boundary.

### Instrument execution

- Begin with a small acyclic graph of typed readings, a recording and a comparison. Check ports, sizes, evidence access, range, valid references and a bounded total expanded component count. Reject recursive inclusion. Give independent nodes a stable evaluation order. Replaying a recording reads only its captured inputs.
- Keep a value blueprint at home. Snapshot the compiled design into a deployable program so an edit cannot silently rewrite a running copy or an echo. Allow packaging one combination for reuse with all its underlying costs. The first UI needs a handful of connections and one output.
- Reuse program admission, disk, memory, reach and CPU sharing. Audit [Program.swift](../Sources/HackerZCore/Program.swift) before adding a payload. `Part` maps raw values and balance, learning, UI and speech depend on those cases. A new case must be reflected in each relevant switch and test. Preserve existing actions and old saves. Avoid multiplying old loadouts in scripted searches.
- Charge active work through the current scheduler. Keep a listening sensor resident like a watching process. Align `Running`, `Run.schedule`, `Game.forecast`, `upcoming`, stop, range loss and actual completion. Avoid silently stopping or overcommitting processes. Ensure the starter deck can carry a useful setup alongside the paid job's tools. Prove this with a route before choosing costs.
- After the first-hour test, a visual editor and fictional language can lower to the same bounded representation. Represent advanced functions as blocks. Restrict execution to game values and explicit simulation operations, with limits on work per tick and memory. Keep user programs out of the host runtime.

### Presentation and feedback

[Session](../Sources/HackerZ/System/Session.swift) applies the whole action before presenting the first event. A two-tick action therefore needs the reading inside each event. Advance a displayed timeline alongside the existing shown values, then reconcile in `settle()`. Do not read the final run for a previous frame. Rehydrate the same display from saved state after launch.

Teach `Shell.command` and parsing the same operations the UI sends. Repeated routine samples must not interrupt `waitForNews` on every tick. Its `isNews` currently defaults to true. Stop for a requested observation, exceptional change, loss of a sensor, danger, user cancellation or phase change. Preserve the existing wait bound and let players inspect a history without advancing time.

Keep one RealityView for home and runs. Build a scene before revealing it. Reuse shared geometry and batched instances for pulses and inhabitants. Keep the scene readable with motion reduced, sound off and colour-independent labels. A diagram, a terminal response and the 3D view should agree on missing evidence. Mark code called by render and audio threads `nonisolated` as required by the app target. For new spoken text check voice coverage and the local recording workflow in [AGENTS.md](../AGENTS.md). Keep the enemy silent until detection.

## Later phases and boundaries

| When a feature earns its place | Extend the existing model | Protect against |
| --- | --- | --- |
| Home and ICE | Separate an editable layout from a validated active snapshot. Reuse authored node and edge semantics. Evaluate defence rehearsals on a copy. | Plans spending resources early, repeated interruptions, accidental asset loss |
| City and rivals | Apply ordered changes on explicit in-game advances. Separate facts, each actor's observations and reports. Keep authored anchors valid when generating variations. Provide an explicit return from the epilogue without replaying delivery. | Updates while closed, stale clues presented as facts, repeated payouts and dead ends |
| Evolution | Separate blueprint lineage, an evaluation, a persistent individual and its memory. Give training its own reproducible random stream and a GPU budget. | Trial populations becoming permanent saves, changed ICE randomness, uncontrolled agent actions |
| Habitats | Advance settlements at bounded intervals using integer subjective-time ratios. Keep detailed histories for tracked individuals and summaries for distant populations. | Offscreen work scaling with every creature, unwinnable early-career demands, confusing ancestry with teaching |
| History | Store evidence separately from claims. Export a versioned historical snapshot with lineage and branch identifiers. Preview selected imports, bound data sizes and keep private material out by default. | Overwriting saves, duplicate individuals, inherited spoilers, untrusted host execution or lost authorship |

Before expanding a phase, run a small representative world and compare time per turn, save size, reload behaviour and visible frame cost to the previous playable build. Pick budgets from measurements. Keep the native Swift package, existing bundle script, local signing and original English world throughout.

## Integration and checks

Use the shared Beads tracker. `HackerZ-py5` owns the original playtest questions. `HackerZ-j70.5` covers the expiring market, `HackerZ-j70.8` covers company changes and `HackerZ-19b.5` covers AI hardware and rivals. New issues link to them. Coordinate those interfaces as the related phases approach. `HackerZ-j70.7` is a separate adviser proposal. Pip begins nonverbal. This chapter makes no decision about making Record 026 dark.

From the assigned checkout, find the next playable increment and inspect its criteria.

```sh
bd ready -l first-hour
bd show HackerZ-uwb.1
bd list -l living-network --limit 0
bd dep cycles
```

For each change use [the project checks](../AGENTS.md). Run `scripts/check-local.sh` for the build, Swift tests and release simulator. Source `scripts/use-xcode.sh` before invoking Swift or xcrun directly. Exercise the following risks where the change can affect them.

| Risk | Evidence to collect |
| --- | --- |
| Rule regression | Pure fixtures, refusals, seed replay, old and mid-run saves, edge cases when a tick ends a run, and the same result from typing and clicking |
| Broken job or progression | Scripted paid-only, observe, intervene, retry and late-repair paths. Check every difficulty, unchanged Record 026 balance, all jobs, loot, investigations and the shop ceiling. |
| UI leakage or loss of control | Inspect both 1240×740 and 2490×1801 for at least six seconds in the active 3D view. Test a resumed side job, lost foresight, silenced audio, reduced motion and waiting near danger. |
| User data or documentation | Use `--save` with a disposable copy. Restore shared settings. Keep the README, player guide, terminal help and recorded lines accurate and spoiler-free as features ship. |
| A solved puzzle that nobody wants to revisit | Follow the [human playtest](game-design.md#how-we-decide-whether-to-expand). Record findings in Beads before widening scope. |

The first result worth reviewing is a short replay on a synthetic machine, a matching save/resume test and evidence that existing scenarios are unaffected. A larger editor, ecosystem or world simulation is unnecessary for that review.
