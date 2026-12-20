# Reference material for PR #1154

Supporting material for
[jenkinsci/lockable-resources-plugin#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154),
which lets `updateLock` change a resource held on a remote server
([#689](https://github.com/jenkinsci/lockable-resources-plugin/issues/689)).

Everything here is about **that branch**: what it was designed to do and how it was verified. Background
that predates it is linked rather than repeated:

| For | Go to |
|---|---|
| Why remote locking exists, use cases, architecture study, and the bridge's design (M1 … M1J) | [docs/remote-lr-pull-1055](https://github.com/kohtaro-satoh/lockable-resources-remote-notes/tree/docs/remote-lr-pull-1055) |
| The client-side view of remote locks, resource discovery and the operational switches (M2+M3) | [docs/remote-lr-pull-1077](https://github.com/kohtaro-satoh/lockable-resources-remote-notes/tree/docs/remote-lr-pull-1077) |
| The local `updateLock(disabledCause:)` this builds on | [#1114](https://github.com/jenkinsci/lockable-resources-plugin/pull/1114) |
| The remote locking epic | [#1025](https://github.com/jenkinsci/lockable-resources-plugin/issues/1025) |

---

## Design

- [LRR_DESIGN_I689](dev/docs-e/i689/LRR_DESIGN_I689.md) ([j](dev/docs-j/i689/LRR_DESIGN_I689.md)): the
  design this PR implements. The server runs the step's own code on the options as given; an update is
  limited to the resources the lock holds, so it never creates one; each option needs what the resources page
  needs for the same change, with a new Disable permission for disabling and enabling; it goes where `serverId`
  or the Forced server ID says and is never inferred; the endpoint's fields and errors; and what is not included
- [LRR_RESULT_I689](dev/docs-e/i689/LRR_RESULT_I689.md) ([j](dev/docs-j/i689/LRR_RESULT_I689.md)): the diff
  by file, the verification below, a mutation check on the tests, the permission commit and how review led to
  it, and the conflict check against open PRs

## Verification

The PR has two commits on `upstream/master` `f7d6a18f`: `1cedb53a`, the feature, and `235d0e2b`, the permission
check that review asked for. `1cedb53a` is `e74b033b` rebased (`git patch-id` matches). `235d0e2b` is `5359533b`
with the conflict with #1142 resolved: #1142 moved the Disable / Enable buttons into `_resourceActions.jelly`, so
the permission check moved with them and now covers the resource detail page too (see LRR_RESULT_I689). Martin
rebased the resolved pair onto #1180 with GitHub's Update branch (`git patch-id` matches).

| Suite | Commit | Result |
|---|---|---|
| `mvn verify` | `235d0e2b` | [report](dev/reports/20261219083933-mvn-verify.md): 795 run / 0 failures / 1 skip; spotless, spotbugs and javadoc clean |
| E2E | `235d0e2b` | [report](dev/reports/20261219092139-e2e-test.md): 33/33 (21 function / 4 data / 6 time / 2 scale) |
| Unit tests on Windows | `39db7b27` | [report](dev/reports/20261220122156-windows-unittest.md): 796 / 0 / 1 skip in a Windows Server 2022 container with JDK 21 |
| Load `stress` | `e74b033b` | [report](dev/reports/20261203095829-load-test-stress.md): 179 SUCCESS / 21 clean `LOCK_WAIT_TIMEOUT`, overlaps 0, HUNG 0 |
| Load `timeout-race` | `e74b033b` | [report](dev/reports/20261203101041-load-test-timeout-race.md): 99 SUCCESS / 101 clean `LOCK_WAIT_TIMEOUT`, overlaps 0, HUNG 0 |

The permission commit changes only the update request and the resources page's Disable / Enable, not the
lock and release path that the load suite drives, so the load runs were not repeated for it. The Windows run is
on `39db7b27`, the branch rebased onto #1177; its 796 tests are the 795 of `235d0e2b` plus the one #1177 adds. The
E2E servers grant every permission to a logged-in user; a missing permission is covered by the unit tests.

S23 is the E2E scenario for this PR: three controllers have a resource of the same name, and
`updateLock(serverId:)` must change only the one on the named server. The run covers all 33 scenarios,
not only S23, so it also serves as the regression check for remote locking as a whole.

The load suite drives lock and release and never calls `updateLock`. Here it shows that the existing
paths are intact. The two presets ask different questions. `stress` is about contention and throughput;
`timeout-race` puts the deadlines *inside* the window, so the code that runs when an allocate timeout
expires is exercised in bulk. Its failure count is the point of the preset, not a regression. The `stress`
failure count also moves from run to run, because each job picks the server it borrows from at random.

Mutual exclusion is judged from the servers' own audit trail rather than from what the clients believed
they held, and both counts are in the reports.

### Coverage

How much of the remote code each layer actually reaches, measured by attaching the JaCoCo agent to the
controllers, not inferred. On `e74b033b`, before the permission check.

| Layer | Line | Branch |
|---|---|---|
| Unit (`mvn -P enable-jacoco verify`) | 91.6% | 79.2% |
| [E2E](dev/reports/20261203104517-coverage-e2e.md) | 81.3% | 60.1% |
| [Load](dev/reports/20261203105806-coverage-load-stress.md) | 47.2% | 27.7% |
| **[All three](dev/reports/20261203113826-coverage-union.md)** | **93.9%** | **82.7%** |

Every remote class is reached. In the union, the classes #689 adds to or changes reach these lines:
`RemoteUpdateLockStepExecution` 71/72, `RemoteApiV1Action` 49/51, `RemoteLockManager` 109/111,
`UpdateLockStepExecution` 79/83. The unit layer's report is not kept, because its exec file alone is 25 MB.

### UI

- [ui-capture](dev/reports/20261203151206-ui-capture.md): the same states photographed on upstream
  `f79dbf95` and on `e74b033b`. The seven existing remote locking screens are unchanged. Two shots are
  new: the Server ID field that `updateLock` gains in the snippet generator, and a resource that a client
  disabled, as the server's resources page shows it

## Test specifications

- [E2E](dev/docs-e/E2E_TEST_SPECIFICATION.md) ([j](dev/docs-j/E2E_TEST_SPECIFICATION.md)): the 33 scenarios,
  each tagged with the axis it covers. S23 is this PR's
- [Load](dev/docs-e/LOAD_TEST_SPECIFICATION.md) ([j](dev/docs-j/LOAD_TEST_SPECIFICATION.md)): the separate
  suite that drives the remote lock at production scale
- [BOUNDARY_COVERAGE_ANALYSIS](dev/docs-e/BOUNDARY_COVERAGE_ANALYSIS.md)
  ([j](dev/docs-j/BOUNDARY_COVERAGE_ANALYSIS.md)): what the E2E suite covers on the data / time / scale
  axes and what it does not

## Test environment

| Path | Content |
|---|---|
| [dev/jenkins-env/](dev/jenkins-env/) | Four-controller Docker environment: `start.sh`, `run-e2e.sh`, `run-load.sh`, `scenarios/`. See its [README](dev/jenkins-env/README.md) (Japanese) |
| [dev/jenkins-env/capture/](dev/jenkins-env/capture/) | Scripted browser that photographs the UI; both plugin versions go through the same script |
| [dev/jenkins-env/coverage/](dev/jenkins-env/coverage/) | JaCoCo agent wiring, per-layer collection, and the union report. Off by default |
| [dev/windows-env/](dev/windows-env/) | Windows container that runs the unit tests. See its [README](dev/windows-env/README.md) |
| [dev/run-mvn-verify.sh](dev/run-mvn-verify.sh) | CI-equivalent `mvn clean install` with all the static gates |
| [dev/githooks/](dev/githooks/) | The pre-commit hook that keeps reports of uncommitted code out of every commit, and its installer |

Every script that writes a report refuses uncommitted changes in the plugin and in this repository, so a
report always names a commit it can be rebuilt from. `--debug` lifts that and writes to `dev/reports/debug/`,
which is not committed; the pre-commit hook refuses such a report wherever it would end up.

---

Working files (implementation notes, drafts, earlier reports) stay on the development branch.
