# Stage 1-16 coverage

MoonFleetLink stage 1 implements the shared VDA 5050 3.0.1 wire foundation.
It does not yet implement order or state payload schemas.

## Protocol version

- Canonical `Major.Minor.Patch` parsing;
- VDA 5050 3.x fail-closed compatibility policy;
- MQTT major topic derivation such as `v3`.

## Protocol header

- Top-level `headerId`, `timestamp`, `version`, `manufacturer` and
  `serialNumber` decoding and encoding;
- uint32 header IDs including the maximum boundary;
- strict UTC timestamp validation with millisecond precision;
- known VDA robot identity validation;
- validation against a selected MQTT topic;
- header IDs tracked independently per topic.

## MQTT topic layer

| Topic | Publisher | Subscriber | QoS | Required |
| --- | --- | --- | --- | --- |
| `order` | fleet control | mobile robot | 0 | yes |
| `instantActions` | fleet control | mobile robot | 0 | yes |
| `state` | mobile robot | fleet control | 0 | yes |
| `visualization` | mobile robot | visualization system | 0 | no |
| `connection` | broker or mobile robot | fleet control | 1 | yes |
| `factsheet` | mobile robot | fleet control | 0 | yes |
| `zoneSet` | fleet control | mobile robot | 0 | no |
| `responses` | fleet control | mobile robot | 0 | no |

The default topic layout is:

```text
<interface>/v<major>/<manufacturer>/<serialNumber>/<topic>
```

Custom interface names are supported for broker deployments. Manufacturer and
serial components reject MQTT delimiters, wildcards and reserved `$` topics.
Serial numbers follow the VDA alphabet: ASCII letters, digits, `_`, `.`, `:`
and `-`.

## Order graph

- VDA Order JSON with embedded protocol header;
- nodes, edges, action parameters, positions, trajectories and corridors;
- release flags for base and horizon;
- graph structure validation before the order enters a scheduler or robot.

The graph validator requires:

- at least one node;
- nodes and edges to alternate;
- node sequence IDs `0, 2, 4, ...` and edge sequence IDs `1, 3, 5, ...`;
- the first node to be released;
- released items to precede all horizon items;
- action IDs to be unique across the complete order;
- action parameter keys to be unique within each action;
- NURBS knots in `[0, 1]`, in nondecreasing order and matching the expected
  control-point/degree count;
- positive control-point weights and valid orientation/deviation ranges.

## Order lifecycle

`OrderLifecycle` tracks whether a robot is idle, active, completed or canceled.
Initial orders require update ID 0. A stitching update must:

- keep the same order ID;
- use the immediately next update ID;
- start at the current decision node;
- preserve the decision node ID, sequence ID, position, actions and parameters;
- preserve or extend the released base;
- replace the horizon only after the unchanged decision point.

Duplicate, deprecated, skipped and post-cancellation updates are rejected with
distinct reason codes. Cancellation preserves the last order/update identifiers
for diagnostics, while completion clears the active order and permits a new
order.

## Instant actions

`InstantActionsMessage` requires a non-empty action array, unique action IDs and
blocking type `NONE`. The module recognizes 24 predefined VDA 5050 instant
actions while preserving unknown vendor actions as `Custom`.

Required parameters are checked for position initialization, map/zone-set
downloads, retries, log reports and certificate updates. Optional values are
validated when present: map hashes, zone-set hashes, cancel-order IDs,
certificate authority URLs and hibernation wake-up timestamps.

Additional vendor parameters remain allowed where VDA 5050 permits them.

## Action execution

`ActionRuntime` applies the blocking policy while scheduling actions:

| Blocking type | Allows driving | Allows parallel actions |
| --- | --- | --- |
| `NONE` | yes | yes |
| `SINGLE` | yes | no |
| `SOFT` | no | yes |
| `HARD` | no | no |

Order actions retain their owning node/edge release state. Actions attached
to unreleased nodes or edges are admitted as historical `WAITING` entries, as
required for `state.actionStates`, but never appear in `ready_actions` and
cannot enter `INITIALIZING`, `RUNNING` or retry until a later order update
releases their node or edge. Removed unreleased horizon actions are pruned on
order update.

Blocking follows the VDA 5050 semantics:

- `NONE` and `SOFT` actions may run in parallel with other `NONE`/`SOFT`
  actions;
- `SINGLE` and `HARD` actions may start only when no other action is active;
- while `NONE` or `SOFT` is active, `SINGLE` and `HARD` are not ready;
- while `SINGLE` or `HARD` is active, no other action is ready;
- `SOFT` and `HARD` require `set_driving(false)` before starting, and block
  `set_driving(true)` while active; `NONE` and `SINGLE` permit driving.

This means a `HARD` action can never start while a `NONE` action is
`INITIALIZING`, `RUNNING` or `PAUSED`.

