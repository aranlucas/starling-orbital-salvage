# Testing

- Before adding a test, name the specific behavior it protects, a credible mistake it catches, and an independently justified expected result.
- Prefer small, fast, reliable tests with diagnostic failures. Use integration or end-to-end tests for interactions isolated tests cannot establish.
- Protect observable contracts. Avoid assertions or mocks that reproduce implementation logic or depend on incidental internals.
- Distinguish temporary scaffolding from maintainable checks. Remove scaffolding after it serves its purpose.
- Never delete or weaken a failing test to make the suite pass.

With Node 20+ and Godot 4.8 on PATH (or GODOT_BIN, see README), run
`node --test tests/*.test.mjs && node tools/check_gameplay.mjs`
(~15s on macOS). This covers headless gameplay, excluding native rendering and performance.
For macOS export, signing and startup with the matching template, run
`node tools/build_macos_release.mjs v0.2.0-audit --output "$(mktemp -d)"` (~12s).

Use Conventional Commit PR titles (e.g. `feat: add a route` or `fix: preserve saves`) because release-please reads squash titles.
