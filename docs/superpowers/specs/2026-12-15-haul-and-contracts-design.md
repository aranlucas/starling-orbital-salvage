# Haul risk and Scrap that lasts — design

Status: building. The user asked to improve the gameplay loop and approved the
default direction for flight ("go for it, both need improving"). Design calls are
the agent's, marked *agent's call*, and every number is meant to be tuned in play.

## Why

Two findings from reading the rules:

1. **Heading home had one right answer.** Carried cores were never at risk: a hit
   cost hull and reset the chain, but the cargo stayed aboard. A full hold slowed
   the ship by 18% at most, every banked core paid a flat 50, and every sector but
   the Leviathan spawned exactly its quota. Best play was one lap and one bank,
   while the guidance said to go home at four cores.
2. **The Workshop ran out fast.** Scrap came only from cores, sectors and the win.
   Score, rank and chains earned none. The whole Workshop cost 2,910 Scrap, about
   five wins, and after that the results screen said WORKSHOP COMPLETE and Scrap
   had no use.

## Goals

- In Deep Orbit flight, "bank now or push for more" is a real decision at every
  core, decided by your hold, your hull, the clock and the hazards around you.
- Skilled play earns more Scrap, and Scrap stays worth earning after the first
  evening.
- New risks are recoverable and readable. A hit is a scramble, not a lost run.

## Non-goals

Survey's flight rules (it stays the onboarding route), daily expeditions,
leaderboards, new art or audio files, controller support.

## Anti-goals

- A spill that makes a sector's quota unreachable.
- Getting hit becoming a way to farm points.
- Co-op crewmates seeing a different hold, quota or offer than the host.
- Breaking legacy saves, Survey's feel, or the historical profile regression proof.

## Approaches considered

- **Risk and reward on the haul (chosen).** Hits spill part of the hold and bigger
  deliveries pay more. It adds the missing cost to carrying and the missing reward
  for carrying, using the dock and cargo rules that already exist.
- **Burn-out on spilled cores.** Spilled cores vanish after a few seconds and
  respawn far away. It is a stronger penalty, but it adds timers, blinking and
  respawn bookkeeping to every machine in co-op. Left as a tuning option.
- **More cores than the quota.** It gives optional greed after the quota is aboard,
  but it changes pinned core counts and sector pacing. Left for later.
- For Scrap, a **cosmetic sink** alone was rejected as weak motivation, and
  **permanent stat decks** as power creep. **Contracts** come from the Phase 2
  roadmap. They add new ways to play, raise the payout for the risk, and give
  goals that outlast the Workshop.

## Design

### Haul (Deep Orbit only)

- **Spill.** When a ship loses hull while carrying cargo, half its hold, rounded
  up, bursts out as loose cores. They fly 15–25 m out over about a second, glow
  orange, and cannot be collected for 1.0 s (no tractor pull, wing or contact
  pickup). *agent's call*
- **Recovery.** Collecting a spilled core puts it back in the hold as plain
  cargo: it banks at x1 and does not count toward the haul multiplier. It pays no
  pickup points and does not extend the chain, because the hit already broke the
  chain and the core was scored when first collected. A spill knocks plain cargo
  loose before counted cargo. *agent's call*
- **Why plain cargo.** If recovered cores kept their value, a hit would cost
  only a few seconds and carrying everything would stay the one right answer. On
  the Shelf, one trip pays 9 × 200 = 1,800 and two trips of 5 and 4 pay 1,150.
  With plain recovery, a hit at 8 aboard leaves 4 counted and 4 plain, so a
  single trip pays 5 × 150 + 4 × 50 = 950. Splitting is now the safer plan,
  and carrying it all clean is the reward for skill.
- Spilled cores never land inside a spire, the Leviathan's hull, the well's
  horizon or beyond 185 m. Spilled cores the well swallows respawn as spilled
  cores. Cores a lost crew ship returns to the field are spilled cores too.
- **Haul pay.** A delivery pays 50 per counted core × its haul multiplier, plus
  50 per plain core. The multiplier is x1 for 1–2 counted cores, x2 for 3–4, x3
  for 5–6 and x4 for 7 or more. In co-op each ship's delivery counts on its own.
  *agent's call*
- **Guidance.** The bracket switches to the dock at 7 cores (the top haul), when
  the crew's cargo covers the quota, within 40 m of home, or when no salvage is
  left. It used to switch at 4.
- **HUD.** The hold line shows the current multiplier and the next threshold.
  Spill and bank notices name the count and the haul.
- **Ranks.** Deep Orbit thresholds rise to S 22,000 / A 17,000 / B 12,000 (from
  18,000 / 14,000 / 10,000), since a two-trip haul plan adds roughly 4,000 points
  to a strong run. Survey's thresholds are unchanged. *agent's call*

### Scrap and the Workshop

- **Rank pays Scrap** on both routes: S +150, A +100, B +50, before the route,
  Broker and contract multipliers.

  ```text
  Scrap = round((banked × 8 + sectors cleared × 40 + (150 if won) + rank bonus)
                × route × Broker × (1 + contract bonuses, on a victory))
  ```

- **Contracts (Deep Orbit).** Pre-launch modifiers bought as Workshop licenses.
  Each license requires Deep Orbit Charts. Toggle them in the Launch section with
  1 / 2 / 3 or the mouse. They stack, the selection is saved, and their bonus pays
  only on a victory. In co-op, the host's contracts apply to the whole crew.

  | Contract | License | Rule | Scrap on victory |
  | --- | --- | --- | --- |
  | Storm Chaser | 300 | Meteor lanes in every sector | +30% |
  | Silent Running | 350 | No ion pulse; Ion Resonator and Overdrive leave the draft | +40% |
  | Heavy Haul | 400 | +50% quota and loose cores (rounded up), +15 s per sector clock | +50% |

  Records list the contracts you have won Deep Orbit with. The Workshop grows to
  3,960 Scrap.
- **Dock reroll** on both routes. At a sector dock, R or the button redraws the
  three offers for Scrap: 50 the first time at that dock, doubling for each
  further reroll there. The new draw deals cards not just shown first and tops up
  from the shown ones. With only the four starting cards, a reroll still brings
  in the one that was left out. A reroll isn't sold when no other card can be
  drawn. Only the host rerolls in co-op, and the crew sees the new offers. A
  draft without a reroll draws exactly as before.

## Constraints that shaped the build

- Rules stay in `Expedition`, wired separately into Survey (`game.gd`) and Deep
  Orbit (`flight3d/coordinator.gd`). Only Deep Orbit gets spills and haul pay.
- Co-op: the host owns every hold and loose core. Spills happen in the host's
  `crew_hit`. Contracts travel in the shared run state, and spilled-core state is
  streamed.
- `tools/prove_profile_regression.mjs` runs the current
  `tests/profile_reliability_test.gd` against the historical loader, so new save
  fields are tested in the Survey suite, not in that file.
- New save keys load with legacy defaults and are normalized at the load boundary.

## Left to tune in play

Spill fraction, scatter and delay, haul thresholds, rank cutoffs, contract
bonuses, Heavy Haul's clock and the reroll price.

Once every license is bought, rerolls are the only thing left to spend Scrap on.
Contract wins in Records are the goal that outlasts the Workshop. A deeper
long-term sink is future work.
