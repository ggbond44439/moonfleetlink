# VDA 5050 vendor interoperability

MoonFleetLink targets VDA 5050 3.0.1 and accepts the `3.x` wire major
version. Use the following workflow when onboarding a fleet-control system or
mobile-robot vendor.

## 1. Generate the topic contract

```text
moon run cmd/main -- integration <manufacturer> <serial>
```

The command emits all eight MQTT routes, their logical journal direction,
publisher, subscriber, QoS, mandatory flag and schema name. The default route
layout is:

```text
vda5050/v3/<manufacturer>/<serial>/<topic>
```

`connection` is the only retained QoS 1 topic. `visualization`, `zoneSet` and
`responses` are optional topics in VDA 5050 3.0.1.

## 2. Audit sample payloads

```text
moon run cmd/main -- audit order '<order-json>'
moon run cmd/main -- audit state '<state-json>'
moon run cmd/main -- audit responses '<responses-json>'
```

The audit command validates the common header, topic-specific required fields,
semantic invariants and strict UTC timestamp profile. It then serializes the
typed message to canonical wire JSON, parses it again and verifies equality.

Missing fields are reported by exact wire name, such as `orderId`,
`referenceStateHeaderId` or `safetyState`. Invalid domain combinations are
rejected rather than passed through, including driving while paused, driving
with a protective-field violation, non-contiguous traversal sequences and
lease expiry on non-granted responses.

## 3. Canonicalize messages for comparison

```text
moon run cmd/main -- canonical connection '<connection-json>'
moon run cmd/main -- coverage
```

`canonical` emits compact JSON from the validated typed representation. The
operation is idempotent: canonicalizing its output produces the same bytes.
This is useful for golden fixtures, broker captures and vendor diffing.

`coverage` lists all eight topics and their required fields. Library users can
obtain the same rows from `protocol_coverage()`.

## 4. Replay captured sessions

Use `SessionJournal` for bidirectional captures (`TO_ROBOT` and `FROM_ROBOT`),
`SessionJournal::to_json`/`from_json` for deterministic persistence and
`SessionJournal::replay` to rebuild a fresh runtime and fleet shadow.

Compare snapshots with `SessionSnapshot::diff`. A clean replay of the same
journal must return an empty difference list. Keep embedded request lease
timestamps and message timestamps fixed so replay does not depend on the host
clock.

## 5. Exercise the closed loop

`reference_delivery_scenario()` runs connection, order, action execution,
state publication, response grants, zone activation, visualization and order
completion through `TwoSidedSimulator`, then verifies deterministic replay.

For integration failures, inspect:

1. Header identity and version against the topic route.
2. Required-field and domain errors from `audit`.
3. Journal sequence and direction in the captured session.
4. Fleet shadow staleness thresholds and report timestamps.
5. Snapshot diffs after replay.

## Supported and unsupported areas

Supported:

- all eight VDA 5050 3.0.1 message schemas and their semantic validators;
- order updates, blocking policies, action states and safety interlocks;
- connection supervision, factsheet capability matching and zone sets;
- responses and lease correlation, visualization references and fleet shadows;
- journals, snapshots, deterministic replay and canonical conformance audits.

Deliberately unsupported:

- opening MQTT broker or client connections;
- wall-clock timers, persistence backends or dashboard storage;
- path planning, VRP, collision search and low-level robot motion control.
