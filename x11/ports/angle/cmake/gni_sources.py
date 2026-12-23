#!/usr/bin/env python3
"""Print the source lists of ANGLE's .gni files as CMake variables.

ANGLE keeps its file lists in GN's language. The three files we need only use list
assignments, `if`/`else` and `foreach`-free expressions, so they translate line by line to
Python, which then evaluates them for an iOS, Metal-only build.

usage: gni_sources.py <angle root> <commit hash> <commit position> <output dir>

Writes sources.cmake, and the two headers GN makes with scripts: angle_commit.h, and
ANGLEShaderProgramVersion.h (a hash of the sources, so that program binaries saved by
another build are not loaded).
"""
import collections
import hashlib
import pathlib
import re
import sys

ROOT, COMMIT, POSITION, OUT = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3], pathlib.Path(sys.argv[4])
# Everything not named here is false.
TRUE = {"is_apple", "is_ios", "is_clang", "angle_enable_metal", "angle_enable_essl",
        "angle_enable_glsl", "angle_has_build"}


def to_python(expression):
    expression = expression.replace("&&", " and ").replace("||", " or ")
    return re.sub(r"!(?!=)", " not ", expression).strip()


def evaluate(gni, env):
    out, depth = [], 0
    text = re.sub(r"(?m)#.*$", "", gni.read_text())
    text = re.sub(r"(=|&&|\|\|)\s*\n\s*", r"\1 ", text)
    text = text.replace("declare_args() {", "if (true) {")
    in_list = 0
    for line in text.splitlines():
        s = line.strip()
        if not s or (not in_list and re.match(r"(import|assert)\(", s)):
            continue
        if in_list:
            out.append("  " * depth + s)
        elif re.fullmatch(r"\}", s):
            depth -= 1
            continue
        else:
            m = re.fullmatch(r"(\} else )?if \((.*)\) \{|(\} else) \{", s)
            if m:
                if m[1] or m[3]:
                    depth -= 1
                word = "else" if m[3] else "elif" if m[1] else "if"
                cond = to_python(m[2] or "")
                out.append("  " * depth + word + (" " + cond if cond else "") + ":")
                depth += 1
                out.append("  " * depth + "pass")
                continue
            out.append("  " * depth + to_python(s))
        in_list += s.count("[") - s.count("]")
    exec(compile("\n".join(out), str(gni), "exec"), env)


env = collections.defaultdict(bool, {name: True for name in TRUE})
env.update(true=True, target_os="ios", host_os="linux", root_gen_dir="", __builtins__={})
lists = {}
for name in ("src/compiler.gni", "src/libGLESv2.gni", "src/libANGLE/renderer/metal/metal_backend.gni"):
    known = set(env)
    evaluate(ROOT / name, env)
    prefix = "src/libANGLE/renderer/metal/" if "metal" in name else ""
    lists.update({v: [prefix + f for f in env[v]] for v in set(env) - known if isinstance(env[v], list)})

OUT.mkdir(parents=True, exist_ok=True)
(OUT / "sources.cmake").write_text("".join(
    f"set({v}\n  " + "\n  ".join(files) + ")\n" for v, files in sorted(lists.items())))
digest = hashlib.md5()
for file in sorted({f for files in lists.values() for f in files}):
    digest.update(file.encode() + (ROOT / file).read_bytes())
(OUT / "ANGLEShaderProgramVersion.h").write_text(
    f'#define ANGLE_PROGRAM_VERSION "{digest.hexdigest()}"\n'
    f"#define ANGLE_PROGRAM_VERSION_HASH_SIZE {digest.digest_size}\n")
(OUT / "angle_commit.h").write_text(
    f'#define ANGLE_COMMIT_HASH "{COMMIT[:12]}"\n#define ANGLE_COMMIT_HASH_SIZE 12\n'
    f'#define ANGLE_COMMIT_DATE "unknown date"\n#define ANGLE_COMMIT_POSITION {POSITION}\n')
