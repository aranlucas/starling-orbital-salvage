# Pilot save

The game keeps the pilot's Scrap, unlocks, records and settings in one file, and writes it after each run, purchase or setting change.

## Sub-features

- Records and settings survive a relaunch
- An unreadable save is kept as a backup

## How to get to it (user POV)

Quit and start the game again. `T` in the hub shows the records.

## Driving it with tools/drive.gd

Preconditions: the baseline in [README.md](README.md).

1. Lose a run and switch sound and motion. Runs go from 0 to 1 and both settings to `true`. A second process prints the same.

   ```sh
   SAVED='=[profile.runs,profile.muted,profile.reduced_motion]'
   play save "$SAVED" Enter:1 Tab:4000 H:1 M:1 F2:1 "$SAVED"
   play save "$SAVED"
   CFG=$(find "$SCRATCH/save" -name starling.cfg); grep -E '^(runs|muted|reduced_motion)=' "$CFG"
   ```

2. Cut the file in the middle of a value and start again. Godot logs a parse error, and the game starts with defaults. The next save keeps the bad file next to the new one: `backup kept`.

   ```sh
   head -c 60 "$CFG" > "$EVIDENCE/cut.cfg"; cp "$EVIDENCE/cut.cfg" "$CFG"
   play save "$SAVED" M:1 "$SAVED"
   cmp "$CFG.bak" "$EVIDENCE/cut.cfg" && echo "backup kept"; grep '^muted=' "$CFG"
   ```

## Gotchas

- A new pilot has no file until the first save. `M:1` is the quickest way to make one.
- On macOS the save is under `Library/Application Support` in the scratch folder. Use `find`; do not write out the path.
