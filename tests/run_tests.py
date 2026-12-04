#!/usr/bin/env python3
"""
Run the COILib unit tests in headless Fiji.

    python3 tests/run_tests.py

Inlines src/COILib.ijm into tests/COILib_test.ijm the same way build.py does,
runs it through Fiji with no display, and exits non-zero if any check failed.
Only the pure helpers are covered — the interactive loops need a human in Fiji.
"""

import re
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
FIJI = Path("/Applications/Fiji.app/Contents/MacOS/ImageJ-macosx")
MARKER = "//@@COILIB@@"

# Fiji's own stack traces and JRE chatter drown the test output.
NOISE = re.compile(r"^\s+at |Unable to locate a Java Runtime|java\.com|^\s*$")


def main():
    lib = (ROOT / "src" / "COILib.ijm").read_text(encoding="utf-8")
    test = (HERE / "COILib_test.ijm").read_text(encoding="utf-8")
    if MARKER not in test:
        sys.exit(f"no {MARKER} in the test file")

    if not FIJI.exists():
        sys.exit(f"Fiji not found at {FIJI}")

    with tempfile.TemporaryDirectory() as tmp:
        macro = Path(tmp) / "run.ijm"
        macro.write_text(
            test.replace(MARKER, lib, 1) + '\neval("script","java.lang.System.exit(0);");\n',
            encoding="utf-8",
        )
        proc = subprocess.run(
            [str(FIJI), "--headless", "--console", "-macro", str(macro)],
            capture_output=True, text=True, timeout=600,
        )

    output = "\n".join(
        line for line in (proc.stdout + proc.stderr).split("\n") if not NOISE.match(line)
    )
    print(output)

    # IJ1 parses a function body only when it is CALLED, so a function the suite
    # never exercises is never syntax-checked either - three parse errors have
    # reached the GUI that way. Name the untested ones rather than let the gap
    # sit invisible behind a green run.
    lib = (ROOT / "src" / "COILib.ijm").read_text(encoding="utf-8")
    defined = re.findall(r"^function\s+(\w+)\s*\(", lib, re.M)
    uncalled = [f for f in defined if not re.search(rf"\b{f}\s*\(", test.replace(f"function {f}(", ""))]
    if uncalled:
        print("\nNOT EXERCISED BY THESE TESTS (so not parse-checked either):")
        for f in sorted(uncalled):
            print("   " + f)
        print("These are only checked when Fiji runs them.")

    if "ALL" in output and "PASSED" in output:
        return 0
    print("\n--- tests did not report a clean pass ---")
    return 1


if __name__ == "__main__":
    sys.exit(main())
