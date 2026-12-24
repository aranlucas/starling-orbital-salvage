# Survey route

Survey is the first route. The pilot flies a flat arena, collects cores, and banks them at the dock before the clock runs out.

## Sub-features

- Collect and bank cores (the main journey in [SKILL.md](../SKILL.md))
- Pause and resume
- Lose when the clock runs out, then return to the hub or retry
- Switch between the 2D and 3D views

## How to get to it (user POV)

Press `Enter` in the hub. Fly with `W A S D`, dash with `Space`, pulse with `E`, pause with `P` or `Esc`.

## Driving it with tools/drive.gd

Preconditions: the baseline in [README.md](README.md).

1. Pause in flight and hold a direction. State is `paused`, and the position and clock must not change. After the second `P` the ship moves again.

   ```sh
   FLIGHT='=[state,pilot.position,time_left]'
   play pause Enter:1 D:30 P:1 "$FLIGHT" D:120 "$FLIGHT" P:1 D:30 "$FLIGHT"
   ```

2. Let the clock run out. State goes to `lost`. `H` returns to `menu`, and `Enter` starts a new run.

   ```sh
   play clock Enter:1 '=state' Tab:4000 '=state' H:1 '=state' Enter:1 '=state'
   ```

3. Switch the view. Both values go from `false` to `true` and back.

   ```sh
   play view Enter:1 '=[profile.view_3d,presenter.visible]' F3:1 '=[profile.view_3d,presenter.visible]' F3:1 '=[profile.view_3d,presenter.visible]'
   ```

4. Press everything at once. The game must stay `running`, and `Enter` in flight must not restart it: the clock keeps its value.

   ```sh
   play mash Enter:1 W+A+S+D+Space+E:120 "$STATE" Enter:1 "$STATE"
   ```

5. Look at the arena. The picture shows the ship to the right of the round `SAFE DOCK`, cores, rocks, and `00 / 08`.

   ```sh
   look arena --unlock-all Enter:1 D:60 shot="$EVIDENCE/survey.png"
   ```

## Gotchas

- `Enter` in the hub launches from every section.
- The clock is 65 seconds, so `Tab:4000` is enough to lose.
