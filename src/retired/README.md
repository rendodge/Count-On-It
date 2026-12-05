# Retired

Not built and not installed — `build.py` globs `src/*.ijm`, which does not
recurse, so anything here is out of the menu while staying in the tree.

## Croptactular (retired 2026-12-04)

Straightening and cropping became steps 1 and 2 of Gridiron, so running a
separate tool over the same folder was busywork. The straighten logic lives in
`straightenPanel()` in `src/Gridiron.ijm` — ported, not rewritten, including
the direction-flips-180 behaviour, the short-line guard and the line flattening.

Circus has no straighten step and does not need one: its plates are round, so
there is no orientation to correct. Nothing was lost by retiring this.

To bring it back anyway, move the file up to `src/` and rebuild — the glob
there is not recursive, which is the whole mechanism.