Order actions also retain a group identifier (`orderId` plus node or edge
`sequenceId`) and their index in that node/edge `actions` array. Scheduling
follows the declared order:

- `NONE` and `SOFT` actions before a barrier may run as a parallel group;
- a `SINGLE` or `HARD` action waits until every preceding action in the same
  group is `FINISHED` or `FAILED`;
- while that `SINGLE`/`HARD` barrier is `WAITING`, `INITIALIZING`, `RUNNING`,
  `PAUSED` or `RETRIABLE`, every action after it in the group is blocked;
- therefore a `NONE` action after a `HARD` action is never ready and cannot be
  started until the `HARD` action finishes or fails;
- once the barrier becomes terminal, subsequent `NONE`/`SOFT` actions can enter
  the next parallel group.

Order updates synchronize release state, group and position for retained
horizon actions without mutating the execution state of active base actions.

The runtime tracks `Waiting`, `Initializing`, `Running`, `Paused`, `Finished`,
`Failed` and `Retriable`. Failures retain a result code and description.
Actions marked `retriable` may enter `Retriable` and be retried or skipped.
Cancellation moves all unfinished work to `Failed` with the `CANCELLED` code.

## Robot state

`RobotStateMessage` captures the required VDA state fields plus optional
position, velocity, loads and distance since the previous node. The message
includes:

- order and update identifiers;
- remaining node and edge traversal states;
- driving, paused and new-base-request flags;
- vehicle position and localization confidence;
- velocity, loads and battery/power-supply telemetry;
- order and instant action states;
- operating mode, errors and safety state.

The validator rejects non-contiguous traversal sequences, released items after
the horizon, duplicate action-state IDs and invalid status/error enumerations.
`driving = true` is rejected while paused, during manual or remote emergency
stop, or while the protective field is violated.

## Connection supervision

`ConnectionStateMessage` encodes the retained VDA connection states. The
supervisor translates application/network events into actions:

- configure the broker last will before connecting;
- publish retained `ONLINE` after connection or wake-up;
- observe `CONNECTION_BROKEN` and schedule bounded exponential reconnect;
- publish retained `OFFLINE` for graceful disconnect or shutdown;
- publish `HIBERNATING` and pause state output;
- resume state output only after `ONLINE` is visible again.

Shutdown from `HIBERNATING` is rejected until the robot wakes. Operating modes
are restricted to the seven VDA values. `AUTOMATIC` and `SEMIAUTOMATIC` are the
only modes marked as accepting fleet orders.

## Factsheet capabilities

`FactsheetMessage` covers robot family, physical parameters, protocol limits,
optional parameter support, action declarations, geometry metadata and load
specifications.

Capability matching checks:

- payload mass against maximum load mass;
- requested load type against advertised load sets;
- navigation and zone support;
- action type, scope and blocking type;
- required and optional action parameter definitions;
- `BOOL`, `NUMBER`, `INTEGER`, `STRING`, `OBJECT` and `ARRAY` parameter data
  types;
- order, instant-action and traversal limits;
- numerical-only identifiers when declared by the robot.

The raw geometry and optional configuration objects are preserved while the
dispatch-relevant capability fields are typed.

## Zones

`ZoneSetMessage` models all ten VDA zone categories. Every zone requires at
least three vertices and a non-zero polygon area. Conditional rules enforce:

- positive maximum speed for `SPEED_LIMIT`;
- entry, during and exit action arrays for `ACTION`;
- `[0, 1]` factors for `PRIORITY` and `PENALTY`;
- direction and limitation mode for `DIRECTED` and `BIDIRECTED`;
- unique zone IDs within a zone set.

`ZoneRuntime` stores multiple zone sets per map, activates one set per map,
replaces matching map/set IDs and performs deterministic point-in-polygon
queries. Point hits produce zone metadata and all non-empty entry/during/exit
action plans.

## Visualization and shared paths

`VisualizationMessage` references one state header ID and may carry:

- a NURBS planned path with traversed node IDs;
- a sensor-derived intermediate polyline;
- waypoint orientation and nondecreasing UTC ETA values;
- the latest robot pose and velocity.

`VisualizationTracker` stores the latest `RobotStateMessage`. An update is
accepted only when its reference header ID matches the latest state and both
messages describe the same manufacturer and serial number. Position and
velocity fall back to the referenced state when omitted from the visualization.

## Request and response correlation

`ResponsesMessage` carries unique request IDs and one of four fleet-control
decisions. `leaseExpiry` is valid only on `GRANTED` responses and uses the
strict VDA UTC timestamp format.

`RequestTracker` moves a request through `Requested`, `Queued`, `Granted`,
`Revoked` and `Expired` states. A granted lease may only be extended to a later
timestamp. Rejection removes the request; revocation and expiry keep it for
release-loss handling until the application calls `complete`.

## Unified sans-I/O runtime

