# lockable-resources-remote-notes

Design notes, specifications, and the development environment for the
**remote lockable resources** feature of the Jenkins
[lockable-resources-plugin](https://github.com/jenkinsci/lockable-resources-plugin)
(epic: [jenkinsci/lockable-resources-plugin#1025](https://github.com/jenkinsci/lockable-resources-plugin/issues/1025)),
and for the features built on it since (remote `updateLock`:
[#689](https://github.com/jenkinsci/lockable-resources-plugin/issues/689)).

Jenkins の [lockable-resources-plugin](https://github.com/jenkinsci/lockable-resources-plugin)
に対する **remote lockable resources** 機能と、その上に足した機能（remote の `updateLock`、#689）の
設計ノート・仕様書・開発環境のリポジトリです。

---

## Document Index / ドキュメント索引

Documents come in English (`docs-e` / `-e` suffix) and Japanese (`docs-j` / `-j`
suffix) pairs. The Japanese versions are the working originals.

### Concept documents / 構想ドキュメント（リポジトリ直下）

| English | 日本語 | Content |
|---|---|---|
| [remote-lock-background-e](docs-e/remote-lock-background-e.md) | [背景](docs-j/remote-lock-background-j.md) | Why: the problem and motivation |
| [remote-lock-usecase-e](docs-e/remote-lock-usecase-e.md) | [ユースケース](docs-j/remote-lock-usecase-j.md) | For whom: UC-1 (HW boards), UC-2 (licenses) |
| [remote-lock-design-notes-e](docs-e/remote-lock-design-notes-e.md) | [設計ノート](docs-j/remote-lock-design-notes-j.md) | Decision log with rationale |
| [lockable-resources-architecture-e](docs-e/lockable-resources-architecture-e.md) | [アーキテクチャ](docs-j/lockable-resources-architecture-j.md) | Upstream plugin architecture study |
| [architecture (baseline `8f03dbf`)](docs-e/lockable-resources-architecture-8f03dbf-e.md) | [baseline `8f03dbf`](docs-j/lockable-resources-architecture-8f03dbf-j.md) | Upstream master pinned as the diff baseline |
| [architecture (remote `65d8415`)](docs-e/lockable-resources-architecture-65d8415-e.md) | [remote `65d8415`](docs-j/lockable-resources-architecture-65d8415-j.md) | The submitted PR code: changes vs upstream, design rationale, review material |

### Development documents / 開発ドキュメント（`dev/`）

Per-milestone specs and progress trackers. **The newest milestone is the current
truth**; older milestone documents are historical snapshots (with banners where
M1B superseded them).

Phase 1 / Milestone 1 documents live under `dev/docs-e/ph1-ms1/` and
`dev/docs-j/ph1-ms1/`, M2 + M3 under `ph1-ms2/`, and work driven by a single upstream issue
under `i<issue>/` (for example `i689/`). The cross-milestone specifications (E2E, load) and the early
design drafts stay at the top of `dev/docs-*/`, because they keep growing across
milestones rather than belonging to one.

| Milestone | Design spec | Implementation steps |
|---|---|---|
| M1 (minimal peer mode) | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1.md) | [e](dev/docs-e/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1.md) / [j](dev/docs-j/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1.md) |
| M1A (transparent lockRequest) | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1A.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1A.md) | [e](dev/docs-e/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1A.md) / [j](dev/docs-j/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1A.md) |
| M1B (transparent equivalence) | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1B.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1B.md) | [e](dev/docs-e/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1B.md) / [j](dev/docs-j/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1B.md) |
| M1C (M1B review fixes) | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1C.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1C.md) | [e](dev/docs-e/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1C.md) / [j](dev/docs-j/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1C.md) |
| M1D (true bridging) | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1D.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1D.md) | [e](dev/docs-e/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1D.md) / [j](dev/docs-j/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1D.md) |
| M1E (404 admission + multi-label exposeLabel) | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1E.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1E.md) | [e](dev/docs-e/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1E.md) / [j](dev/docs-j/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1E.md) |
| M1F (M1E review triage: bridge hardening) | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1F.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1F.md) | [e](dev/docs-e/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1F.md) / [j](dev/docs-j/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1F.md) |
| M1G (package the remote layer; no behaviour change) | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1G.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1G.md) | [e](dev/docs-e/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1G.md) / [j](dev/docs-j/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1G.md) |
| M1H (PR #1055 CI follow-up: security hardening + B2) | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1H.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1H.md) | [e](dev/docs-e/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1H.md) / [j](dev/docs-j/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1H.md) |
| **M1I (queued-expiry-poll-404 regression fix; found by load testing)** | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1I.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1I.md) | [e](dev/docs-e/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1I.md) / [j](dev/docs-j/ph1-ms1/LRR_IMPLEMENTATION_STEPS_P1_M1I.md) |
| **M1J (remote config help-link 404 fix; reported by the reviewer)** | [e](dev/docs-e/ph1-ms1/LRR_DESIGN_P1_M1J.md) / [j](dev/docs-j/ph1-ms1/LRR_DESIGN_P1_M1J.md) | — (single-commit fix; no separate steps doc) |

