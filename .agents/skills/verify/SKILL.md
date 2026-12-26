---
name: verify
description: Verify Starling by flying Survey, Deep Orbit or a two-player crew with key events, then reading the game's state, save file and screenshots. Use before shipping a change to flight, scoring, saves, co-op, the hub or rendering; skip for docs-only or test-only changes.
---

# Verify Starling

The checks in `AGENTS.md` cover known behaviour. This plays the change. `tools/drive.gd` loads the game, sends real key events, and prints or photographs the result. Run everything from the repository root in one shell (zsh or bash).

## Launch

Use macOS and Python 3.10+. Keep the same shell for cleanup. Wait for `launch ready` before Doctor.

```sh
EVIDENCE=${VERIFY_EVIDENCE:-$(mktemp -d)}
PORT=${VERIFY_PORT:-6918}; CREW_PORT=${VERIFY_CREW_PORT:-24790}
NC= STARTED_NC= RUN= HOST= GUEST=
stamp() {
  [[ -d $SCRATCH && -d $EVIDENCE && -f $SCRATCH/.verify-run && ! -L $SCRATCH/.verify-run ]] &&
    stat -f '%d:%i:%N' "$SCRATCH" "$SCRATCH/.verify-run" "$EVIDENCE" "$PWD" &&
    printf '%s\n' "$$:$PORT:$CREW_PORT"
}
gone() {
  python3 - "$@" <<'PYTHON'
import os, sys
for pid in filter(None, sys.argv[1:]):
    try:
        os.kill(int(pid), 0)  # Existence check only.
    except ProcessLookupError:
        continue
    sys.exit(1)
PYTHON
}
ports_free() {
  python3 - "$CREW_PORT" "$@" <<'PYTHON'
import socket, sys
with socket.socket(type=socket.SOCK_DGRAM) as udp:
    udp.bind(("0.0.0.0", int(sys.argv[1])))
for value in sys.argv[1:]:
    with socket.socket() as tcp:
        tcp.bind(("0.0.0.0", int(value)))
PYTHON
}
same_run() {
  local row cwd
  [[ -n $RUN && $NC == "$STARTED_NC" && $(stamp) == "$RUN" ]] &&
    row=$(ps -p "$$" -o pid=) && [[ ${row// /} == "$$" ]] &&
    cwd=$(lsof -a -p "$$" -d cwd -Fpn) && [[ $cwd == "p$$"$'\nfcwd\nn'"$(pwd -P)" ]]
}
our_listener() {
  local row cwd listener parent cmd
  [[ -n $NC ]] &&
    row=$(ps -ww -p "$NC" -o ppid=,command=) &&
    read -r parent cmd <<< "$row" && [[ $parent == "$$" && $cmd == "nc -dlk 127.0.0.1 $PORT" ]] &&
    cwd=$(lsof -a -p "$NC" -d cwd -Fpn) && [[ $cwd == "p$NC"$'\nfcwd\nn'"$SCRATCH" ]] &&
    listener=$(lsof -nP -a -p "$NC" -iTCP:"$PORT" -sTCP:LISTEN -t) && [[ $listener == "$NC" ]]
}
launch() {
  mkdir -p "${EVIDENCE:?}" && EVIDENCE=$(cd "$EVIDENCE" && pwd -P) &&
    SCRATCH=$(mktemp -d) && SCRATCH=$(cd "${SCRATCH:?}" && pwd -P) &&
    mkdir "$SCRATCH/import" && touch "$SCRATCH/.verify-run" && RUN=$(stamp) &&
    git status --porcelain > "$EVIDENCE/tree.txt" &&
    HOME="$SCRATCH/import" godot --headless --path . --import > "$EVIDENCE/import.log" 2>&1 || return 1
  (cd "$SCRATCH" && exec nc -dlk 127.0.0.1 "$PORT") > /dev/null & NC=$! STARTED_NC=$!
  for i in {1..50}; do gone "$NC" && return 1; same_run && our_listener && return 0; sleep 0.2; done
  return 1
}
run() {
  local out code
  printf '$ %s\n' "$*" >> "$EVIDENCE/$1.log"
  out=$(env -u XDG_DATA_HOME HOME="${SCRATCH:?}/$1" godot --path . --fixed-fps 60 "${MODE[@]}" --script tools/drive.gd -- scenes/main.tscn "${@:2}" 2>&1); code=$?
  printf '%s\n' "$out" | tee -a "$EVIDENCE/$1.log"
  [[ $code == 0 && $out != *"SCRIPT ERROR"* ]]
}
play() { local MODE=(--headless); run "$@"; }
look() { local MODE=(--embedded --remote-debug "tcp://127.0.0.1:$PORT" --wid 1 --editor-pid $$ --audio-driver Dummy); run "$@"; }
STATE='=[state,run.route,run.cargo,run.banked,run.score,pilot.health,ceili(time_left)]'
launch && echo "launch ready"
```

