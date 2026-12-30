# ADR 03 · Make simulation changes reproducible

Accepted on 30 December 2026 for HackerZ 0.4.0. [Decision index](README.md) · Q4, Q12, Q18, Q31, Q32, Q39, Q40

## Context

The existing [rules](../../Sources/HackerZCore/Game.swift) are deterministic. Final balance outcomes can still hide behaviour changes. Two shipped patrols stayed on a repeated waypoint for the last 12 of 24 ticks for seeds 1–8. The route cursor currently advances only when a move occurs.

## Decision

Each repeated waypoint consumes one patrol interval and advances the cursor. A one-waypoint patrol stays put. Preserve detour, forecast and mid-pause resume behaviour. Check all difficulties before accepting any resulting balance change.

Keep `Game.apply(Action)` as the entry point, with ordered events and unchanged state on refusal. Separate validation, network operations, career and world responsibilities using cohesive Swift extensions first. Preserve existing tick order, including machine samples, ICE, traps, contact, trace and exits. Introduce no generic ECS or dependency injection framework.

Derive separate deterministic streams for ICE, city, rivals, agent evolution, ecology and market. Persist their position and specify migration for older states. An extra draw in one domain must leave every other stream unchanged. Keep current route expectations until a reviewed change warrants new fixtures.

## Compatibility

| Artifact | Contract |
|---|---|
| Career | Migrate every publicly released format |
| Exchange capsule | Accept explicitly supported format versions after validation |
| Replay | Require matching simulation and content versions |

Record the initial state, supplied identity, seed, versions, ordered actions and events, and periodic canonical state checksums. Sort unordered values and use a stable representation across processes. On failure report the first divergent action, subsystem and relevant fields locally. Refuse mismatched versions. Migrate or replace fixtures only through an explicit review. Keep replay developer-facing and exclude personal saves and puzzle answers from public examples.

## Consequences

Use Swift Testing and seeded bounded generators across ordinary jobs, leads, tutorial, recovery, agents, workshop and inheritance. Test refusal purity, identical inputs, save parity, visibility, hardware effects and bounded resource use. Exercise post-story actions too. Record a reproducible failing sequence. A deliberately changed intermediate event must fail even when the ending still matches.
