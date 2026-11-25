"""Drop-in for pathlib.Path and re in the *-ios-fixes.sh python hunks (used by the Plasma scripts).

An edit that finds nothing, or whose file is gone, must not pass unnoticed: upstream moves code and the port silently
loses behaviour. Text read through Path remembers its file; str.replace() and re.sub()/re.subn() on it record a MISS when
they change nothing. A missing file is a MISS too, and so is todo(). Any MISS fails the script when the
interpreter exits: repair the edit, or delete it if upstream no longer needs it.

XIOS_FIX_SRC is the source tree, XIOS_FIX_RECORD=<file> appends the misses there instead of failing."""
import atexit
import hashlib
import os
import pathlib
import re as _real_re
import sys

_Base = type(pathlib.Path())
_misses = []


def _rel(path):
    root = os.environ.get("XIOS_FIX_SRC")
    try:
        return str(pathlib.Path(path).resolve().relative_to(pathlib.Path(root).resolve())) if root else str(path)
    except ValueError:
        return str(path)


def _miss(kind, path, what):
    what = str(what)
    first = next((l.strip() for l in what.splitlines() if l.strip()), "")[:70]
    _misses.append(f"{kind}\t{_rel(path)}\t{hashlib.sha1(what.encode()).hexdigest()[:10]}\t{first}")


class _Text(str):
    """File text that knows its path and notices edits that match nothing."""
    path = ""

    def _wrap(self, value):
        t = _Text(value)
        t.path = self.path
        return t

    def replace(self, old, new, count=-1):
        # Not a miss: nothing to change (old == new), or the new text is already there.
        if old not in self and old != new and not (new and new in self):
            _miss("EDIT", self.path, old)
        return self._wrap(str.replace(self, old, new, count))


_sub, _subn = _real_re.sub, _real_re.subn


def _traced_subn(pattern, repl, string, count=0, flags=0):
    out, n = _subn(pattern, repl, string, count=count, flags=flags)
    if isinstance(string, _Text):
        if n == 0:
            _miss("EDIT", string.path, getattr(pattern, "pattern", pattern))
        out = string._wrap(out)
    return out, n


_real_re.subn = _traced_subn
_real_re.sub = lambda pattern, repl, string, count=0, flags=0: (
    _traced_subn(pattern, repl, string, count, flags)[0] if isinstance(string, _Text)
    else _sub(pattern, repl, string, count=count, flags=flags))


class Path(_Base):
    def read_text(self, *a, **k):
        if not self.exists():
            _miss("FILE", self, "missing")
            return ""  # a plain str: edits on it would only repeat the FILE miss
        t = _Text(super().read_text(*a, **k))
        t.path = str(self)
        return t

    def write_text(self, data, *a, **k):
        if not self.exists() and data == "":
            return 0
        return super().write_text(data, *a, **k)


def todo(msg):
    """An edit whose anchor moved. Recorded like any other MISS."""
    _miss("TODO", "-", msg)


@atexit.register
def _report():
    if not _misses:
        return
    record = os.environ.get("XIOS_FIX_RECORD")
    if record:
        with open(record, "a") as f:
            f.writelines(m + "\n" for m in _misses)
        return
    for m in _misses:
        print("MISS " + m.replace("\t", " | "), file=sys.stderr)
    print(f"{len(_misses)} edit(s) match nothing: repair or delete them (see xios_fixlib.py)", file=sys.stderr)
    sys.stderr.flush()
    sys.stdout.flush()
    os._exit(1)


# ---- X11 guarding (shared by the plasma-workspace / plasma-desktop fix scripts) -------------------------------------
# KWindowSystem is built WITHOUT_X11 here, so KX11Extras / netwm / KStartupInfo / Xlib headers do not exist. Upstream
# calls them only behind KWindowSystem::isPlatformX11() (false at runtime), so compiling the calls out is exact.
# HAVE_X11 comes from config-X11.h (0 on iOS); an undefined HAVE_X11 also evaluates to 0.
import re as _re

_X11_INCLUDE = _re.compile(
    r'^#include [<"](?:KX11Extras|NETWM|netwm\.h|fixx11h\.h|KStartupInfo|X11/[A-Za-z0-9_/]+\.h|private/qtx11extras_p\.h|QX11Info)[>"]\s*$',
    _re.M)
_X11_STMT_START = _re.compile(r'^\s*(?:KX11Extras::|KStartupInfo::|NETRootInfo\b|NETWinInfo\b|XChangeProperty\b|XSetClassHint\b|XClassHint\b)')


def guard_x11_tree(root, subdirs=("",)):
    """guard_x11 over every C++ source/header below root that mentions an X11-only API."""
    total = 0
    root = pathlib.Path(root)
    for sub in subdirs:
        for f in sorted((root / sub).rglob("*")):
            if f.suffix in (".cpp", ".cc", ".h", ".hpp", ".mm") and "/build/" not in str(f):
                try:
                    t = f.read_text()
                except (UnicodeDecodeError, OSError):
                    continue
                if _re.search(r"KX11Extras|KStartupInfo|NETRootInfo|NETWinInfo|<netwm\.h>|<NETWM>|<X11/|fixx11h\.h|qtx11extras_p\.h", t):
                    total += guard_x11(f)
    return total


def guard_x11(path, label=""):
    """Wrap X11-only includes and whole X11-only statements in `#if HAVE_X11`. Idempotent. Returns the number of edits."""
    p = Path(path)
    text = p.read_text()
    if not text or "xios-x11-guarded" in text:
        return 0
    n = 0

    def inc(m):
        nonlocal n
        n += 1
        if "KX11Extras" in m.group(0):
            return "#include <KWindowSystem> // xios: KX11Extras is X11-only; KWindowSystem stays"
        return "#if defined(HAVE_X11) && HAVE_X11\n" + m.group(0) + "\n#endif"

    text = _X11_INCLUDE.sub(inc, text)

    lines = text.split("\n")
    out = []
    i = 0
    in_guard = 0
    while i < len(lines):
        ln = lines[i]
        s = ln.strip()
        if s.startswith("#if") and "HAVE_X11" in s and "!" not in s:
            in_guard += 1
        elif s.startswith("#if"):
            if in_guard:
                in_guard += 1
        elif s.startswith("#endif") and in_guard:
            in_guard -= 1
        if not in_guard and _X11_STMT_START.match(ln):
            j, depth = i, 0
            while j < len(lines):
                depth += lines[j].count("(") - lines[j].count(")")
                if depth <= 0 and lines[j].rstrip().endswith(";"):
                    break
                j += 1
            out.append("#if defined(HAVE_X11) && HAVE_X11")
            out.extend(lines[i:j + 1])
            out.append("#endif")
            n += 1
            i = j + 1
            continue
        out.append(ln)
        i += 1
    text = "\n".join(out)
    if n:
        text += "\n// xios-x11-guarded\n"
        p.write_text(text)
    return n
