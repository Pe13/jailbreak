#!/usr/bin/env bash
# Nightly security updater (owner, 2026-12-13; ROADMAP questions 58-61).
#
# Started by the systemd user timer in this folder at 02:00. It:
#   1. asks audit-upstream-versions.py which security-critical recipes are behind
#      on a fix release of the series they ship (policy "security": true);
#   2. for each one, oldest-first, starts one headless Claude run with
#      agent-prompt.md, serially, never two at once (shared build_base);
#   3. first finishes what an earlier night left: updates cut off half-way ("Status:
#      interrupted") and device tests missed while the iPad was unreachable ("Status:
#      awaiting-device-test"), and looks again at what waits for another package's upstream
#      once the report's "Recheck: YYYY-MM-DD" date has come.
# It does not start a new package after $XIOS_NIGHTLY_CUTOFF (default 07:00); an agent still
# running then finishes its work (owner, 2026-12-15). It stops
# for the night when Claude's usage limit is reached (owner, 2026-12-15): packages not
# started get no report and stay in the next night's queue.
#
# Every attempted update has a report, x11/docs/update-reports/<pkg>-<version>.md (the agent
# writes it); a package that needs no update gets none. What the night did not get to is in
# QUEUE.md there, with the reason. Settled reports go after two weeks (rotate-reports.py).
# Logs: ~/.cache/xios-nightly/<date>/.
#
# Usage: run-nightly.sh [--dry-run] [--only <recipe>]
set -uo pipefail

JB=/home/pi/repos/jailbreak
PROCURSUS=${XIOS_PROCURSUS:-/home/pi/repos/Procursus-roothide}
HERE="$JB/x11/tools/nightly-updates"
REPORTS="$JB/x11/docs/update-reports"
STATE="$HOME/.cache/xios-nightly"
CUTOFF="${XIOS_NIGHTLY_CUTOFF:-07:00}"
# Only against an agent that hangs: one started just before 07:00 ends before the next 02:00.
PER_PACKAGE_TIMEOUT="${XIOS_NIGHTLY_TIMEOUT:-18h}"
# The build needs the cross toolchain (cctools), cargo, po4a (vendor_perl) and pod2man
# (core_perl); the owner's login shell adds these directories, systemd does not.
export PATH="$HOME/.local/bin:$HOME/cctools/bin:$HOME/.cargo/bin:/usr/local/bin:/usr/bin:/bin:/usr/bin/vendor_perl:/usr/bin/core_perl"
export THEOS="${THEOS:-$HOME/theos}"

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

missing=""
for t in claude git python3 make po4a pod2man aarch64-apple-darwin-clang aarch64-apple-darwin-otool \
		cargo ldid dpkg-deb; do
	command -v "$t" >/dev/null || missing="$missing $t"
done
# QUEUE.md: when the updater last ran, and what is left over with the reason.
# Not for --only runs, which know one package.
left_file="$LOGDIR/left.tsv"; done_file="$LOGDIR/done.tsv"
: > "$left_file"; : > "$done_file"
write_queue() {   # start | skip <why> | end <audit.json>
	[ -n "$ONLY" ] || [ "$DRY" = 1 ] || \
		python3 "$HERE/write-queue.py" "$REPORTS/QUEUE.md" "$NIGHT" "$@" >> "$LOG" 2>&1 || \
		log "could not write QUEUE.md"
}
# If the computer sleeps through 02:00, systemd starts the timer's run when it wakes up. In the
# daytime that would compete with the owner's work, so it is skipped (by hand it may run any time).
if [ -n "${XIOS_NIGHTLY_TIMER:-}" ] && [ "$(date +%H%M)" -ge "${CUTOFF/:/}" ] && [ "$(date +%H)" -lt 22 ]; then
	log "started by the timer at $(date +%H:%M), after the $CUTOFF cutoff: skipping this night"
	write_queue skip "the computer was asleep at 02:00 and woke up at $(date +%H:%M)"
	exit 0
fi
if [ -n "$missing" ]; then
	log "missing from PATH:$missing; not starting any build"
	write_queue skip "tools missing from its PATH:$missing"
	exit 1
fi
# Tools that are there but stopped working, such as ld64 after an LLVM upgrade. Only logged: most
# packages don't need every tool.
"$JB/bin/setup-linux-host.sh" --check 2>&1 | grep '^MISSING' | while read -r line; do log "host tools: $line"; done || true

# A git tree of the whole worktree (tracked and untracked, not ignored), made in a scratch
# index so the real one is untouched. Two of them show what an agent changed, even in files
# that were already modified.
snapshot() (
	cd "$JB" || exit 1
	cp "$(git rev-parse --git-path index)" "$LOGDIR/snapshot.index" || exit 1
	export GIT_INDEX_FILE="$LOGDIR/snapshot.index"
	git add -A 2>/dev/null && git write-tree
)

