# Retired

Not built and not installed — `build.py` globs `src/*.ijm`, which does not
recurse, so anything here is out of the menu while staying in the tree.

## Croptactular (retired 2026-12-04)

Straightening and cropping became steps 1 and 2 of Gridiron, so running a
separate tool over the same folder was busywork. The straighten logic lives in
`straightenPanel()` in `src/Gridiron.ijm` — ported, not rewritten, including
the direction-flips-180 behaviour, the short-line guard and the line flattening.

**Circus has no straighten step of its own.** If a circular plate needs
levelling, that is the gap this left. Either move this file back to `src/` and
rebuild, or give Circus its own straighten panel.