`VdaRuntime` composes the protocol subsystems while leaving transport and
execution loops to the embedding application. Every robot-scoped inbound
message is checked against the runtime's configured manufacturer and serial
number before state is changed.

The runtime coordinates:

- connection lifecycle actions and last-will configuration;
- factsheet compatibility gates and capacity-checked order admission;
- order updates, instant actions, cancellation and completion;
- action initialization, running, completion and ready-action planning;
- request registration, response correlation and lease expiration;
- zone-set installation/activation, state storage and visualization tracking.

## Fleet state shadows and monitoring

`FleetMonitor` maintains the latest `RobotStateMessage` and
`ConnectionStateMessage` for every manufacturer/serial pair. State updates are
validated and must move forward by timestamp; equal timestamps require a
strictly greater state `headerId`. Connections use equivalent per-topic
ordering.

Reports classify each robot as `UNKNOWN`, `OFFLINE`, `HIBERNATING`, `STALE`,
`EMERGENCY_STOP`, `SAFETY_STOP`, `ERROR`, `CHARGING`, `BUSY` or `IDLE` and
aggregate:

- online, offline and hibernating counts;
- stale state/connection counts using a deterministic clock supplied by the
  caller;
- active orders, driving, charging and active/failed actions;
- warning/critical error totals and emergency-stop counts;
- low-battery robots, plus average and minimum state of charge.

Strict VDA timestamps can be converted to Unix epoch milliseconds, allowing
duration and freshness calculations without a host clock dependency.

## Session journal and deterministic replay

`SessionJournal` records messages in the two logical directions
`TO_ROBOT` and `FROM_ROBOT`. Each topic has an expected direction, entries
receive contiguous sequence numbers and capacity is enforced before append.
Every `SessionMessage` can be serialized with its topic-tagged envelope and
imported back for all eight VDA message types.

`SessionJournal::replay` validates the journal and applies messages in sequence
to a fresh `VdaRuntime` and `FleetMonitor`. Orders, actions, states, factsheets,
responses, zone sets, connections and visualization paths are reconstructed;
zone sets are installed and activated, and response requests are registered
before correlation.

The resulting `SessionSnapshot` records order, action, request, zone,
visualization, factsheet and fleet aggregates. Replaying the same journal
twice produces equal snapshots, and `SessionSnapshot::diff` reports changed
fields with their before/after values.

## Conformance auditing and protocol coverage

`audit_protocol_message` accepts any of the eight VDA 5050 topics, applies the
topic-specific schema and semantic validators, serializes canonical wire JSON,
parses it again and compares the reconstructed typed message. The returned
audit contains the schema, direction, publisher, subscriber, QoS, mandatory
flag, header identity and canonical payload.

`protocol_coverage()` publishes a machine-readable matrix covering all eight
topics and their required fields. The CLI exposes this matrix through:

- `audit <topic> <json>` for success/failure conformance checks;
- `canonical <topic> <json>` for vendor payload normalization;
- `coverage` for the complete eight-topic matrix;
- `integration <manufacturer> <serial>` for generated MQTT routes, ownership,
  QoS and schemas used during vendor onboarding.

## Two-sided simulation and release hardening

`TwoSidedSimulator` owns a robot `VdaRuntime`, a `FleetMonitor`, independent
robot/fleet `HeaderSequence` instances and a bidirectional `SessionJournal`.
It publishes connection and state telemetry, dispatches orders and instant
actions, correlates responses, installs and activates zone sets, publishes
visualizations and executes/completes actions. Journal capacity is checked
before each mutating operation so overflow does not leave partially updated
state.

`reference_delivery_scenario()` runs a deterministic closed loop across
connection, order, action execution, telemetry, response grant, zone
activation, visualization and completion. It replays the captured journal
twice and verifies that both snapshots are identical.

The stage 16 hardening and scheduling regressions bring the total to 345
MoonBit tests. It covers:

- all common header fields on all eight topics;
- required topic fields and invalid value types;
- identity, timestamp, version, manufacturer and serial guards;
- order, action, state, zone, response and visualization domain invariants;
- canonical CLI idempotence for all eight topics;
- topic parsing, timestamp boundaries, uint32 header boundaries and enums.
- unreleased node/edge action gating, order-update release synchronization and
  the complete `NONE`/`SINGLE`/`SOFT`/`HARD` start/parallel/driving matrix.
- same-node and same-edge action ordering, including `[HARD, NONE]`,
  `[NONE, HARD, NONE]` and parallel `[NONE, SOFT, HARD, NONE]` groups.

## Deliberately out of scope

- concrete MQTT client or broker implementation;
- message serialization transport or clock scheduling;
- MQTT broker-side persistence or long-term time-series storage;
- wall-clock-based background replay scheduling;
- network-level vendor test harnesses; integration output prepares routes and
  conformance checks but does not open broker connections;
- physical robot timing, collision simulation or kinetic models;
- route planning, fleet scheduling, collision search or robot motion control.
