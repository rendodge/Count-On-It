#!/usr/bin/env python3
"""
Run the COUNT ON-IT unit tests in headless Fiji.

    python3 tests/run_tests.py

Two suites:

  COILib_test.ijm     the shared library's pure helpers
  Gridiron_test.ijm   Gridiron's own functions

Both carry a //@@COILIB@@ marker and get src/COILib.ijm spliced in, the same way
build.py does. Gridiron_test.ijm additionally carries //@@TOOLFUNCS@@ and gets
everything after //@@FUNCS_BELOW@@ in src/Gridiron.ijm spliced in, so the
definitions under test are the ones the tool ships rather than copies of them.

Exits non-zero if any suite fails. Only the pure helpers are covered - the
interactive loops need a human in Fiji.
"""

import re
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
MARKER = "//@@COILIB@@"
TOOLFUNCS = "//@@TOOLFUNCS@@"
FUNCS_BELOW = "//@@FUNCS_BELOW@@"

sys.path.insert(0, str(ROOT))
from build import (find_fiji, fiji_launcher,          # noqa: E402  (shared)
                   lint_call_arity, lint_reserved_names)

# Fiji's own stack traces and JRE chatter drown the test output.
NOISE = re.compile(r"^\s+at |Unable to locate a Java Runtime|java\.com|^\s*$")

# Which .ijm each suite's functions come from, for the splice and for the
# coverage report below.
SUITES = [
    ("COILib_test.ijm", None),
    ("Gridiron_test.ijm", "Gridiron.ijm"),
]


def tool_functions(name: str) -> str:
    """Everything after the FUNCS_BELOW marker in a tool's source."""
    text = (ROOT / "src" / name).read_text(encoding="utf-8")
    if FUNCS_BELOW not in text:
        sys.exit(f"src/{name}: no {FUNCS_BELOW} marker")
    return text.split(FUNCS_BELOW, 1)[1]


def run_suite(launcher: Path, suite: str, lib: str, extra: str) -> str:
    test = (HERE / suite).read_text(encoding="utf-8")
    if MARKER not in test:
        sys.exit(f"{suite}: no {MARKER}")
    body = test.replace(MARKER, lib, 1)
    if extra:
        if TOOLFUNCS not in body:
            # Appending is equivalent: IJ1 reads every definition before it runs
            # the first statement, so where they sit in the file does not matter.
            body = body + "\n" + extra
        else:
            body = body.replace(TOOLFUNCS, extra, 1)

    with tempfile.TemporaryDirectory() as tmp:
        macro = Path(tmp) / "run.ijm"
        macro.write_text(
            # eval("script") needs a JavaScript engine; run("Quit") is the
            # fallback for a Fiji that has none.
            body + '\neval("script","java.lang.System.exit(0);");\nrun("Quit");\n',
            encoding="utf-8",
        )
        proc = subprocess.run(
            [str(launcher), "--headless", "--console", "-macro", str(macro)],
            capture_output=True, text=True, timeout=600,
        )
    return "\n".join(
        line for line in (proc.stdout + proc.stderr).split("\n") if not NOISE.match(line)
    )


def uncalled(defined_in: str, exercised_by: str) -> list:
    defined = re.findall(r"^function\s+(\w+)\s*\(", defined_in, re.M)
    return [
        f for f in defined
        if not re.search(rf"\b{f}\s*\(", exercised_by.replace(f"function {f}(", ""))
    ]


def main():
    lib = (ROOT / "src" / "COILib.ijm").read_text(encoding="utf-8")

    app = find_fiji()
    launcher = fiji_launcher(app) if app else None
    if launcher is None:
        sys.exit("Could not find Fiji. Set COI_FIJI to the path of Fiji.app.")

    failed = False
    gaps = []

    # The test files get the same static checks the tools do. They have had
    # both of these bugs - a call with one argument too many, and a built-in
    # name used as a variable - and in a test the symptom is a confusing
    # failure rather than an obvious one.
    for suite, tool in SUITES:
        body = (HERE / suite).read_text(encoding="utf-8")
        spliced = body.replace(MARKER, lib, 1)
        if tool:
            spliced += "\n" + tool_functions(tool)
        bad = lint_call_arity(spliced, suite) + lint_reserved_names(spliced, suite)
        if bad:
            print(f"--- static problems in {suite} ---")
            for b in bad:
                print("  " + b)
            failed = True
    for suite, tool in SUITES:
        extra = tool_functions(tool) if tool else ""
        output = run_suite(launcher, suite, lib, extra)
        print(f"===== {suite} " + "=" * (60 - len(suite)))
        print(output)
        if not ("ALL" in output and "PASSED" in output):
            failed = True
            print(f"--- {suite} did not report a clean pass ---")

        source = extra if extra else lib
        test_text = (HERE / suite).read_text(encoding="utf-8")
        gaps += [(tool or "COILib.ijm", f) for f in uncalled(source, test_text)]

    # IJ1 parses a function body only when it is CALLED, so a function no suite
    # exercises is never syntax-checked either - three parse errors have reached
    # the GUI that way. Name the gaps rather than let them sit behind a green run.
    if gaps:
        print("\nNOT EXERCISED BY THESE TESTS (so not parse-checked either):")
        for where, f in sorted(set(gaps)):
            print(f"   {where:<16} {f}")
        print("These are only checked by running the tools in Fiji.")

    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
