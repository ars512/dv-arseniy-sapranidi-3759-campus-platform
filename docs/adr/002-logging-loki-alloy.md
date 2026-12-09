# ADR-002: Loki + Alloy for central logging
Status: accepted

**Context.** The variant fixes the stack: Loki + Alloy. The app writes JSON logs with a `request_id`.
**Decision.** Loki single-binary with 168 h retention on a local-path volume; Alloy as a collector that parses the JSON and labels by namespace/pod. Grafana has Loki as a data source.
**Consequences.** Cheap and enough for one team; a request can be traced across pods by `request_id` (`docs/evidence/04-*`). No HA and no object-store backend, so logs older than 7 days are lost by design.