### Phase 1 / M2 + M3 — merged as PR #1077 (release 1560)

The PR branched off `master` after #1055 landed. It merges issue #1025's Phase 1 M2 and M3 (they are
inseparable: M2's remaining part is the LR page mode switch, which needs M3's `GET /resources`) and
absorbs the M1 leftovers. Merged 2026-09-12, which completed Phase 1.

- [design_01](dev/docs-e/ph1-ms2/design_01.md) ([j](dev/docs-j/ph1-ms2/design_01.md))
- implementation plan, with the per-step record of the work: [j](dev/docs-j/ph1-ms2/implimentation_plan.md) (Japanese only)

### #689 — `updateLock` on a resource held on a remote server

`updateLock(serverId:)` and `POST /lease/{lockId}/update`: the remote counterpart of #1114's
`updateLock(disabledCause:)`, so that a pipeline can take a resource it holds on a server out of
circulation before releasing it. Transparent equivalence: the server carries the step's options out
with the step's own code, on a resource the lock holds only, and checks what the resources page checks for the
same change. Two commits, submitted as
[PR #1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154) (ready for review since 2026-12-03; the
second, after review, adds the permission check).
The material for its reviewers is on
[docs/remote-lr-pull-1154](https://github.com/kohtaro-satoh/lockable-resources-remote-notes/tree/docs/remote-lr-pull-1154).

- [LRR_DESIGN_I689](dev/docs-e/i689/LRR_DESIGN_I689.md) ([j](dev/docs-j/i689/LRR_DESIGN_I689.md))
- [LRR_RESULT_I689](dev/docs-e/i689/LRR_RESULT_I689.md) ([j](dev/docs-j/i689/LRR_RESULT_I689.md)) —
  with the permission check (`39db7b27`): mvn verify 796/0/1skip, E2E 33/33 (S23 added). On `e74b033b`: the
  Windows container 711/0/1skip, load unchanged, UI capture (existing screens unchanged, #689's two
  photographed), coverage union 93.9% / 82.7%. The conflicts with #1142 (one line of `table.jelly`) and #1177 (tests at the same place) are resolved

Per-cycle result summaries: [LRR_RESULT_P1_M1C](dev/docs-e/ph1-ms1/LRR_RESULT_P1_M1C.md) ([j](dev/docs-j/ph1-ms1/LRR_RESULT_P1_M1C.md)),
[LRR_RESULT_P1_M1D](dev/docs-e/ph1-ms1/LRR_RESULT_P1_M1D.md) ([j](dev/docs-j/ph1-ms1/LRR_RESULT_P1_M1D.md)),
[LRR_RESULT_P1_M1E](dev/docs-e/ph1-ms1/LRR_RESULT_P1_M1E.md) ([j](dev/docs-j/ph1-ms1/LRR_RESULT_P1_M1E.md)),
[LRR_RESULT_P1_M1F](dev/docs-e/ph1-ms1/LRR_RESULT_P1_M1F.md) ([j](dev/docs-j/ph1-ms1/LRR_RESULT_P1_M1F.md)),
[LRR_RESULT_P1_M1G](dev/docs-e/ph1-ms1/LRR_RESULT_P1_M1G.md) ([j](dev/docs-j/ph1-ms1/LRR_RESULT_P1_M1G.md)),
[LRR_RESULT_P1_M1H](dev/docs-e/ph1-ms1/LRR_RESULT_P1_M1H.md) ([j](dev/docs-j/ph1-ms1/LRR_RESULT_P1_M1H.md)),
[LRR_RESULT_P1_M1I](dev/docs-e/ph1-ms1/LRR_RESULT_P1_M1I.md) ([j](dev/docs-j/ph1-ms1/LRR_RESULT_P1_M1I.md)).

E2E test specification (unified across milestones; each test item is tagged with the milestone or
issue that added it, P1M1 … P1M2M3 / Boundary / #689) + the latest run report:

- [E2E_TEST_SPECIFICATION](dev/docs-e/E2E_TEST_SPECIFICATION.md) ([j](dev/docs-j/E2E_TEST_SPECIFICATION.md)) —
  all 33 scenarios (S01–S23, B01–B07, D01–D03) in both languages
- [BOUNDARY_COVERAGE_ANALYSIS](dev/docs-e/BOUNDARY_COVERAGE_ANALYSIS.md) ([j](dev/docs-j/BOUNDARY_COVERAGE_ANALYSIS.md)) — what the suite covers on the
  data / time / scale axes, what it does not, and the findings that came out of closing the gaps.
  This is how the A6 defect (a queued remote request never timing out on its own deadline) was found
- latest run (plugin `39db7b27`): [20261220103444-e2e-test.md](dev/reports/20261220103444-e2e-test.md) —
  33/33 PASS (21 function / 4 data / 6 time / 2 scale)

UI capture — the same states photographed on upstream and on this branch, because a tab, a badge and
a banner are not reviewable from a diff:

- [20261203151206-ui-capture.md](dev/reports/20261203151206-ui-capture.md) — upstream `f79dbf95` against
  `e74b033b` (#689): the seven existing screens unchanged, plus #689's two — the Server ID field on
  `updateLock`, and a resource disabled from the client as it shows on the server's page. It also records
  what the same pipeline does on the base: `serverId` dropped with a warning, `updateLock` run locally. The
  harness is `dev/jenkins-env/capture/`. The August run (`111a767`, M2+M3), whose before side predates the
  Remote tab and which turned up five defects by looking, is in git history (commit `8288058`)

High-load / stress test specification (a separate suite; this is how the M1I regression was found) + the latest run report:

- [LOAD_TEST_SPECIFICATION](dev/docs-e/LOAD_TEST_SPECIFICATION.md) ([j](dev/docs-j/LOAD_TEST_SPECIFICATION.md))
- two presets are kept, because they ask different questions. Both judge mutual exclusion from the
  servers' own audit trail (`[B6]`), not from what the clients believed they held; the reports carry
  both counts and say which one the verdict came from. Latest runs, plugin `e74b033b`, 4×50=200 jobs:
  - `stress` — contention, throughput, and the shape of the queue:
    [20261203095829-load-test-stress.md](dev/reports/20261203095829-load-test-stress.md) —
    179 SUCCESS / 21 FAILURE, every failure a clean `LOCK_WAIT_TIMEOUT`, overlaps 0, HUNG 0. The
    timeout count moves from run to run with the random choice of server (10 in August on `111a767`,
    12 in the instrumented run below)
  - `timeout-race` — deadlines land *inside* the window instead of beyond it, so the code that runs
    when an allocate timeout expires is exercised in bulk rather than a handful of times:
    [20261203101041-load-test-timeout-race.md](dev/reports/20261203101041-load-test-timeout-race.md) —
    99 SUCCESS / 101 FAILURE, all 101 a clean `LOCK_WAIT_TIMEOUT`, overlaps 0, HUNG 0. Read the
    failure count against the preset's intent: timeouts here are the point, not a regression
- the reports embed the Jenkinsfile and the plots

Coverage — the JaCoCo agent on the four controllers during E2E and load, merged with the unit tests',
to find code that no layer reaches (`dev/jenkins-env/coverage/`). Plugin `e74b033b`, remote-related
code, line / branch:

- [20261203113826-coverage-union.md](dev/reports/20261203113826-coverage-union.md) — the union of
  the three layers: **93.9% / 82.7%**, and no remote class left unentered
- per layer: unit 91.6% / 79.2% (`mvn -P enable-jacoco clean verify`, 711 tests; the 25 MB exec is not
  kept), [E2E](dev/reports/20261203104517-coverage-e2e.md) 81.3% / 60.1%,
  [load stress](dev/reports/20261203105806-coverage-load-stress.md) 47.2% / 27.7%. The per-layer
  directories keep only the exec files; their HTML regenerates from the exec and the plugin at the
  same commit. The E2E and load runs made with the agent attached are not kept: the reports above
  come from runs without it, because the agent distorts the timings

Reviews / レビュー:

- [LRR_REVIEW_P1_M1A](dev/docs-e/ph1-ms1/LRR_REVIEW_P1_M1A.md) ([j](dev/docs-j/ph1-ms1/LRR_REVIEW_P1_M1A.md)) —
  full review at M1A completion; the findings drove the M1B redesign
- [LRR_REVIEW_P1_M1B](dev/docs-e/ph1-ms1/LRR_REVIEW_P1_M1B.md) ([j](dev/docs-j/ph1-ms1/LRR_REVIEW_P1_M1B.md)) —
  full review at M1B completion; findings C-1 / C-2 drive the M1C cycle
- [LRR_REVIEW_P1_M1D](dev/docs-e/ph1-ms1/LRR_REVIEW_P1_M1D.md) ([j](dev/docs-j/ph1-ms1/LRR_REVIEW_P1_M1D.md)) —
  full review at M1D completion; findings H-1 / M-2 drive the M1E cycle
- [LRR_REVIEW_P1_M1E](dev/docs-e/ph1-ms1/LRR_REVIEW_P1_M1E.md) ([j](dev/docs-j/ph1-ms1/LRR_REVIEW_P1_M1E.md)) —
  full diff review (master..m1e); H-1 / M-2 resolved on the main path; one residual M1E-1
  (no promotion-path admission re-check → ephemeral re-creation of a deleted resource).
  Triaged into the M1F cycle (bridge hardening L-b/L-c/L-d implemented; M1E-1 intentionally retained)
- [LRR_REVIEW_P1_M1F](dev/docs-e/ph1-ms1/LRR_REVIEW_P1_M1F.md) ([j](dev/docs-j/ph1-ms1/LRR_REVIEW_P1_M1F.md)) —
  review at M1F completion (m1e..m1f delta); the three bridge hardenings honor the lens with no new
  fail-open and no canonical contamination. PR-quality within scope; findings Low/nit only
  (F-1 isHttpUrl/resolve whitespace asymmetry, F-2 L-d empty errorCode). M1E-1 re-confirmed as a
  known intentionally-deferred item
- [LRR_REVIEW_P1_M1H](dev/docs-e/ph1-ms1/LRR_REVIEW_P1_M1H.md) ([j](dev/docs-j/ph1-ms1/LRR_REVIEW_P1_M1H.md)) —
  starting review for the PR #1055 CI follow-up (post-M1G). Diagnoses the "master conflict" as
  non-existent (mergeable; just behind), triages the 4 Jenkins Security Scan alerts (#49–52), and
  decides B2 for #52 (pure-read GET; QUEUED liveness folded onto the queue timeout). Drives the M1H cycle

- [LRR_REVIEW_UPSTREAM_FOLLOWUP_UX](dev/docs-e/ph1-ms1/LRR_REVIEW_UPSTREAM_FOLLOWUP_UX.md) ([j](dev/docs-j/ph1-ms1/LRR_REVIEW_UPSTREAM_FOLLOWUP_UX.md)) —
  review of the maintainer's follow-up branch (`feature/1025-remote-lr-followup-ux`, submitted as
  [kohtaro-satoh#1](https://github.com/kohtaro-satoh/lockable-resources-plugin/pull/1)). Confirms one real
  bug fix on our side (HTTP status swallowed by `RemoteApiException extends IOException`, which had
  silently disabled the 404/410 branch in `RemoteLockSession.pollOnce()`), two dashboard additions, and
  the CRLF regression that turns PR #1055's CI red. Verified with mvn verify 394/0/1skip, E2E 21/21 and
  two 200-job stress runs

Incident notes / 障害調査:

- [LRR_ISSUE_P1_M1H_queued_expiry_poll_404](dev/docs-e/ph1-ms1/LRR_ISSUE_P1_M1H_queued_expiry_poll_404.md)
  ([j](dev/docs-j/ph1-ms1/LRR_ISSUE_P1_M1H_queued_expiry_poll_404.md)) — root-cause analysis of the
  queued-expiry-poll-404 regression found by the load suite; drives the M1I cycle

Early design drafts (Japanese only, historical): [dev/docs-j/design-00/](dev/docs-j/design-00/)

### Development environment / 開発環境（`dev/`）

| Path | Content |
|---|---|
| [dev/jenkins-env/](dev/jenkins-env/) | Docker-based 4-controller E2E environment (`start.sh` / `run-e2e.sh` / `scenarios/`, scenarios registered in `lib/scenarios.tsv`), the load suite (`run-load.sh`), the UI capture (`capture/`) and the coverage tooling (`coverage/`). See its [README](dev/jenkins-env/README.md) |
| [dev/run-mvn-verify.sh](dev/run-mvn-verify.sh) | The local gate equivalent to CI: `mvn clean install` with the CI quality gates, writing `dev/reports/<id>-mvn-verify.md` |
| [dev/windows-env/](dev/windows-env/) | Windows container harness for the plugin unit tests, built to reproduce the `windows-21`-only CI failure of #1077 and used again for #1154. See its [README](dev/windows-env/README.md) |
| [dev/pr-assets/](dev/pr-assets/) | Screenshots the PRs link to |
| [dev/githooks/](dev/githooks/) | The pre-commit hook that keeps reports of uncommitted code out of every commit, and its installer |
| `dev/reports/` | The latest report of each kind (mvn verify, E2E, load, UI capture, coverage, Windows unit tests). Older ones are deleted when a newer one is committed |

Every script that writes a report refuses uncommitted changes in the plugin and in this repository (outside
`dev/reports/`), so that a report always names a state that can be rebuilt. `--debug` (`-AllowUncommitted` for
the Windows script) lifts that and writes to `dev/reports/debug/` (not committed, marked NOT REPRODUCIBLE).

The pre-commit hook in `dev/githooks/` backs this up on every branch, the PR branches included: it refuses a
commit that adds anything under `dev/reports/debug/`, or a report whose header says NOT REPRODUCIBLE or
"+ local changes". Hooks are not cloned, so install it once per clone with `dev/githooks/install.sh`.

---

## Status / 現況

- **#689 remote `updateLock` in review** (2026-12-19): `updateLock(serverId:)` and `POST /lease/{lockId}/update`,
  submitted as **[PR #1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154)** from
  `feature/689-remote-update-lock`. Martin approved it on 2026-12-05, after rebasing it onto #1155 as `0794b028`
  (the same patch as `e74b033b`). Review asked what permission a remote update needs, so a second commit,
  `5359533b`, adds a Disable permission (implied by Configure) and checks, option by option, what the resources
  page checks for the same change. Martin rebased the branch several times on 2026-12-11 (the same patches).
  #1142 was merged first on 2026-12-14 and conflicted in one line of `table.jelly`; on 2026-12-16 the branch was
  rebased onto #1183 as `b1a7a472` and `5ff44a32`, with that line moved to `_resourceActions.jelly`, where #1142
  put the buttons. Martin rebased it onto #1180 on 2026-12-18 as `1cedb53a` and `235d0e2b` (the same patches, CI
  green). #1177 was merged on 2026-12-20 and conflicted in `RemoteApiV1ActionTest` (tests added at the same
  place); the branch was rebased onto it as `34a7e31a` and `39db7b27`, keeping both. Waiting for Martin's
  re-review. On `39db7b27`: mvn verify BUILD SUCCESS 796/0/1skip, E2E 33/33.
  On `e74b033b`: load (stress / timeout-race: overlaps 0, HUNG 0), coverage (union 93.9% / 82.7% of the remote
  code), UI capture (existing screens unchanged) and the Windows container unit tests (711/0/1skip). None of the
  open PRs conflicts with the branch. #689 has a comment
  pointing to the PR.
  Reviewer material: [docs/remote-lr-pull-1154](https://github.com/kohtaro-satoh/lockable-resources-remote-notes/tree/docs/remote-lr-pull-1154).
  See LRR_DESIGN/RESULT_I689.
- **Phase 1 complete** (2026-09-12): PR #1077 (M2 + M3, submitted 2026-08-14) merged and released in
  `1560.va_b_cd589f23eb_`. #1025 was rewritten to describe what shipped, and closed.
- **PR #1055 merged** (2026-08-04) and released in 1554. M1I (2026-06-22, the queued-expiry-poll-404 fix found by
  the load suite) and M1J (2026-07-19, the remote settings help links) were the last cycles on it.
- **Phase 1 / M1H complete** (2026-06-21): PR #1055 CI follow-up. Addressed the 4 Jenkins Security Scan alerts
  (#49–52) on the remote API and re-synced master. #49/#50/#51: `doCheckUrl` / `doCheckForcedServerId` now require
  POST (+ ADMINISTER on `doCheckUrl`) with `checkMethod="post"` on the form fields. #52 = **B2**: `GET /acquire/{lockId}`
  is now a pure read — the poll-keepalive (`touchPoll`) is removed and QUEUED liveness is folded onto the unified queue
  timeout (`RemoteQueueEntry` deadline). The suspected "master conflict" did not exist (mergeable; just 2 commits behind);
  resolved by rebasing onto `upstream/master` `8f03dbf` (#1056 crowdin, #1057 BOM bump) with no conflict. Verified:
  mvn verify BUILD SUCCESS 383/0/1skip (all gates ok), E2E 20/20; re-verified post-rebase on the new BOM (383/0/0/1skip).
  plugin `7c3b325` on **`feature/1025-remote-lr-p1-m1`** (single M1H commit on top of master). Push (force) pending.
  See LRR_REVIEW/DESIGN/RESULT_P1_M1H.
- **PR branch finalized** (2026-06-15): the whole feature was squashed onto current upstream master
  (`87c4a7e`) as a single commit `4f3577f` on **`feature/1025-remote-lr-p1-m1`** (the PR branch), and the
  remote-added comments were cleaned up for review (ASCII-only; milestone/decision-history markers removed,
  describing only the current spec; the one phase-1 backlog note tagged `issue #1025 phase 1`). Final
  verification on the squashed branch: mvn 382/0/1skip, E2E 20/20. Comment-only vs the M1G code; no behaviour
  change. The pre-squash `feature/1025-remote-lr-p1-m1g-rebased` (`4b40a42`) and `feature/1025-remote-lr-p1-m1g`
  (`57d2e6d`) are kept as references. Push (force) and PR are pending.
- **Phase 1 / M1G complete** (2026-06-15): behaviour-preserving refactor that coheres the remote
  feature into the `…lockableresources.remote` package so the diff to existing core files reads as a
  minimal feature addition. Extracted the client state machine (`RemoteLockSession` + `RemoteLockRouting`
  + `RemoteCredentials`) out of `LockStepExecution`, and the server admission/resolution
  (`RemoteResolver`) out of `LockableResourcesManager`. Core-file additions dropped **+1208 → +665**;
  the unified-queue hook, the `getAvailableResources(Predicate)` seam, the public DSL/resource state and
  global config are kept in core as unavoidable seams. mvn 382/0 (unchanged count), E2E 20/20. No
  behaviour change. See LRR_DESIGN_P1_M1G / LRR_RESULT_P1_M1G. plugin `57d2e6d` (branch
  `feature/1025-remote-lr-p1-m1g`, base `de54e90`).
- **Rebased onto current upstream master for PR** (2026-06-15): master updated to `upstream/master`
  `87c4a7e` (#1050/#1049/#1053); the M1G stack was rebased onto it as
  `feature/1025-remote-lr-p1-m1g-rebased` (M1G `4b40a42`). Only `LockStepExecution.java` conflicted
  (import block + the `implements Serializable` that #1049 had removed — reconciled to `Host` only).
  Re-verified: mvn 382/0, E2E 20/20. The pre-rebase `feature/1025-remote-lr-p1-m1g` (`57d2e6d`) is kept.
  See LRR_RESULT_P1_M1G "Rebase onto upstream master".
- **Phase 1 / M1F complete** (2026-06-14): M1E-review triage by the lens "lean on lock()'s
  existing logic; only add network-bridge-derived judgement." Implemented bridge hardening
  only — L-b (reject non-http(s) remote URLs), L-c (cap POST body at 1 MiB → 413), L-d (map any
  terminal FAILED to 4xx, never 202). M1E-1 (promotion-path ephemeral re-creation, canonical
  `create=true`-derived) is intentionally retained and documented (design §4); M1E-2/M1E-3/L-a/L-e
  retained too. No lock()-semantic change. See LRR_DESIGN_P1_M1F.
- Phase 1 / M1E complete (2026-06-14): M1D review fixes + intentional simplification.
  Unknown/unexposed acquires are rejected up front with a uniform 404 (admission) and the
  server no longer creates ephemeral resources for them (H-1 fix); the exposure
  `ExtensionPoint` is removed in favour of a single `exposeLabel` filter, now a
  whitespace-separated set of labels (OR exposure, backward compatible). "exposed but busy"
  still QUEUEs. 378 unit tests; E2E 20/20 PASS (S17 added). See LRR_RESULT_P1_M1E.
- Phase 1 / M1D complete (2026-06-13): "true bridging" — the server delegates
  to lock()'s canonical resolution + shares env-var generation, so per-feature
  residue (property env vars, ephemeral, resourceSelectStrategy) is eliminated at
  once. 375 unit tests; E2E 19/19 PASS (S16 added). See LRR_RESULT_P1_M1D.
  (Note: M1D's `RemoteResourceExposurePolicy` ExtensionPoint was removed in M1E.)
- Phase 1 / M1C complete (2026-06-12): resolved the M1B-completion review findings
  (C-1/C-2/M-2/M-3; M-1 deferred) plus follow-up F-1 (label unspecified quantity =
  all). 375 unit tests; E2E 18/18 PASS (S14/S15). See LRR_RESULT_P1_M1C.
- Phase 1 / M1B complete, including follow-ups F-1–F-3 (2026-06-12): all 8 steps
  + 3 follow-up items, 360 unit tests, 16/16 E2E.
- Phase 1 / M1 plugin branches (historical; `feature/1025-remote-lr-p1-m1` became PR #1055):
  - `feature/1025-remote-lr-p1-m1` — **PR branch** (HEAD `4f3577f`): the whole feature as a single squashed
    commit on current upstream master (`87c4a7e`), comments cleaned for review. mvn 382/0, E2E 20/20.
  - `feature/1025-remote-lr-p1-m1g-rebased` — pre-squash reference (HEAD `4b40a42`): M1G stack rebased onto
    `87c4a7e`, before squashing/comment cleanup.
  - `feature/1025-remote-lr-p1-m1g` — M1G work (HEAD `57d2e6d`); behaviour-preserving package refactor,
    branched from the squashed `feature/1025-remote-lr-p1` (`de54e90`). Kept as the pre-rebase reference.
  - `feature/1025-remote-lr-p1` — single-commit squash of the M1A–M1F series onto (old) master.
  - `feature/1025-remote-lockable-resources-p1-m1f` — M1F work; branched from m1e.
  - `feature/1025-remote-lockable-resources-p1-m1e` — M1E work (HEAD `5d956de`); branched from m1d.
  - `feature/1025-remote-lockable-resources-p1-m1d` — M1D work (HEAD `819daa0`); branched from m1c.
  - `feature/1025-remote-lockable-resources-p1-m1c` — M1C work (HEAD `5296b50`); branched from m1b.
  - `feature/1025-remote-lockable-resources-p1-m1b` — M1B work (HEAD `02fcfae`)
  - `feature/1025-remote-lockable-resources-p1-m1a` — M1A only (HEAD `c782c28`); m1b is branched from here.
