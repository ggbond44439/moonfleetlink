# Changelog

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
