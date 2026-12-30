# ADR 02 · Preserve careers through every switch and migration

Accepted on 30 December 2026 for HackerZ 0.4.0. [Decision index](README.md) · Q2, Q3, Q9, Q10, Q11, Q21, Q22, Q23, Q24, Q38, Q39

## Context

A failed day 2 autosave left day 1 on the shelf when a subsequent switch succeeded. Separately, four v0.3.1 seeds resumed under one branch identity. [SaveFile](../../Sources/HackerZ/System/SaveFile.swift) copies the on-disk slot, while [History](../../Sources/HackerZCore/History.swift) derives identity from a seed that defaults to zero on old saves. Both paths can succeed while losing something the player relies on.

## Decision

Use an envelope with save format, game version, content version, persistent career identifier and game state. Keep format version independent of the player's in-game version. Assign identity outside the simulation and pass it in as an explicit input. Preserve it across resume and reopening. Give fresh and inherited careers distinct identities. Keep existing exchanged lineage references meaningful. Replaying a fixture must never allocate a new identity mid-run.

Support migration from every public release, starting with v0.2.0, v0.3.0 and v0.3.1. Identify unversioned saves explicitly. Preserve original bytes, migrate in memory, validate against current content, then atomically replace the active save. Retain the original for recovery. A retry after interruption must preserve any already committed identity. Unsupported newer formats stay untouched.

| Load result | Behaviour |
|---|---|
| Valid | Resume and verify the next action |
| Recoverable | Explain the smallest safe repair and retain the original |
| Incompatible or unreadable | Offer recovery and preserve the file |
| Absent | Allow a fresh career |

Check phase and run consistency, node and machine references, patrol indices, active programs, resource limits and lineage. Never treat a failed read as an empty slot.

For a new, inherited or reopened career, validate the destination and preserve the latest in-memory progress before replacing the slot. On failure keep the current career active with a visible retry path. Maintain three prior validated saves in rotation, separate from permanent private career snapshots. Reopening must leave earlier shelf entries unchanged.

## Consequences

Start with synchronous atomic writes. Benchmark mature careers and reconsider ordering and shutdown semantics if p95 repeatedly exceeds 5 ms. Extra disk space and migration fixtures are deliberate costs. Fault-injection tests cover every write boundary and confirm that the original bytes or latest progress remain recoverable.

Extract repository, migration and career coordination interfaces before introducing a headless `HackerZPersistence` target depending only on Core. Keep dialogs, choices and presentation in the app. Give persistence its own tests. The simulator may use this target for migration verification. The narrower exchange and replay policies are defined [separately](03-simulation.md).
