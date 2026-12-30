# HackerZ architecture decisions

Hendrik accepted these decisions on 30 December 2026 for the 0.4.0 stabilisation milestone. They describe the intended design. The reviewed implementation is `7f5eb94`. Track progress and evidence in Beads under `HackerZ-6cu`.

The immediate priority is to protect player progress and reproduce gameplay before changing it. The [existing development plan](../architecture.md) and [game design](../game-design.md) supply the historical context.

## Decision index

| Record | Review questions |
|---|---|
| [01 · Keep the hacking experience central](01-scope.md) | Q1, Q8, Q20, Q35, Q36, Q37, Q43, Q44, Q45, Q46 |
| [02 · Preserve careers through every switch and migration](02-careers.md) | Q2, Q3, Q9, Q10, Q11, Q21, Q22, Q23, Q24, Q38, Q39 |
| [03 · Make simulation changes reproducible](03-simulation.md) | Q4, Q12, Q18, Q31, Q32, Q39, Q40 |
| [04 · Validate a data-driven contract catalogue](04-content.md) | Q5, Q13, Q14, Q27, Q29, Q30, Q41 |
| [05 · Separate presentation, scene ownership and real-time work](05-mac.md) | Q6, Q7, Q11, Q16, Q17, Q25, Q26, Q28 |
| [06 · Keep external data inert and preserve player privacy](06-boundaries.md) | Q14, Q15, Q33, Q41 |
| [07 · Keep release evidence reproducible and honest](07-verification.md) | Q8, Q19, Q20, Q33, Q34, Q37, Q40, Q42, Q43, Q44, Q45, Q46 |

## Phase map

| Phase | Beads epic | Work items | Decisions |
|---|---|---:|---|
| 0 · Capture the regression baseline | `HackerZ-6cu.2` | 3 | [01](01-scope.md), [05](05-mac.md), [07](07-verification.md) |
| 1 · Protect careers and correct patrols | `HackerZ-6cu.3` | 5 | [02](02-careers.md), [03](03-simulation.md) |
| 2 · Bound rendering work and background activity | `HackerZ-6cu.4` | 3 | [05](05-mac.md) |
| 3 · Make regressions reproducible | `HackerZ-6cu.5` | 3 | [03](03-simulation.md), [05](05-mac.md) |
| 4 · Separate simulation and presentation responsibilities | `HackerZ-6cu.6` | 4 | [02](02-careers.md), [03](03-simulation.md), [05](05-mac.md) |
| 5 · Make ordinary contracts data-driven | `HackerZ-6cu.7` | 4 | [04](04-content.md) |
| 6 · Validate local inputs and isolate real-time audio | `HackerZ-6cu.8` | 3 | [05](05-mac.md), [06](06-boundaries.md) |
| 7 · Automate regression and endurance checks | `HackerZ-6cu.9` | 4 | [03](03-simulation.md), [07](07-verification.md) |
| 8 · Align architecture, contributor and player documentation | `HackerZ-6cu.10` | 3 | [01](01-scope.md), [07](07-verification.md) |
| 9 · Qualify the release candidate | `HackerZ-6cu.11` | 2 | [01](01-scope.md), [05](05-mac.md), [07](07-verification.md) |

Use `bd show HackerZ-6cu` for scope and `bd ready --label hz-040 --limit 0` for current availability. Epics group outcomes. Follow the dependencies on individual tasks. All three baseline measurements precede production changes. Independent work may overlap once its prerequisites are met.

The [verification record](07-verification.md) identifies the seven existing playtest and hardware issues. They retain their original owners and evidence. The target version does not authorise publishing.