# True when the agent was stopped by Claude's usage limit. Looks at the end of its output
# only, and only after a failed exit: a report may quote the message.
hit_limit() { [ "$1" != 0 ] && tail -n 3 "$2" | grep -qiE "hit your .*limit|usage limit reached"; }

# Recipes whose builds take a whole night, or whose patches are hard to rebase,
# get the larger model; leaf libraries get the cheaper one (memory: model by complexity).
model_for() {
	case "$1" in
		firefox|webkitgtk|openssl|openssh|ffmpeg|poppler) echo opus ;;
		*) echo sonnet ;;
	esac
}

# The first cutoff after the start, as a moment: an agent may finish in the afternoon, and
# nothing new may start then either.
DEADLINE="$(date -d "today $CUTOFF" +%s)"
[ "$DEADLINE" -gt "$(date +%s)" ] || DEADLINE="$(date -d "tomorrow $CUTOFF" +%s)"
past_cutoff() { [ "$(date +%s)" -ge "$DEADLINE" ]; }

# Another build in Procursus shares build_base: building beside it corrupts both
# (AGENT_GUIDE, Subagents). Skip the night instead.
procursus_busy() { ps ax -o args= | grep -E "^make .*(-package|rebuild-)" | grep -v grep >/dev/null; }

# 1. The queue: cut-off updates and device tests from earlier nights, then new updates.
queue_file="$LOGDIR/queue.tsv"
: > "$queue_file"
for r in "$REPORTS"/*.md; do
	[ -e "$r" ] || continue
	if [ -n "$ONLY" ] && [ "$(basename "$r" .md | sed 's/-[^-]*$//')" != "$ONLY" ]; then continue; fi
	if grep -q '^Status: interrupted' "$r"; then
		printf 'resume\t%s\t%s\n' "$(basename "$r" .md)" "$r" >> "$queue_file"
	elif grep -q '^Status: awaiting-device-test' "$r"; then
		printf 'retest\t%s\t%s\n' "$(basename "$r" .md)" "$r" >> "$queue_file"
	fi
done
# Rechecks go last: the new updates matter more than something that waits anyway.
recheck_file="$LOGDIR/recheck.tsv"
: > "$recheck_file"
for r in "$REPORTS"/*.md; do
	[ -e "$r" ] || continue
	if [ -n "$ONLY" ] && [ "$(basename "$r" .md | sed 's/-[^-]*$//')" != "$ONLY" ]; then continue; fi
	due="$(sed -n 's/^Recheck: \([0-9-]\{10\}\).*/\1/p' "$r" | head -n 1)"
	if [ -n "$due" ] && [[ ! "$due" > "$NIGHT" ]] && ! grep -qE '^Status: (interrupted|awaiting-device-test|retry)' "$r"; then
		printf 'recheck\t%s\t%s\n' "$(basename "$r" .md)" "$r" >> "$recheck_file"
	fi
done

audit_json="$LOGDIR/audit.json"
if ! python3 "$JB/x11/linux-build/tools/audit-upstream-versions.py" --security-only --refresh \
		--format json --output "$audit_json" >> "$LOG" 2>&1; then
	log "auditor failed; see above"
	write_queue skip "looking up the newest versions failed, see $LOG"
	exit 1
fi
python3 - "$audit_json" "$REPORTS" "$ONLY" >> "$queue_file" <<'PY'
import json, os, re, sys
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
    if os.path.exists(report) and not re.search(r"^Status: retry\b", open(report).read(), re.M):
        continue
    print(f"update\t{recipe}\t{r['current']}\t{r['candidate']}\t{report}")
PY

cat "$recheck_file" >> "$queue_file"

log "queue:"; sed 's/^/    /' "$queue_file" | tee -a "$LOG"
[ "$DRY" = 1 ] && { log "dry run: stopping before any agent starts"; exit 0; }
python3 "$HERE/rotate-reports.py" "$REPORTS" 2>&1 | tee -a "$LOG"
[ -s "$queue_file" ] || { log "nothing to do"; write_queue start; write_queue end "$audit_json"; exit 0; }
write_queue start

