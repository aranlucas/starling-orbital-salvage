---
name: verify
description: Verify Starling by flying Survey, Deep Orbit or a two-player crew with key events, then reading the game's state and screenshots. Use before shipping a change to flight, scoring, saves, co-op, the hub or rendering; skip for docs-only or test-only changes.
---

# Verify Starling

The checks in `AGENTS.md` cover known behaviour. This plays the change: `tools/drive.gd` loads the game, sends real key events and prints or photographs the result. Run everything from the repository root in one shell.

## Launch

`HOME` points at a scratch folder because the default one holds the player's real Scrap and records. Runs with different `HOME`s can go side by side.

```sh
OUT=$(mktemp -d)
godot --headless --path . --import > $OUT/import.log 2>&1; echo "import $?"
drive() { HOME=$OUT/home godot --headless --path . --fixed-fps 60 --script tools/drive.gd -- scenes/main.tscn "$@"; }
STATE='=[state,run.route,run.cargo,run.banked,run.score,pilot.health,ceili(time_left)]'
drive "$STATE"
```

Ready when it prints `["menu", "survey", 0, 0, 0, 3, 65]`. Steps are `KEYS:FRAMES` (60 frames is one second; `Tab:60` just waits), quoted `'=expression'` on the game node, and `shot=/path.png`. `--unlock-all` gives every unlock and 5,000 Scrap in a throwaway profile. A bad step prints `DRIVE FAILED` and exits 1. Also search the output for `SCRIPT ERROR`: Godot still exits 0 after one.

## Drive

1. Survey: launch, collect the core to the right, bank it, pause. The second state must show 0 cargo, 1 banked and a score of 150, then `paused`. Rocks are random, so rerun if one hits the ship.

   ```sh
   drive Enter:1 D:95 "$STATE" A:102 Tab:60 "$STATE" P:1 '=state'
   ```

2. Let the clock run out, then relaunch. State must be `lost`, and the second process must still report 1 run.

   ```sh
   drive Enter:1 Tab:4000 '=state' '=[profile.runs,profile.scrap]'
   drive '=[profile.runs,profile.scrap]'
   ```

3. Deep Orbit with a contract: thrust moves the ship away from the dock, and 9 cores are out.

   ```sh
   drive --unlock-all Q:1 1:1 '=[profile.selected_route,profile.selected_contracts]' Enter:1 W:60 '=[state,run.route,pilot.position.length(),flight.cores().size()]'
   ```

4. A crew of two processes in real time. Both must report a roster of 2 and `["running", "deep"]`; the guest's Esc must not pause; the guest returns to `menu` when the host leaves.

   ```sh
   crew() { HOME=$OUT/$1 godot --headless --path . --script tools/drive.gd -- scenes/main.tscn "${@:2}" > $OUT/$1.log 2>&1; }
   crew host '=session.host(24790)' Tab:240 '=session.roster.size()' Enter:1 W:240 '=[state,run.route]' & HOST=$!
   sleep 1
   crew guest '=session.join("127.0.0.1",24790)' Tab:120 '=session.roster.size()' Tab:180 '=[state,run.route]' Escape:1 '=state' Tab:300 '=state'
   wait $HOST; cat $OUT/host.log $OUT/guest.log
   ```

5. Look at it. Headless draws nothing, and a normal window takes focus and captures the mouse of whoever is using the Mac. This macOS form renders with no window; the `nc` listener stands in for the editor it expects. On Linux, use `xvfb-run -a godot` without the embed flags (not tried here). `det == 0` errors come from the missing window.

   ```sh
   nc -lk 127.0.0.1 6918 > /dev/null & NC=$!
   look() { HOME=$OUT/look godot --path . --embedded --remote-debug tcp://127.0.0.1:6918 --wid 1 --editor-pid $$ --audio-driver Dummy --fixed-fps 60 --script tools/drive.gd -- scenes/main.tscn "$@"; }
   look --unlock-all shot=$OUT/hub.png Enter:1 D:60 shot=$OUT/survey.png
   look --unlock-all Q:1 Enter:1 W:60 shot=$OUT/deep.png
   ```

   Open all three PNGs: the Roost, the flat Survey arena, and the Deep Orbit chase view with its scanner.

Then try to break your change. Give each case its own `HOME`:

- Buy with no Scrap: `B:1 Space:1` must leave `=[profile.scrap,profile.owned]` at `[0, []]`.
- Press everything at once: `W+A+S+D+Space+E:120` in flight, `P:1` twice, `Enter:1` while running.
- Hold thrust for 20 seconds in Deep Orbit: `W:1200` must keep `=pilot.position.length()` under 210.
- Damaged save: cut `starling.cfg` in the scratch profile off mid-value. The game must start with defaults, and the next save (`M:1`) must keep the bad file as `starling.cfg.bak`.
- Same day, same Daily: `Y:1 Enter:1 '=run.upgrade_offers()'` must match across two processes.

Real sound, mouse steering, frame rate and the exported app need a windowed run; ask first.

## Clean up

```sh
kill $NC; git status --short
```

Importing can add `*.uid` files. Leave them out of your commit. The PNGs and logs stay in `$OUT`.

## Report

Give each command, the state it printed and what the screenshots show. If the import or the game failed, quote the error.
