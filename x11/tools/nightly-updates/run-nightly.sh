#!/usr/bin/env bash
# Nightly security updater (owner, 2026-12-13; ROADMAP questions 58-61).
#
# Started by the systemd user timer in this folder at 02:00. It:
#   1. asks audit-upstream-versions.py which security-critical recipes are behind
#      on a fix release of the series they ship (policy "security": true);
#   2. for each one, oldest-first, starts one headless Claude run with
#      agent-prompt.md, serially, never two at once (shared build_base);
#   3. first re-tries device tests of updates built on an earlier night while the
#      iPad was unreachable (reports with "Status: awaiting-device-test").
# It does not start a new package after $XIOS_NIGHTLY_CUTOFF (default 07:00).
#
# Every run writes x11/docs/update-reports/<pkg>-<version>.md (the agent does).
# Logs: ~/.cache/xios-nightly/<date>/.
#
# Usage: run-nightly.sh [--dry-run] [--only <recipe>]
set -uo pipefail

JB=/home/pi/repos/jailbreak
PROCURSUS=/home/pi/repos/Procursus-roothide
HERE="$JB/x11/tools/nightly-updates"
REPORTS="$JB/x11/docs/update-reports"
STATE="$HOME/.cache/xios-nightly"
CUTOFF="${XIOS_NIGHTLY_CUTOFF:-07:00}"
PER_PACKAGE_TIMEOUT="${XIOS_NIGHTLY_TIMEOUT:-6h}"
export PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin"

DRY=0; ONLY=""
while [ $# -gt 0 ]; do
	case "$1" in
		--dry-run) DRY=1 ;;
		--only) ONLY="$2"; shift ;;
		*) echo "usage: $0 [--dry-run] [--only <recipe>]" >&2; exit 2 ;;
	esac
	shift
done

NIGHT="$(date +%F)"
LOGDIR="$STATE/$NIGHT"
mkdir -p "$LOGDIR" "$REPORTS"
LOG="$LOGDIR/runner.log"
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }

# One runner at a time.
exec 9>"$STATE/lock"
if ! flock -n 9; then log "another nightly run holds the lock; exiting"; exit 0; fi

# Recipes whose builds take a whole night, or whose patches are hard to rebase,
# get the larger model; leaf libraries get the cheaper one (memory: model by complexity).
model_for() {
	case "$1" in
		firefox|webkitgtk|openssl|openssh|ffmpeg|poppler) echo opus ;;
		*) echo sonnet ;;
	esac
}

past_cutoff() { [ "$(date +%H:%M)" \> "$CUTOFF" ] && [ "$(date +%H:%M)" \< "12:00" ]; }

# Another build in Procursus shares build_base: building beside it corrupts both
# (AGENT_GUIDE, Subagents). Skip the night instead.
procursus_busy() { ps ax -o args= | grep -E "^make .*(-package|rebuild-)" | grep -v grep >/dev/null; }

# 1. The queue: device tests left over from earlier nights, then new updates.
queue_file="$LOGDIR/queue.tsv"
: > "$queue_file"
for r in "$REPORTS"/*.md; do
	[ -e "$r" ] || continue
	if grep -q '^Status: awaiting-device-test' "$r"; then
		printf 'retest\t%s\t%s\n' "$(basename "$r" .md)" "$r" >> "$queue_file"
	fi
done

audit_json="$LOGDIR/audit.json"
if ! python3 "$JB/x11/linux-build/tools/audit-upstream-versions.py" --security-only --refresh \
		--format json --output "$audit_json" >> "$LOG" 2>&1; then
	log "auditor failed; see above"
	exit 1
fi
python3 - "$audit_json" "$REPORTS" "$ONLY" >> "$queue_file" <<'PY'
import json, os, sys
results, reports, only = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]
# Owner's order (ROADMAP 58): what faces the network or untrusted content first.
FIRST = ["webkitgtk", "firefox", "openssh", "openssl", "curl", "nghttp2", "gnutls",
         "libsoup3", "poppler", "ffmpeg", "libtiff", "libjpeg-turbo", "zlib"]
def rank(r):
    name = os.path.basename(r["file"]).removesuffix(".mk")
    return (FIRST.index(name) if name in FIRST else len(FIRST), name)
results.sort(key=rank)
seen = set()
for r in results:
    if r["status"] != "update":
        continue
    recipe = os.path.basename(r["file"]).removesuffix(".mk")
    # poppler-qt6 builds from the same version as poppler: one item for both
    if recipe == "poppler-qt6":
        recipe = "poppler"
    if only and recipe != only:
        continue
    if recipe in seen:
        continue
    seen.add(recipe)
    report = os.path.join(reports, f"{recipe}-{r['candidate']}.md")
    # A report that exists means this version was tried; a failed try is retried
    # only when the owner deletes or edits its report (Status: retry).
    if os.path.exists(report) and "Status: retry" not in open(report).read():
        continue
    print(f"update\t{recipe}\t{r['current']}\t{r['candidate']}\t{report}")
PY

log "queue:"; sed 's/^/    /' "$queue_file" | tee -a "$LOG"
[ "$DRY" = 1 ] && { log "dry run: stopping before any agent starts"; exit 0; }
[ -s "$queue_file" ] || { log "nothing to do"; exit 0; }

# 2. Work through it, one agent at a time.
while IFS=$'\t' read -r kind a b c d; do
	if past_cutoff; then log "past $CUTOFF: leaving the rest for tomorrow"; break; fi
	if procursus_busy; then log "a make is running in Procursus: stopping for tonight"; break; fi
	if [ "$kind" = retest ]; then
		recipe="${a%-*}"; task="Re-run the device tests for the update in report $b (recipe $recipe). It was built on an earlier night while the iPad was unreachable."
		report="$b"
	else
		recipe="$a"; task="Update recipe $recipe from $b to $c (a fix release of the series we ship). Report: $d"
		report="$d"
	fi
	model="$(model_for "$recipe")"
	alog="$LOGDIR/$recipe.log"
	log "start $kind $recipe (model $model) -> $alog"
	dirty_before="$(cd "$JB" && git status --porcelain=v1 | sed 's/^/    /')"
	prompt="$(cat "$HERE/agent-prompt.md")

## Tonight's task

$task

Night: $NIGHT. Runner log: $LOG.

Files with uncommitted changes in the jailbreak worktree before you started (not yours:
never commit these, and if you must edit one of them, leave your change uncommitted):
$dirty_before"
	( cd "$JB" && timeout --kill-after=5m "$PER_PACKAGE_TIMEOUT" \
		claude -p "$prompt" --model "$model" --permission-mode auto \
		--output-format text ) > "$alog" 2>&1
	rc=$?
	log "end $recipe rc=$rc; report: $(grep -m1 '^Status:' "$report" 2>/dev/null || echo 'MISSING')"
	if [ ! -f "$report" ]; then
		{
			echo "# $recipe: nightly run left no report"
			echo
			echo "Status: failed"
			echo
			echo "The agent exited with code $rc without writing this report. Its output is in $alog."
		} > "$report"
	fi
done < "$queue_file"
log "night done"
