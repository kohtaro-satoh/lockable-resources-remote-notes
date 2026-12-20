# Windows container unit tests

Runs the plugin's unit tests (`mvn test`) in a Windows Server 2022 container with JDK 21, which is
close to ci.jenkins.io's `windows-21` leg. The harness was built when a test failed on `windows-21` only
in #1077's CI. That test, `LockStepWithRestartTest#testReserveOverRestart`, turned out to be flaky on
master as well. For #1154 the harness ran the whole suite, most recently on `39db7b27`:
[report](../reports/20261220122156-windows-unittest.md).

## Requirements

- Docker Desktop switched to **Windows containers**, with Hyper-V isolation
- About 12 GB of memory for the container. The restart tests do not survive Hyper-V's 1 GB default

## Usage

From `dev/windows-env/scripts/` in PowerShell:

```powershell
.\build-image.ps1        # once; about 10 minutes, mostly warming the Maven repository
.\run-test.ps1 -Rev e74b033b -Test '*Test' -ExtraMvnArgs '-Penable-jacoco -DforkCount=1C' -Memory 12g
```

| Option | Meaning |
|---|---|
| `-Rev` | Revision of the plugin fork to test. It is cloned inside the container, so the host's working trees play no part |
| `-Test` | Surefire test pattern. The default is `LockStepWithRestartTest` |
| `-Repeat` | Run the pattern n times, to tell a flaky failure from a real one |
| `-ExtraMvnArgs` | Extra Maven arguments. `-Penable-jacoco -DforkCount=1C` is what CI adds |
| `-Memory` / `-Cpus` | Container limits (defaults 8g / 6) |
| `-Keep` | Leave the stopped container in place for `docker logs` and inspection |
| `-AllowUncommitted` | Run although the notes have uncommitted changes outside `dev/reports/`. The report goes to `dev/reports/debug/` and is marked NOT REPRODUCIBLE. This is `--debug` of the bash scripts; `-Debug` is a PowerShell common parameter |

The report is written to `dev/reports/<timestamp>-windows-unittest.md`, with the Maven log, the surefire
reports and the environment next to it. The report records the notes commit it ran from. The script and the
image shape the run and the report, so uncommitted changes in the notes are refused unless
`-AllowUncommitted`. Reports in `dev/reports/` waiting to be committed do not count.

To compare with the code before a change, run the base revision first and the branch second. A failure that
appears only on the branch is the one worth reading.

## Why it is built this way

- **Hyper-V isolation.** Process isolation needs a base image that matches the host's Windows build, and
  none was available. Under Hyper-V, bind mounts go over virtual SMB and are slow, so everything the build
  touches (source, Maven repository, temp) stays inside the container. Results come back with `docker cp`
  from the stopped container. There is no volume, and the container is not started with `--rm`.
- **A real clone, not a copy.** The plugin's `.mvn/extensions.xml` loads the git changelist extension, which
  reads `.git`. The fork is public, so the clone is anonymous HTTPS and no credential enters the image.
- **The Maven repository is baked into the image.** It is warmed at a fixed revision during the build.
  Rebuild the image to refresh it (`.\build-image.ps1 -CleanBuild`).
- **Long paths.** Long paths are enabled and the temp directory is `C:\t`, since the Jenkins test harness
  creates deep temp directories and `MAX_PATH` makes a Windows-only run fail for unrelated reasons.

`build-image.ps1 -?` lists the cleanup options for reclaiming disk space.

The plan the harness was built from, and the #1077 CI investigation it served, are in [PLAN.md](PLAN.md)
and [HANDOFF_TO_WSL.md](HANDOFF_TO_WSL.md) (Japanese, working notes).
