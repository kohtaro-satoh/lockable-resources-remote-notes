# #689 result (updateLock over remote: `POST /lease/{lockId}/update`)

> Design: [LRR_DESIGN_I689.md](LRR_DESIGN_I689.md)
> Branch: `feature/689-remote-update-lock` (commit `e74b033b`, one commit on `upstream/master` `f79dbf95`, pushed
> to origin)
> PR: [jenkinsci/lockable-resources-plugin#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154)

## Summary

A resource held through `lock(serverId:)` can now be changed on the server by an `updateLock` with the same
`serverId`. The typical use is catching an exception inside the `lock()` closure and disabling a resource that may
be broken before it is released. The resource stays disabled after the release and goes to no build until a
maintainer enables it.

The server takes the options of `updateLock` as they are on `POST /lease/{lockId}/update` and carries them out with
the same code as the local step (`UpdateLockStepExecution.apply()`): transparent equivalence. Only a resource the
lock holds can be updated, so a remote request never creates a resource on the server.

## Diff (plugin, commit `e74b033b`)

| Kind | File | Lines |
|---|---|---|
| new | `RemoteUpdateLockStepExecution.java` | +175 |
| existing | `UpdateLockStepExecution.java` | +26 / -5 |
| existing | `UpdateLockStep.java` | +22 |
| existing | `actions/RemoteApiV1Action.java` | +163 / -2 |
| existing | `remote/RemoteLockManager.java` | +67 |
| existing | `remote/RemoteLockRouting.java` | +32 |
| existing | `remote/RemoteApiClient.java` | +24 |
| existing | `LockableResourcesManager.java` | 0 (unchanged) |
| resources | `Messages.properties` (4 errors), `UpdateLockStep/config.jelly` / `config.properties` (Server ID field), `help-serverId.html` (new), `help-disabledCause.html` (addition) | +32 |
| docs | `README.md` ("Updating a resource you hold on a server"), `src/doc/examples/remote-api-curl.md` (example and reference) | +112 |
| tests | `UpdateLockStepRemoteTest` (new, 13), `RemoteApiV1ActionTest` (+8), `RemoteLockManagerTest` (+12), `RemoteServerFixture` (records updates, scripted responses, a chosen lockId) | +1029 / -16 |

18 files / +1682, -23 in all. 33 test methods added.

## Verification

All without `--debug` (reports reproducible from the committed plugin and notes). Load and coverage
ran on notes `d5eb8e1`, the UI capture on `1eeecdb`, which adds its #689 shots, and the Windows unit
tests on `ed5a426`.

| Check | Result | Report |
|---|---|---|
| `run-mvn-verify.sh` (`mvn clean install` as CI runs it, in place) | **BUILD SUCCESS**. 711 tests, 0 failures, 0 errors, 1 skipped (the known `LockStepInversePrecedenceTest`). 35 min | `dev/reports/20261203073804-mvn-verify.md` |
| `run-e2e.sh` (all) | **33/33 PASS** (function 21 / data 4 / time 6 / scale 2). The new S23 passed all 23 checkpoints | `dev/reports/20261203071123-e2e-test.md` |
| `run-load.sh --preset stress` (4×50 = 200 jobs) | 179 SUCCESS / 21 FAILURE, every failure a clean `LOCK_WAIT_TIMEOUT` (fail-closed). **Overlaps 0, HUNG 0** | `dev/reports/20261203095829-load-test-stress.md` |
| `run-load.sh --preset timeout-race` | 99 SUCCESS / 101 FAILURE, all `LOCK_WAIT_TIMEOUT` (the preset exists to make deadlines expire in bulk). **Overlaps 0, HUNG 0** | `dev/reports/20261203101041-load-test-timeout-race.md` |
| Coverage (unit, E2E, load, and their union) | Remote-related code, line / branch: unit 91.6% / 79.2%, E2E 81.3% / 60.1%, load 47.2% / 27.7%, **union 93.9% / 82.7%**. No remote class left unentered | `dev/reports/20261203113826-coverage-union.md` and the per-layer reports |
| UI capture (upstream `f79dbf95` against `e74b033b`, 9 pairs) | The 7 existing screens **unchanged** (5 pairs byte-identical, 2 differing by font rendering only). #689's 2 screens photographed: the Server ID field on `updateLock`, and a resource disabled from the client as the server shows it | `dev/reports/20261203151206-ui-capture.md` |
| Unit tests in the Windows container (`run-test.ps1 -Test '*Test'`, Windows Server 2022, JDK 21, `-Penable-jacoco -DforkCount=1C`) | **PASS**. 711 tests, 0 failures, 0 errors, 1 skipped (the same `LockStepInversePrecedenceTest` as verify). Includes the 13 new `UpdateLockStepRemoteTest` tests. `testReserveOverRestart`, which failed only on windows-21 in #1077's CI, passed too. 20 min | `dev/reports/20261203154212-windows-unittest.md` |

- The stress failure count moves between runs (10 in August on `111a767`, 12 in this round's
  instrumented run), because each job picks the server it borrows from at random. Correctness is judged
  from overlaps in the servers' own audit trail and from HUNG, not from the failure count
- The load suite drives lock and release and never calls `updateLock`. What it shows here is that #689
  leaves the existing paths intact
- #689's classes in the union (lines): `RemoteUpdateLockStepExecution` 71/72, `RemoteApiV1Action` 49/51,
  `RemoteLockManager` 109/111, `UpdateLockStepExecution` 79/83
- The coverage unit layer (`mvn -P enable-jacoco clean verify`) also passed 711 with 0 failures, and the
  instrumented E2E passed 33/33. As in August, the E2E and load reports of the instrumented runs are
  not kept, because the agent distorts the timings
- The UI capture gained two shots for #689 (notes `1eeecdb`). The snippet generator's `updateLock` has
  the Server ID field, and the generated script carries `serverId: 'hw-lab'`. After a client pipeline
  disables `hw-rig-02`, which it holds, the server's resource table shows it DISABLED with the reason
  `[remote: jenkins-a] rig did not power on`
- The same pipeline on the upstream base drops `serverId` with an "Unknown parameter" warning and runs
  `updateLock` on the client itself (FAILURE here, as the client has no resource of that name). With a
  local resource of the same name, it would have disabled that one, with only the warning

- The Maven log shows that spotless (129 files clean), spotbugs (`BugInstance size is 0`), javadoc, enforcer and
  surefire actually ran. checkstyle and pmd are not bound in the POM and do not run (the "ok" in the report's gate
  table means "did not fail", not "ran")
- `e74b033b`, which only changed the commit message, has the same tree as `128688ee`, used along the way. verify
  (711) and S23 (23/23) had passed on `128688ee` too

### What a mutation showed

To check that the tests asserting "a disabled resource goes to no waiting build" really look at disabled, the
`LockableResourcesManager` was changed temporarily.

- Removing the exclusion at selection (`isDisabled()` in `areAllAvailable`, and the one in the freestyle selection)
  does not fail the tests, because acquisition (`lock()` → `getCauses`, where `getLockCauseDetail` includes
  disabled) refuses it. On the pipeline path, disabled is guarded twice: at selection and at acquisition
- Making `LockableResource.isDisabled()` always false does fail them. The tests detect disabled

### Conflict check against upstream (2026-12-03)

The branch was merged with each of the following with `git merge-tree`. None conflicts.

| Against | Result |
|---|---|
| #1136 (moves the LockStep queue to a separate store, open) | no conflict. #1136 only changes where `queuedContexts` lives, and this branch does not touch the queue. `setDisabledCause` / `refreshQueue()` / `save()` / `removeResources`, which a server-side update goes through, are unchanged in #1136 |
| `upstream/master` `dadd7556` (#1148, reordering resources) | no conflict |
| #1151 and #1153 (open PRs overlapping in `Messages.properties` / `README.md`) | no conflict |

## Commits

- plugin: `feature/689-remote-update-lock` `e74b033b` "Let updateLock change a resource held on a remote server".
  Pushed to origin. When PR #1154 left draft, it was rebased onto `upstream/master` `dadd7556` (#1148) as
  `c1a7ac97`. The patch is the same (`git patch-id` matches), so the verification above stands for it
- notes: the S23 scenario (`73b59d7`), the report rotation with the README and the E2E series table (`2932224`),
  this cycle's documents (DESIGN / RESULT in Japanese and English, E2E specification S19–S23, README;
  `d5eb8e1`), the #689 shots in the UI capture (`1eeecdb`), the rotation of the load, coverage and UI
  capture reports, and that of the Windows container unit test report (`c03f518`)

## Open items / next

- **PR**: [#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154), against `upstream/master`
  (opened as a draft on 2026-12-03 and marked ready for review the same day; #689 has a comment pointing to it)
- Open design question: updating a resource the lock does not hold (design §6)
- If #1114's `updateLock` grows to steal / reserve, add the fields to the same endpoint
