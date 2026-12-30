# ADR 01 · Keep the hacking experience central

Accepted on 30 December 2026 for HackerZ 0.4.0. [Decision index](README.md) · Q1, Q8, Q20, Q35, Q36, Q37, Q43, Q44, Q45, Q46

## Context

The [design](../game-design.md) asks what would bring someone back to a network after payment. The Living Network and controller work at `7f5eb94` make more answers possible, but scripted victories cannot tell us whether the player cared. A broader feature list would make that question harder to answer.

## Decision

Target 0.4.0 for the existing Living Network and controls, reliable recovery, validated content, modularity, diagnostics, verification and accurate documentation. Reserve additional gameplay systems for a later milestone, provisionally 0.5.0. Preserve the appeal of independent exploration, inventing solutions and taking risks. Judge every surrounding system by how it affects those choices.

Start by recording reference behaviour, save fixtures, checkpoints, all difficulty results, startup and persistence timings, rendering and memory measurements and spoiler-free images. Record the known defects as expected differences. A baseline change needs a reason and a comparison with the prior result.

Keep the game playable at each stage. The [phase map](README.md) gives the intended order. Beads holds dependencies, evidence and ownership. Tests and documentation move with each change. Consolidate the guides after the interfaces settle.

## Consequences

The candidate needs technical checks and direct player observations. Combine the first unprompted return with ten expeditions across fresh and resumed careers. Ask what changed in the player's approach and what they still wanted to try after closing the game. Use the existing human checks listed in the [verification decision](07-verification.md). Record gaps honestly and leave the release decision with Hendrik.

The target version is a planning choice. Implementation, version edits, signing beyond the existing local process, commits, pushes, tags and publication each remain outside this planning change.
