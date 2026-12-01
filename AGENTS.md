# Testing

- Before adding a test, name the specific behavior it protects, a credible mistake it catches, and an independently justified expected result.
- Prefer small, fast, reliable tests with diagnostic failures. Use integration or end-to-end tests for interactions isolated tests cannot establish.
- Protect observable contracts. Avoid assertions or mocks that reproduce implementation logic or depend on incidental internals.
- Distinguish temporary scaffolding from maintainable checks. Remove scaffolding after it serves its purpose.
- Never delete or weaken a failing test to make the suite pass.
