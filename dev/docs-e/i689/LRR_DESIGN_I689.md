# #689 design (updateLock over remote: `POST /lease/{lockId}/update`)

> Origin: [jenkinsci/lockable-resources-plugin#689](https://github.com/jenkinsci/lockable-resources-plugin/issues/689)
> (take a resource offline / reserve / steal it from a pipeline) and [#1114](https://github.com/jenkinsci/lockable-resources-plugin/pull/1114)
> (`updateLock(disabledCause:)`, merged 2026-11-12)
> Branch: `feature/689-remote-update-lock` (commit `e74b033b`, one commit on `upstream/master` `f79dbf95`)
> Result: [LRR_RESULT_I689.md](LRR_RESULT_I689.md)
> PR: [jenkinsci/lockable-resources-plugin#1154](https://github.com/jenkinsci/lockable-resources-plugin/pull/1154)
> Standing: a feature added after #1025 (remote lock) Phase 1 was completed. It is not one of #1025's milestones.

## 1. Purpose

### 1.1 The use case

When the closure of a `lock()` catches an exception, take that resource out of circulation. A board whose tests
crashed may be broken, so it should not go to the next build before a maintainer has looked at it. Until now this
was done by calling `steal()` directly and having the maintainer *Unreserve* it in the UI.

### 1.2 Locally, #1114 is enough

`updateLock(disabledCause:)` from #1114 does this without a gap.

- Disabling a resource while it is held leaves it with the build (as `setDisabledCause` specifies)
- After the release the resource is free but disabled. It goes to no waiting build, including the ones that were
  already queued when it was disabled. A disabled resource is turned away in two places: at selection
  (`areAllAvailable`) and at acquisition (`lock()` → `getCauses`)
- It is enabled again with the *Enable* button in the UI, or with `updateLock(disabledCause: null)`

So no steal step is added; the work builds on disable (decided 2026-12-02).

### 1.3 Over remote it is not

`updateLock` reaches local resources only. A resource held through a remote `lock(serverId:)` lives on the
server, so the client's `updateLock` cannot reach it. In delegated mode (Forced server ID) a pipeline cannot even
reach the local resources.

## 2. Approach: transparent equivalence

The remote `updateLock` takes **the same options with the same meaning** as the local `updateLock`, and the server
carries them out with **the same code as the local step**. Every option goes through, enabling
(`disabledCause: null`) included.

### 2.1 Permissions: what the resources page needs for the same change

The plugin checks its permissions only on the resources page and its HTTP endpoints (the remote API among them);
no step checks them. The local `updateLock` has no permission check at run time either.

A remote request comes over HTTP, as the user on the server that the client authenticates as with its API token.
It has a user, as a click on the page does, so the server can apply the page's rules. Besides `RemoteUse` and the
lockId (proof of ownership), each option needs **the permission that the resources page needs for the same
change**:

| Option | Permission |
|---|---|
| `disabledCause` | Disable (new) |
| `setLabels` / `addLabels` / `removeLabels` / `createResource` / `deleteResource` | Configure |
| `setNote` | Reserve |

- Acquire and release only take and return the request's own lock, and need no permission, as a local `lock()`
  does not. They stay at `RemoteUse` alone
- `updateLock` changes the resource itself, and the change outlives the lock, so it is treated apart from them
- **Disable is new.** Taking a resource out of service and putting it back is an operation closer to Reserve /
  Steal / Unlock than to creating or relabelling one (Configure). Using Configure for it would mean giving
  Configure to client tokens, and with it the resources page's HTTP endpoints, which create, edit and delete any
  resource, the unexposed ones included
- Configure implies Disable, so whoever could disable a resource before still can. The page's Disable / Enable
  check it too
- A missing permission is refused with 403 `MISSING_PERMISSION` before the lock is looked at, so a request without
  it learns nothing about the lock
- The meaning of the options and the code that carries them out do not change (transparent equivalence, #1025),
  and neither does the step's DSL
- Permissions belong to users on the server. To vary them per client, give each client its own user

History: the first version (`e74b033b`) had `RemoteUse` alone, on the grounds that "the local `updateLock` trusts
whoever writes the pipeline, and narrowing it for remote only would be inconsistent" (decided 2026-12-02). In
review, vidhumahajan pointed out that `RemoteUse` alone could disable a resource, which needs Configure on the
page, and Martin suggested "Remote && configure". That led to the above (decided 2026-12-04, commented on the PR).
It still narrows nothing for remote only: no new category is introduced, the page's rules are applied as they are.

### 2.2 Excluded: only what touches "never create a resource on the server"

Remote has the rule that a remote request never creates a resource on the server (no ephemeral resources, M1E).
Of what `updateLock` can do, only what touches that rule is excluded.

The implementation limits the update to **the resources that the lock holds**. That makes creation structurally
impossible.

- `createResource`: a resource the lock holds exists, so it does nothing, as it does locally for an existing one
- The name of a resource the lock does not hold: refused (nothing is created and no other resource is touched)
- `deleteResource`: refused for the same reason as locally, where a locked resource cannot be deleted. It is not a
  remote-specific rule

## 3. Server: `POST /lockable-resources/remote/v1/lease/{lockId}/update`

### 3.1 Why this shape

- **Under the lease.** Ownership is proven by the lockId, as for release (`/lease/{lockId}/release`).
- **Added to v1.** Nothing about the existing endpoints changes; it is an addition only, so there is no reason to
  bump the version. An older server does not know the path and answers a bare 404 without an `errorCode`, which is
  how a client tells it apart.
- **An endpoint for updateLock.** If #1114's `updateLock` grows to steal or reserve, adding the fields puts them
  on the same endpoint.

### 3.2 Request

The body is the options of the `updateLock` step, with the same names and the same meaning.

| Field | Type | Required | Meaning |
|---|---|---|---|
| `resource` | string | yes | name of a resource that the lock holds |
| `disabledCause` | string / `null` | | disables with this cause; `null` or blank enables |
| `setNote` | string | | replaces the note |
| `setLabels` | string | | replaces the labels (space separated); not together with `addLabels` / `removeLabels` |
| `addLabels` | string | | adds labels |
| `removeLabels` | string | | removes labels |
| `createResource` | boolean | | as for the step; does nothing for a resource the lock holds |
| `deleteResource` | boolean | | as for the step; refused, since the resource is locked |

- **Absent means "not given".** Only `disabledCause` tells `null` from absent: `null` enables, absent leaves it as
  it is - the same difference as between `disabledCause: null` and not writing `disabledCause` in the step.
- **Types are checked strictly.** A `createResource` that is not a boolean, or a text that is not a string, is
  refused rather than read as some other value (the lesson of A7 in #1077: do not turn a value that cannot be
  interpreted into a default).
- **An unknown field is refused, not ignored.** A typo that is silently dropped hides the fact that the intended
  change did not happen.

### 3.3 Processing

1. Check, in this order: the `RemoteUse` permission, that the remote API is enabled, the body (1 MiB cap, JSON),
   the field names, `resource`
2. Build an `UpdateLockStep` from the body through its setters. The setters carry the meaning as they do for the
   step (blank is "not given", a blank `disabledCause` is "enable")
3. `UpdateLockStep.validate()` checks how the options combine, by the step's own rules
4. The permissions of the options (§2.1) are checked; a missing one is 403 `MISSING_PERMISSION`. This comes before
   the lock is looked at
5. `RemoteLockManager.updateHeldResource(lockId, step)` runs under `syncResources`
   - The lock is ACQUIRED or STALE (as for release: STALE only means the state is unknown, and a request carrying
     the owner's lockId is accepted)
   - The lock holds the resource (both the name in the record and `remoteLockedBy` on the resource)
   - `disabledCause` is prefixed with `[remote: <clientId>] ` (`[remote] ` without a clientId), so that the
     server's page shows which client disabled the resource
   - It calls `UpdateLockStepExecution.apply(step, lrm, null)`. The local step's `start()` goes through the same
     `apply()`

The check and the change happen under the same monitor as release, so a release cannot slip in between.

### 3.4 Response

`204 No Content` on success.

| HTTP | errorCode | Meaning |
|---|---|---|
| 400 | `INVALID_JSON` | the body is not JSON |
| 400 | `UNSUPPORTED_FIELD` | a field `updateLock` does not have (the message names it) |
| 400 | `MISSING_RESOURCE` | `resource` is missing or blank |
| 400 | `INVALID_FIELD_VALUE` | a value of the wrong type |
| 400 | `INVALID_REQUEST` | options that do not go together by the step's rules (refused by `validate()`) |
| 403 | `REMOTE_API_DISABLED` | the remote API is not enabled |
| 403 | `MISSING_PERMISSION` | an option's permission is missing (the message names it, as `Lockable Resources/Disable (disabledCause)`); nothing is changed |
| 404 | `RESOURCE_NOT_HELD` | the lock is active but does not hold the resource |
| 409 | `UPDATE_REJECTED` | the step would fail for the same reason (`deleteResource` on a locked resource, for one) |
| 410 | `LOCK_NOT_FOUND` | the lock is unknown, still queued, or over |
| 413 | `PAYLOAD_TOO_LARGE` | the body is over 1 MiB |

## 4. Client: `updateLock(serverId:)`

### 4.1 Routed by `serverId` or Forced server ID only

`UpdateLockStep` gains `serverId`. The routing is the same as for `lock()` (`RemoteLockRouting`).

- With `serverId`, the update goes to that server
- With a Forced server ID (delegated mode), it goes to that server with or without `serverId`. In delegated mode a
  pipeline cannot reach local resources, so `updateLock` follows `lock()`. When `serverId` and the Forced server ID
  differ, the Forced server ID wins with an INFO log (as for `lock()`)
- With neither, it stays local, as before

**`serverId` is not inferred from the enclosing `lock()`** (decided 2026-12-02). Remote carries no deciding
logic of its own: it is transparent. Inferring it would hide from the writer where the update goes when the same
resource name is held on two servers.

### 4.2 Which lock it is sent with

Sending needs a lockId. The step looks up, in `RemoteClientRegistry`, the locks that the same build has ACQUIRED on
the same server.

- Locks whose resource names are known and match come first; locks whose names are not known (a resumed build, an
  older server) come after
- On a 404 `RESOURCE_NOT_HELD` from the server it tries the next candidate. When the names are not known, the
  server is the one that says which lock holds the resource
- With no candidate it fails without sending ("this build does not hold [r] on server X"). With `createResource`
  it adds that a remote updateLock never creates a resource

### 4.3 Before and how it sends

- Before sending, `step.validate()` checks the step's rules (the server checks them again)
- Only the options that were given are sent. `disabledCause: null` goes as JSON `null`, which keeps its meaning of
  "enable"
- It is an HTTP call, so it runs as a `SynchronousNonBlockingStepExecution` (on a pool thread)

### 4.4 Failures fail the step (fail-closed)

As with the remote `lock()`, a change that was not made never looks as if it was.

| Response | Step error |
|---|---|
| 404 without `errorCode` | the server does not have this feature (older plugin); asks to update the plugin there |
| 410 | the lock on the server is no longer active; the resource was not updated |
| 404 `RESOURCE_NOT_HELD` (every candidate) | this build does not hold that resource on that server |
| anything else | the server's message as it is |

On success the console shows `Resource [r] disabled on server [s]: <cause>` / `enabled on server [s].` /
`updated on server [s].`

## 5. Keep the changes to existing code minimal

In an upstream review, the diff of an existing file is read as regression risk. No logic is moved and no existing
API is split "just in case" (decided 2026-12-02).

| Existing file | Diff | What |
|---|---|---|
| `UpdateLockStepExecution.java` | +26 / -5 | adds `public static apply()` (`@Restricted(NoExternalUse)`) and replaces the delete / update dispatch in `start()` with it; the `handle*` methods stay private and unchanged |
| `UpdateLockStep.java` | +22 / 0 | `serverId`, and the routing to remote in `start()` |
| `remote/RemoteLockRouting.java` | +32 / 0 | `isRemoteRequest` / `effectiveServerId` taking a `String` `serverId` |
| `remote/RemoteLockManager.java` | +67 / 0 | `updateHeldResource` and `UpdateResult` |
| `remote/RemoteApiClient.java` | +24 / 0 | `updateLease` |
| `actions/RemoteApiV1Action.java` | +163 / -2 | `doUpdate` and reading the fields |
| `LockableResourcesManager.java` | 0 | unchanged |

- The existing `UpdateLockStep` is reused as the carrier of the update on the server. No new POJO
- `apply()` calls the private `handle*` of `new UpdateLockStepExecution(step, null)` from inside the same class.
  `handle*` uses the step and nothing of the pipeline context, so no context is needed
- A split of `LockableResourcesManager.setDisabledCause` made along the way was withdrawn. `refreshQueue()` →
  `scheduleQueueMaintenance()` only schedules `Queue.scheduleMaintenance()` asynchronously, so calling it under
  `syncResources` is fine, and the existing local path has the same shape

## 6. Not included

- **Updating a resource the lock does not hold** (one held by another build, or an exposed resource nobody holds).
  The local `updateLock` can reach resources it does not hold, so this departs from equivalence, but proving
  ownership by lockId cannot express it. Open
- **steal / reserve** (what #689 asked for). If #1114's `updateLock` gains them, they go on the same endpoint by
  adding the fields, as in 3.1
- **Inferring `serverId`** (4.1)
- **A new API version** (3.1)

## 7. Test approach

- **Unit (the layer that goes into the PR)**
  - `RemoteLockManagerTest`: a holder disables / enables, a STALE lock can still update, no waiting build gets it,
    nothing is created, deletion is refused, a resource the lock does not hold is refused, only the named one of
    several held resources changes
  - `RemoteApiV1ActionTest`: the contract (status and errorCode pairs), `null` vs absent `disabledCause`, the other
    options act as for the step, unknown fields are refused
  - `UpdateLockStepRemoteTest`: the client step. What is sent, the step's rules checked first, how candidate locks
    are found, an older server / a lock that is over / a refusal, Forced server ID, two servers, and loopback (the
    same Jenkins as the server: a remote update has the effect of the same local one, and no waiting build gets the
    resource)
  - Equivalence always probes defaults, unspecified and empty (`disabledCause` `null` / absent / blank)
- **E2E**: S23 `remote-update-lock-multi-server` ([E2E_TEST_SPECIFICATION.md](../E2E_TEST_SPECIFICATION.md#s23-remote-update-lock-multi-server--updatelockserverid-changes-only-what-the-named-server-holds-689)). Three controllers with
  a resource of the same name: an update reaches the `serverId`'s server only

## Change history

| Date | Change |
|---|---|
| 2026-12-03 | First version (records the design as implemented in `e74b033b`) |
| 2026-12-07 | §2.1 replaced: from "no narrowing by permission" to "what the resources page needs for the same change" (a new Disable permission). §3.3 and §3.4 follow. Implemented in `5359533b` |
