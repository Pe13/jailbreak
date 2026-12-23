#!/bin/sh
# Do the programs on the iPad still run shell commands and pipes? (owner, 2026-12-18)
#
# Rootless iOS has no /bin/sh. A program that execs it by path, or calls libSystem's popen(),
# fails, often silently: an empty result and exit status 0. An update can bring that back
# (gawk 5.4 started to exec /bin/sh for system()), and a test that only runs the program
# doesn't see it. Each check compares real output.
#
# Run from the host, as mobile:  ssh mobile@<ip> sh < shell-smoke.sh
# Runs everything twice, with $SHELL set and unset: programs fall back to /bin/sh when it is
# unset. Prints FAIL, and skip for a program that isn't installed; exit status 1 on any FAIL.
export PATH=/var/jb/usr/local/bin:/var/jb/usr/bin:/var/jb/usr/sbin:/var/jb/bin:/var/jb/sbin
export HOME=/var/jb/var/mobile TERM=xterm-256color LC_CTYPE=UTF-8
unset LC_ALL LANG
D=$(mktemp -d /var/jb/var/mobile/tmp/shell-smoke.XXXXXX) || exit 2
trap 'rm -rf "$D"' EXIT
cd "$D" || exit 2
fails=0; n=0
echo data > d
printf 'hello\n' | gzip > h.gz
printf 'hello\n' | zstd -q > h.zst

# check <program> <name> <expected output> <command>
check() {
	command -v "$1" >/dev/null 2>&1 || { echo "skip $1: not installed"; return; }
	n=$((n + 1))
	out=$(sh -c "$4" 2>&1 </dev/null)
	[ "$out" = "$3" ] && return
	fails=$((fails + 1))
	echo "FAIL [SHELL $mode] $1, $2: expected '$3', got '$(printf %s "$out" | head -c 300)'"
}

for mode in set unset; do
	if [ $mode = set ]; then export SHELL=/var/jb/bin/sh; else unset SHELL; fi
	for c in gzip xz zstd; do
		command -v $c >/dev/null 2>&1 && check tar "create with --$c" d "tar --$c -cf o.tar d && tar -tf o.tar"
	done
	check tar "-I program" d "tar -I 'zstd -3' -cf o.tar d && tar -I zstd -tf o.tar"
	check tar "--to-command" data "tar -cf o.tar d && tar -xf o.tar --to-command='cat; true'"
	check tar "--checkpoint-action=exec" ok "tar -cf o.tar --checkpoint=1 --checkpoint-action=exec='echo ok' d | sort -u"
	check gawk "system()" ok "gawk 'BEGIN { system(\"echo ok; true\") }'"
	check gawk "command | getline" ok "gawk 'BEGIN { \"echo ok\" | getline x; print x }'"
	check gawk "print | command" ok "gawk 'BEGIN { print \"ok\" | \"cat; true\" }'"
	check gawk "coprocess |&" ok "gawk 'BEGIN { c = \"cat\"; print \"ok\" |& c; close(c, \"to\"); c |& getline x; print x }'"
	check sed "s///e" ok "echo x | sed 's/.*/echo ok/e'"
	check sed "e command" "ok
x" "echo x | sed '1e echo ok'"
	check m4 "syscmd, esyscmd" "ok
