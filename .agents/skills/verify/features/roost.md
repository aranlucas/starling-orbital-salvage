# The Roost

The Roost is the hub between runs. The pilot picks a route and ship, spends Scrap in the Workshop, and turns the Daily on.

## Sub-features

- Deep Orbit stays locked until the pilot owns the Charts
- Buy in the Workshop, and a refusal without Scrap
- Daily: the same start for everybody on one day

## How to get to it (user POV)

Start the game. `L`, `B`, `T` and `C` open Launch, Workshop, Records and Co-op. `Q` changes route, `F` the frame, `Y` the Daily. `Space` buys the selected Workshop item.

## Driving it with tools/drive.gd

Preconditions: the baseline in [README.md](README.md).

1. As a new pilot, try to change route and to buy. The route stays `survey` and the purse stays `[0, []]`.

   ```sh
   PURSE='=[profile.scrap,profile.owned,profile.selected_route]'
   play poor Q:1 B:1 Space:1 "$PURSE"
   ```

2. Give a pilot 400 Scrap by editing its save, then buy the Charts. Scrap goes from 400 to 150. A second `Space` must not charge again. `Q` now selects `deep`, and a relaunch prints the same purse.

   ```sh
   play rich M:1
   CFG=$(find "$SCRATCH/rich" -name starling.cfg)
   sed 's/^scrap=0/scrap=400/' "$CFG" > "$EVIDENCE/rich.cfg"; cp "$EVIDENCE/rich.cfg" "$CFG"
   play rich "$PURSE" B:1 Space:1 "$PURSE" Space:1 L:1 Q:1 "$PURSE"
   play rich "$PURSE"
   ```

3. Start the Daily in two processes. Both print the same first core and the same upgrade offers.

   ```sh
   DAILY='=[world.get_child(1).position,run.upgrade_offers()]'
   play daily1 Y:1 Enter:1 "$DAILY"
   play daily2 Y:1 Enter:1 "$DAILY"
   ```

4. Look at the hub. The picture shows `The Roost`, `5000 SCRAP`, and the four section buttons.

   ```sh
   look hub --unlock-all shot="$EVIDENCE/hub.png"
   ```

## Gotchas

- The Daily follows the UTC date. Do not run step 3 across midnight UTC.
- `--unlock-all` writes to a separate file and forgets it. Do not use it to test buying or saving.
