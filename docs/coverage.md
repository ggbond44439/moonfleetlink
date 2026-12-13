# Stage 1 coverage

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

## Out of scope for stage 1

- Order, state, action, zone, factsheet and visualization payload models;
- MQTT client or broker implementation;
- path planning, fleet scheduling or robot control.
