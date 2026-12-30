# ADR 06 · Keep external data inert and preserve player privacy

Accepted on 30 December 2026 for HackerZ 0.4.0. [Decision index](README.md) · Q14, Q15, Q33, Q41

## Context

A local game still accepts career files, custom scenarios, exchange capsules, configurable controls and player-made circuits. A format can be structurally sound while its references are stale. A preview should never gain authority to change a career.

## Decision

| Boundary | Required behaviour |
|---|---|
| Bundled and developer content | Validate all definitions and cross-references before use. Bound custom input size, paths, work and object counts. |
| Full saves and shelf copies | Treat as private. Preserve unsupported or damaged data and apply [semantic recovery](02-careers.md). |
| Exchange files | Keep the 16 KiB limit, maximum 16 branches, version checks, strict schema, bounded fields and independent preview. Include the optional design only by consent. |
| Player circuits | Check types, ports, references and acyclic expansion. Limit memory and work on each tick to the simulation budget. |
| Physical and remapped input | Use the Command path, approved menu and dialog exceptions, conflict handling and accessible controls. Release held state on interruption. |
| Diagnostics and replay | Stay local. Limit retention and use synthetic traces for shared verification. |

[HistoryFile](../../Sources/HackerZContent/HistoryFile.swift) and [History](../../Sources/HackerZCore/History.swift) define the portable subset. Validate selected local files with bounded reads. Keep unknown fields out. Export to a new file without overwriting existing data. Verify that previews and refusals leave both the active game and its files unchanged.

## Consequences

Keep the fictional network offline. User content can express only supported game operations. Do not execute host code, introduce external telemetry or add general-purpose scripting. New formats require explicit support and boundary tests. Reject excessive or inconsistent inputs with a helpful explanation and no partial mutation.
