# Changelog

## 0.16.2 - 2026-12-23

### Fixed

- Order actions now retain their owning node/edge action group and array
  position so scheduling follows the VDA 5050 `actions` array order.
- `SINGLE` and `HARD` actions act as sequence barriers: actions after an
  unfinished barrier cannot be listed as ready or started.
- `SINGLE` and `HARD` actions wait until every preceding action in the same
  node/edge group reaches `FINISHED` or `FAILED`.
- `NONE` and `SOFT` actions may still run in parallel within the same group
  until a `SINGLE`/`HARD` barrier is encountered.
- Order updates synchronize group and position metadata for retained horizon
  actions while preserving active base execution state.
- Added direct regression tests for `[HARD, NONE]`, `[NONE, HARD, NONE]` and
  parallel `[NONE, SOFT, HARD, NONE]` action sequences.

## 0.16.1 - 2026-12-19

### Fixed

- Order actions now retain node/edge release state and only released actions
  can appear in `ready_actions` or start.
- Order updates synchronize newly released horizon actions and prune removed
  unreleased horizon actions.
- Blocking semantics now follow VDA 5050: `NONE`/`SOFT` permit parallel
  actions, while `SINGLE`/`HARD` require all active actions to finish first.
- A `HARD` or `SINGLE` action can no longer start while a `NONE` action is
  `INITIALIZING`, `RUNNING` or `PAUSED`.
- Added explicit `ActionNotReleased` diagnostics and regression tests for
  release and blocking constraints.

## 0.16.0 - 2026-12-16

### Added

- `TwoSidedSimulator` joining robot runtime, fleet shadow, header sequences and
  bidirectional session journal into one closed-loop harness.
- Connection, order, instant-action, response, zone-set, state and
  visualization simulation operations with journal-capacity preflight.
- End-to-end reference delivery scenario covering all protocol loops and
  deterministic replay verification.
- 200+ additional hardening tests for common headers, required fields, domain
  invariants, canonicalization, topics, timestamps, header IDs and enums.
- Release, migration and vendor interoperability documentation.

### Quality

- 337 MoonBit tests passing across Wasm, Wasm-GC and JavaScript.

## 0.15.0 - 2026-12-16

### Added

- Unified conformance audit that parses, validates, canonicalizes and
  round-trips all eight VDA 5050 message types.
- Public protocol coverage matrix with direction, publisher, subscriber, QoS,
  mandatory status, required fields and validation status.
- Canonical JSON export for vendor interoperability checks.
- `audit`, `canonical`, `coverage` and `integration` CLI commands.
- Conformance audit example and full eight-topic round-trip tests.

## 0.14.0 - 2026-12-16

### Added

- Bidirectional `SessionJournal` with bounded capacity, direction validation
  and contiguous sequence numbers.
- Topic-tagged `SessionMessage` envelopes for all eight VDA 5050 message types,
  including deterministic JSON import/export.
- Request, order, action, zone, visualization and fleet state snapshots.
- Deterministic replay into a fresh `VdaRuntime` and `FleetMonitor`.
- Snapshot diff reports with explicit semantic differences.
- Runtime factsheet replacement for journal replay and runnable session replay
  example.

## 0.13.0 - 2026-12-16

### Added

- `FleetMonitor` state shadows keyed by manufacturer and serial number.
- Monotonic state and connection ingestion with timestamp and header-ID
  regression protection.
- Configurable stale-state and low-battery thresholds.
- Per-robot health classification for offline, hibernating, stale, emergency,
  safety, error, charging, busy and idle conditions.
- Fleet-wide online, order, driving, charging, error, action, battery and
  staleness aggregates with deterministic JSON serialization.
- VDA timestamp to Unix-millisecond conversion and runnable fleet monitor
  example.

## 0.12.0 - 2026-12-16

### Added

- Unified sans-I/O `VdaRuntime` that owns connection, order, action, request,
  zone, visualization and state components behind one deterministic API.
- Identity checks on every inbound robot-scoped message.
- Capacity-checked order admission, optional factsheet compatibility gates,
  duplicate protocol admission and ready-action planning.
- Unified response correlation, lease expiry, zone activation, visualization
  updates and order cancellation/completion.
- Runnable `runtime_plan` example integrating five protocol subsystems.

## 0.11.0 - 2026-12-16

### Added

- Typed VDA Responses messages for GRANTED, QUEUED, REVOKED and REJECTED
  decisions.
- Lease expiry validation and grant-only lease fields.
- Deterministic request tracker with Requested, Queued, Granted, Revoked and
  Expired states.
- Lease extension checks, response-batch correlation, explicit completion and
  expiration cleanup.
- `responses` CLI audit command and request lifecycle example.

## 0.10.0 - 2026-12-16

### Added

