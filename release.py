#!/usr/bin/env python3
"""Assemble the folder that gets sent to other people, and zip it.

    python3 release.py

Produces  release/COUNT-ON-IT-<version>/   and  release/COUNT-ON-IT-<version>.zip

    COUNT-ON-IT-3.0.0/
        README-FIRST.txt          install sheet, version stamped in
        COUNT-ON-IT-Manual.pdf    the manual
        Count-On-It/              <- the folder they drag into Fiji's plugins/
            Circus_.ijm
            Gridiron_.ijm

Everything here is derived: the macros come from build.py, the install sheet
from docs/README-FIRST.txt, the manual from docs/manual.html. release/ is not
in git for that reason - rebuild it rather than editing it, since anything
changed in place is lost on the next run.

The build runs first and its lint has to pass, so a release can never be cut
from source that would not install.
"""

import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DIST = ROOT / "dist"
DOCS = ROOT / "docs"
OUT = ROOT / "release"

MANUAL_PDF = ROOT / "COUNT-ON-IT-Manual.pdf"
MANUAL_HTML = DOCS / "manual.html"

# The two built macros, under the names Fiji needs. build.py adds the trailing
# underscore; keep these as the names it produces, not as the source stems.
MACROS = ["Circus_.ijm", "Gridiron_.ijm"]


def version() -> str:
    """The one definition of the version is coiVersion() in the library."""
    src = (ROOT / "src" / "COILib.ijm").read_text(encoding="utf-8")
    m = re.search(r'function\s+coiVersion\s*\(\s*\)\s*\{\s*return\s+"([^"]+)"', src)
    if not m:
        sys.exit("could not read the version out of src/COILib.ijm")
    return m.group(1)


def build() -> None:
    """Rebuild dist/. Its lint failing has to fail the release too."""
    print("building...")
    r = subprocess.run([sys.executable, "build.py"], cwd=ROOT)
    if r.returncode != 0:
        sys.exit("\nbuild failed - nothing assembled")


def check_manual_is_current() -> None:
    """A PDF older than its source means someone edited the HTML and did not
    reprint it. Refuse rather than ship last week's instructions."""
    if not MANUAL_PDF.exists():
        sys.exit(f"missing {MANUAL_PDF.name} - print it from docs/manual.html first")
    if MANUAL_HTML.exists() and MANUAL_HTML.stat().st_mtime > MANUAL_PDF.stat().st_mtime:
        sys.exit(
            f"{MANUAL_HTML.name} is newer than {MANUAL_PDF.name}.\n"
            "Reprint it, then re-run:\n\n"
            '  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" '
            "--headless --no-pdf-header-footer \\\n"
            f'      --print-to-pdf="{MANUAL_PDF}" "file://{MANUAL_HTML}"'
        )


def assemble(v: str) -> Path:
    folder = OUT / f"COUNT-ON-IT-{v}"
    if folder.exists():
        shutil.rmtree(folder)
    plugin_dir = folder / "Count-On-It"
    plugin_dir.mkdir(parents=True)

    for name in MACROS:
        src = DIST / name
        if not src.exists():
            sys.exit(f"missing {src} - did the build produce it?")
        shutil.copy2(src, plugin_dir / name)
        print(f"  Count-On-It/{name}")

    shutil.copy2(MANUAL_PDF, folder / MANUAL_PDF.name)
    print(f"  {MANUAL_PDF.name}")

    sheet = (DOCS / "README-FIRST.txt").read_text(encoding="utf-8")
    (folder / "README-FIRST.txt").write_text(
        sheet.replace("@VERSION@", v), encoding="utf-8"
    )
    print("  README-FIRST.txt")
    return folder


def zip_up(folder: Path) -> Path:
    """Zip with the version folder as the top level, so unzipping never
    scatters files into whatever directory they were in."""
    # Not with_suffix(".zip"): the version makes "3.0.0" look like a suffix to
    # it, and COUNT-ON-IT-3.0.0 comes back out as COUNT-ON-IT-3.0.zip.
    archive = folder.parent / (folder.name + ".zip")
    if archive.exists():
        archive.unlink()
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as z:
        for p in sorted(folder.rglob("*")):
            if p.name == ".DS_Store":
                continue
            z.write(p, p.relative_to(folder.parent))
    return archive


def main() -> None:
    v = version()
    build()
    check_manual_is_current()
    print(f"\nassembling COUNT-ON-IT-{v}")
    folder = assemble(v)
    archive = zip_up(folder)
    kb = archive.stat().st_size / 1024
    print(f"\n  {folder}")
    print(f"  {archive}  ({kb:.0f} KB)")
    print("\nSend the .zip. The recipient drags the Count-On-It folder inside it")
    print("into Fiji.app/plugins/ and uses Help > Refresh Menus.")


if __name__ == "__main__":
    main()
