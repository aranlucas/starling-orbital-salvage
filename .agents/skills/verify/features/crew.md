# Crew

Two to four pilots fly Deep Orbit together, each in their own process. The host decides everything that they share.

## Sub-features

- Host, join and launch
- No pause in co-op
- The guest returns to the hub when the host leaves

## How to get to it (user POV)

Press `C` in the hub. One pilot hosts. The others type the host's address and join. The host presses `Enter`.

## Driving it with tools/drive.gd

Preconditions: the baseline in [README.md](README.md), with `crew port free`. This runs in real time, for about 20 seconds.

1. Start a host, wait until its port is open, and start a guest. Let the host launch, let the guest press `Esc`, and let the host leave.

   ```sh
   crew() { exec env -u XDG_DATA_HOME HOME="${SCRATCH:?}/$1" godot --headless --path . --script tools/drive.gd -- scenes/main.tscn "${@:2}" > "$EVIDENCE/$1.log" 2>&1; }
   crew host "=session.host($CREW_PORT)" Tab:360 '=session.roster.size()' Enter:1 W:600 '=[state,run.route]' & HOST=$!
   for i in {1..50}; do lsof -nP -a -p $HOST -iUDP:"$CREW_PORT" > /dev/null && break; sleep 0.2; done
   crew guest "=session.join(\"127.0.0.1\",$CREW_PORT)" Tab:120 '=session.roster.size()' Tab:300 '=[state,run.route]' Escape:1 '=state' Tab:600 '=[state,session.status]' & GUEST=$!
   wait $HOST; echo "host $?"; wait $GUEST; echo "guest $?"
   cat "$EVIDENCE/host.log" "$EVIDENCE/guest.log"
   ```

   Both exit 0 and print a roster of `2` and `["running", "deep"]`. After `Esc` the guest is still `running`. At the end it prints `menu` and `The host closed the crew`.

2. Join when nobody hosts. The guest stays in `menu` with a roster of 0, and `Enter` starts a solo run.

   ```sh
   play alone "=session.join(\"127.0.0.1\",$CREW_PORT)" Tab:60 '=[state,session.roster.size()]' Enter:1 '=state'
   ```

## Gotchas

- Do not add `--fixed-fps` here. It runs each process at its own speed, and the two lose each other.
- As in the real game, the host listens on every network interface until it quits.
- On a very busy machine the guest can start late. If the roster is `1`, run it again before you blame the game.
