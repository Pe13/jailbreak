#!/usr/bin/env bash
# Split the swift-toolchain stage into packages by packages.txt.
#   split-packages.sh <manifest> <stage root> <dist dir> <prefix: $(MEMO_PREFIX)$(MEMO_SUB_PREFIX)> <tree: lib/swift-6.4.3>
# Each staged file or symlink is copied to <dist>/<package>/<prefix>/<path> for the first
# manifest line whose pattern matches its path relative to <prefix>. A path no line matches
# is an error, so nothing is shipped or dropped by accident. Directories follow their files.
set -euo pipefail
manifest=$1 stage=$2 dist=$3 prefix=$4 tree=$5
pkgs=() pats=()
while read -r pkg pat; do
	case $pkg in ''|'#'*) continue;; esac
	pkgs+=("$pkg"); pats+=("${pat/#T\//$tree/}")
done < "$manifest"
root=$stage$prefix
unmatched=0
while IFS= read -r -d '' f; do
	rel=${f#"$root"/}
	hit=
	for i in "${!pats[@]}"; do
		# shellcheck disable=SC2254
		case $rel in ${pats[$i]}) hit=${pkgs[$i]}; break;; esac
	done
	if [ -z "$hit" ]; then echo "unassigned: $rel" >&2; unmatched=$((unmatched + 1)); continue; fi
	[ "$hit" = - ] && continue
	mkdir -p "$dist/$hit$prefix/$(dirname "$rel")"
	cp -a "$f" "$dist/$hit$prefix/$rel"
done < <(find "$root" \( -type f -o -type l \) -print0)
[ "$(find "$stage" \( -type f -o -type l \) -not -path "$root/*" | wc -l)" = 0 ] || {
	echo "files outside $prefix in the stage:" >&2; find "$stage" \( -type f -o -type l \) -not -path "$root/*" >&2; exit 1; }
[ "$unmatched" = 0 ] || { echo "$unmatched staged files match no line of $manifest" >&2; exit 1; }
printf '%s\n' "${pkgs[@]}" | grep -vx -- - | sort -u
