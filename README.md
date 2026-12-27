# Starling: Deep Orbit

A **Godot 4.8 GDScript** arcade salvage game. Fly for **The Roost**, recover energy
cores, bank them at the safe dock, and rebuild your home station with persistent Scrap.
Survey is a three-sector, 2–4 minute expedition. Deep Orbit adds four 3D sectors and
co-op for 2–4 ships.

![An orange salvage tug tows a cargo pod through debris above a blue planet.](docs/cover.jpg)

## Play

Download the macOS app from [GitHub Releases](https://github.com/aranlucas/starling-orbital-salvage/releases),
unzip it and open `Starling.app` (Apple Silicon macOS 13+, Intel macOS 11+). Builds are
ad-hoc signed and not Apple-notarized.

Or import `project.godot` into Godot 4.8 and press **F5**. No addons or export templates
are needed.

```sh
godot --path .
godot --path . -- --unlock-all   # all unlocks, 5000 Scrap; real save untouched
godot --path . -- --crew=2       # offline Deep Orbit with 2–4 ships; crewmates idle
```

Co-op uses UDP port 24680. A home network works as is; internet play needs that port
forwarded to the host.

| Control | Action |
| --- | --- |
| WASD / arrows | Survey: move |
| Mouse / arrows, W / S, A / D | Deep Orbit: steer, thrust / brake, strafe |
| Space / E | Dash / ion pulse |
| 1 / 2 / 3 | Install an upgrade at the dock; toggle Deep Orbit contracts in Launch |
| Enter / Esc or P / R | Launch / pause / restart or reroll |
| L / B / T, C, Y, Q, F | Hub: sections, co-op, Daily, route, ship frame |
| H | Return to The Roost from results |
| I / M / F2 / F3 | Invert-Y / sound / reduced motion / Survey 2D–3D |

Saves live in `user://starling.cfg`.

## Test and build

Needs Node.js 24+ and the Godot 4.8 editor on `PATH` or in `GODOT_BIN`. This installs a
checksum-verified editor on Linux x86_64 or macOS:

```sh
ci_dir=$(mktemp -d)
node tools/install_godot.mjs --version 4.8 --destination "$ci_dir/editor" --cache "$ci_dir/downloads"
export GODOT_BIN="$ci_dir/editor/godot"   # macOS: $ci_dir/editor/Godot.app/Contents/MacOS/Godot
node --test tests/*.test.mjs
node tools/check_gameplay.mjs
```

On macOS, `node tools/build_macos_release.mjs v0.2.0` builds and verifies the app in
`builds/release/`.

Blender is only needed to rebuild the art; see the [art notes](assets/ART_NOTES.md).

## Release

release-please opens a version PR from Conventional Commits on main. A maintainer must
approve that PR's workflow runs before its checks can pass. Merging it tags the release
and attaches the app. If the build fails, use **Run workflow** on
[Release macOS](https://github.com/aranlucas/starling-orbital-salvage/actions/workflows/release.yml)
from the matching tag with that version.
