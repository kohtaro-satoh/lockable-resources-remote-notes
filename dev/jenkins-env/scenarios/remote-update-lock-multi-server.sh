#!/usr/bin/env bash
set -euo pipefail

# S23: updateLock(serverId: ...) with locks held on two servers at once (#689).
#
# A holds a resource on B and one on C, nested, and updates each through updateLock. The resource has
# the same name on B, on C and on A itself, so the only thing that can tell the updates apart is the
# serverId: an update that lands on the wrong controller, or on the local resource of that name, shows
# up as a note, a label or a disabled cause where it does not belong. The step chooses the server from
# serverId alone - it never guesses it from the enclosing lock() - so a resource held on B and named
# with serverId 'c' is refused, not quietly sent to B.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

scenario_init "S23" "remote-update-lock-multi-server" "${1:-}"

STAMP="$(scenario_stamp)"
RES="s23-dut-$STAMP"      # on B, on C and (locally) on A
B_ONLY="s23-bonly-$STAMP" # on B only, held as an extra of the B lock

scenario_step "Expose $RES on B and on C, $B_ONLY on B, and a local $RES on A"
setup_remote_pair "s23" "a" "b" "$RES"
setup_remote_pair "s23" "a" "c" "$RES"
expose_resource "b" "$B_ONLY"
configure_local_resource "$CONTROLLER_A_URL" "$RES"
scenario_cleanup_hook drop_resources "b" "$RES" "$B_ONLY"
scenario_cleanup_hook drop_resources "c" "$RES"
scenario_cleanup_hook drop_resources "a" "$RES"

PIPELINE_SCRIPT="$(cat <<EOF
def attempt = { String what, Closure body ->
  try {
    body()
    echo "ACCEPTED \${what}"
  } catch (e) {
    echo "REFUSED \${what}: \${e.message}"
  }
}
lock(resource: '$RES', serverId: 'b', variable: 'BV', extra: [[resource: '$B_ONLY']]) {
  lock(resource: '$RES', serverId: 'c', variable: 'CV') {
    updateLock(serverId: 'b', resource: '$RES', setNote: 's23 via b', addLabels: 's23-mark-b',
               disabledCause: 's23 broken on b')
    updateLock(serverId: env.CV_SERVER_ID, resource: '$RES', setNote: 's23 via c', addLabels: 's23-mark-c')
    updateLock(serverId: 'b', resource: '$B_ONLY', setNote: 's23 extra via b')
    attempt('b-only via c') {
      updateLock(serverId: 'c', resource: '$B_ONLY', setNote: 's23 must not land')
    }
    echo "S23_BODY_END"
  }
}
EOF
)"

scenario_step "From A, hold $RES on B and on C, and update each one through its serverId"
upsert_pipeline_job "$CONTROLLER_A_URL" "s23-update-two-servers" "$PIPELINE_SCRIPT"
build_url="$(trigger_and_resolve_build_url "$CONTROLLER_A_URL" "s23-update-two-servers" 120)"
result="$(wait_for_build_result "$build_url" 600)" || result="TIMEOUT"
console="$SCENARIO_DIR/console.txt"
save_console_log "$build_url" "$console"
scenario_artifact "console" "$console"

scenario_check "Build result" "Build API" "SUCCESS" "$result"
scenario_check_contains "The body ran to its end" "$console" "S23_BODY_END"
scenario_check_contains "B's resource was disabled through serverId 'b'" "$console" \
  "Resource [$RES] disabled on server [b]"
scenario_check_contains "C's resource was updated through env.CV_SERVER_ID" "$console" \
  "Resource [$RES] updated on server [c]."
scenario_check_contains "A resource held on B, named with serverId 'c', is refused" "$console" \
  "REFUSED b-only via c: This build does not hold [$B_ONLY] on the remote server c"
scenario_check_absent "...and not sent anywhere else instead" "$console" "ACCEPTED b-only via c"

# resource_attrs <controller_key> <resource> - the attributes updateLock changes, as key=value lines.
resource_attrs() {
  run_groovy_script "$(controller_url "$1")" "
import org.jenkins.plugins.lockableresources.LockableResourcesManager

def r = LockableResourcesManager.get().fromName('$2')
println('EXISTS=' + (r != null))
println('NOTE=' + (r == null ? '' : (r.getNote() ?: '')))
println('LABELS=' + (r == null ? '' : r.getLabelsAsList().join(' ')))
println('DISABLED=' + (r != null && r.isDisabled()))
println('CAUSE=' + (r == null ? '' : (r.getDisabledCause() ?: '')))
" | tr -d '\r'
}

has_label() {
  [[ " $(resource_field "$1" LABELS) " == *" $2 "* ]] && echo true || echo false
}

scenario_step "Each update landed on its own server, and only there"
b_state="$(resource_attrs b "$RES")"
c_state="$(resource_attrs c "$RES")"
b_only_state="$(resource_attrs b "$B_ONLY")"
a_state="$(resource_attrs a "$RES")"
printf '%s\n' "--- B $RES" "$b_state" "--- C $RES" "$c_state" "--- B $B_ONLY" "$b_only_state" \
  "--- A (local) $RES" "$a_state" >"$SCENARIO_DIR/resource-attrs.txt"
scenario_artifact "resource attributes" "$SCENARIO_DIR/resource-attrs.txt"

scenario_check "B: note from the 'b' update" "Groovy on b" "s23 via b" "$(resource_field "$b_state" NOTE)"
scenario_check "B: label from the 'b' update" "Groovy on b" "true" "$(has_label "$b_state" s23-mark-b)"
scenario_check "B: no label from the 'c' update" "Groovy on b" "false" "$(has_label "$b_state" s23-mark-c)"
scenario_check "B: disabled, with the client named" "Groovy on b" \
  "[remote: jenkins-a] s23 broken on b" "$(resource_field "$b_state" CAUSE)"

scenario_check "C: note from the 'c' update" "Groovy on c" "s23 via c" "$(resource_field "$c_state" NOTE)"
scenario_check "C: label from the 'c' update" "Groovy on c" "true" "$(has_label "$c_state" s23-mark-c)"
scenario_check "C: no label from the 'b' update" "Groovy on c" "false" "$(has_label "$c_state" s23-mark-b)"
scenario_check "C: not disabled by the 'b' update" "Groovy on c" "false" "$(resource_field "$c_state" DISABLED)"

scenario_check "B's extra: note from its own update, not the refused one" "Groovy on b" \
  "s23 extra via b" "$(resource_field "$b_only_state" NOTE)"

scenario_check "A: the local resource of that name exists" "Groovy on a" "true" "$(resource_field "$a_state" EXISTS)"
scenario_check "A: its note is untouched" "Groovy on a" "" "$(resource_field "$a_state" NOTE)"
scenario_check "A: no label from either update" "Groovy on a" "false" \
  "$( [[ "$(has_label "$a_state" s23-mark-b)" == true || "$(has_label "$a_state" s23-mark-c)" == true ]] && echo true || echo false )"
scenario_check "A: not disabled" "Groovy on a" "false" "$(resource_field "$a_state" DISABLED)"

scenario_step "Both leases were released; B's resource stays disabled"
scenario_check_resource_free "B's resource released" "b" "$RES"
scenario_check_resource_free "B's extra released" "b" "$B_ONLY"
scenario_check_resource_free "C's resource released" "c" "$RES"
scenario_check "B's resource still disabled after the release" "Groovy on b" "true" \
  "$(resource_field "$(resource_attrs b "$RES")" DISABLED)"

scenario_fact "build_url" "$build_url"
scenario_fact "result" "$result"

scenario_finish
