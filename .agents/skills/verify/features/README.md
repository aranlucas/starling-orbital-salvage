# Feature map

| File | Covers |
| --- | --- |
| [survey.md](survey.md) | Survey route: collect, bank, pause, lose, 2D and 3D views |
| [deep-orbit.md](deep-orbit.md) | Deep Orbit route: thrust, dash, contracts, the edge of the zone |
| [roost.md](roost.md) | The hub: route lock, Workshop, Daily |
| [pilot-save.md](pilot-save.md) | Records and settings across launches, and a damaged save |
| [crew.md](crew.md) | Two-process co-op: join, launch, no pause, host leaves |

## Baseline preconditions

- `Launch` and `Doctor` in [SKILL.md](../SKILL.md) have passed in this shell, so `play`, `look`, `$STATE`, `$SCRATCH`, `$EVIDENCE` and `$CREW_PORT` exist.
- Each command uses its own pilot name, so it starts with no save. Run a file twice only after a fresh `Launch`.

## Proof rules

- Read the state before and after the action. The last value alone does not prove that the action caused it.
- Rocks, sentries and meteors are random. Compare what the action must change, and rerun once if a hit gets in the way.
- For saves, check the file and a second process.
- Screenshots count only after you have opened them.