- `play PILOT STEP...` runs headless. `look` takes the same arguments and also draws.
- `PILOT` is a throwaway player. Reuse a name to test a relaunch; use a new one for a fresh start. The game saves Scrap and records, so never drive it with your real `HOME`.
- A step is `KEYS:FRAMES` (60 frames is one second; `Tab:60` just waits), `=expression` on the game node, or `shot=/path.png`. `--unlock-all` gives every unlock and 5,000 Scrap in a profile that is not kept.
- Both return non-zero for a bad step (`DRIVE FAILED`) or a `SCRIPT ERROR`. Godot alone exits 0 after a script error. A warning about leaked ObjectDB instances at exit is normal.
- `look` needs macOS. It renders without a window, so it takes neither focus nor the mouse. `nc` stands in for the editor it expects. Its `det == 0` errors come from the missing window. Not verified: Linux, where `xvfb-run -a godot` without the embed flags should do the same.
- Two runs can go side by side with different `VERIFY_PORT`s and `VERIFY_CREW_PORT`s. In one checkout, let the first import finish before starting the second.

## Doctor

```sh
godot --version; git rev-parse HEAD; grep -c ERROR "$EVIDENCE/import.log"
same_run && our_listener && echo "port ours" && ports_free && echo "crew port free" &&
play doctor "$STATE" M:1 && find "$SCRATCH/doctor" -name starling.cfg
```

Go on only if you see `4.8.stable`, your commit, `0` errors, `port ours`, `crew port free`, the state `["menu", "survey", 0, 0, 0, 3, 65]`, and a `starling.cfg` inside the scratch folder. If Launch or Doctor fails, use Clean up before retrying with different ports.

## Drive

Launch Survey, collect the core to the right, and bring it to the dock.

```sh
play main Enter:1 "$STATE" D:95 "$STATE" A:102 Tab:60 "$STATE"
```

Cargo goes 0, 1, 0, banked 0, 0, 1 and the score 0, 100, 150. Rocks are random, so run it again if one hits the ship.

Then follow the files in [features](features/README.md) that your change touches, and try to break it there.

## Evidence

`$EVIDENCE` holds one log per pilot with each command and its output, the import log and the screenshots. Open every PNG. For a save, check the file as well as the state.

## Clean up

Use the Launch shell, even after an interruption. Let any crew finish first. If a check fails, keep the run variables intact and retry after resolving the failure.

```sh
clean_starling() {
  local before after
  same_run && gone "$HOST" "$GUEST" || return 1
  if ! gone "$NC"; then
    our_listener && kill "$NC" || return 1
    wait "$NC" 2>/dev/null
  fi
  gone "$NC" && ports_free "$PORT" && echo "ports free" &&
    before=$(cat "$EVIDENCE/tree.txt") && after=$(git status --porcelain) && [[ $before == "$after" ]] &&
    echo "tree unchanged" && same_run && rm -rf "${SCRATCH:?}" &&
    ls "$EVIDENCE" && echo "evidence: $EVIDENCE"
}
clean_starling
```

## Report

Give each command, the state it printed and what the screenshots show. Quote any import or script error. Say what was not covered: real sound, mouse steering, frame rate and the exported app. Those need a windowed or exported run; ask first.
