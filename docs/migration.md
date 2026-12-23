# Migration guide

MoonFleetLink uses semantic versions. The `0.x` series keeps the public
MoonBit API source-oriented while stages are added; minor releases may add
types, fields and methods, while breaking changes are avoided unless required
by VDA 5050 3.0.1 validation.

## Upgrading from 0.16.1 to 0.16.2

- Existing APIs remain source compatible.
- `ActionExecution` now stores `group_id` and `position`; use
  `ActionRuntime::admit_grouped_order_action` for custom node/edge schedulers.
- `ActionRuntime::admit_order_action` remains available and assigns sequential
  positions within one implicit group for the order.
- Custom schedulers that intentionally started actions out of declared array
  order must be updated; VDA 5050 requires `SINGLE`/`HARD` barriers to preserve
  order within a node or edge.

## Upgrading from 0.16.0 to 0.16.1

- Existing order and action APIs remain source compatible.
- `ActionRuntimeError` adds `ActionNotReleased` for attempts to start an action
  whose node or edge has not been released.
- `ActionRuntime::admit_order_action`, `release`, and the horizon cleanup
  helpers are available for callers implementing custom order schedulers.
- Code that started `SINGLE` or `HARD` actions alongside active actions must
  be updated; VDA 5050 requires those blocking types to wait for all active
  actions to finish.

## Upgrading from 0.15.x to 0.16.0

- Existing protocol, runtime, fleet and session APIs remain available.
- `TwoSidedSimulator` and `reference_delivery_scenario()` are new.
- `SimulationError` wraps runtime, fleet, journal and protocol failures for
  closed-loop simulations.
- The validation suite now contains more than 300 MoonBit tests.

## Upgrading from 0.13.x or 0.14.x to 0.16.0

- `VdaRuntime::set_factsheet` allows journal replay to install a factsheet
  before evaluating orders.
- `SessionMessage` and `SessionJournal` provide topic-tagged envelopes for all
  eight wire messages.
- `ConformanceAudit` and `protocol_coverage()` add canonical validation and a
  machine-readable coverage matrix.

## Upgrading applications from earlier 0.x releases

The package name, license and core entry points are stable:

```moonbit
let runtime = @moonfleetlink.VdaRuntime::new(
  identity,
  retry_policy,
  action_capacity,
)
```

Applications should prefer the typed subsystem entry points:

- `VdaRuntime` for one robot session;
- `FleetMonitor` for multi-robot shadows and aggregate health;
- `SessionJournal` for capture, persistence and deterministic replay;
- `audit_protocol_message` and `canonicalize_protocol_message` for wire
  onboarding;
- `TwoSidedSimulator` for controller/robot loop tests.

## Vendor payload migrations

VDA 5050 2.x payloads are rejected. Upgrade every header to major version 3
and update topic prefixes from `v2` to `v3`. Validate converted fixtures with:

```text
moon run cmd/main -- canonical <topic> '<v3-message-json>'
```

Recommended migration sequence:

1. Convert topic routes to `vda5050/v3/...`.
2. Add all common header fields and strict millisecond UTC timestamps.
3. Split legacy monolithic messages into the appropriate VDA 5050 topic.
4. Run `coverage`, `audit` and `canonical` on vendor fixtures.
5. Capture a session and confirm deterministic replay produces no snapshot
   differences.