ok" "printf 'syscmd(echo ok)esyscmd(printf ok)' | m4"
	check split "--filter" ok "split -l1 --filter='cat >/dev/null; echo ok' d"
	check zless "gzip" hello "zless h.gz | cat"
	check zstdless "zstd" hello "zstdless h.zst | cat"
	check less "LESSOPEN pipe" filtered "LESSOPEN='|-echo filtered; cat %s >/dev/null' less d | cat"
	check ex-vi ":!command" ok "printf '!echo ok\nq\n' | ex-vi -s d | grep -x ok"
	check vim "system(), filter" "ok b a" "printf 'a\nb\n' > f; vim -Nu NONE -es -c 'call writefile([trim(system(\"echo ok\"))], \"r\")' -c '%!sort -r' -c wq f; cat r f | tr '\n' ' ' | sed 's/ \$//'"
	check zgrep "its grep" hello "zgrep hello h.gz"
	check vim ":terminal, :python3 shell=True" "ok ok" "printf '%s\n' 'terminal ++shell echo ok; true' 'let b = bufnr()' 'while job_status(term_getjob(b)) ==# \"run\" | sleep 100m | endwhile' 'call term_wait(b, 500)' 'python3 import subprocess, vim; vim.vars[\"p\"] = subprocess.check_output(\"echo ok; true\", shell=True, text=True).strip()' 'call writefile([getbufline(b, 1)[0] . \" \" . g:p], \"vt\")' 'qa!' > vt.vim; vim -Nu NONE -es -S vt.vim; cat vt"
	check vim "UTF-8" "utf-8 1" "vim -Nu NONE -es -c 'call writefile([&encoding . \" \" . strchars(\"é\")], \"r\")' -c q; cat r"
	check make "recipe with a shell" ok "printf 'SHELL = /bin/sh\na:\n\t@echo ok; true\n' > mk; make -s -f mk"
	check git "shell alias" ok "git -c alias.x='!echo ok' x"
	check git "filter-branch" ok "git init -q fb\$\$$mode && cd fb\$\$$mode && git -c user.name=t -c user.email=t@x commit -q --allow-empty -m a && FILTER_BRANCH_SQUELCH_WARNING=1 git -c user.name=t -c user.email=t@x filter-branch -f --msg-filter 'echo ok' HEAD >/dev/null && git log -1 --format=%s"
	check git "man viewer command" git-commit "git -c man.viewer=x -c man.x.cmd=echo help -m commit"
	check perl "system, backquotes" "ok
ok" "perl -e 'print \`echo ok; true\`; system(\"echo ok; true\")'"
	printf '#!/bin/sh\necho ok\n' > direct-sh; printf '#!%s\nprint "ok\\n";\n' "$(command -v perl)" > direct-pl; chmod +x direct-sh direct-pl
	check perl "start scripts directly" "ok
ok" "perl -e 'system(\"./direct-sh\") == 0 or print \"system: \$!\"; print \`./direct-pl\` || \$!'"
	check python3 "start scripts directly" "ok
ok" "python3 -c 'import subprocess as s; s.run([\"./direct-sh\"]); s.run([\"./direct-pl\"])'"
	check python3 "subprocess shell=True" ok "python3 -c 'import subprocess; print(subprocess.check_output(\"echo ok; true\", shell=True, text=True).strip())'"
	check python3 "os.popen, os.system" "ok
ok" "python3 -c 'import os; print(os.popen(\"echo ok; true\").read().strip(), flush=True); os.system(\"echo ok; true\")'"
	check gjs "GLib spawn" "ok
ok" "printf '#!/bin/sh\necho ok\n' > glib-sh; chmod +x glib-sh; gjs -c 'const G = imports.gi.GLib; for (const c of [\"echo ok\", \"./glib-sh\"]) print(new TextDecoder().decode(G.spawn_command_line_sync(c)[1]).trim())'"
	check find "-exec" ok "find d -exec echo ok ';'"
	check fish "LC_CTYPE" UTF-8 "env -u LC_CTYPE fish -c 'echo \$LC_CTYPE'"
	# nano needs a terminal: ^T runs a command and inserts its output.
	command -v nano >/dev/null 2>&1 && check python3 "driving nano's ^T" ok "python3 -I - <<'P'
import os, pty, select, time
open('n', 'w').close()
pid, fd = pty.fork()
if pid == 0:
    os.execvp('nano', ['nano', '-I', 'n'])
def wait(quiet, limit=15):
    end = time.time() + limit
    while time.time() < end and select.select([fd], [], [], quiet)[0]:
        try:
            if not os.read(fd, 65536): return
        except OSError:
            return
wait(1)
for k in (b'\x14', b'echo ok\r', b'\x0f', b'\r', b'\x18'):
    try: os.write(fd, k)
    except OSError: break
    wait(.7)
try: os.kill(pid, 9)
except OSError: pass
os.waitpid(pid, 0)
print(open('n').read().strip())
P"
done
echo "shell-smoke: $n checks, $fails failed"
[ $fails = 0 ]
