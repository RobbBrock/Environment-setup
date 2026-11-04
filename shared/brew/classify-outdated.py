#!/usr/bin/env python3
"""Classify Homebrew outdated formulae: bottle (download) vs source (compile).

Also estimates compile size for source packages (quick vs large).
Casks are listed separately (binary downloads; not compiled).

Usage:
  classify-outdated.py
  classify-outdated.py --json
  classify-outdated.py --write-json PATH
  classify-outdated.py --from-json PATH
  classify-outdated.py --from-json PATH --print-bottles
  classify-outdated.py --print-bottles
  classify-outdated.py --print-source
  classify-outdated.py --print-source-quick
  classify-outdated.py --print-source-large
  classify-outdated.py --print-casks
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from typing import Any

# Formulae whose source builds are typically long on Intel Macs.
LARGE_COMPILE_PATTERNS = [
    r"^llvm(@.*)?$",
    r"^gcc(@.*)?$",
    r"^rust(@.*)?$",
    r"^go(@.*)?$",
    r"^node(@.*)?$",
    r"^python(@.*)?$",
    r"^ruby(@.*)?$",
    r"^openjdk(@.*)?$",
    r"^icu4c(@.*)?$",
    r"^boost(@.*)?$",
    r"^qt(@.*)?$",
    r"^webkit.*$",
    r"^ffmpeg(@.*)?$",
    r"^postgresql(@.*)?$",
    r"^mysql(@.*)?$",
    r"^grpc(@.*)?$",
    r"^tensorflow.*$",
    r"^opencv(@.*)?$",
    r"^harfbuzz$",
    r"^glib$",
    r"^gobject-introspection$",
    r"^sphinx-doc$",
    r"^cmake$",
    r"^git$",
    r"^z3$",
]

HEAVY_BUILD_DEPS = {
    "llvm",
    "rust",
    "go",
    "node",
    "cmake",
    "ninja",
    "swig",
    "doxygen",
}


def _terminate(proc: subprocess.Popen[str]) -> None:
    """Best-effort stop of a child process after interrupt/cancel."""
    if proc.poll() is not None:
        return
    try:
        proc.terminate()
        proc.wait(timeout=5)
    except Exception:  # noqa: BLE001
        try:
            proc.kill()
            proc.wait(timeout=2)
        except Exception:  # noqa: BLE001
            pass


def run(cmd: list[str]) -> str:
    p = subprocess.Popen(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    try:
        out, _ = p.communicate()
    except KeyboardInterrupt:
        _terminate(p)
        raise
    if p.returncode:
        raise subprocess.CalledProcessError(p.returncode, cmd, output=out)
    return out or ""


def run_ok(cmd: list[str]) -> tuple[int, str]:
    p = subprocess.Popen(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
    )
    try:
        out, err = p.communicate()
    except KeyboardInterrupt:
        _terminate(p)
        raise
    return p.returncode or 0, (out or "") + (err or "")


def brew_info_json(name: str, cask: bool = False) -> dict[str, Any]:
    args = ["brew", "info", "--json=v2"]
    if cask:
        args.append("--cask")
    args.append(name)
    data = json.loads(run(args))
    key = "casks" if cask else "formulae"
    items = data.get(key) or []
    return items[0] if items else {}


def is_large_compile(name: str, formula: dict[str, Any] | None = None) -> bool:
    for pat in LARGE_COMPILE_PATTERNS:
        if re.match(pat, name, re.I):
            return True
    if formula:
        bdeps = set(formula.get("build_dependencies") or [])
        if bdeps & HEAVY_BUILD_DEPS:
            return True
        deps = formula.get("dependencies") or []
        if len(deps) >= 25:
            return True
    return False


def has_pourable_bottle(name: str, formula: dict[str, Any]) -> bool:
    """True if a bottle can be poured without building from source."""
    versions = formula.get("versions") or {}
    if versions.get("bottle") is False:
        return False

    bottle = formula.get("bottle") or {}
    stable = bottle.get("stable") if isinstance(bottle, dict) else None
    files = (stable or {}).get("files") if isinstance(stable, dict) else None
    if files:
        return True
    if versions.get("bottle") is True:
        return True

    code, out = run_ok(["brew", "fetch", "--force-bottle", "--retry", name])
    if code != 0:
        return False
    low = out.lower()
    if "no bottle" in low or "bottle is not available" in low:
        return False
    if re.search(r"\.bottle[.\w-]*\.(tar\.gz|tar\.xz|tar\.zst)", out):
        return True
    if "pouring" in low:
        return True
    if "downloading" in low and "formula" in low and "bottle" not in low:
        return False

    code2, out2 = run_ok(["brew", "install", "--dry-run", "--force-bottle", name])
    low2 = out2.lower()
    if code2 == 0 and "build from source" not in low2 and "from source" not in low2:
        return True
    return False


def classify() -> dict[str, Any]:
    try:
        outdated_f = [x for x in run(["brew", "outdated", "--formula"]).split() if x]
    except subprocess.CalledProcessError:
        outdated_f = []
    try:
        outdated_c = [x for x in run(["brew", "outdated", "--cask"]).split() if x]
    except subprocess.CalledProcessError:
        outdated_c = []

    bottles: list[dict[str, Any]] = []
    source_quick: list[dict[str, Any]] = []
    source_large: list[dict[str, Any]] = []

    for name in outdated_f:
        try:
            f = brew_info_json(name)
        except Exception as e:  # noqa: BLE001
            source_large.append({"name": name, "reason": f"info_failed:{e}", "size": "large"})
            continue
        if has_pourable_bottle(name, f):
            bottles.append({"name": name, "reason": "bottle_available", "size": "bottle"})
        else:
            large = is_large_compile(name, f)
            entry = {
                "name": name,
                "reason": "no_bottle_or_source_only",
                "size": "large" if large else "quick",
                "build_deps": (f.get("build_dependencies") or [])[:12],
            }
            (source_large if large else source_quick).append(entry)

    casks = [{"name": n, "reason": "cask_binary_download", "size": "cask"} for n in outdated_c]
    arch = ""
    try:
        arch = os.uname().machine
    except Exception:  # noqa: BLE001
        arch = ""
    return {
        "arch": arch,
        "bottles": bottles,
        "source_quick": source_quick,
        "source_large": source_large,
        "casks": casks,
    }


def load_classify_json(path: str) -> dict[str, Any]:
    with open(path, encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, dict):
        raise ValueError(f"invalid classify cache (not an object): {path}")
    for key in ("bottles", "source_quick", "source_large", "casks"):
        if key not in data or not isinstance(data[key], list):
            data[key] = []
    return data


def write_classify_json(path: str, data: dict[str, Any]) -> None:
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    tmp = f"{path}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=2)
        fh.write("\n")
    os.replace(tmp, path)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--json", action="store_true", help="Print classification JSON to stdout")
    ap.add_argument(
        "--write-json",
        metavar="PATH",
        help="Write classification JSON to PATH (in addition to normal output mode)",
    )
    ap.add_argument(
        "--from-json",
        metavar="PATH",
        help="Load a previously written classification JSON instead of re-querying brew",
    )
    ap.add_argument("--print-bottles", action="store_true")
    ap.add_argument("--print-source", action="store_true")
    ap.add_argument("--print-source-quick", action="store_true")
    ap.add_argument("--print-source-large", action="store_true")
    ap.add_argument("--print-casks", action="store_true")
    args = ap.parse_args()
    try:
        if args.from_json:
            data = load_classify_json(args.from_json)
        else:
            data = classify()
    except KeyboardInterrupt:
        print("\nInterrupted (Ctrl+C). Classification cancelled.", file=sys.stderr)
        return 130
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        print(f"Failed to load classify cache: {exc}", file=sys.stderr)
        return 1

    if args.write_json:
        try:
            write_classify_json(args.write_json, data)
        except OSError as exc:
            print(f"Failed to write classify cache: {exc}", file=sys.stderr)
            return 1

    if args.print_bottles:
        print("\n".join(x["name"] for x in data["bottles"]))
        return 0
    if args.print_source:
        print("\n".join(x["name"] for x in data["source_quick"] + data["source_large"]))
        return 0
    if args.print_source_quick:
        print("\n".join(x["name"] for x in data["source_quick"]))
        return 0
    if args.print_source_large:
        print("\n".join(x["name"] for x in data["source_large"]))
        return 0
    if args.print_casks:
        print("\n".join(x["name"] for x in data["casks"]))
        return 0
    if args.json:
        json.dump(data, sys.stdout, indent=2)
        print()
        return 0

    print("Homebrew outdated classification")
    print(f"  arch: {data.get('arch') or 'unknown'}")
    print()
    print(f"Bottles / pourable formulae ({len(data['bottles'])}) - download only:")
    if not data["bottles"]:
        print("  (none)")
    for x in data["bottles"]:
        print(f"  + {x['name']}")
    print()
    print(f"Casks ({len(data['casks'])}) - binary download (not compiled):")
    if not data["casks"]:
        print("  (none)")
    for x in data["casks"]:
        print(f"  + {x['name']}")
    print()
    print(f"Source build - quick ({len(data['source_quick'])}):")
    if not data["source_quick"]:
        print("  (none)")
    for x in data["source_quick"]:
        print(f"  * {x['name']}")
    print()
    print(f"Source build - large / long ({len(data['source_large'])}):")
    if not data["source_large"]:
        print("  (none)")
    for x in data["source_large"]:
        bdeps = ", ".join(x.get("build_deps") or [])
        extra = f"  [build: {bdeps}]" if bdeps else ""
        print(f"  * {x['name']}{extra}")
    print()
    print("Use: update-packages                 # bottles + casks only")
    print("     update-packages-brew-source --quick")
    print("     update-packages-brew-source --all")
    print("     update-packages-brew-source --large")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        # Safety net for interrupts outside main()'s classify() try block
        # (e.g. during argument parsing or final printing).
        print("\nInterrupted (Ctrl+C).", file=sys.stderr)
        sys.exit(130)
