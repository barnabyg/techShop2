#!/usr/bin/env python3
"""Canonical, non-mutating verification for TechShop2.

Run from the repository root:

    python tools/verify.py

Gates, in order: format check, lint, Godot script compile check,
static analysis (same linter + compile check; no other GDScript
analyser exists upstream), automated headless tests, the Phase 1
gate multi-customer sale proof (scripts/phase1_gate.gd), Readability
Gallery deterministic checks + golden diff (scripts/gallery_verify.gd;
the golden diff skips cleanly with an explicit message when no
approved goldens or no windowed captures exist - headless rendering
cannot capture, see docs/gallery.md), dependency pin check, then
headless import + 30-frame runtime smoke test.

The only files written are the gitignored .godot/ import cache and
nothing else. Environment overrides:

    GODOT_BIN    path to the pinned Godot binary
    GDFORMAT_BIN path to gdformat (default: gdformat on PATH)
    GDLINT_BIN   path to gdlint (default: gdlint on PATH)
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ERROR_MARKERS = ("SCRIPT ERROR", "ERROR:", "Parse Error", "Failed to load")


def run(argv: list[str], label: str) -> tuple[int, str]:
    print(f"\n== {label} ==")
    print(" ".join(argv))
    result = subprocess.run(argv, cwd=ROOT, capture_output=True, text=True)
    output = result.stdout + result.stderr
    if output.strip():
        print(output, end="" if output.endswith("\n") else "\n")
    if result.returncode != 0:
        print(f"FAIL: {label} exited {result.returncode}", file=sys.stderr)
        return result.returncode, output
    for marker in ERROR_MARKERS:
        if marker in output:
            print(f"FAIL: {label} emitted warning/error marker {marker!r}", file=sys.stderr)
            return 1, output
    return 0, output


def require_tool(name: str, env_var: str) -> str:
    path = __import__("os").environ.get(env_var) or shutil.which(name)
    if not path:
        print(
            f"FAIL: {name} not found. Install the pinned version from "
            f"tools/pins.json or set {env_var}.",
            file=sys.stderr,
        )
        sys.exit(1)
    return path


def main() -> int:
    pins = json.loads((ROOT / "tools" / "pins.json").read_text(encoding="utf-8"))
    expected_version = pins["godot"]["version"]
    godot = require_tool("godot", "GODOT_BIN")
    gdformat = require_tool("gdformat", "GDFORMAT_BIN")
    gdlint = require_tool("gdlint", "GDLINT_BIN")

    scripts = sorted(
        [p for p in (ROOT / "scripts").glob("*.gd")]
        + [p for p in (ROOT / "tests").glob("*.gd")]
    )
    script_paths = [str(p.relative_to(ROOT)) for p in scripts]

    # 1. Formatting check (non-mutating).
    rc, _ = run([gdformat, "--check", *script_paths], "format check")
    if rc:
        return rc

    # 2. Lint / style analysis.
    rc, _ = run([gdlint, *script_paths], "lint")
    if rc:
        return rc

    # Prerequisite for gate 3: --check-only resolves global class names
    # (class_name) from the .godot/ cache, which only exists after an
    # import. This writes only the gitignored import cache.
    rc, _ = run(
        [godot, "--headless", "--import", "--path", "."],
        "headless import (global class cache)",
    )
    if rc:
        return rc

    # 3. Compiler / parse check for every script.
    for script in script_paths:
        rc, _ = run(
            [godot, "--headless", "--check-only", "--script", script],
            f"compile check {script}",
        )
        if rc:
            return rc

    # 4. Static bug analysis: gdlint (gate 2) + compile check (gate 3)
    #    cover GDScript; Godot ships no separate static analyser. No
    #    suppression file is used; every diagnostic fails the build.

    # 5. Automated tests.
    rc, _ = run([godot, "--headless", "-s", "tests/run_tests.gd"], "headless tests")
    if rc:
        return rc

    # 5a. Phase 1 gate (issue #16): multi-customer automated sale proof
    #     through the real interact path, including a queued second
    #     customer and a lost outcome.
    rc, _ = run(
        [godot, "--headless", "-s", "scripts/phase1_gate.gd"], "phase 1 gate"
    )
    if rc:
        return rc

    # 5b. Readability Gallery deterministic checks (+ golden diff when
    #     approved goldens and windowed captures are both present).
    #     scripts/gallery_verify.gd exits 0 on a golden-diff skip, so
    #     a headless build with no goldens/captures stays green without
    #     ever claiming a golden-diff PASS.
    rc, _ = run(
        [godot, "--headless", "-s", "scripts/gallery_verify.gd"],
        "gallery deterministic checks",
    )
    if rc:
        return rc

    # 6. Dependency / pin check: binary version must match tools/pins.json.
    rc, output = run([godot, "--version", "--headless"], "dependency pin check")
    if rc:
        return rc
    if expected_version not in output:
        print(
            f"FAIL: Godot version {output.strip()!r} does not match pinned "
            f"{expected_version!r} in tools/pins.json",
            file=sys.stderr,
        )
        return 1

    # 7. Build / runtime validation: headless import, then run the main
    #    scene for 30 frames. Exporting a binary is not validated here:
    #    export templates are a separate ~1.3 GB download and are not
    #    required to run the project; see docs/verification.md.
    rc, _ = run([godot, "--headless", "--import", "--path", "."], "headless import")
    if rc:
        return rc
    rc, _ = run(
        [godot, "--headless", "--path", ".", "--quit-after", "30"],
        "headless runtime smoke test",
    )
    if rc:
        return rc

    print("\nVERIFY PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
