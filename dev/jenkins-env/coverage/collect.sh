#!/usr/bin/env bash
#
# collect.sh - turn a coverage run into a report.
#
#   PLUGIN_DIR=../../../lockable-resources-plugin ./start.sh --clean --coverage
#   PLUGIN_DIR=../../../lockable-resources-plugin ./run-e2e.sh
#   ./coverage/collect.sh --label e2e
#
# The agent writes its exec file when the JVM exits, so this stops the controllers first. That is
# not a tidiness step: skip it and the file on disk is whatever the last graceful shutdown left,
# which for a fresh run is nothing at all.
#
# The report names a plugin commit, so it refuses to run unless that commit is both what the
# controllers ran (.deployed-plugin, from start.sh) and what the probes are matched against (a
# clean PLUGIN_DIR at the same commit), and the harness is committed. --debug lifts that: the
# report goes to reports/debug/ and is marked NOT REPRODUCIBLE.
set -euo pipefail

COVERAGE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_DIR="$(cd "$COVERAGE_DIR/.." && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

LABEL="run"
KEEP_RUNNING=false
DEBUG_MODE=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --label) LABEL="$2"; shift 2 ;;
    --keep-running) KEEP_RUNNING=true; shift ;;
    --debug) DEBUG_MODE=true; shift ;;
    -h|--help) sed -n '2,17p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) err "Unknown option: $1"; exit 2 ;;
  esac
done

PLUGIN_DIR="${PLUGIN_DIR:-$SCRIPT_DIR/../../../lockable-resources-plugin}"
PLUGIN_DIR="$(cd "$PLUGIN_DIR" && pwd)"
CLASSES="$PLUGIN_DIR/target/classes"
SOURCES="$PLUGIN_DIR/src/main/java"

PLUGIN_SHA="$(git -C "$PLUGIN_DIR" rev-parse --short HEAD 2>/dev/null || echo unknown)"
PLUGIN_HEAD="$(git -C "$PLUGIN_DIR" rev-parse HEAD 2>/dev/null || echo unknown)"
PLUGIN_DIRTY="$(git -C "$PLUGIN_DIR" status --porcelain 2>/dev/null || true)"
DEPLOYED="$(cat "$SCRIPT_DIR/.deployed-plugin" 2>/dev/null || true)"
DEPLOYED_SHA="$(cut -f1 <<<"$DEPLOYED")"
DEPLOYED_STATE="$(cut -f3 <<<"$DEPLOYED")"
problems=()
if [[ -z "$DEPLOYED" ]]; then
  problems+=("no record of what the controllers run (.deployed-plugin); start them with start.sh")
else
  [[ "$DEPLOYED_STATE" == clean ]] || problems+=("the controllers run a plugin built from uncommitted changes (start.sh --debug)")
  [[ "$PLUGIN_HEAD" == "$DEPLOYED_SHA"* ]] || problems+=("the controllers run $DEPLOYED_SHA, but $PLUGIN_DIR is at $PLUGIN_SHA")
fi
[[ -z "$PLUGIN_DIRTY" ]] || problems+=("$PLUGIN_DIR has uncommitted changes")
if [[ ${#problems[@]} -gt 0 ]] && ! $DEBUG_MODE; then
  err "The report would not describe a committed plugin:"
  printf '  - %s\n' "${problems[@]}" >&2
  err "Fix that and re-run, or pass --debug (report goes to reports/debug/ and is not reproducible)."
  exit 1
fi
require_clean_harness
if [[ -n "$PLUGIN_DIRTY" || "$DEPLOYED_STATE" == dirty ]]; then PLUGIN_SHA="$PLUGIN_SHA + local changes"; fi

REPORTS_ROOT="$SCRIPT_DIR/../reports"
SUMMARY_FLAGS=()
if $DEBUG_MODE; then
  REPORTS_ROOT="$REPORTS_ROOT/debug"
  SUMMARY_FLAGS+=(--not-reproducible)
  log "--debug: uncommitted changes allowed; report goes to reports/debug/ and is NOT reproducible"
fi

if [[ ! -d "$CLASSES" ]]; then
  err "No compiled classes at $CLASSES."
  err "The report matches probes against bytecode, so the plugin must have been built:"
  err "  (cd $PLUGIN_DIR && mvn -DskipTests package)"
  exit 1
fi

MVN="$HOME/.local/apache-maven-3.9.9/bin/mvn"
[[ -x "$MVN" ]] || MVN=mvn

RUN_ID="${COVERAGE_RUN_ID:-$(date '+%Y%m%d%H%M%S')}"
OUT_DIR="$REPORTS_ROOT/$RUN_ID-coverage-$LABEL"
EXEC_DIR="$COVERAGE_DIR/target/exec"
rm -rf "$EXEC_DIR" "$COVERAGE_DIR/target/merged.exec" "$COVERAGE_DIR/target/site"
mkdir -p "$EXEC_DIR" "$OUT_DIR"

if ! $KEEP_RUNNING; then
  log "Stopping the controllers so the agent flushes its exec file"
  (cd "$SCRIPT_DIR" && docker compose stop) >/dev/null 2>&1 || true
fi

found=0
for k in a b c d; do
  src="$SCRIPT_DIR/jh$k/jacoco.exec"
  if [[ -s "$src" ]]; then
    cp "$src" "$EXEC_DIR/$k.exec"
    log "  jh$k/jacoco.exec  $(du -h "$src" | cut -f1)"
    found=$((found + 1))
  else
    log "  jh$k/jacoco.exec  (absent - was this run started with --coverage?)"
  fi
done

if [[ $found -eq 0 ]]; then
  err "No exec files. Start the environment with --coverage before running a suite."
  exit 1
fi

log "Merging $found controller(s) and reporting against $PLUGIN_DIR"
"$MVN" -q -f "$COVERAGE_DIR/pom.xml" verify \
  -Dlrr.plugin.classes="$CLASSES" \
  -Dlrr.plugin.sources="$SOURCES" \
  -Dlrr.exec.dir="$EXEC_DIR" \
  -Dlrr.report.dir="$OUT_DIR/site"

# Keep the raw exec next to the report: union.sh needs the layers side by side, and target/exec is
# wiped by the next collect.
mkdir -p "$OUT_DIR/exec"
cp "$EXEC_DIR"/*.exec "$OUT_DIR/exec/"

CSV="$OUT_DIR/site/jacoco.csv"
[[ -f "$CSV" ]] || { err "No jacoco.csv produced at $CSV"; exit 1; }

python3 "$COVERAGE_DIR/summarize.py" "$CSV" "$LABEL" "$PLUGIN_SHA" "${SUMMARY_FLAGS[@]}" > "$OUT_DIR.md"

log "Report:  $OUT_DIR.md"
log "Browse:  $OUT_DIR/site/index.html"
