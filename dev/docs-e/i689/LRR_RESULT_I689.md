# #689 result (updateLock over remote: `POST /lease/{lockId}/update`)

> Design: [LRR_DESIGN_I689.md](LRR_DESIGN_I689.md)
> Branch: `feature/689-remote-update-lock` (two commits on `upstream/master` `2cbd0df6`: `5858e9f3` and `a54b7b35`,
> Martin's rebase onto #1149 of `e74b033b` and of `5359533b`, the permissions; the same patches)
> PR: [jenkinsci/lockable-resources-plugin#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154)

## Summary

A resource held through `lock(serverId:)` can now be changed on the server by an `updateLock` with the same
`serverId`. The typical use is catching an exception inside the `lock()` closure and disabling a resource that may
be broken before it is released. The resource stays disabled after the release and goes to no build until a
maintainer enables it.

The server takes the options of `updateLock` as they are on `POST /lease/{lockId}/update` and carries them out with
the same code as the local step (`UpdateLockStepExecution.apply()`): transparent equivalence. Only a resource the
lock holds can be updated, so a remote request never creates a resource on the server.

Besides `RemoteUse`, the server requires, option by option, the permission the resources page needs for the same
change: the new Disable (implied by Configure) for disable / enable, Configure for the labels, creating and
deleting, Reserve for the note. It came with review, in a second commit ("Permissions added" below).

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

Verification of `e74b033b`. All without `--debug` (reports reproducible from the committed plugin and notes).
The mvn verify and E2E reports were replaced by those of the latest `a54b7b35`, so the two in this table are in git history. Load and coverage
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

## Permissions added (commit `5359533b`, 2026-12-07)

### How it came about

- 2026-12-03, vidhumahajan's review: "a user with only RemoteUse can change the labels, the note and the disabled
  state of a resource their lock holds, while disabling from the resources page needs Configure". Martin suggested
  "Remote && configure"
- 2026-12-04, the approach was commented on the PR: a remote request needs, besides `RemoteUse`, the permission
  that the resources page needs for the same change, option by option. A new Disable permission for disable /
  enable, implied by Configure (design §2.1). vidhumahajan agreed, and suggested a test that a user with only
  Disable sees Disable / Enable but not Edit or Delete
- 2026-12-05, Martin merged #1155, rebased this PR with GitHub's Update branch (`0794b028`, `git patch-id` equal to
  `e74b033b`'s) and approved it. No answer in words on whether to include the permission
- 2026-12-07, the permission was added as a second commit on top of `0794b028`, pushed, and another review was
  requested. CI all green. vidhumahajan commented in agreement with the suggested test and the permission table
- 2026-12-11, Martin rebased this PR after merging #1150 and again after #1149 (`5858e9f3`, `a54b7b35`; both
  with `git patch-id` equal to before). CI all green on `a54b7b35`. mvn verify and E2E were re-run on `a54b7b35`

### Changes (`0794b028` → `5359533b`)

| Kind | File | Lines |
|---|---|---|
| existing | `actions/LockableResourcesRootAction.java` (new `DISABLE`; `doDisable` / `doEnable` check it) | +14 / -2 |
| existing | `actions/RemoteApiV1Action.java` (`missingPermissions` in `doUpdate`, 403 `MISSING_PERMISSION`) | +57 / -4 |
| existing | `remote/RemoteLockManager.java` (the Javadoc's rationale only) | +2 / -2 |
| resources | `Messages.properties` (Disable's description), `table.jelly` (Disable / Enable buttons on `it.DISABLE`), `help-serverId.html` (the permissions needed) | +9 / -1 |
| docs | `README.md` (Disable in the permission table, "edit its note" for Reserve, RemoteUse points to the updateLock section, a permission bullet there), `remote-api-curl.md` (permissions needed, 403 in the error table) | +20 / -10 |
| tests | `RemoteApiV1ActionTest` (+1), `UpdateLockStepRemoteTest` (+1), `LockableResourcesRootActionDisableTest` (+1) | +171 |

11 files / +273 -19 in total. 3 test methods added (36 in the whole PR).

- `RemoteApiV1ActionTest.updateNeedsWhatTheResourcesPageNeedsForTheSameChange`: four users, RemoteUse only /
  + Disable / + Configure / + Reserve, and which options each gets through. A request with only the resource name
  needs nothing; an unknown lockId gets 403 as well (the check comes before the lock is looked at); Configure
  implies Disable but not Reserve
- `UpdateLockStepRemoteTest.theServerChecksThePermissionOfTheClientsUser`: a real round trip with API token
  authentication. Without Disable the step fails with `MISSING_PERMISSION` and the resource stays enabled; with it
  the update goes through
- `LockableResourcesRootActionDisableTest.theDisablePermissionIsEnoughToDisableAndEnable`: a user with only
  Disable sees and can use Disable / Enable, does not see Edit or Delete, and a delete POST gets 403. In the same
  resource's row, a Configure user sees Edit and Delete (vidhumahajan's suggestion)

### Verification

Re-run on `a54b7b35` (on `upstream/master` `2cbd0df6`), after Martin's rebase.

| Check | Result | Report |
|---|---|---|
| `run-mvn-verify.sh` | **BUILD SUCCESS**. 734 tests, 0 failures, 0 errors, 1 skipped (the known `LockStepInversePrecedenceTest`). 734 is the 721 before the rebase, plus 5 from #1155, 2 from #1150, 3 from #1149 and 3 from this commit. Spotless (132 files clean), spotbugs (`BugInstance size is 0`). 37 min | `dev/reports/20261211162038-mvn-verify.md` |
| `run-e2e.sh` (all) | **33/33 PASS** (function 21 / data 4 / time 6 / scale 2). S23 passed all 23 checkpoints | `dev/reports/20261211165809-e2e-test.md` |

- `5359533b`, before the rebase (on `8197ca96`), gave the same results: verify 729 tests, 0 failures, 1 skipped;
  E2E 33/33 PASS. Its reports (`20261207120521-mvn-verify.md`, `20261207124141-e2e-test.md`) are in git history

- The E2E servers grant every permission to a logged-in user (`FullControlOnceLoggedInAuthorizationStrategy`), so
  the client's user has Disable. The refusal of a missing permission is covered by the unit tests above
- Load, coverage, UI capture and the Windows unit tests stay at `e74b033b` (not re-run). This commit changes only
  the update request and the page's Disable / Enable, not the lock and release path the load runs stress

### Conflict check (2026-12-11, `git merge-tree` on `a54b7b35`; the same on `5359533b` on 2026-12-07)

- #1142 (resource detail page, moves the buttons into `_resourceActions.jelly`) conflicts in one line of
  `table.jelly`. Whichever lands second sets the Disable / Enable condition in `_resourceActions.jelly` to
  `it.DISABLE` (vidhumahajan: if #1154 goes in first, #1142 adds it). #1142's tests check that a Configure user sees
  disable, which still holds since Configure implies Disable
- No conflict with #1136, #1151 or #1153. `upstream/master` (`2cbd0df6`, up to #1149) is an ancestor of `a54b7b35`

## Commits

- plugin: `feature/689-remote-update-lock` `e74b033b` "Let updateLock change a resource held on a remote server".
  Pushed to origin. When PR #1154 left draft, it was rebased onto `upstream/master` `dadd7556` (#1148) as
  `c1a7ac97`. The patch is the same (`git patch-id` matches), so the verification above stands for it. On
  2026-12-05 Martin rebased it onto #1155 as `0794b028` (`git patch-id` matches again). On 2026-12-07 the
  permissions were added as `5359533b` "Check the page's permission for each remote updateLock change". On
  2026-12-11 Martin rebased the branch twice, onto #1150 and then #1149; it is now `5858e9f3` and `a54b7b35`
  (`git patch-id` matches for both)
- notes: the S23 scenario (`73b59d7`), the report rotation with the README and the E2E series table (`2932224`),
  this cycle's documents (DESIGN / RESULT in Japanese and English, E2E specification S19–S23, README;
  `d5eb8e1`), the #689 shots in the UI capture (`1eeecdb`), the rotation of the load, coverage and UI
  capture reports, and that of the Windows container unit test report (`c03f518`). For the permissions: design
  §2.1 replaced (`03bfb4b`), the mvn verify and E2E reports of `5359533b` (`58a6e32`), this section (`12aa90c`), and the re-run on `a54b7b35`. Along with
  them, the guard and the pre-commit hook that keep reports of uncommitted code out of the record (`c4693eb`,
  `6f76174`)

## Open items / next

- **PR**: [#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154), against `upstream/master`
  (opened as a draft on 2026-12-03 and marked ready for review the same day; #689 has a comment pointing to it).
  Martin approved the first commit on 2026-12-05. The second, with the permissions, was pushed on 2026-12-07 with
  a request for another review; vidhumahajan agreed. Martin rebased it on 2026-12-11 (the approval stands).
  Waiting for Martin's re-review
- Whichever of #1142 and this PR lands second sets the Disable / Enable condition in `_resourceActions.jelly` to
  `it.DISABLE`
- Load, coverage, UI capture and the Windows unit tests stay at `e74b033b`
- Open design question: updating a resource the lock does not hold (design §6)
- If #1114's `updateLock` grows to steal / reserve, add the fields to the same endpoint
