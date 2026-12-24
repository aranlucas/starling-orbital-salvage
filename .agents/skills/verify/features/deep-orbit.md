# Deep Orbit route

Deep Orbit is the 3D route. The pilot flies freely around a dock, and licensed contracts make the run harder for more Scrap.

## Sub-features

- Thrust and dash away from the dock
- Contracts that change the rules
- The edge of the flight zone

## How to get to it (user POV)

Own the Deep Orbit Charts, then press `Q` in the hub to change route. `1`, `2` and `3` pick contracts. `Enter` launches. `W` thrusts, `S` brakes, `Space` dashes.

## Driving it with tools/drive.gd

Preconditions: the baseline in [README.md](README.md). `--unlock-all` supplies the Charts and the licences.

1. Launch, thrust and dash. The distance from the dock grows at each reading, and 9 cores are out.

   ```sh
   DIST='=pilot.position.length()'
   play thrust --unlock-all Q:1 Enter:1 '=[state,run.route,flight.cores().size()]' "$DIST" W:60 "$DIST" W+Space:10 W:20 "$DIST"
   ```

2. Launch without a contract, then with Heavy Haul. The quota goes from 9 to 14 and the clock from 65 to 80 seconds.

   ```sh
   RULES='=[profile.selected_contracts,run.quota(),run.sector_seconds()-8*run.upgrades.chrono]'
   play plain --unlock-all Q:1 Enter:1 "$RULES"
   play heavy --unlock-all Q:1 3:1 Enter:1 "$RULES"
   ```

3. Hold thrust for 20 seconds. The ship must stay within 210 m of the dock.

   ```sh
   play edge --unlock-all Q:1 Enter:1 W:1200 "$DIST"
   ```

4. Look at it. The picture shows the ship from behind, the `DOCK` marker, and the oval scanner at the bottom.

   ```sh
   look deep --unlock-all Q:1 Enter:1 W:60 shot="$EVIDENCE/deep.png"
   ```

## Gotchas

- `--unlock-all` includes the Launch Rig, which starts each run with one random upgrade. A Chronometer adds 8 seconds, so step 2 subtracts it.
- `pilot.position` is 3D here and 2D in Survey. Use `length()` only in Deep Orbit.
- Without `--unlock-all`, `Q` does nothing for a new pilot. See [roost.md](roost.md).
