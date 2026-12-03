# #689 result (updateLock over remote: `POST /lease/{lockId}/update`)

> Design: `LRR_DESIGN_I689.md`
> Branch: `feature/689-remote-update-lock` (commit `e74b033b`, one commit on `upstream/master` `f79dbf95`, pushed
> to origin)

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

Both without `--debug` (reports reproducible from the committed plugin and notes).

| Check | Result | Report |
|---|---|---|
| `run-mvn-verify.sh` (`mvn clean install` as CI runs it, in place) | **BUILD SUCCESS**. 711 tests, 0 failures, 0 errors, 1 skipped (the known `LockStepInversePrecedenceTest`). 35 min | `dev/reports/20261203073804-mvn-verify.md` |
| `run-e2e.sh` (all) | **33/33 PASS** (function 21 / data 4 / time 6 / scale 2). The new S23 passed all 23 checkpoints | `dev/reports/20261203071123-e2e-test.md` |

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
  Pushed to origin
- notes: the S23 scenario (`73b59d7`), the report rotation with the README and the E2E series table (`2932224`),
  and this cycle's documents (DESIGN / RESULT in Japanese and English, E2E specification S19–S23, README)

## Open items / next

- **Open the PR** (against `upstream/master`). #689 already has a comment saying updateLock is being added to the
  remote API and a PR will follow
- Open design question: updating a resource the lock does not hold (design §6)
- If #1114's `updateLock` grows to steal / reserve, add the fields to the same endpoint
