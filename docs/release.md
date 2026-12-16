# Release checklist

MoonFleetLink publishes every completed roadmap stage as its own MoonCakes
version and GitHub commit. Stage 16 is version `0.16.0`.

## Version policy

- Patch releases fix defects without changing documented behavior.
- Minor `0.x` releases add protocol capabilities, runtime components or
  conformance tools.
- Any future removal or incompatible signature change requires explicit
  migration notes before a `1.0.0` release.
- The protocol target is VDA 5050 `3.0.1`; incompatible wire majors are
  rejected fail-closed.

## Required local checks

```text
moon fmt
moon info
moon fmt --check
moon check --target all
moon test --target wasm
moon test --target wasm-gc
moon test --target js
moon build
moon package --list
```

Run every example listed in `README.mbt.md`. The stage 16 suite must remain at
or above 300 tests; this release contains 337.

## Conformance smoke checks

```text
moon run cmd/main -- coverage
moon run cmd/main -- integration KIT 0001
moon run cmd/main -- audit order '<valid-order-json>'
moon run cmd/main -- canonical state '<valid-state-json>'
moon run examples/two_sided_simulator
```

`reference_delivery_scenario()` must report `replay_equal=true`.

## Publication procedure

1. Update `moon.mod`, `CHANGELOG.md`, `README.mbt.md`, `docs/coverage.md` and
   CI examples for the stage.
2. Run the complete local validation matrix and inspect `pkg.generated.mbti`.
3. Commit the stage as one reviewable change.
4. Upload the exact commit tree to GitHub and wait for CI success.
5. Run `moon publish` and verify the server returns HTTP 200.
6. Confirm the published version and retain the GitHub Actions run URL.

## Release safety

- Do not publish a version whose CI failed or whose generated interfaces
  differ from the committed files.
- Do not use host clocks inside deterministic replay; pass timestamps in all
  freshness calculations.
- Keep old MoonCakes versions available for rollback. Applications can pin a
  previous `0.x` version without changing wire behavior.
- For interoperability regressions, preserve the failing JSON fixture and
  journal before filing a fix; `audit`, `canonical` and snapshot diffs provide
  the minimal reproduction path.
