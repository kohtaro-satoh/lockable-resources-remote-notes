# Coverage — load-stress

- plugin: `e74b033b`
- source: `/home/ksato/projects/jenkins/rlr/lockable-resources-remote-notes/dev/jenkins-env/../reports/20261203105806-coverage-load-stress/site/jacoco.csv`
- measured by attaching the JaCoCo agent to the four controllers, so this is what the suite
  drives through a running Jenkins — not what the unit tests reach.

## Totals

| Scope | Line | Branch |
|---|---|---|
| remote-related | 47.2% (734/1554) | 27.7% (205/739) |
| whole plugin | 33.9% (2108/6217) | 21.7% (730/3359) |

## Remote classes this suite never entered

Nothing here is necessarily wrong: some of it is only reachable from a unit test by
design. It is the list to read before assuming a suite covers something.

| Class | Lines missed |
|---|---|
| `lockableresources.RemoteUpdateLockStepExecution` | 72 |
| `actions.ResourcesResource` | 45 |
| `remote.Resource` | 20 |
| `remote.RemoteApiException` | 13 |
| `remote.RemoteCatalog` | 13 |
| `remote.ExtraResource` | 12 |
| `remote.UpdateResult` | 4 |
| `actions.InvalidFieldException` | 2 |

## Remote classes with the most unreached lines

| Class | Line | Branch | Lines missed |
|---|---|---|---|
| `remote.RemoteLockSession` | 50.4% | 33.8% | 125 |
| `remote.RemoteApiClient` | 48.8% | 31.7% | 125 |
| `actions.LeaseResource` | 15.3% | 8.1% | 83 |
| `remote.RemoteResolver` | 57.0% | 33.0% | 52 |
| `actions.AcquireRouter` | 51.1% | 23.7% | 44 |
| `remote.RemoteLockManager` | 64.0% | 37.9% | 40 |
| `remote.RemoteCatalogCache` | 17.5% | 0.0% | 33 |
| `remote.RemoteLockRouting` | 39.5% | 23.1% | 23 |
| `actions.RemoteApiV1Action` | 64.7% | 70.8% | 18 |
| `lockableresources.DescriptorImpl` | 5.6% | 0.0% | 17 |
| `lockableresources.RemoteConnection` | 50.0% | 23.3% | 17 |
| `remote.RemoteCredentials` | 50.0% | 50.0% | 14 |
| `remote.Entry` | 48.0% | 21.4% | 13 |
| `remote.RemoteClientRegistry` | 54.5% | 20.0% | 10 |
| `remote.RemoteLockRequest` | 86.4% | 26.9% | 6 |

