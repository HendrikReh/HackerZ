# ADR 07 · Keep release evidence reproducible and honest

Accepted on 30 December 2026 for HackerZ 0.4.0. [Decision index](README.md) · Q8, Q19, Q20, Q33, Q34, Q37, Q40, Q42, Q43, Q44, Q45, Q46

## Context

The earlier review of `7f5eb94` passed 236 Swift tests and 55 simulator checks using temporary SwiftPM storage and the native backend. The ordinary script encountered sandbox permissions. One nonexistent loot selection returned success without a case. In the 300 random games, no game got stuck and none reached the record. These results establish limited coverage. They do not qualify a release candidate.

## Decision

Extend `hackerz-sim` with `verify`, `validate-content`, `balance`, `replay`, `benchmark`, `endurance` and `verify-migrations`. Preserve existing options during migration. Return nonzero for invalid inputs, empty selections and failed cases. Report case counts and machine-readable JSON where useful. Keep live graphics in the app.

| Gate | Evidence |
|---|---|
| Development | Build, formatting, focused tests, catalogue validation and applicable architecture checks |
| Integration | Full simulation, migration bank, replay, generated invariants and package boundaries |
| Release | Candidate revision, clean build, local signing, both window sizes, endurance, real devices, player observations and documentation review |

Keep [local checks](../../scripts/check-local.sh) authoritative. Run compatible gates in CI and mark unavailable toolchains or hardware explicitly. Keep the existing Pages workflow separate. Prefer compiler boundaries, Swift Testing and small local scripts. Check imports, clock and filesystem isolation, authored identifiers in generic rules, Command routing and knowledge-aware hints.

Use [AGENTS.md](../../AGENTS.md) for shared practice. Prefer value types, explicit ownership and one responsibility per component. Review files around 500 lines for independent responsibilities. Require a demonstrated need for dependencies, protocols or factories. Keep gameplay changes separate from mechanical refactors.

A task is done when acceptance criteria and applicable tests pass, reproduced defects have regression coverage, and determinism, migration, resource cost, trust, documentation and visual effects have been checked where relevant. Attach evidence, exceptions and any remaining risk in Beads.

## Human evidence

| Existing Beads issue | Outstanding observation |
|---|---|
| HackerZ-fwr | Physical DualSense including Create and touchpad, disconnect during play, mouse orbit and platform selection |
| HackerZ-3il | Foreground desk performance on an unlocked display, listening and slider feel |
| HackerZ-uwb.6 | Voluntary return and changed expectations without coaching |
| HackerZ-py5 | Risk, exit, adaptation and whether the player wants to retry |
| HackerZ-a2z.5 | Ten real expeditions, fresh and resumed, with a later follow-up |
| HackerZ-bft.3 | Both manual and automated visitor outcomes |
| HackerZ-2ma.3 | Unprompted post-story project discovery and continued progress |

Keep observations on the original issues. The candidate decision links results and records unresolved items and Hendrik's disposition. An automated run cannot supply human sign-off.

## Consequences

Keep the README short, preserve the historical architecture plan, maintain a current architecture description and keep [game design](../game-design.md) distinct. Publish local development, content-authoring, simulation, persistence, security, performance and testing guides alongside implementation. Check the guide, help, shop, hints and release notes against the candidate. Keep spoilers out. Beads retains work status and dependencies.
