# ADR 04 · Validate a data-driven contract catalogue

Accepted on 30 December 2026 for HackerZ 0.4.0. [Decision index](README.md) · Q5, Q13, Q14, Q27, Q29, Q30, Q41

## Context

[Loader](../../Sources/HackerZContent/Loader.swift) discovers folders, while some progression rules assume particular job and machine IDs. The simulator pairs three trace ranges with jobs by position. In [Scenario](../../Sources/HackerZCore/Scenario.swift), the address mask yields only 64 codes. At node 65 the allocator can keep searching forever.

## Decision

Use typed Swift definitions decoded from declarative JSON. An ordinary new contract using existing mechanics supplies topology, objectives, actors, routes, signals, interventions, progression, visual choices, texts and verification expectations. A new mechanic still belongs in Core with a test.

Declare experiments, visitors, changing topology, retained evidence, field instruments and rivals through capabilities and validated references. Resolve authored identifiers in content. Order entries deterministically. Check the entire catalogue for duplicate IDs, missing links, unsupported versions and incompatible capabilities before constructing scenes. Report the source and field to the author.

Build immutable adjacency and node indexes. Preserve directed travel and separate signal reachability. Rebuild indexes when the graph changes. Cache distances only if a benchmark justifies it. Preserve all shipped addresses, allocate deterministically with a bounded search and extend to three characters when needed. Start with a provisional 256-node limit. Check collisions, terminal round trips and sizes 64, 65, 256 and 257.

## Consequences

Limits apply to links, actors, machines, expanded circuit work, retained evidence, file sizes and search operations. Document each limit and its measured rationale. Reject unsupported content early.

The acceptance exercise adds an example fourth job through data alone, including keyed balance ranges and verification cases. All applicable tests must discover it without changing Swift. Keep the fixture out of the shipped roster. This milestone supports developer loading, validation and authoring instructions. Player installation and distribution remain future work. Exclude host scripting, executable plugins and a marketplace.