# 2. Work through it, one agent at a time.
# left <kind> <a> <b> <c> <reason>: one line of QUEUE.md for a queue item
left() {
	if [ "$1" = update ]; then printf '%s\t%s\t%s\t%s\n' "$2" "$3" "$4" "$5"
	else printf '%s\t\t%s (%s)\t%s\n' "${2%-*}" "${2##*-}" "$1" "$5"; fi >> "$left_file"
}
mapfile -t items < "$queue_file"
stop=""   # why the night ended early; set, it sends every remaining item to QUEUE.md
for item in "${items[@]}"; do
	IFS=$'\t' read -r kind a b c d <<< "$item"
	if [ -z "$stop" ] && past_cutoff; then
		log "past $CUTOFF: leaving the rest for tomorrow"; stop="not started before the $CUTOFF deadline"
	elif [ -z "$stop" ] && procursus_busy; then
		log "a make is running in Procursus: stopping for tonight"; stop="not started: another build was running in Procursus"
	fi
	if [ -n "$stop" ]; then left "$kind" "$a" "$b" "$c" "$stop"; continue; fi
	if [ "$kind" = retest ]; then
		recipe="${a%-*}"; task="Re-run the device tests for the update in report $b (recipe $recipe). It was built on an earlier night while the iPad was unreachable."
		report="$b"
	elif [ "$kind" = recheck ]; then
		recipe="${a%-*}"; task="Look again at report $b (recipe $recipe). The update, or a package that depends on it, was waiting for an upstream. If a newer version than the report's is the current fix release, or what it waited for has been released, do the pending work by the standing instructions and update the report; remove the Recheck line when nothing waits any more. If nothing has changed upstream, only move the Recheck date two weeks ahead."
		report="$b"
	elif [ "$kind" = resume ]; then
		recipe="${a%-*}"; task="Finish the update in report $b (recipe $recipe). An earlier night's run was cut off before it was done. The report lists the files that changed while it ran: treat them as your own changes from that run, not as the owner's, even though they are in the list of uncommitted files below (check the diff; a file that also holds the owner's earlier work is still not yours to commit). Look at what is already done, then finish or undo it, and rewrite the report."
		report="$b"
	else
		recipe="$a"; task="Update recipe $recipe from $b to $c (a fix release of the series we ship). Report: $d"
		report="$d"
	fi
	model="$(model_for "$recipe")"
	alog="$LOGDIR/$recipe-$kind.log"
	log "start $kind $recipe (model $model) -> $alog"
	dirty_before="$(cd "$JB" && git status --porcelain=v1 | sed 's/^/    /')"
	prompt="$(cat "$HERE/agent-prompt.md")

## Tonight's task

$task

Night: $NIGHT. Runner log: $LOG.

Files with uncommitted changes in the jailbreak worktree before you started (not yours:
never commit these, and if you must edit one of them, leave your change uncommitted):
$dirty_before"
	tree_before="$(snapshot)"
	( cd "$JB" && timeout --kill-after=5m "$PER_PACKAGE_TIMEOUT" \
		claude -p "$prompt" --model "$model" --permission-mode auto \
		--output-format text ) > "$alog" 2>&1 < /dev/null
	rc=$?
	log "end $recipe rc=$rc; report: $(grep -m1 '^Status:' "$report" 2>/dev/null || echo 'MISSING')"
	# A retry or resume starts with a report already there: its old status means no new one.
	finished=1
	if [ ! -f "$report" ] || grep -qE '^Status: (retry|interrupted)' "$report"; then finished=0; fi
	why=""
	if hit_limit "$rc" "$alog"; then why="Claude's usage limit"
	elif [ "$rc" = 124 ] || [ "$rc" = 137 ]; then why="the $PER_PACKAGE_TIMEOUT time limit"; fi
	if [ -n "$why" ]; then
		log "$recipe stopped by $why: $(tail -n 1 "$alog")"
		if [ "$finished" = 0 ]; then
			changed="$(git -C "$JB" diff --name-only "$tree_before" "$(snapshot)" -- 2>/dev/null | sed 's/^/- /')"
			if [ "$kind" = resume ] && [ "$rc" = 124 -o "$rc" = 137 ]; then
				# Twice out of time: don't let it block the queue every night.
				sed -i 's/^Status: interrupted/Status: failed/' "$report"
				log "$recipe ran out of time again; marked failed, its changes are still in the worktree"
			elif [ "$kind" = resume ]; then
				log "$recipe is still interrupted; it goes first tomorrow"
			elif [ -n "$changed" ]; then
				{
					echo "# $recipe: cut off by $why"
					echo
					echo "Status: interrupted"
					echo
					echo "$task"
					echo "The night of $NIGHT stopped half-way; the next one finishes it. Agent output: $alog."
					echo
					echo "Files that changed while it ran (uncommitted):"
					echo "$changed"
				} > "$report"
				log "$recipe left changes; marked interrupted"
			fi
			grep -q '^Status: failed' "$report" 2>/dev/null || \
				left "$kind" "$a" "$b" "$c" "started, then cut off by $why"
		fi
		log "stopping for tonight; the rest stays queued"
		stop="not started: the night ended at $why"
		continue
	fi
	if [ ! -f "$report" ]; then
		{
			echo "# $recipe: nightly run left no report"
			echo
			echo "Status: failed"
			echo
			echo "The agent exited with code $rc without writing this report. Its output is in $alog."
		} > "$report"
	elif grep -q '^Status: committed' "$report"; then
		[ "$kind" = recheck ] || basename "$report" .md | sed 's/-\([^-]*\)$/ \1/' >> "$done_file"
	elif grep -q '^Status: interrupted' "$report"; then
		left "$kind" "$a" "$b" "$c" "the agent ended without finishing it, see its report"
	fi
done
write_queue end "$audit_json"
log "night done"