- Typed VDA Visualization messages referencing a specific state header ID.
- NURBS planned paths with traversed node IDs.
- Sensor-derived intermediate polylines with orientation and monotonic ETA.
- Position and velocity overlays with fallback to the referenced robot state.
- `VisualizationTracker` that rejects missing, stale or cross-robot
  visualization references.
- `visualization` CLI audit command and shared-path example.

## 0.9.0 - 2026-12-16

### Added

- Typed VDA ZoneSet messages and all ten zone types.
- Polygon vertices, speed limits, release-loss behavior, priority and penalty
  factors, direction constraints and zone actions.
- Conditional validation for speed, action, priority, penalty and directional
  zone definitions.
- Installable/activatable `ZoneRuntime` with per-map zone-set management.
- Polygon hit testing, active zone queries and entry/during/exit action plans.
- `zone` CLI audit command and runnable zone runtime example.

## 0.8.0 - 2026-12-16

### Added

- Typed Factsheet models for robot type, physical limits, protocol limits,
  optional protocol features, actions and load specifications.
- Mobile robot action scopes, parameter data types, blocking types and
  pause/cancel capability declarations.
- Capability requirement matching for payload mass, load type, navigation,
  zone support and required actions.
- Order and instant-action compatibility checks for action scope, blocking
  type, required/optional parameters, JSON data type and numerical-only IDs.
- `factsheet` CLI audit command and runnable capability matching example.

## 0.7.0 - 2026-12-16

### Added

- Typed VDA 5050 Connection state messages for ONLINE, OFFLINE, HIBERNATING and
  CONNECTION_BROKEN.
- Deterministic connection supervisor with MQTT last-will configuration,
  exponential reconnect backoff and graceful disconnect.
- Hibernation state that pauses state-message publication until wake-up.
- Fail-closed shutdown rule requiring wake before shutdown.
- Complete seven-value OperatingMode model and order-acceptance predicate.
- Connection and operating-mode CLI utilities plus connection example.

## 0.6.0 - 2026-12-16

### Added

- Typed VDA 5050 Robot State messages for order progress, traversal arrays,
  motion, position, velocity, loads, action states and instant-action states.
- Power-supply, operating-mode, error-reference and safety-state models.
- Validation for alternating node/edge traversal sequences and base/horizon
  ordering.
- Driving interlocks for pause, emergency stop and protective-field violation.
- Bounded localization score, orientation, battery charge/health and load
  values.
- `state` CLI audit command and runnable robot state example.

## 0.5.0 - 2026-12-16

### Added

- Stateful `ActionRuntime` with VDA 5050 `NONE`, `SINGLE`, `SOFT` and `HARD`
  blocking policies.
- Action states from `WAITING` through `INITIALIZING`, `RUNNING`, `PAUSED`,
  `FINISHED`, `FAILED` and `RETRIABLE`.
- Ready-action planning, driving interlocks, pause/resume, retry/skip-retry,
  cancellation and terminal cleanup.
- Failure result code and description tracking.
- Blocking policy CLI reference and runnable action runtime example.

## 0.4.0 - 2026-12-16

### Added

- Typed `InstantActionsMessage` with embedded header and unique action IDs.
- Fail-closed rule that every instant action uses blocking type `NONE`.
- Recognition of 24 VDA 5050 3.0.1 predefined instant actions plus custom
  vendor actions.
- Parameter validation for position initialization, map and zone-set
  transfers, hibernation wake time, cancellation, retries and certificate
  updates.
- Instant action CLI auditing and runnable example.

## 0.3.0 - 2026-12-16

### Added

- Stateful `OrderLifecycle` for new orders, stitching updates, completion and
  cancellation.
- Decision-point checks that preserve released base nodes and prevent changed
  stitching metadata.
- Explicit rejection reasons for duplicate, deprecated, non-sequential,
  mismatched and post-cancellation updates.
- Stable VDA-style reason codes and diagnostic messages.
- Order lifecycle example and expanded graph validation.

## 0.2.0 - 2026-12-16

### Added

- Typed VDA 5050 Order graph models for nodes, edges, actions, parameters,
  positions, trajectories and corridors.
- Order JSON codecs that merge the common protocol header into the message.
- Graph validation for node/edge alternation, contiguous even/odd sequence IDs,
  released base/horizon ordering and unique action IDs.
- NURBS trajectory validation for degree, control points, weights and knot
  vectors.
- CLI `order` auditing and a runnable order graph example.

## 0.1.0 - 2026-12-13

### Added

- VDA 5050 3.0.1 protocol version parsing and compatibility checks.
- Strict common Protocol Header decoding, encoding and topic validation.
- uint32 header ID sequencing, tracked independently for every topic.
- Strict UTC millisecond timestamp validation.
- All eight VDA 5050 MQTT topics with publisher, subscriber, QoS and
  mandatory metadata.
- Topic construction, parsing, identity validation and UTF-8 byte limits.
- CLI commands for headers, topic construction, topic parsing and topic
  discovery.
