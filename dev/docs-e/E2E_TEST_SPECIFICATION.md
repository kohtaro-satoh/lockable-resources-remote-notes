# E2E Test Specification (Unified)

This document defines the design and specification of the E2E tests executed by
`dev/jenkins-env/run-e2e.sh`.

> **About this unification:** This document consolidates the former
> `E2E_TEST_SPECIFICATION_P1_M1.md` / `_P1_M1A.md` / `_P1_M1B.md` (2026-06-12).
> Every test item is annotated with the milestone that introduced it
> (**P1M1** / **P1M1A** / **P1M1B** / **P1M1C** / **P1M1D** / **P1M1E** / **P1M1I** / **P1M2M3** / **Boundary**)
> or the issue that did (**#689**).

---

## Purpose

The suite automatically verifies the following about the remote lock feature of
lockable-resources-plugin:

| # | Verification | Since |
|---|---|---|
| 1 | The basic remote lock lifecycle: acquire, wait, release | P1M1 |
| 2 | Each connection pattern of the "composition of independent one-way relays" model from issue #1025 holds in a production-like environment | P1M1 |
| 3 | Local locks and remote locks are mutually exclusive on the same resource | P1M1 |
| 4 | Remote API failures fail closed without auto-releasing locks | P1M1 |
| 5 | Extended topologies with a 4th controller (`jenkins-d`) | P1M1 |
| 6 | Reproducible result capture with reports and console logs | P1M1 |
| 7 | Transparent lockRequest payload (server-side interpretation of `label` / `quantity` / `variable` / `skipIfLocked`) | P1M1A |
| 8 | lockEnvVars expansion equivalent to local `lock()` (`$V`, `${V}0`, `${V}1`) | P1M1A |
| 9 | forcedServerId delegated mode (transparent delegation of serverId-less DSL) | P1M1A |
| 10 | Atomic extra acquisition (main + extra under a single lease) | P1M1B |
| 11 | Heartbeat resilience (job continues through failures; normal release afterwards) | P1M1B |
| 12 | Unified queue priority (remote waiters' priority applies across local waiters) | P1M1B |
| 13 | STALE admin release (STALE transition → fail-close hold → Force Release → waiter wakes) | P1M1B |
| 14 | Atomic acquisition of label-based extra (main + label-extra under a single lease) | P1M1C |
| 15 | Label with unspecified quantity locks ALL matching (equivalent to local "0 = all") | P1M1C |
| 16 | Resource-property env var propagation over the bridge (`VAR0_<PROP>` reaches the body) | P1M1D |
| 17 | **Data boundary**: the rejection contract of POST /acquire (status + errorCode) and the 1 MiB body cap | Boundary |
| 18 | **Data boundary**: resource-name encoding round trip (space / multibyte / long / comma) | Boundary |
| 19 | **Temporal boundary**: terminal-record TTL, catalogue TTL and abort, checked on both sides of each threshold | Boundary |
| 20 | **Scale boundary**: what discovery costs as the catalogue grows, and what it costs lock acquisition | Boundary |
| 21 | `GET /resources` lists only the exposed resources, each with its current state, and never names who holds them | P1M2M3 |
| 22 | The client's LR page shows a remote hold and drops it after the release; in delegated mode the page says so and still lists the local resources | P1M2M3 |
| 23 | The maintenance switch refuses only new acquires, with 503, and leaves the leases already granted alone | P1M2M3 |
| 24 | `updateLock(serverId:)` changes only what the named server holds, and refuses a resource the build does not hold there | #689 |

---

## Test Structure

### Scenario matrix

| ID | Script | Connection model / feature | Main validation | Controllers | Milestone |
|---|---|---|---|---|---|
| S01 | `mutual-peer` | A→B and B→A (mutual sharing) | Independent one-way relays run in parallel without interference | a, b | P1M1 |
| S02 | `fan-in-contention` | A→B, C→B (same-resource contention) | Queueing and QUEUED state transition | a, b, c | P1M1 |
| S03 | `server-self-use` | B holds locally while A acquires remotely | Local-vs-remote exclusion on the same resource | a, b | P1M1 |
| S04 | `mixed-local-remote` | A holds local + B remote in one pipeline | Nested simultaneous local+remote holds | a, b | P1M1 |
| S05 | `skip-if-locked` | A tries skipIfLocked remotely while B holds locally | Remote skipIfLocked path | a, b | P1M1 |
| S06 | `three-way-mesh` | A→B, B→C, C→A (full 3-way relays) | 3 parallel relays, no phantom locks | a, b, c | P1M1 |
| S07 | `fail-closed` | A→B (fault injection) | No body execution on communication/auth failures | a, b | P1M1 |
| S08 | `label-env-vars` | Label-based acquisition + variable expansion | label acquisition + equivalent lockEnvVars expansion | a, b | P1M1A |
| S09 | `delegated-mode` | Delegation via forcedServerId | Transparent delegation of serverId-less DSL and fallback | a, b | P1M1A |
| S10 | `extra-resources` | Atomic extra acquisition | Multiple resources under one lockId, comma-joined variable | a, b | P1M1B |
| S11 | `heartbeat-resilience` | Heartbeat fault injection | Job continuation through heartbeat failures | a, b | P1M1B |
| S12 | `priority-ordering` | local/remote priority contention | Unified queue priority dispatch | a, b | P1M1B |
| S13 | `stale-admin-release` | Ghost lease → STALE → admin release | STALE transition, fail-close hold, Force Release | b | P1M1B |
| S14 | `extra-label-resources` | resource + label-based extra atomic acquire | label-extra acquired under one lease (C-1 regression) | a, b | P1M1C |
| S15 | `label-quantity-all` | label acquire with no quantity | all matching locked under one lease ("0 = all" equivalence) | a, b | P1M1C |
| S16 | `remote-resource-properties` | resource-property env var propagation | `VAR0_<PROP>` reaches the remote body (M1D shared env-var generation) | a, b | P1M1D |
| S17 | `remote-unknown-rejected` | acquire for an unknown/unexposed resource | uniform 404 fast rejection + no ephemeral created on the server (H-1 regression) | a, b | P1M1E |
| S18 | `remote-acquire-timeout` | allocation timeout (>120s) under contention | timeout fails closed as `LOCK_WAIT_TIMEOUT` (not a 404 / communication failure); queued-expiry-poll-404 regression | a, b | P1M1I |
| S19 | `remote-resources-endpoint` | `GET /resources` (REST called directly) | unexposed resources stay out, entries carry their state, no note and no reserver's name, states stay true while paused | a, b | P1M2M3 |
| S20 | `client-side-remote-view` | A reads its own LR page while holding a resource on B | the Remote tab shows the hold, and the row goes away after the release | a, b | P1M2M3 |
| S21 | `delegated-mode-page` | A's LR page with Forced server ID = b | the delegated badge, B's exposed resources and A's local resources side by side; the badge goes when the setting is cleared | a, b | P1M2M3 |
| S22 | `remote-maintenance-switch` | B pauses new acquires | a new acquire gets 503 `ACQUIRES_PAUSED` and the client waits; a lease taken before the pause is kept and released normally | a, b | P1M2M3 |
| S23 | `remote-update-lock-multi-server` | A holds same-named resources on B and C at once and calls `updateLock(serverId:)` | an update reaches the `serverId`'s server only; a resource not held there is refused and not sent elsewhere; the disable outlives the release | a, b, c | #689 |
| B01 | `acquire-payload-boundaries` | Value range of POST /acquire | 13 rejections by status+errorCode; both sides of the 1 MiB cap | a, b | Boundary |
| B02 | `lease-lifecycle-edges` | Calls against a lease in the wrong state | heartbeat/release/poll on absent, released and queued leases; both sides of TERMINAL_TTL | a, b | Boundary |
| B03 | `resource-name-boundaries` | Resource-name encoding | space / multibyte / 244-char / comma-bearing names round trip | a, b | Boundary |
| B04 | `catalog-cache-ttl` | Freshness of the client-side catalogue | stale within TTL / catches up past it / still renders with the server down | a, b | Boundary |
| B05 | `acquire-abort-races` | Build abort | aborted while QUEUED leaves no phantom lock; aborted while ACQUIRED releases before STALE | a, b | Boundary |
| B06 | `catalog-scale` | Catalogue size | response time and completeness at 100/500/2000; acquire latency under discovery load | a, b | Boundary |
| B07 | `queue-depth-scale` | Queue depth | promotion throughput and fairness with 1/10/50 waiters on one resource | b | Boundary |
| D01 | `fan-in-4` | A, B, C contend for D's resource | 4-client → 1-server queue stability | a, b, c, d | P1M1 |
| D02 | `chain-4` | A→B, B→C, C→D (independent chain) | n parallel one-way relays | a, b, c, d | P1M1 |
| D03 | `diamond` | A→(B+C), B→D, C→D (diamond dependency) | No deadlock under indirect shared dependency | a, b, c, d | P1M1 |

> **About the B (boundary) series**: the S and D series check that a feature works; the B series probes
> the edges of **value ranges, time thresholds and scale**. The reasoning, the remaining gaps and what the
> measurements found are in [BOUNDARY_COVERAGE_ANALYSIS.md](BOUNDARY_COVERAGE_ANALYSIS.md). B01 calls the
> API directly, so its checkpoints run in a few seconds.

**History**: the early `peer-basic` scenario was absorbed into S01/S02 and retired; the old `fail-closed` carried over as S07.

### Topology diagrams (Mermaid)

#### S01 mutual-peer [P1M1]

```mermaid
flowchart LR
  A[Controller A] -- lock serverId=b --> BR[(B resource)]
  B[Controller B] -- lock serverId=a --> AR[(A resource)]
```

#### S02 fan-in-contention [P1M1]

```mermaid
flowchart LR
  A[Controller A holder] -- lock serverId=b --> BR[(Shared resource on B)]
  C[Controller C waiter] -- lock serverId=b --> BR
```

#### S03 server-self-use [P1M1]

```mermaid
flowchart LR
  B[Controller B local holder] -- local lock --> XR[(Resource X on B)]
  A[Controller A remote waiter] -- lock serverId=b --> XR
```

#### S04 mixed-local-remote [P1M1]

```mermaid
flowchart LR
  subgraph AFlow[Controller A single pipeline]
    L[lock local-a]
    R[lock remote-b serverId=b]
    L --> R
  end
  R --> BR[(Remote resource on B)]
```

#### S05 skip-if-locked [P1M1]

```mermaid
flowchart LR
  B[Controller B local holder] --> XR[(Resource X on B)]
  A[Controller A skipIfLocked] -- skipIfLocked=true serverId=b --> XR
```

#### S06 three-way-mesh [P1M1]

```mermaid
flowchart LR
  A[Controller A] -- serverId=b --> BR[(B resource)]
  B[Controller B] -- serverId=c --> CR[(C resource)]
  C[Controller C] -- serverId=a --> AR[(A resource)]
```

#### S07 fail-closed [P1M1]

```mermaid
flowchart LR
  A[Controller A] -- lock serverId=b --> BAPI[(Remote API on B)]
  BAPI -. failure injection .-> F[Build FAILURE and no body execution]
```

#### S08 label-env-vars [P1M1A]

```mermaid
flowchart LR
  A[Controller A] -- "lock(label:'hw', quantity:1, variable:'HW_LOCK', serverId:'b')" --> BHW[(B: label=hw resource)]
  BHW -- "lockEnvVars: {HW_LOCK: res-name, HW_LOCK0: res-name}" --> A
  A -- "echo ${HW_LOCK}" --> BODY[Pipeline body on A]
```

#### S09 delegated-mode [P1M1A]

```mermaid
flowchart LR
  CONFIG[Controller A\nforcedServerId = 'b'] --> LOCK["lock(resource: 'res-b') { ... }\n(serverId-less DSL)"]
  LOCK -- "delegated (forcedServerId wins)" --> B[Controller B]
```

#### S10 extra-resources [P1M1B]

```mermaid
flowchart LR
  A[Controller A] -- "lock(resource: R1, extra: [[resource: R2]], variable: 'S10RES', serverId: 'b')" --> B[(B: R1 + R2)]
  B -- "both locked under a single lockId" --> CHECK["during body: R1.remoteLockedBy == R2.remoteLockedBy"]
  B -- "lockEnvVars: {S10RES: 'R1,R2', S10RES0: R1, S10RES1: R2}" --> A
```

#### S11 heartbeat-resilience [P1M1B]

```mermaid
sequenceDiagram
    participant A as Controller A (job body 40s)
    participant B as Controller B

    A->>B: acquire → ACQUIRED, body starts
    Note over B: remoteApiEnabled = false (for 25s)
    A--xB: heartbeat failures (×2, warning logs only)
    Note over A: the job keeps running
    Note over B: remoteApiEnabled = true (restored)
    A->>B: release (on body completion)
    Note over B: resource confirmed free
```

#### S12 priority-ordering [P1M1B]

```mermaid
sequenceDiagram
    participant H as B: holder (local)
    participant L as B: local waiter (priority 0)
    participant R as A: remote waiter (priority 10)

    H->>H: acquires the lock (holds 25s)
    L->>L: enqueues (first, priority 0)
    R->>R: enqueues (second, priority 10)
    H->>H: release
    Note over R: priority 10 acquires first (priority beats FIFO)
    R->>R: holds 10s → release
    Note over L: then the local waiter acquires
```

#### S13 stale-admin-release [P1M1B]

```mermaid
sequenceDiagram
    participant G as ghost client (curl)
    participant B as Controller B
    participant W as B: local waiter
    participant ADM as admin

    G->>B: POST /acquire (never sends heartbeats)
    B-->>G: ACQUIRED + lockId
    W->>B: lock() → queued
    Note over B: STALE transition after ~60s
    Note over B: resource stays held while STALE (fail-close, no auto release)
    ADM->>B: POST /lockable-resources/releaseRemoteLock?resource=R
    Note over B: resource freed
    W->>W: wakes, runs the body → SUCCESS
```

#### S14 extra-label-resources [P1M1C]

```mermaid
flowchart LR
  A[Controller A] -- "lock(resource: R1, extra: [[label: GPU, quantity: 1]], variable: 'S14RES', serverId: 'b')" --> B[(B: R1 + GPU-labelled resource)]
  B -- "single lease locks R1 AND the label-resolved resource (atomic)" --> A
  B -- "lockEnvVars: {S14RES: 'R1,GPU1', S14RES0: R1, S14RES1: GPU1}" --> A
```

#### S15 label-quantity-all [P1M1C]

```mermaid
flowchart LR
  A[Controller A] -- "lock(label: POOL, serverId: 'b')  // no quantity" --> B[(B: POOL1 + POOL2 + POOL3)]
  B -- "single lease locks all three (0 = all)" --> A
```

#### S16 remote-resource-properties [P1M1D]

```mermaid
flowchart LR
  A[Controller A] -- "lock(resource: R, variable: 'S16RES', serverId: 'b')" --> B[(B: R with property S16_IP)]
  B -- "lockEnvVars: {S16RES: R, S16RES0: R, S16RES0_S16_IP: <value>}" --> A
```

#### D01 fan-in-4 [P1M1]

```mermaid
flowchart LR
  A[Controller A] -- serverId=d --> DR[(Shared resource on D)]
  B[Controller B] -- serverId=d --> DR
  C[Controller C] -- serverId=d --> DR
```

#### D02 chain-4 [P1M1]

```mermaid
flowchart LR
  A[Controller A] -- serverId=b --> BR[(B resource)]
  B[Controller B] -- serverId=c --> CR[(C resource)]
  C[Controller C] -- serverId=d --> DR[(D resource)]
```

#### D03 diamond [P1M1]

```mermaid
flowchart TD
  A[Controller A]
  B[Controller B]
  C[Controller C]
  D[Controller D]
  A -->|serverId=b| B
  A -->|serverId=c| C
  B -->|serverId=d| D
  C -->|serverId=d| D
```

---

## Environment

### 4-controller layout

| Service | Container | Host port | Internal URL | Jenkins home |
|---|---|---|---|---|
| `jenkins-a` | `lrr-jenkins-a` | 8081 | `http://jenkins-a:8080/jenkins` | `jha/` |
| `jenkins-b` | `lrr-jenkins-b` | 8082 | `http://jenkins-b:8080/jenkins` | `jhb/` |
| `jenkins-c` | `lrr-jenkins-c` | 8083 | `http://jenkins-c:8080/jenkins` | `jhc/` |
| `jenkins-d` | `lrr-jenkins-d` | 8084 | `http://jenkins-d:8080/jenkins` | `jhd/` |

Each scenario declares the controllers it needs in the `controllers` column of `lib/scenarios.tsv`.
**run-e2e.sh checks only the controllers the selected scenarios need, and SKIPs by name a scenario whose
controllers are not up** (previously each D-series script probed jenkins-d itself).

### Harness layout

```
run-e2e.sh              selects, runs and reports; holds no scenario definitions
lib/scenarios.tsv       the scenario registry, the single place a scenario is declared
                          id / name / series / controllers / axis / summary
lib/scenario.sh         records checkpoints, the narrative and artifacts; writes the details
lib/timings.sh          the plugin's timing constants, by name, with drift detection
lib/common.sh           Jenkins operations, a REST client, resource state, relay runs
scenarios/<name>.sh     the scenarios themselves
```

**Adding a scenario is one line in `lib/scenarios.tsv`.** The `--only` choices, the run order, the
report's rows and the per-axis totals all follow from it (previously four places in run-e2e.sh had to be
kept in step).

### lib/scenario.sh: recording verdicts

A checkpoint is **recorded where it is decided**, and `scenario-details.md` is always written, from an
EXIT trap.

```
scenario_init <id> <name> <results_dir>     set up (installs the EXIT trap)
scenario_step "<text>"                       narrative (SEQnn)
scenario_check <label> <action> <expected> <actual>
scenario_check_contains / _absent / _matches / _ge / _lt
scenario_check_resource_free / _resource_locked <label> <ctrl> <resource>
scenario_check_api <label> <status> <actual> <errorCode> <response_file>
scenario_observe <label> <action> <value>    record a measurement (not a verdict)
scenario_require*                            precondition (stops the scenario on failure)
scenario_fact / scenario_artifact / scenario_cleanup_hook / scenario_skip
scenario_finish                              mark a normal end
```

Checks **accumulate** by default, so one run shows everything that is broken. Only preconditions
(`scenario_require*`) stop the scenario. An unexpected stop under `set -e` is recorded too, as an ABORT
line that says which step it happened in.

### lib/timings.sh: timing constants

The plugin's constants are held by name and **compared with the plugin source on every run**; a mismatch
stops the run. Temporal scenarios derive their waits from these instead of a bare `sleep 25`.

| Variable | Value | Source |
|---|---|---|
| `RLR_POLL_INTERVAL_S` | 3 | `RemoteClientDefaults.DEFAULT_POLL_INTERVAL_SECONDS` |
| `RLR_HEARTBEAT_INTERVAL_S` | 10 | `RemoteClientDefaults.DEFAULT_HEARTBEAT_INTERVAL_SECONDS` |
| `RLR_REQUEST_TIMEOUT_S` | 5 | `RemoteClientDefaults.DEFAULT_REQUEST_TIMEOUT_SECONDS` |
| `RLR_MAX_POLL_FAILURES` | 20 | `RemoteLockSession.MAX_CONSECUTIVE_POLL_FAILURES` |
| `RLR_STALE_THRESHOLD_S` | 60 | `RemoteLockManager.STALE_THRESHOLD_MS` |
| `RLR_TERMINAL_TTL_S` | 120 | `RemoteLockManager.TERMINAL_TTL_MS` |
| `RLR_CATALOG_TTL_S` | 10 | `RemoteCatalogCache.TTL_MILLIS` |
| `RLR_MAX_BODY_CHARS` | 1048576 | `RemoteApiV1Action.MAX_BODY_CHARS` |

`rlr_inside <threshold>` / `rlr_past <threshold>` give a wait just inside or just past a threshold (the
margin is the poll interval plus one second).

### Key common.sh helpers

```
# Setup
setup_remote_pair(prefix, client_key, server_key, resource, [auth_mode])
  → expose on the server → issue a token → register the credential on the client → configure the
    remote → verify, in one call (these five steps used to be repeated in every scenario)
expose_resource(server_key, resource)         add an exposed resource to an existing server
configure_local_resource(base_url, resource)  a local-only resource
configure_label_resource(base_url, resource, label, [expose_label])
configure_forced_server_id / _empty(base_url) set or clear delegated mode
drop_resources(server_key, resource...)       clean up what a scenario created (free ones only)

# REST (calls the API directly, bypassing lock(); for boundary tests)
api_acquire / api_acquire_file / api_poll / api_heartbeat / api_release / api_resources
api_field(response_file, key)                 a field of a response
remote_record_state(server_key, lock_id)      state of the server-side record (GONE if absent)

# State
resource_state(controller_key, resource)      EXISTS/LOCKED/QUEUED/REMOTE_LOCK_ID/RESERVED_BY
remote_lease_id(controller_key, resource)     the lease id (empty when not held)
wait_for_resource_free(controller_key, resource, timeout)

# Running
relay_reset / relay_trigger(key, job, marker) / relay_await_all(timeout)
  → run builds on several controllers at once, one checkpoint per leg
abort_build(base_url, build_url)              abort a build (the red X)
console_value(console_file, NAME)             the value of NAME=... that a pipeline echoed
poll_until(timeout, command...)               the one polling loop
```

### Required commands

- `curl`
- `docker`
- `python3`
- `base64`

### run-e2e.sh options

```
PLUGIN_DIR=<path> ./run-e2e.sh [options]

--only <name|series>  run one scenario or one series (default: all)
--list                print the scenario registry and exit
--coverage            attach the JaCoCo agent to the controllers, so coverage/collect.sh can report
                      what the suite actually drove. Slower; off by default
--debug               allow uncommitted changes in the plugin and the harness. The report goes to
                      reports/debug/ and is marked NOT REPRODUCIBLE
-h, --help            show help
```

Without `--debug`, every run rebuilds and redeploys the plugin from its committed HEAD, so a report always
describes a state that can be reproduced. Before the run, `lib/timings.sh` is checked against the
plugin's constants.

| Series | Content |
|---|---|
| `s` | S01–S07 (P1M1) |
| `m1a` | S08–S09 (P1M1A) |
| `m1b` | S10–S13 (P1M1B) |
| `m1c` | S14–S15 (P1M1C) |
| `m1d` | S16 (P1M1D) |
| `m1e` | S17 (P1M1E) |
| `m1i` | S18 (P1M1I; the allocate timeout is derived from TERMINAL_TTL; about 190s on its own) |
| `m2m3` | S19–S22 (Phase C of M2+M3) |
| `i689` | S23 (#689: `updateLock` with `serverId`; same-named resources on two servers) |
| `boundary` | B01–B07 (data / time / scale boundaries) |
| `d` | D01–D03 (needs jenkins-d; SKIPped by run-e2e.sh when it is not up) |
| `all` | all 33 scenarios |

### Execution order (all)

The order of `lib/scenarios.tsv` is the run order.

```
S01 → … → S23 → B01 → … → B07 → D01 → D02 → D03
```

### Report

`reports/<runId>-e2e-test.md` contains:

- the environment (plugin commit / harness commit / commandLine)
- the pass/fail summary and **coverage by axis** (pass/fail/skip for each of function / data / time / scale)
- the scenario list (ID / axis / status / link to the artifacts)
- each scenario's details (Result line, Sequence, Checkpoints table, Summary, Artifacts)

---

## Common Conventions

### Resource naming

Because E2E runs reuse the same Jenkins homes, resource names carry a scenario
prefix plus a `$(date +%s)` timestamp (no interference with previous runs even
under `--skip-start` container reuse).

```
<prefix>-<timestamp>

Examples:
  s01-board-a-1748000000   ← resource exposed by A in S01
  s10-res1-1781234567      ← main resource in S10
```

### exposeLabel

Resources exposed over the remote API carry the `remote-enabled` label.
Local-only resources carry `local-only` to distinguish them.
Label-based scenarios (S08 onward) attach both the exposure label
(`remote-enabled` etc.) and the search label (`hw` etc.).

### Pipeline notation (lesson from P1M1B)

**Write label-only or extra-carrying lock() calls in scripted pipelines
(`node { }`).** Declarative `steps` blocks validate the `@DataBoundConstructor`
parameter `resource` as required at compile time (known upstream issue
JENKINS-50260), so `lock(label:...)` alone fails with
`Missing required parameter: "resource"`. When using Declarative, spell out
`resource: null` (actually hit in S08).

### Credential naming

| Scenario | Credentials ID | Location | Content | Milestone |
|---|---|---|---|---|
| S01 A→B | `s01-a-for-b` | A | B admin API token | P1M1 |
| S01 B→A | `s01-b-for-a` | B | A admin API token | P1M1 |
| S02 A/C→B | `s02-for-b` | A, C | B admin API token (same ID and value) | P1M1 |
| S03 A→B | `s03-a-for-b` | A | B admin API token | P1M1 |
| S04 A→B | `s04-a-for-b` | A | B admin API token | P1M1 |
| S05 A→B | `s05-a-for-b` | A | B admin API token | P1M1 |
| S06 A→B | `s06-a-for-b` | A | B admin API token | P1M1 |
| S06 B→C | `s06-b-for-c` | B | C admin API token | P1M1 |
| S06 C→A | `s06-c-for-a` | C | A admin API token | P1M1 |
| S07 valid | `s07-valid-creds` | A | B admin API token | P1M1 |
| S07 auth error | `s07-invalid-auth-creds` | A | `admin/not-a-valid-api-token` | P1M1 |
| S07 missing ID | `s07-missing-creds` | (not created) | references a nonexistent ID | P1M1 |
| S07 type mismatch | `s07-type-mismatch-creds` | A | StringCredentialsImpl | P1M1 |
| S08 A→B | `s08-a-for-b` | A | B admin API token | P1M1A |
| S09 A→B | `s09-a-for-b` | A | B admin API token | P1M1A |
| S10 A→B | `s10-a-for-b` | A | B admin API token | P1M1B |
| S11 A→B | `s11-a-for-b` | A | B admin API token | P1M1B |
| S12 A→B | `s12-a-for-b` | A | B admin API token | P1M1B |
| S13 (direct curl) | none (uses the API token directly) | - | B admin API token | P1M1B |
| S14 A→B | `s14-a-for-b` | A | B admin API token | P1M1C |
| S15 A→B | `s15-a-for-b` | A | B admin API token | P1M1C |
| S16 A→B | `s16-a-for-b` | A | B admin API token | P1M1D |
| S17 A→B | `s17-a-for-b` | A | B admin API token | P1M1E |
| D01 A,B,C→D | `d01-for-d` | A, B, C | D admin API token | P1M1 |
| D02 A→B | `d02-a-for-b` | A | B admin API token | P1M1 |
| D02 B→C | `d02-b-for-c` | B | C admin API token | P1M1 |
| D02 C→D | `d02-c-for-d` | C | D admin API token | P1M1 |
| D03 A→B | `d03-a-for-b` | A | B admin API token | P1M1 |
| D03 A→C | `d03-a-for-c` | A | C admin API token | P1M1 |
| D03 B→D | `d03-b-for-d` | B | D admin API token | P1M1 |
| D03 C→D | `d03-c-for-d` | C | D admin API token | P1M1 |

---

## S01: mutual-peer — Mutual Peer Sharing [P1M1]

### Test intent

Confirm that the A→B relay (A as client, B as server) and the B→A relay (B as
client, A as server) hold simultaneously and independently — the most basic case
of issue #1025's "mutual sharing via composed independent one-way relays".

```
A pipeline:  lock(resource: '<A_RES>', serverId: 'b') { sleep 20s }   # A→B relay
B pipeline:  lock(resource: '<B_RES>', serverId: 'a') { sleep 20s }   # B→A relay
(started simultaneously)
```

### Preconditions

- **Controller A**: `remoteApiEnabled=true`, `exposeLabel=remote-enabled`, exposes the A resource
- **Controller B**: `remoteApiEnabled=true`, `exposeLabel=remote-enabled`, exposes the B resource
- **Credentials on A** (`s01-a-for-b`): B admin API token
- **Credentials on B** (`s01-b-for-a`): A admin API token
- **Remotes on A**: `remotes[a→b]` = B internal URL + `s01-a-for-b`
- **Remotes on B**: `remotes[b→a]` = A internal URL + `s01-b-for-a`

### Pipeline structure

| Job | Controller | Content |
|---|---|---|
| `s01-a-holder` | A | `lock(resource: <A's exposed resource>, serverId: 'b')` then sleeps 20s |
| `s01-b-holder` | B | `lock(resource: <B's exposed resource>, serverId: 'a')` then sleeps 20s |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | `s01-a-holder` build result | `SUCCESS` |
| CP02 | `s01-b-holder` build result | `SUCCESS` |
| CP03 | `A_ACQUIRED` in A's console | `true` |
| CP04 | `B_ACQUIRED` in B's console | `true` |
| CP05 | `Remote lock acquired on` in A's console | `true` (WARN level) |
| CP06 | `Remote lock acquired on` in B's console | `true` (WARN level) |
| CP07 | Both builds ran in parallel without waiting on each other (total < 40s) | `true` |

CP07 is circumstantial evidence that the A and B relays are independent.

### Output files

```
reports/<runId>-e2e-test/mutual-peer/a-console.txt
reports/<runId>-e2e-test/mutual-peer/b-console.txt
reports/<runId>-e2e-test/mutual-peer/summary.txt
reports/<runId>-e2e-test/mutual-peer/scenario-details.md
```


---

## S02: fan-in-contention — Same-Resource Contention [P1M1]

### Test intent

When A and C try to acquire the same resource on B simultaneously, the queue
works correctly (one passes through QUEUED and acquires in turn).

```
A pipeline:  lock(resource: '<SHARED>', serverId: 'b') { sleep 25s }   # acquires first
C pipeline:  lock(resource: '<SHARED>', serverId: 'b') { sleep 5s  }   # waits → acquires later
(C started right after A)
```

### Preconditions

- **Controller B**: `remoteApiEnabled=true`, `exposeLabel=remote-enabled`, one shared resource
- **Credentials on A** (`s02-for-b`): B's admin API token (created on A)
- **Credentials on C** (`s02-for-b`): same ID and value (created on C)
- **Remote config on A**: `remotes[a->b]`
- **Remote config on C**: `remotes[c->b]`

### Pipeline structure

| Job | Controller | Content |
|---|---|---|
| `s02-holder` | A | Holds the shared resource for 25s |
| `s02-waiter` | C | Acquires the shared resource and holds it for 5s |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | `s02-holder` build result | `SUCCESS` |
| CP02 | `s02-waiter` build result | `SUCCESS` |
| CP03 | `HOLDER_ACQUIRED` in A's console | `true` |
| CP04 | `WAITER_ACQUIRED` in C's console | `true` |
| CP05 | Waiter duration ≥ 15s | `true` (proves it waited during the hold) |

### Output files

```
reports/<runId>-e2e-test/fan-in-contention/holder-console.txt
reports/<runId>-e2e-test/fan-in-contention/waiter-console.txt
reports/<runId>-e2e-test/fan-in-contention/summary.txt
reports/<runId>-e2e-test/fan-in-contention/scenario-details.md
```


---

## S03: server-self-use — Remote Client Contends with the Server's Local Hold [P1M1]

### Test intent

While B's own pipeline holds resource X via a local lock (`lock(resource: X)`,
no `serverId`), A attempts to acquire the same X remotely
(`lock(resource: X, serverId: 'b')`). Verifies `remoteLockedBy` and `isLocked()`
exclude each other correctly.

The most critical scenario: "can a server-side local lock and a remote lock
exclude each other on the same resource". Plugin defects surface here.

```
B pipeline (local):   lock(resource: X) { sleep 30s }          # local hold
A pipeline (remote):  lock(resource: X, serverId: 'b') { ... }  # remote attempt
(A started right after B)
```

### Preconditions

- **Controller B**: `remoteApiEnabled=true`, `exposeLabel=remote-enabled`, exposes resource X
  (B's own pipeline can lock the same X without a serverId)
- **Credentials on A** (`s03-a-for-b`): created on A, holding B's admin API token
- **Remote config on A**: `remotes[a->b]`

### Pipeline structure

| Job | Controller | Content |
|---|---|---|
| `s03-local-holder` | B | Holds resource X locally with `lock(resource: X)` (30s) |
| `s03-remote-waiter` | A | Acquires resource X remotely with `lock(resource: X, serverId: 'b')` |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | `s03-local-holder` build result | `SUCCESS` |
| CP02 | `s03-remote-waiter` build result | `SUCCESS` |
| CP03 | `LOCAL_HOLDER_ACQUIRED` in B's console | `true` |
| CP04 | `REMOTE_WAITER_ACQUIRED` in A's console | `true` |
| CP05 | Remote waiter duration ≥ 20s | `true` (proves A waited during B's local hold) |

### Output files

```
reports/<runId>-e2e-test/server-self-use/local-holder-console.txt
reports/<runId>-e2e-test/server-self-use/remote-waiter-console.txt
reports/<runId>-e2e-test/server-self-use/summary.txt
reports/<runId>-e2e-test/server-self-use/scenario-details.md
```


---

## S04: mixed-local-remote — Simultaneous Local and Remote Holds [P1M1]

### Test intent

A single pipeline on A holds its own local resource and B's remote resource via
nested `lock()` calls simultaneously, and both are released afterwards.

```
A pipeline:
  lock(resource: 'local-a-<ts>') {                       # A's local resource
    lock(resource: 'remote-b-<ts>', serverId: 'b') {     # B's remote resource
      echo "BOTH_ACQUIRED"
    }
  }
```

### Preconditions

- **Controller A**: creates a local-only resource `s04-local-a-<timestamp>` (no exposeLabel)
- **Controller B**: `remoteApiEnabled=true`, `exposeLabel=remote-enabled`, exposes `s04-remote-b-<timestamp>`
- **Credentials on A** (`s04-a-for-b`): B's admin API token
- **Remote config on A**: `remotes[a->b]`

### Pipeline structure

| Job | Controller | Content |
|---|---|---|
| `s04-mixed-lock` | A | `lock(local-a) { lock(remote-b, serverId:'b') { echo BOTH_ACQUIRED } }` |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | `s04-mixed-lock` build result | `SUCCESS` |
| CP02 | `BOTH_ACQUIRED` in A's console | `true` |
| CP03 | B's resource `s04-remote-b-*` released afterwards | `true` (via Groovy scriptText) |
| CP04 | A's resource `s04-local-a-*` released afterwards | `true` (via Groovy scriptText) |

### Output files

```
reports/<runId>-e2e-test/mixed-local-remote/console.txt
reports/<runId>-e2e-test/mixed-local-remote/summary.txt
reports/<runId>-e2e-test/mixed-local-remote/scenario-details.md
```


---

## S05: skip-if-locked — Remote skipIfLocked Path [P1M1]

### Test intent

While B holds resource X locally, A attempts a remote acquisition with
`skipIfLocked: true`; the pipeline must finish `SUCCESS` without running the body.

```
B pipeline (local):   lock(resource: X) { sleep 30s }
A pipeline (remote):  lock(resource: X, skipIfLocked: true, serverId: 'b') {
                        echo "SKIP_BODY_EXECUTED"   ← must NOT appear
                      }
```

### Preconditions

- **Controller B**: `remoteApiEnabled=true`, `exposeLabel=remote-enabled`, exposes resource X
- **Credentials on A** (`s05-a-for-b`): B's admin API token
- **Remote config on A**: `remotes[a->b]`

### Pipeline structure

| Job | Controller | Content |
|---|---|---|
| `s05-local-holder` | B | Holds resource X locally (30s) |
| `s05-skip-test` | A | `lock(resource: X, skipIfLocked: true, serverId: 'b') { echo SKIP_BODY_EXECUTED }` |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | `s05-local-holder` build result | `SUCCESS` |
| CP02 | `s05-skip-test` build result | `SUCCESS` |
| CP03 | `SKIP_BODY_EXECUTED` does **NOT** appear in A's console | `true` |
| CP04 | A skip message appears in A's console | `true` (WARN level) |

### Output files

```
reports/<runId>-e2e-test/skip-if-locked/local-holder-console.txt
reports/<runId>-e2e-test/skip-if-locked/skip-test-console.txt
reports/<runId>-e2e-test/skip-if-locked/summary.txt
reports/<runId>-e2e-test/skip-if-locked/scenario-details.md
```


---

## S06: three-way-mesh — Three Parallel Relays [P1M1]

### Test intent

The three one-way relays A→B, B→C, C→A hold simultaneously. Each relay is fully
independent and must not affect the others' state.

```
A pipeline:  lock(resource: B's resource, serverId: 'b') { sleep 15s }   # A→B
B pipeline:  lock(resource: C's resource, serverId: 'c') { sleep 15s }   # B→C
C pipeline:  lock(resource: A's resource, serverId: 'a') { sleep 15s }   # C→A
(all three started simultaneously)
```

### Preconditions

- **Controllers A/B/C**: each with `remoteApiEnabled=true`, `exposeLabel=remote-enabled`, exposing a resource
- Credentials and remote configuration:
  - `s06-a-for-b`: created on A (B's API token), A's `remotes[a->b]`
  - `s06-b-for-c`: created on B (C's API token), B's `remotes[b->c]`
  - `s06-c-for-a`: created on C (A's API token), C's `remotes[c->a]`

### Pipeline structure

| Job | Controller | serverId | Hold |
|---|---|---|---|
| `s06-a-to-b` | A | `b` | 15s |
| `s06-b-to-c` | B | `c` | 15s |
| `s06-c-to-a` | C | `a` | 15s |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01–CP03 | All three build results | `SUCCESS` |
| CP04–CP06 | `*_ACQUIRED` markers in each console | `true` |
| CP07 | All builds ran in parallel (total < 30s) | `true` |
| CP08 | All resources released (LRM state check) | `true` |

### Output files

```
reports/<runId>-e2e-test/three-way-mesh/a-console.txt
reports/<runId>-e2e-test/three-way-mesh/b-console.txt
reports/<runId>-e2e-test/three-way-mesh/c-console.txt
reports/<runId>-e2e-test/three-way-mesh/summary.txt
reports/<runId>-e2e-test/three-way-mesh/scenario-details.md
```


---

## S07: fail-closed — Fail-Closed on API Failures and Misconfiguration [P1M1]

### Test intent

When remote API communication failures, authentication failures, or
misconfiguration occur, the build becomes `FAILURE` without executing the lock
body.

### Common preconditions

- **Controller B**: a remote server that requires authentication (base configuration)
- **Controller A**: the client; uses the credential `s07-valid-creds` as its base

### Lock body (all failure cases)

```groovy
lock(resource: X, serverId: 'b') {
  echo "UNEXPECTED_BODY_EXECUTION"
}
```

### Case list

| ID | Case | Fault injection | Expected build result |
|---|---|---|---|
| S07-C01 | `remote-down` | Stop B via `docker compose stop jenkins-b` | `FAILURE` |
| S07-C02 | `timeout` | Point the remote URL at unreachable `http://10.255.255.1:18082/jenkins` | `FAILURE` |
| S07-C03 | `auth-error` | Credentials set to `admin/not-a-valid-api-token` | `FAILURE` |
| S07-C04 | `missing-credentials-id` | Remote connection references a nonexistent credentials ID | `FAILURE` |
| S07-C05 | `credentials-type-mismatch` | Remote connection references a `StringCredentialsImpl` ID | `FAILURE` |

### Checkpoints (all cases)

| ID | Check | Expected |
|---|---|---|
| CP01 | Build result | `FAILURE` |
| CP02 | A failure message appears in the console | `true` (WARN level) |
| CP03 | `UNEXPECTED_BODY_EXECUTION` does **NOT** appear | `true` |

S07-C04/C05 additionally: `Remote credentials not found for serverId=b, credentialsId=` appears.

### Output files

```
reports/<runId>-e2e-test/fail-closed/remote-down/console.txt
reports/<runId>-e2e-test/fail-closed/timeout/console.txt
reports/<runId>-e2e-test/fail-closed/auth-error/console.txt
reports/<runId>-e2e-test/fail-closed/missing-credentials-id/console.txt
reports/<runId>-e2e-test/fail-closed/credentials-type-mismatch/console.txt
reports/<runId>-e2e-test/fail-closed/scenario-details.md
```


---

## S08: label-env-vars — Label Acquisition and lockEnvVars Expansion [P1M1A]

### Test intent

When A acquires B's resource remotely with `label` and `variable`:

1. A resource matching `label` is acquired on B
2. The `lockEnvVars` generated by B expand as environment variables inside A's pipeline body
3. `echo ${HW_LOCK}` prints the acquired resource name

```
A pipeline:
  lock(label: 'hw', resource: null, quantity: 1, variable: 'HW_LOCK', serverId: 'b') {
    echo "HW_LOCK=${env.HW_LOCK}"          // e.g. "HW_LOCK=s08-hw-board-1748..."
    echo "HW_LOCK0=${env.HW_LOCK0}"        // same resource name
  }
```

This evidences equivalence with local `lock(label: 'hw', quantity: 1, variable: 'HW_LOCK')`.

> **Note**: Declarative pipelines must spell out `resource: null`
> (JENKINS-50260; see [Pipeline notation](#pipeline-notation-lesson-from-p1m1b)).

### Preconditions

- **Controller B**: `remoteApiEnabled=true`, `exposeLabel=remote-enabled`
- **Resource on B**: `s08-hw-board-<timestamp>` carries both the `remote-enabled` and `hw` labels
- **Credentials on A** (`s08-a-for-b`): B's admin API token
- **Remote config on A**: `remotes[a->b]` = B's internal URL + `s08-a-for-b`

### Pipeline structure

| Job | Controller | Content |
|---|---|---|
| `s08-label-env` | A | `lock(label:'hw', resource: null, quantity:1, variable:'HW_LOCK', serverId:'b') { echo HW_LOCK=... ; echo HW_LOCK0=... }` |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | `s08-label-env` build result | `SUCCESS` |
| CP02 | A line starting `HW_LOCK=s08-hw-board-` in A's console | `true` |
| CP03 | A line starting `HW_LOCK0=s08-hw-board-` in A's console | `true` |
| CP04 | CP02 and CP03 values match (single resource → variable equals variable0) | `true` |
| CP05 | B's resource `s08-hw-board-*` released after completion | `true` |
| CP06 | `Remote lock acquired on` in A's console | `true` |

### Output files

```
reports/<runId>-e2e-test/label-env-vars/console.txt
reports/<runId>-e2e-test/label-env-vars/summary.txt
reports/<runId>-e2e-test/label-env-vars/scenario-details.md
```


---

## S09: delegated-mode — Transparent Delegation via forcedServerId [P1M1A]

### Test intent

With `forcedServerId = 'b'` configured on A, running a `lock()` DSL without
`serverId`:

1. The lock is delegated to B's remote API (delegation evidence in A's build log)
2. The pipeline body executes normally
3. After clearing `forcedServerId`, no delegation occurs and local behavior returns (cleanup check)

```
A pipeline (forcedServerId='b'):
  lock(resource: '<B_RES>') {        // no serverId
    echo "DELEGATED_ACQUIRED"
  }
```

### Preconditions

- **Controller B**: `remoteApiEnabled=true`, `exposeLabel=remote-enabled`, exposes a resource
- **Credentials on A** (`s09-a-for-b`): B's admin API token
- **Remote config on A**: `remotes[a->b]` = B's internal URL + `s09-a-for-b`
- **`forcedServerId` on A**: `b` (set when the scenario starts, cleared afterwards)

### Pipeline structure

| Job | Controller | DSL | forcedServerId |
|---|---|---|---|
| `s09-delegated` | A | `lock(resource: B_RES) { echo DELEGATED_ACQUIRED }` | `b` (set) |
| `s09-local-fallback` | A | `lock(resource: A_LOCAL_RES) { echo LOCAL_ACQUIRED }` | `` (after clearing) |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | `s09-delegated` build result | `SUCCESS` |
| CP02 | `DELEGATED_ACQUIRED` in A's console | `true` |
| CP03 | `Remote lock acquired on` in A's console (delegation evidence) | `true` |
| CP04 | `serverId=b` in A's console (delegation target via forcedServerId) | `true` |
| CP05 | `s09-local-fallback` build result | `SUCCESS` |
| CP06 | `LOCAL_ACQUIRED` in the fallback console | `true` |
| CP07 | `Remote lock acquired on` does **NOT** appear in the fallback console (local behavior restored) | `true` |
| CP08 | B's resource `s09-res-b-*` released | `true` |

### Output files

```
reports/<runId>-e2e-test/delegated-mode/delegated-console.txt
reports/<runId>-e2e-test/delegated-mode/fallback-console.txt
reports/<runId>-e2e-test/delegated-mode/summary.txt
reports/<runId>-e2e-test/delegated-mode/scenario-details.md
```


---

## S10: extra-resources — Atomic extra Acquisition [P1M1B]

### Test intent

Remote locks with `extra` **never produce partial locks** (confirms the
resolution of M1A review finding 3-1).

1. Both the main and extra resources are acquired
2. Both resources' `remoteLockedBy` hold the **same lockId** (single lease = atomic)
3. The combined `variable` value is **comma-separated** (confirms finding 3-2)
4. Release frees both resources together

### Pipeline structure

Uses a scripted pipeline (see [Pipeline notation](#pipeline-notation-lesson-from-p1m1b)).

| Job | Controller | Content |
|---|---|---|
| `s10-extra` | A | `lock(resource: R1, extra: [[resource: R2]], variable: 'S10RES', serverId: 'b') { echo + sleep 8 }` |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | Build result | `SUCCESS` |
| CP02 | During the body, R1 and R2 on B share the same non-null `remoteLockedBy` | `true` (direct atomicity proof) |
| CP03 | `S10RES` contains both R1 and R2, comma-separated | `true` |
| CP04 | Indexed variables `S10RES0` / `S10RES1` exist | `true` |
| CP05 | Both R1 and R2 free after completion | `true` |
| CP06 | `Remote lock acquired on` in the console | `true` |

### Output files

```
reports/<runId>-e2e-test/extra-resources/console.txt
reports/<runId>-e2e-test/extra-resources/summary.txt
reports/<runId>-e2e-test/extra-resources/scenario-details.md
```


---

## S11: heartbeat-resilience — Job Continuation Through Heartbeat Failures [P1M1B]

### Test intent

Heartbeat failures must not kill the job (proof of M1B decision B).
**To prevent a vacuous pass, the test proves via logs that heartbeat failures
actually happened.**

### Fault injection

During body execution (40s), set B's `remoteApiEnabled` to `false` for 25
seconds. Roughly 2 heartbeats (10s interval) fail. Restore before the body ends
so the final release succeeds.

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | Build result (despite heartbeat failures) | `SUCCESS` |
| CP02 | The body ran to completion (`S11_BODY_END` marker) | `true` |
| CP03 | The warning `Remote heartbeat failed (continuing job; server retains lock)` **actually appears** in container A's logs (`docker logs --since`) | ≥ 1 |
| CP04 | B's resource free after completion | `true` |

Without CP03 we could not detect "the fault injection didn't take effect".
Warnings are saved to `heartbeat-warnings.txt` in the scenario artifact directory.

### Output files

```
reports/<runId>-e2e-test/heartbeat-resilience/console.txt
reports/<runId>-e2e-test/heartbeat-resilience/heartbeat-warnings.txt
reports/<runId>-e2e-test/heartbeat-resilience/summary.txt
reports/<runId>-e2e-test/heartbeat-resilience/scenario-details.md
```


---

## S12: priority-ordering — Unified Queue Priority Dispatch [P1M1B]

### Test intent

Remote waiters participate in the unified LRM queue, and **priority applies
across local and remote** (core verification of M1B decision E / the unified
queue bridge).

### Contention design

1. A holder (local job) on B holds the resource for 25 seconds
2. A local waiter (priority 0) on B enqueues **first**
3. A remote waiter (priority 10, serverId: 'b') from A enqueues **second**
4. After the holder releases, **the remote waiter acquires first** (holds 10s)
5. Then the local waiter acquires

### Discriminating power

Polling after the holder releases:

- Priority works → the resource is observed **remote-locked** (`remoteLockedBy != null`)
- Priority broken (FIFO) → the first-enqueued local waiter acquires, observed
  as a **build lock** (`isLocked()`)

The observations are mutually exclusive, so the test cannot pass by accident.

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | All three builds (holder / local waiter / remote waiter) | `SUCCESS` |
| CP02 | After the holder releases, the resource is observed remote-locked first (FAIL if the local build lock comes first) | `true` |
| CP03 | Both waiters' body markers appear | `true` |
| CP04 | The resource is free at the end | `true` |

### Output files

```
reports/<runId>-e2e-test/priority-ordering/holder-console.txt
reports/<runId>-e2e-test/priority-ordering/local-waiter-console.txt
reports/<runId>-e2e-test/priority-ordering/remote-high-console.txt
reports/<runId>-e2e-test/priority-ordering/summary.txt
reports/<runId>-e2e-test/priority-ordering/scenario-details.md
```


---

## S13: stale-admin-release — STALE Transition and Admin Release [P1M1B]

### Test intent

End-to-end proof of the completed fail-close design (M1B design spec §8):

1. A lease that never sends heartbeats transitions to STALE (~60s threshold)
2. While STALE it is **not auto-released** (fail-close)
3. The admin Force Release endpoint frees it
4. The release wakes the queued local waiter (unified-queue wake-up path)

### Ghost client approach

The plugin's own client always sends heartbeats, so the test creates a "client
that never heartbeats" by calling
`POST /lockable-resources/remote/v1/acquire/` directly with curl. The lockId
comes from the response JSON.

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | Ghost acquire response | `state=ACQUIRED` + lockId |
| CP02 | The record becomes `STALE` after ~60s without heartbeats (polled via Groovy: `RemoteLockManager.find(lockId).getState()`) | `true` |
| CP03 | The resource stays held while STALE (`remoteLockedBy != null`) | `true` (fail-close) |
| CP04 | `POST /lockable-resources/releaseRemoteLock?resource=R` (requires UNLOCK permission + crumb) | success |
| CP05 | The queued local job wakes and finishes `SUCCESS` | `true` |
| CP06 | The resource is free at the end | `true` |

### Duration

Includes the STALE threshold wait (`max(heartbeatInterval × 6, 60)` = 60s);
S13 alone takes roughly 70–90 seconds.

### Output files

```
reports/<runId>-e2e-test/stale-admin-release/waiter-console.txt
reports/<runId>-e2e-test/stale-admin-release/summary.txt
reports/<runId>-e2e-test/stale-admin-release/scenario-details.md
```


---

## S14: extra-label-resources — Atomic Acquisition of label-based extra [P1M1C]

### Test intent

A remote lock whose `extra` list contains a **label-based entry** must actually
lock the label-resolved resource (verification of M1B review finding **C-1**).

Under M1B, label-based extra entries were **silently dropped** server-side: only
the main resource was locked while the body ran (a fail-open partial lock). This
scenario proves directly that a label-extra is acquired **atomically with the
main resource under a single lease**.

1. Both the main resource (R1) and the label-resolved resource (GPU) are acquired
2. Both resources' `remoteLockedBy` carry the **same lockId** (single lease = atomic)
3. The `variable` joined value contains both resources, comma-separated
4. Release frees both resources together

### B-side setup

- R1: a public resource via `configure_remote_server` (label `remote-enabled`).
- GPU: via `configure_label_resource`, carrying `[remote-enabled, <GPU_LABEL>]`
  (both exposed and label-matchable). `GPU_LABEL` is timestamp-uniqued.

### Pipeline

Scripted pipeline (see [pipeline notation](#pipeline-notation-lesson-from-p1m1b)).

| Job | controller | Body |
|---|---|---|
| `s14-extra-label` | A | `lock(resource: R1, extra: [[label: GPU_LABEL, quantity: 1]], variable: 'S14RES', serverId: 'b') { echo + sleep 8 }` |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | Build result | `SUCCESS` |
| CP02 | During the body, R1 and GPU have the same non-null `remoteLockedBy` on B (**core of C-1**: the label-extra is not dropped and is acquired under one lease) | `true` |
| CP03 | `S14RES` contains both R1 and GPU, comma-separated | `true` |
| CP04 | `S14RES0` / `S14RES1` individual variables present | `true` |
| CP05 | Both R1 and GPU released after completion | `true` |
| CP06 | `Remote lock acquired on` appears in the console | `true` |

### Output files

```
reports/<runId>-e2e-test/extra-label-resources/console.txt
reports/<runId>-e2e-test/extra-label-resources/summary.txt
reports/<runId>-e2e-test/extra-label-resources/scenario-details.md
```

---

## S15: label-quantity-all — Unspecified-quantity label locks ALL [P1M1C]

### Test intent

`lock(label: X)` with **no quantity** must lock **every** matching resource
(verification of the M1C follow-up fix).

local `lock()` interprets `requiredNumber == null` (quantity 0/unspecified) as
"0 = all" and acquires every resource carrying the label
(`LockableResourcesManager.getRequiredAmount`). Since M1A the remote path instead
defaulted to 1 (`claimSelector "?: 1"`, POST `optInt("quantity", 1)`), so
`lock(label: X)` locked all locally but only one remotely. It **survived three
cycles because every test pinned an explicit quantity**.

### B-side setup

Three exposed resources carrying `$POOL_LABEL` (timestamp-uniqued): POOL1 via
`configure_remote_server` (auth + exposed), then POOL1–3 via
`configure_label_resource` adding `[remote-enabled, $POOL_LABEL]`.

### Pipeline

Scripted pipeline; the point is to omit `quantity`.

| Job | controller | Body |
|---|---|---|
| `s15-label-all` | A | `lock(label: POOL_LABEL, variable: 'S15RES', serverId: 'b') { echo + sleep 8 }` (no quantity) |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | Build result | `SUCCESS` |
| CP02 | During the body, POOL1/2/3 have the **same non-null** `remoteLockedBy` on B (all three = "0 = all" under one lease) | `true` |
| CP03 | `S15RES` contains all three pool resources, comma-separated | `true` |
| CP05 | All three released after completion | `true` |
| CP06 | `Remote lock acquired on` appears in the console | `true` |

### Output files

```
reports/<runId>-e2e-test/label-quantity-all/console.txt
reports/<runId>-e2e-test/label-quantity-all/summary.txt
reports/<runId>-e2e-test/label-quantity-all/scenario-details.md
```

---

## S16: remote-resource-properties — Resource-property env var propagation [P1M1D]

### Test intent

local `lock()` injects a locked resource's properties as `VAR0_<propName>` env vars into the body.
After M1D shared the env-var generator between local and remote
(`LockStepExecution.buildLockEnvVars`), a **remote lock exposes the same `VAR0_<PROP>`** to the body.
This proves the canonical-delegation win end-to-end (remote previously dropped property env vars — one
of the "true non-equivalences").

### B-side setup

`configure_remote_server` creates the exposed resource `RES`; a Groovy snippet then adds a property
`S16_IP=<value>` to `RES` (a `LockableResourceProperty` via `setProperties`).

### Pipeline

Scripted pipeline with `variable: 'S16RES'`; the body echoes `env.S16RES0_S16_IP`.

| Job | controller | Body |
|---|---|---|
| `s16-props` | A | `lock(resource: RES, variable: 'S16RES', serverId: 'b') { echo S16RES0_S16_IP }` |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | Build result | `SUCCESS` |
| CP02 | `S16RES` / `S16RES0` equal `RES` | `true` |
| CP03 | **`S16RES0_S16_IP` equals the property value (property env var bridged = M1D)** | `true` |
| CP04 | `Remote lock acquired on` appears in the console | `true` |
| CP05 | `RES` released after completion | `true` |

### Output files

```
reports/<runId>-e2e-test/remote-resource-properties/console.txt
reports/<runId>-e2e-test/remote-resource-properties/summary.txt
reports/<runId>-e2e-test/remote-resource-properties/scenario-details.md
```

---

## S17: remote-unknown-rejected — 404 rejection of unknown/unexposed + no ephemeral creation [P1M1E]

### Test intent

M1E rejects "a resource this client cannot lock (unknown / unexposed)" up front with a **uniform 404**
(intentionally replacing M1D's "unknown → QUEUED"). It also proves end-to-end that the **server does not
create an ephemeral resource for an unknown name** (the H-1 regression guard: M1D ran `createResource`
before the exposure filter, leaving never-exposed, never-locked ephemerals created and persisted). The
client also **fails immediately** on the 404 (M1D hung to the timeout).

### B-side setup

`configure_remote_server` provides one exposed resource `EXPOSED` (exposeLabel=`remote-enabled`). A
non-existent name `UNKNOWN` (never created) is the acquire target.

### Pipeline

Scripted pipeline that tries to lock the unknown resource via serverId=b (the body must not run).

| Job | controller | Body |
|---|---|---|
| `s17-unknown` | A | `lock(resource: UNKNOWN, serverId: 'b') { echo "should not run" }` |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | Build result (fast 404 failure = no hang) | `FAILURE` |
| CP02 | Console shows `HTTP 404` / `UNKNOWN_RESOURCE` (ties failure to the 404 rejection) | `true` |
| CP03 | The lock body did not run | `true` |
| CP04 | **No ephemeral resource for `UNKNOWN` was created on server B (H-1)** | `true` |

### Output files

```
reports/<runId>-e2e-test/remote-unknown-rejected/console.txt
reports/<runId>-e2e-test/remote-unknown-rejected/summary.txt
reports/<runId>-e2e-test/remote-unknown-rejected/scenario-details.md
```

---

## S18: remote-acquire-timeout — Clean termination of an allocation timeout [P1M1I]

### Test intent

Prove that when a remote acquire times out waiting for a busy resource, it fails closed with a clear
`LOCK_WAIT_TIMEOUT` (**the decisive guard for the queued-expiry-poll-404 regression**).

This is the regression test for the bug found by the load test suite (`run-load.sh` stress). The terminal-record
retention TTL (120s) in `RemoteLockManager` was keyed off `enqueuedAt`, so with `timeoutForAllocateResource > 120s`
the FAILED record was already past its TTL the instant it was created and got evicted immediately; the client's
`GET /acquire/{lockId}` poll then received **404 -> "server may have restarted / communication failure"** (a
legitimate timeout mislabeled as a transport error). After the fix (terminal TTL from the terminal transition time
+ the client normalizing a poll 404 to a timeout) the client receives a clean **`LOCK_WAIT_TIMEOUT`**. See
`LRR_ISSUE_P1_M1H_queued_expiry_poll_404.md` (development branch only).

> **The TTL boundary is the point**: the allocate timeout must exceed the 120s terminal TTL (this scenario
> derives it from `RLR_TERMINAL_TTL_S`: 124s). A shorter timeout leaves the FAILED window intact and the
> test passes spuriously.

### Preconditions

- **Controller B**: `remoteApiEnabled=true`, `exposeLabel=remote-enabled`, resource `s18-shared-*` exposed
- **A-side credentials** (`s18-a-for-b`): B's admin API token
- **A remote config**: `remotes[a→b]`

### Pipeline layout

| job | controller | content |
|---|---|---|
| `s18-local-holder` | B | `lock(resource: R) { sleep T + 60s }` local hold, well past the waiter's deadline |
| `s18-remote-waiter` | A | `lock(resource: R, serverId:'b', timeoutForAllocateResource: T, timeoutUnit:'SECONDS') { echo SHOULD_NOT_RUN }`, where `T` = `rlr_past RLR_TERMINAL_TTL_S` = 124 |

### Acceptance criteria

| ID | Check | Expected |
|---|---|---|
| CP01 | `s18-local-holder` build result | `SUCCESS` (held through the waiter's allocate window) |
| CP02 | `s18-remote-waiter` build result | `FAILURE` (allocate timeout, fail-closed) |
| CP03 | **waiter console contains `LOCK_WAIT_TIMEOUT`** (**core**) | `true` |
| CP03b | waiter console does NOT contain `server may have restarted` / `communication failure` / `HTTP 404` | `true` |
| CP04 | lock body (`SHOULD_NOT_RUN`) did not run (fail-closed) | `true` |
| CP05 | waiter waited >= 120s (a genuine allocate timeout, not an instant failure) | `true` |
| CP08 | **the timeout fired on its own deadline**, not when the holder released | within 20s of the deadline |
| — | R is free again afterwards | (checked once the holder releases) |

> **Where CP08 comes from (F1)**: an allocate timeout is a promise about the longest a build will wait. A
> deadline that is only noticed when queue maintenance runs for some other reason is not that promise: it
> holds only while other traffic keeps the queue moving, so **it fails exactly when the resource is stuck,
> which is when the limit is needed most**.
>
> The old S18 held for 150s against a 130s deadline and checked `>= 120s`, so it **could not tell "failed
> on the deadline" from "failed on the release"**. The holder now holds for the deadline plus 60 seconds,
> which keeps the two far apart. Before the fix, a 124s deadline fired after 183s, 59 seconds late. See
> [BOUNDARY_COVERAGE_ANALYSIS.md](BOUNDARY_COVERAGE_ANALYSIS.md) §4 F1.

### Duration

The allocate timeout is derived from `RLR_TERMINAL_TTL_S` (124s) and the holder holds for 60 seconds more,
so S18 takes **about 190 seconds** on its own.

### Output files

```
reports/<runId>-e2e-test/remote-acquire-timeout/local-holder-console.txt
reports/<runId>-e2e-test/remote-acquire-timeout/remote-waiter-console.txt
reports/<runId>-e2e-test/remote-acquire-timeout/summary.txt
reports/<runId>-e2e-test/remote-acquire-timeout/scenario-details.md
```

---

## S19: remote-resources-endpoint — What `GET /resources` exposes, and in what state [P1M2M3]

### Test intent

`GET /resources` is the discovery endpoint the client's LR page (S20 / S21) draws remote resources from.
Three things have to hold at once, and only a real environment shows that they do:

- **exposeLabel decides what is visible.** A resource that is not exposed is not listed
- **Each entry carries its current state.** That is what lets a client draw remote resources
- **The holder's identity is not given out.** The server's administrator exposed the resource, not the
  names of the builds using it, and the list is drawn on a controller whose users may have no account on
  this server

The reserved resource gets a deliberately recognisable note and reserver name. If either appears anywhere
in the response, the third point is broken. The scenario also pauses new acquires with the maintenance
switch (S22) and checks that the same list then says `acceptNewAcquires:false` without misreporting the
resources' state (a reserved resource stays `RESERVED`).

### Preconditions

- **Controller B**: `configure_remote_server` exposes `s19-exposed-*` (exposeLabel `remote-enabled`) and
  creates `s19-hidden-*` without exposing it
- On B, `s19-exposed-*` gets the note `S19_SECRET_NOTE` and is reserved by `s19-operator`

### Steps

No pipeline: REST is called directly with B's API token.

| Step | What |
|---|---|
| 1 | `GET /lockable-resources/remote/v1/resources/` → `resources.json` |
| 2 | Turn off new acquires on B (`setAcceptNewAcquires(false)`) and read again → `resources-paused.json`. Turned back on at the end |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | The endpoint answers | `200` |
| CP02 | The exposed resource is listed | contains `s19-exposed-*` |
| CP03 | exposeLabel is the boundary of what is visible | does not contain `s19-hidden-*` |
| CP04 | Entries carry a state | contains `"state"` |
| CP05 | The reserved resource shows as `RESERVED` | contains `"RESERVED"` |
| CP06 | The note does not leave the server | does not contain `S19_SECRET_NOTE` |
| CP07 | The reserver's name does not leave the server | does not contain `s19-operator` |
| CP08 | The kind of holder is given | contains `"heldByKind"` |
| CP09 | While accepting, `acceptNewAcquires` is true | `"acceptNewAcquires":true` |
| CP10 | While paused, `acceptNewAcquires` is false | `"acceptNewAcquires":false` |
| CP11 | Pausing does not change the resources' state | `"RESERVED"` in `resources-paused.json` |

### Output files

```
reports/<runId>-e2e-test/remote-resources-endpoint/resources.json
reports/<runId>-e2e-test/remote-resources-endpoint/resources-paused.json
reports/<runId>-e2e-test/remote-resources-endpoint/summary.txt
reports/<runId>-e2e-test/remote-resources-endpoint/scenario-details.md
```

---

## S20: client-side-remote-view — A remote hold on the client's LR page [P1M2M3]

### Test intent

The LR page answers "what is this controller doing with locks right now". It used to list local resources
only, so a build holding a board on another controller was invisible there. The row has to appear while the
lock is held and go away when it is released. A row that outlives its lock is worse than no row (it looks
like a lock nobody can find), so its removal is checked too.

### Preconditions

- `setup_remote_pair` connects A→B and exposes `s20-board-*` on B

### Pipeline structure

| Job | Controller | Body |
|---|---|---|
| `s20-hold` | A | `lock(resource: R, serverId: 'b') { echo 'S20_HOLDING'; sleep 45 }` |

Once `S20_HOLDING` appears, A's `/lockable-resources/` is read (`page-holding.html`), and read again after
the build ends (`page-released.html`).

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | The page has a Remote tab | contains `data-lr-tab="remote"` |
| CP02 | The held lock is shown by resource name | contains `s20-board-*` |
| CP03 | It shows as `ACQUIRED` | contains `ACQUIRED` |
| CP04 | The page says the server holds the truth (the client's view is an observation, not the authority) | contains `source of truth` |
| CP05 | Result of the holding build | `SUCCESS` |
| CP06 | After the release the row is gone | `page-released.html` does not contain `s20-board-*` |
| CP07 | The resource is released on B | free (no lock, lease or reservation) |

### Output files

```
reports/<runId>-e2e-test/client-side-remote-view/console.txt
reports/<runId>-e2e-test/client-side-remote-view/page-holding.html
reports/<runId>-e2e-test/client-side-remote-view/page-released.html
reports/<runId>-e2e-test/client-side-remote-view/summary.txt
reports/<runId>-e2e-test/client-side-remote-view/scenario-details.md
```

---

## S21: delegated-mode-page — The LR page in delegated mode [P1M2M3]

### Test intent

In delegated mode, `lock('x')` on this controller means something else. If the page does not say so, an
administrator reads a list that no longer describes where locks go. The design decision to protect is the
second one: **the local resources stay in the list**. They exist, and other controllers can still lock them.
Hiding them would make resources that exist look as if they did not.

### Preconditions

- `setup_remote_pair` connects A→B and exposes `s21-remote-*` on B
- A local resource `s21-local-*` on A
- A's Forced server ID set to `b` (cleared at the end)

### Steps

| Step | What |
|---|---|
| 1 | Read A's `/lockable-resources/` (`page-warmup.html`). The catalogue is fetched in the background and cached for `RLR_CATALOG_TTL_S`, and the first load only starts the fetch, so the page is read again once the TTL has passed (`page-delegated.html`) |
| 2 | Clear the Forced server ID and read again (`page-peer.html`) |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | The page says it is in delegated mode | contains `Delegated mode` |
| CP02 | The local resources stay in the list | contains `s21-local-*` |
| CP03 | The page explains why they stay | contains `remain lockable by other controllers` |
| CP04 | The delegated-to server's (B's) resources are listed | contains `s21-remote-*` |
| CP05 | The badge follows the setting (gone once cleared) | `page-peer.html` does not contain `Delegated mode` |
| CP06 | The local resources stay after clearing too | `page-peer.html` contains `s21-local-*` |

### Output files

```
reports/<runId>-e2e-test/delegated-mode-page/page-warmup.html
reports/<runId>-e2e-test/delegated-mode-page/page-delegated.html
reports/<runId>-e2e-test/delegated-mode-page/page-peer.html
reports/<runId>-e2e-test/delegated-mode-page/summary.txt
reports/<runId>-e2e-test/delegated-mode-page/scenario-details.md
```

---

## S22: remote-maintenance-switch — Pausing new acquires without disturbing leases already granted [P1M2M3]

### Test intent

The switch exists so that an administrator can drain a server before taking it down. That works only if two
things are kept apart: new acquires are refused, while a lease already granted keeps its heartbeat and its
resource and is released normally. A pause that broke leases already granted would turn a planned stop into
an outage.

The other half is that the refusal is a 503. A 503 is not an error but "come back later", so the client
waits instead of failing the build.

### Preconditions

- `setup_remote_pair` connects A→B and exposes `s22-held-*` on B
- `s22-wanted-*` on B, labelled `remote-enabled`

### Pipeline structure

| Job | Controller | Body |
|---|---|---|
| `s22-holder` | A | `lock(resource: HELD, serverId: 'b') { sleep 90 }` (acquired before the pause) |
| `s22-waiter` | A | `lock(resource: WANTED, serverId: 'b') { echo 'S22_WAITER_IN' }` (started during the pause) |

### Steps

| Step | What |
|---|---|
| 1 | `s22-holder` acquires HELD |
| 2 | Turn off new acquires on B (turned back on at the end) |
| 3 | Send a `POST /acquire` directly and check for 503 (`acquire-paused.json`) |
| 4 | Start `s22-waiter` and wait for `not accepting new acquire requests` in its console |
| 5 | Check that HELD is still held by the remote lease |
| 6 | Turn acquires back on and wait for both builds to finish |

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | A new acquire during the pause is refused | `503` / `ACQUIRES_PAUSED` |
| CP02 | During the pause the waiter has not entered its body | does not contain `S22_WAITER_IN` |
| CP03 | The lease taken before the pause is still held | remote lease held on B |
| CP04 | Result of the waiter after the resume | `SUCCESS` |
| CP05 | The waiter eventually entered its body | contains `S22_WAITER_IN` |
| CP06 | The holder finished normally across the pause | `SUCCESS` |
| CP07 | The holder released as usual | contains `S22_HOLDER_RELEASED` |
| CP08 | HELD is released | free (no lock, lease or reservation) |
| CP09 | WANTED is released | free (no lock, lease or reservation) |

### Output files

```
reports/<runId>-e2e-test/remote-maintenance-switch/acquire-paused.json
reports/<runId>-e2e-test/remote-maintenance-switch/holder.txt
reports/<runId>-e2e-test/remote-maintenance-switch/waiter-while-paused.txt
reports/<runId>-e2e-test/remote-maintenance-switch/waiter-final.txt
reports/<runId>-e2e-test/remote-maintenance-switch/summary.txt
reports/<runId>-e2e-test/remote-maintenance-switch/scenario-details.md
```

---

## S23: remote-update-lock-multi-server — `updateLock(serverId:)` changes only what the named server holds [#689]

### Test intent

The remote `updateLock` (`POST /lease/{lockId}/update`, issue #689), checked while locks are held on two
servers at once. A holds a resource on B and a resource on C, nested, and updates each with `updateLock`.
The resource name is the same on B, on C and on A (locally), so `serverId` is the only thing that tells the
updates apart. An update that goes to the wrong place (another controller, or A's local resource of the
same name) shows up as a note, label or disabled cause where none should be.

The step decides where to go from `serverId` (and the Forced server ID) only, and does not infer it from the
enclosing `lock()`. So naming a resource held on B with `serverId: 'c'` is refused rather than quietly sent
to B. The scenario also checks:

- `serverId` accepts `env.CV_SERVER_ID` (the value `lock(variable: 'CV')` sets)
- a disabled cause is kept on the server as `[remote: <Client ID>] <cause>`
- the disable outlives the release (which is what the feature is for: taking a broken resource out of
  circulation)

The unit tests (`UpdateLockStepRemoteTest` and others) replace the server with a fixture, so "it reaches
the right one of two real servers, and only that one" can only be shown here.

### Preconditions

- `setup_remote_pair` connects A→B and A→C, and exposes `s23-dut-*` with the same name on B and on C
- `s23-bonly-*` on B (held as an extra of the lock on B)
- A local resource `s23-dut-*` of the same name on A
- Controllers needed: a, b, c

### Pipeline structure

Job `s23-update-two-servers` (A):

```groovy
def attempt = { String what, Closure body ->
  try { body(); echo "ACCEPTED ${what}" } catch (e) { echo "REFUSED ${what}: ${e.message}" }
}
lock(resource: RES, serverId: 'b', variable: 'BV', extra: [[resource: B_ONLY]]) {
  lock(resource: RES, serverId: 'c', variable: 'CV') {
    updateLock(serverId: 'b', resource: RES, setNote: 's23 via b', addLabels: 's23-mark-b',
               disabledCause: 's23 broken on b')
    updateLock(serverId: env.CV_SERVER_ID, resource: RES, setNote: 's23 via c', addLabels: 's23-mark-c')
    updateLock(serverId: 'b', resource: B_ONLY, setNote: 's23 extra via b')
    attempt('b-only via c') {
      updateLock(serverId: 'c', resource: B_ONLY, setNote: 's23 must not land')
    }
    echo "S23_BODY_END"
  }
}
```

After the build, a Groovy script on each controller reads the resources' note, labels and disabled state
(`resource-attrs.txt`).

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01 | Build result | `SUCCESS` |
| CP02 | The body ran to the end | contains `S23_BODY_END` |
| CP03 | B's resource was disabled through `serverId: 'b'` | `Resource [RES] disabled on server [b]` |
| CP04 | C's resource was updated through `env.CV_SERVER_ID` | `Resource [RES] updated on server [c].` |
| CP05 | Naming the resource held on B with `serverId: 'c'` is refused | `REFUSED b-only via c: This build does not hold [B_ONLY] on the remote server c` |
| CP06 | ... and it was not sent anywhere else instead | does not contain `ACCEPTED b-only via c` |
| CP07 | B: the note of the `b` update | `s23 via b` |
| CP08 | B: the label of the `b` update is there | `true` |
| CP09 | B: the label of the `c` update is not | `false` |
| CP10 | B: disabled, with a cause that names the client | `[remote: jenkins-a] s23 broken on b` |
| CP11 | C: the note of the `c` update | `s23 via c` |
| CP12 | C: the label of the `c` update is there | `true` |
| CP13 | C: the label of the `b` update is not | `false` |
| CP14 | C: not disabled by the `b` update | `false` |
| CP15 | B's extra: its own update's note, not the refused one's | `s23 extra via b` |
| CP16 | A: the local resource of the same name exists | `true` |
| CP17 | A: its note is unchanged | (empty) |
| CP18 | A: neither update's label | `false` |
| CP19 | A: not disabled | `false` |
| CP20 | B's resource is released | free (no lock, lease or reservation) |
| CP21 | B's extra is released | free |
| CP22 | C's resource is released | free |
| CP23 | B's resource is still disabled after the release | `true` |

### Output files

```
reports/<runId>-e2e-test/remote-update-lock-multi-server/console.txt
reports/<runId>-e2e-test/remote-update-lock-multi-server/resource-attrs.txt
reports/<runId>-e2e-test/remote-update-lock-multi-server/summary.txt
reports/<runId>-e2e-test/remote-update-lock-multi-server/scenario-details.md
```

---

## B01: acquire-payload-boundaries — The value range of POST /acquire [Boundary / data]

### Test intent

Every other scenario reaches the API through `lock()`. A client only ever sends well-formed requests, so
**the rejecting side of the contract (which status, which errorCode) was entirely untested**. "400" alone
does not tell a caller what to do (retry, or fix the pipeline), so the **pair** of status and errorCode is
checked.

The other side is checked too: loose but legitimate forms that real clients send must still be accepted.
Strict parsing must not turn into brittle parsing.

### Checkpoints

| Group | Case | Expected |
|---|---|---|
| Structure | not JSON / `lockRequest` missing / `lockRequest` not an object | 400 `INVALID_JSON` / `MISSING_LOCK_REQUEST` ×2 |
| lock() semantics | no target / resource and label together / unknown strategy / priority with inversePrecedence | 400 `INVALID_REQUEST` (the same validator a local `lock()` uses) |
| extra | an entry naming neither resource nor label | 400 `INVALID_EXTRA` |
| heartbeat | `heartbeatIntervalSeconds` = 0 / negative / not a number | 400 `INVALID_HEARTBEAT_INTERVAL` |
| Out of reach | a resource that does not exist / a label that matches nothing | 404 `UNKNOWN_RESOURCE` / `UNKNOWN_LABEL` |
| **Body cap** | exactly 1 MiB / one character over | **202** / **413 `PAYLOAD_TOO_LARGE`** (both sides) |
| Uninterpretable values | `quantity`, `priority` or `timeoutForAllocateResource` that is not a number; `timeoutUnit` that is not a TimeUnit (`MINUTE`); `quantity` inside an extra entry | 400 `INVALID_FIELD_VALUE` |
| Loose but legitimate | `quantity` as a numeric string (`"1"`) / explicit `null` fields / lower-case `timeoutUnit` / negative `quantity` and timeout (which mean "no limit" locally too) | 202 |
| Clean-up | the rejected requests left nothing behind | resource free, no resource created for the unknown name |

> Before #1077's fix (A7), an invalid `timeoutUnit` was accepted with 202 and turned into "no deadline", and a
> non-numeric `quantity` became 0, which on a label means "every match". See
> [BOUNDARY_COVERAGE_ANALYSIS.md](BOUNDARY_COVERAGE_ANALYSIS.md) §4 F1a and F2a.

---

## B02: lease-lifecycle-edges — Calls against a lease in the wrong state [Boundary / time]

### Test intent

A correct client goes through acquire → heartbeat → release once each, in order. Real clients do not: an
abort ends the lease in between, a retry sends release twice, a resumed session heartbeats a lease that is
over. Each is **a call against a lease that is not in the state the caller expects**, and the answer must be
one the client can act on.

The temporal side is the terminal-record TTL. A released or failed record stays readable for
`RLR_TERMINAL_TTL_S` (so that a client polling just after can learn what happened) and is a 404 after that.
**Both sides** are checked.

### Checkpoints

| Case | Expected |
|---|---|
| heartbeat / poll on an unknown lockId | 410 `LOCK_NOT_FOUND` / 404 `LOCK_NOT_FOUND` |
| release of an unknown lockId | **204** (idempotent: a retry does not fail) |
| heartbeat / release on a live lease | 204 / 204 |
| release twice | 204 |
| heartbeat after release | 410 `LOCK_NOT_FOUND` |
| poll just after release | 200 with `state=FAILED` / `errorCode=RELEASED` (there is no RELEASED state) |
| heartbeat on a QUEUED request | 410 `LOCK_NOT_FOUND` |
| release of a QUEUED request (withdrawal) | 204, and it does not take the resource after the holder releases |
| poll past TERMINAL_TTL | 404 `LOCK_NOT_FOUND`, the record is GONE |

---

## B03: resource-name-boundaries — Resource-name encoding [Boundary / data]

### Test intent

A name on the server travels a long way: JSON → JSON parser → environment variable → shell. The existing
scenarios use only lower-case letters, hyphens and digits, so nothing on that path was checked for
encoding.

A comma is different in kind. `lock(variable: 'V')` puts the acquired names into `V` **joined with commas**,
so a name that contains a comma makes one resource indistinguishable from two. The indexed `V0` is not
affected.

### Checkpoints

| Case | Expected |
|---|---|
| a name with a space | `V0` round-trips exactly |
| a multibyte (Japanese) name | the same; the catalogue response carries it as raw UTF-8 |
| a 244-character name | not truncated |
| a name with a comma | `V0` is exact; the number of elements from splitting `V` on `,` is **recorded as a measurement** |
| catalogue health | with these names present, `GET /resources` still answers 200 with everything |

> Finding: for a lock on one resource, `V.split(',')` gives 2 elements, neither of them a real name. See
> [BOUNDARY_COVERAGE_ANALYSIS.md](BOUNDARY_COVERAGE_ANALYSIS.md) §4 F3.

---

## B04: catalog-cache-ttl — Freshness of the client-side catalogue [Boundary / time]

### Test intent

Drawing the page makes no HTTP call. It shows the local snapshot, and asks for a refresh in the background
when that is older than `RLR_CATALOG_TTL_S`. That gives **two behaviours in tension**:

- within the TTL the page is stale on purpose (a resource just added on the server is not shown yet); this
  is what makes the page cheap
- past the TTL it has to catch up; otherwise the "cache" becomes "wrong forever"

The third is what justifies the design: **the page must still render when the server cannot be reached**.
The display is best-effort (unlike lock acquisition, which fails closed), and an outage must mean a stale
view, not a hanging page.

The refresh is asynchronous, so "past the TTL" is checked with two reads: the first starts the refresh, the
second sees its result.

### Checkpoints

| Case | Expected |
|---|---|
| after warm-up | the server's resource appears on the client page |
| just after adding a resource (within the TTL) | **not shown yet** (evidence the cache is in effect) |
| after the TTL | the new resource appears, and the old one is still there |
| with the server stopped | the page renders and keeps what it last knew, in less than `RLR_REQUEST_TIMEOUT_S` + 10 seconds |
| after the server is back | the view recovers |

---

## B05: acquire-abort-races — Aborting a build [Boundary / time]

### Test intent

Every other scenario ends the same way: the body finishes and the step releases on the way out. An abort
does not take that path, and it is **the most common way a lock's life ends in practice**. There are two
moments, and they break differently:

- **Aborted while QUEUED**: the request is still waiting. If the withdrawal does not reach the server's
  queue, the resource is promoted to a client that is no longer listening: it looks locked, nobody is using
  it, and only an administrator can free it.
- **Aborted while ACQUIRED**: the lease is live. If it is not released, it stays held until STALE
  (`RLR_STALE_THRESHOLD_S`), and someone has to step in.

The second is judged at a bound **well inside** the STALE threshold. Reaching STALE does not show that the
safety net works; it is this test failing slowly.

### Checkpoints

| Case | Expected |
|---|---|
| abort while QUEUED | build = ABORTED, body never ran |
| after the holder releases | the resource is free (not handed to the aborted request) |
| abort while ACQUIRED | build = ABORTED |
| time from abort to release | free within half the STALE threshold; the measured time is recorded |

---

## B06: catalog-scale — Catalogue size and interference [Boundary / scale]

### Test intent

The load suite varies one dimension, the number of clients locking at once, and keeps everything else at
"a handful". Nobody varied the size of the catalogue, and the discovery endpoint added in M2+M3 carries a
structural risk: `GET /resources` **serialises every exposed resource into one response, with no paging**,
and does so while holding `syncResources`, the same monitor every lock acquisition needs.

So the size question and the interference question are the same question. Hundreds of resources are fine.
What a site with thousands would want to know before finding out for itself is **whether serving the list
starts to eat into lock latency**.

The verdicts use loose absolute limits that a healthy system passes easily. They are not regression
thresholds, because the numbers depend on the host. **The measurements are always recorded, whatever the
verdict**, so runs can be compared.

### Checkpoints

| Case | Expected |
|---|---|
| 100 / 500 / 2000 resources | response time and size recorded; **every resource is listed** (no paging, so a short response means truncation) |
| response time at 2000 | under 15 seconds |
| acquire under discovery load from 4 parallel clients | median under 5 seconds; the multiple of the unloaded figure is recorded too |

The sizes can be changed: `B06_SIZES="100 1000 5000" ./scenarios/catalog-scale.sh <dir>`.

> Baseline (2026-08-10, on the test host): 100 resources 12ms / 15KB, 500 21ms / 53KB, 2000 42ms / 197KB.
> Acquire median 71ms → 119ms while 2000 resources were fetched by 4 clients in parallel: 1.68 times.
> No cliff, but the interference is real and measurable.

---

## B07: queue-depth-scale — Queue depth [Boundary / scale]

### Test intent

The load suite varies the number of clients locking at once, spread over many resources. This scenario
varies **how many wait for the same resource**, which is the dimension a locking mechanism is really judged
on. The other scenarios create only one or two waiters.

- **Throughput**: from the holder's release to the next waiter getting in. A queue rescanned from the head on
  every promotion degrades quadratically, and a deep queue is where that first shows.
- **Fairness**: whether everyone is served eventually. A queue that keeps promoting from one end starves the
  other, but with a depth of 2 **any order serves everyone**, so it cannot show.

Fairness is a verdict; the times are recorded as measurements (they depend on the host).

### Checkpoints

| Case | Expected |
|---|---|
| depth 1 / 10 / 50 accepted | every request accepted with 202 |
| fairness | **accepted = served** (no starvation) |
| promotion latency | recorded (release → the first waiter served; a pure server-side figure) |
| drain time | recorded (all waiters; **includes the clients' notice latency, so not a server figure**) |
| clean-up | the resource is free after each depth |

The depths can be changed: `B07_DEPTHS="1 10 100 500" ./scenarios/queue-depth-scale.sh <dir>`.

> Baseline (2026-08-10, on the test host, two runs): promotion latency at depth 1 = 50 / 55ms, depth 10 =
> 54 / 106ms, depth 50 = 125 / 99ms. One run was faster at depth 50 than at depth 10, so the differences are
> noise rather than depth: **no quadratic degradation from rescanning the queue**. Fairness 100% at every
> depth.

> **A note on measuring**: each waiter is watched by its own client, which looks at **its own lease only**.
> Scanning every id in one loop needs O(N²) requests to watch a queue of depth N, and the harness's own
> polling then swamps the measurement (the first version took 33 seconds to drain depth 50; 15 seconds after
> the fix).

---

## D01: fan-in-4 — Four-Controller Contention [P1M1]

### Test intent

When A, B, and C try to acquire D's same resource, the queue stably returns
ACQUIRED to all three in turn.

```
A pipeline:  lock(resource: D's resource, serverId: 'd') { sleep 20s }
B pipeline:  lock(resource: D's resource, serverId: 'd') { sleep 5s  }
C pipeline:  lock(resource: D's resource, serverId: 'd') { sleep 5s  }
(all three started nearly simultaneously)
```

### Preconditions

- **Controller D**: `remoteApiEnabled=true`, `exposeLabel=remote-enabled`, one shared resource
- A, B and C each get the credential `d01-for-d` and `remotes[*->d]`

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01–CP03 | All three build results | `SUCCESS` |
| CP04 | `ACQUIRED` markers in all three consoles | `true` |
| CP05 | No two clients ACQUIRED at the same moment (timestamp check) | `true` (WARN level) |

### Output files

```
reports/<runId>-e2e-test/fan-in-4/a-console.txt
reports/<runId>-e2e-test/fan-in-4/b-console.txt
reports/<runId>-e2e-test/fan-in-4/c-console.txt
reports/<runId>-e2e-test/fan-in-4/summary.txt
reports/<runId>-e2e-test/fan-in-4/scenario-details.md
```


---

## D02: chain-4 — Independent Four-Controller Chain [P1M1]

### Test intent

The three independent one-way relays A→B, B→C, C→D run in parallel. Each relay
is fully independent (A→B does not depend on B→C), confirming issue #1025's
design principle "n one-way relays coexist without affecting each other" at scale.

### Preconditions

- B, C and D each expose a resource with `remoteApiEnabled=true`
- Credentials and remote configuration:
  - `d02-a-for-b`: created on A, A's `remotes[a->b]`
  - `d02-b-for-c`: created on B, B's `remotes[b->c]`
  - `d02-c-for-d`: created on C, C's `remotes[c->d]`

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01–CP03 | All build results | `SUCCESS` |
| CP04–CP06 | `ACQUIRED` in each console | `true` |
| CP07 | All builds in parallel (total < 30s) | `true` |

### Output files

```
reports/<runId>-e2e-test/chain-4/a-console.txt
reports/<runId>-e2e-test/chain-4/b-console.txt
reports/<runId>-e2e-test/chain-4/c-console.txt
reports/<runId>-e2e-test/chain-4/summary.txt
reports/<runId>-e2e-test/chain-4/scenario-details.md
```


---

## D03: diamond — Diamond Dependency Topology [P1M1]

### Test intent

A requests B's and C's resources; B and C independently request D's resource —
a diamond dependency. No deadlock must occur.

```
           A
          / \
         B   C
          \ /
           D
```

```
A pipeline:  lock(B's resource, serverId:'b') {
               lock(C's resource, serverId:'c') {
                 echo "DIAMOND_ACQUIRED"
               }
             }

B pipeline:  lock(D's resource, serverId:'d') { sleep 10s }
C pipeline:  lock(D's resource, serverId:'d') { sleep 10s }
```

**Note**: B and C contend for D's same resource, so one waits in QUEUED. A
blocks until both B and C complete (sequential acquisition due to nested
`lock()`). No deadlock is expected; the overall timeout is set to 180 seconds.

### Preconditions

- B, C and D each expose a resource with `remoteApiEnabled=true`
- Credentials and remote configuration:
  - `d03-a-for-b`, `d03-a-for-c`: created on A
  - `d03-b-for-d`: created on B
  - `d03-c-for-d`: created on C
  - A's `remotes[a->b]` and `remotes[a->c]`
  - B's `remotes[b->d]`, C's `remotes[c->d]`

### Checkpoints

| ID | Check | Expected |
|---|---|---|
| CP01–CP03 | All three build results | `SUCCESS` |
| CP04 | `DIAMOND_ACQUIRED` in A's console | `true` |
| CP05 | No deadlock (all three in infinite wait) | `true` |

### Output files

```
reports/<runId>-e2e-test/diamond/a-console.txt
reports/<runId>-e2e-test/diamond/b-console.txt
reports/<runId>-e2e-test/diamond/c-console.txt
reports/<runId>-e2e-test/diamond/summary.txt
reports/<runId>-e2e-test/diamond/scenario-details.md
```


---

## Reporting Contract

Each run generates:

```
reports/<runId>-e2e-test.md
reports/<runId>-e2e-test/          ← per-scenario artifacts
```

The report records (see "Report" under Environment for more):

- runId, executedAt, mode, commandLine, plugin commit, harness (notes) commit
- pass / fail / skip counts, and coverage by axis
- a scenario status table, one row per scenario run
- the content of each `scenario-details.md`

---

## Exit Codes

- All scenarios pass: 0
- Any scenario fails: 1
- Scenario skipped (e.g. jenkins-d not running for the D-series): exit 10 (handled in `run_scenario`)

---

## Verified Results

| Date | Range | Result | Report |
|---|---|---|---|
| 2026-05-23 | S01–S07 + D01–D03 (10, P1M1) | 10/10 PASS | `dev/reports/20260523133947-e2e-test.md` |
| 2026-06-11 | All 12 (P1M1 + P1M1A) | 11/12 (S08 was a scenario-script issue) | `dev/reports/20260611162303-e2e-test.md` |
| 2026-06-12 | All 16 (incl. P1M1B, `--clean-start`) | **16/16 PASS** | `dev/reports/20260612011822-e2e-test.md` |
| 2026-06-12 | All 16 (incl. M1B follow-ups F-1–F-3, `--clean-start`) | **16/16 PASS** | `dev/reports/20260612110631-e2e-test.md` |
| 2026-06-12 | All 17 (incl. M1C / S14, `--clean-start`) | **17/17 PASS** | `dev/reports/20260612201703-e2e-test.md` |
| 2026-06-12 | All 18 (incl. M1C follow-up / S15, `--clean-start`) | **18/18 PASS** | `dev/reports/20260612233944-e2e-test.md` |
| 2026-06-13 | All 19 (incl. M1D / S16, `--clean-start`) | **19/19 PASS** | `dev/reports/20260613132702-e2e-test.md` |
| 2026-06-14 | All 20 (incl. M1E / S17, `--clean-start`) | **20/20 PASS** | `dev/reports/20260614004015-e2e-test.md` |
| 2026-08-14 | All 32 (incl. S19–S22 and B01–B07, plugin `bdca858`) | **32/32 PASS** | `dev/reports/20260814195206-e2e-test.md` |
| 2026-12-03 | All 33 (incl. #689 / S23, plugin `e74b033b`) | **33/33 PASS** | `dev/reports/20261203071123-e2e-test.md` |
| 2026-12-07 | All 33 (plugin `5359533b`, #689 with the permission check) | **33/33 PASS** | `dev/reports/20261207124141-e2e-test.md` |
| 2026-12-11 | All 33 (plugin `a54b7b35`, `5359533b` rebased onto #1149) | **33/33 PASS** | `dev/reports/20261211165809-e2e-test.md` |
| 2026-12-16 | All 33 (plugin `5ff44a32`, rebased onto #1183 with the conflict with #1142 resolved) | **33/33 PASS** | `dev/reports/20261216075538-e2e-test.md` |
| 2026-12-19 | All 33 (plugin `235d0e2b`, `5ff44a32` rebased onto #1180) | **33/33 PASS** | `dev/reports/20261219092139-e2e-test.md` |
| 2026-12-20 | All 33 (plugin `39db7b27`, rebased onto #1177 with the conflict with it resolved) | **33/33 PASS** | [`dev/reports/20261220103444-e2e-test.md`](../reports/20261220103444-e2e-test.md) |

Only the latest report is kept in `dev/reports/`; the earlier ones are in the git history.

---

## Revision History

- 2026-05-23: Integrated the Step 6d verification into the E2E suite; switched
  `peer-basic` to authenticated mode; added `missing-credentials-id` /
  `credentials-type-mismatch` to `fail-closed`.
- 2026-05-23: Added the S/D series; full test-structure revision. Absorbed
  `peer-basic` into S01/S02 and retired it; carried `fail-closed` over as S07.
- 2026-06-11: Defined the M1A scenarios S08 (label-env-vars), S09 (delegated-mode)
  (former `_P1_M1A.md`).
- 2026-06-12: Defined the M1B scenarios S10–S13 (former `_P1_M1B.md`). Following
  the S08 lesson (Declarative required-parameter validation), M1B scenarios use
  scripted pipelines.
- 2026-06-12: **Consolidated the three documents (P1_M1 / P1_M1A / P1_M1B) into
  this one.** Annotated every test item with its milestone (P1M1 / P1M1A /
  P1M1B). Updated the environment, run-e2e.sh contract, and naming conventions
  to the current state. The English edition now mirrors the Japanese original
  in full (per-scenario details for the P1M1 scenarios added).
- 2026-06-12: Defined the M1C scenario S14 (extra-label-resources), a regression
  for M1B review finding C-1. Added the `m1c-series` group; runnable in isolation
  via `--only extra-label-resources`.
- 2026-06-12: Added the M1C follow-up scenario S15 (label-quantity-all), proving a
  label acquire with no quantity locks ALL matching resources ("0 = all",
  local-equivalent). Added to `m1c-series`.
- 2026-06-13: Added the M1D scenario S16 (remote-resource-properties), proving
  resource-property env vars (`VAR0_<PROP>`) propagate to the remote body (canonical
  delegation + shared env-var generation). Added the `m1d-series` group.
- 2026-06-14: Added the M1E scenario S17 (remote-unknown-rejected), proving an acquire for
  an unknown/unexposed resource fails fast with a uniform 404 and creates no ephemeral on
  the server (H-1 fix). Added the `m1e-series` group; all 20 scenarios 20/20 PASS.
- 2026-06-22: Added the M1I scenario S18 (remote-acquire-timeout), the decisive guard for the
  queued-expiry-poll-404 regression found by load testing: an allocate timeout (130s > the 120s
  terminal TTL) fails closed with `LOCK_WAIT_TIMEOUT` (not a 404 / communication failure). Added the
  `m1i-series` group. The timeout must exceed 120s to cross the TTL boundary.
- 2026-08-10: **Refactored the harness and added the boundary series B01-B06.**
  (1) New `lib/scenario.sh`: checkpoints are recorded where they are decided, and
  `scenario-details.md` is written from an EXIT trap so it always exists (previously 22 scenarios
  hardcoded `PASS` in a trailing heredoc, and **a failing scenario produced no details at all**).
  Checks accumulate by default; only preconditions stop the run.
  (2) `lib/scenarios.tsv` is now the single place a scenario is declared; run-e2e.sh carries no
  scenario list (it used to carry the same list four times). The `controllers` column moved the
  jenkins-d probe out of the D-series scripts and into run-e2e.sh.
  (3) `lib/timings.sh` names the plugin's timing constants and checks them against the plugin source
  on every run; temporal scenarios derive their waits from those instead of bare sleeps.
  (4) `setup_remote_pair`, `poll_until`, a REST client, `resource_state` and relay batches are shared.
  Scenarios went from 3534 to 2090 lines while gaining assertions (release checks, timing evidence
  for exclusion).
  (5) Added B01-B07 (2 data, 3 temporal, 2 scale), runnable via `--only boundary`. Analysis and the
  remaining gaps are in [BOUNDARY_COVERAGE_ANALYSIS.md](BOUNDARY_COVERAGE_ANALYSIS.md).
  Side effect: S08 used a fixed label `hw` and was **binding to a resource left by a previous run** -
  invisible until the prefix-match assertion was tightened to an equality check.
- 2026-08-10: Added the M2+M3 Phase C scenarios S19–S22 (`m2m3`): `GET /resources`, the client's LR
  page, the page in delegated mode, and the maintenance switch. Written up here on 2026-12-03.
- 2026-12-03: Added the #689 scenario S23 (remote-update-lock-multi-server): on three controllers that
  each have a resource of the same name (A, B, C), `updateLock(serverId:)` changes only what the named
  server holds and refuses a resource the build does not hold there. Added the `i689` series; all 33
  scenarios 33/33 PASS.
- 2026-12-03: Brought the English edition level with the Japanese one, which had moved on since August:
  the Environment section (harness layout, `lib/scenario.sh`, `lib/timings.sh`, the current options and
  series, `--coverage`), the S19–S23 and B01–B07 sections, and S18's CP08. Both editions now describe B01
  and S18 as the scripts run them today: B01 after #1077's A7 fix, S18's deadline and holder after F1.
