# MoonFleetLink roadmap

- [x] 1. Protocol foundation, header and MQTT topic routing.
- [x] 2. Order graph and traversal invariants.
- [x] 3. Order lifecycle, updates, cancellation and rejection.
- [x] 4. Instant actions and predefined action parameters.
- [x] 5. Action blocking types and execution state machine.
- [x] 6. Robot state, positions and node/edge traversal.
- [x] 7. Connection lifecycle and operating modes.
- [x] 8. Factsheet and capability matching.
- [x] 9. Zone sets and interactive zones.
- [x] 10. Visualization and planned paths.
- [x] 11. Responses and request correlation.
- [x] 12. Sans-I/O VDA 5050 runtime planner.
- [x] 13. Fleet state shadows and aggregate monitoring.
- [x] 14. Session journals, state snapshots and deterministic replay.
- [x] 15. CLI conformance auditing and protocol coverage.
- [x] 16. Two-sided simulator, end-to-end scenarios and release hardening.

Status: all 16 stages completed. Release 0.16.2 contains 345 tests across
Wasm, Wasm-GC and JavaScript, including release-aware, order-preserving action
scheduling and VDA 5050 blocking-policy regressions.
