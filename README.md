# COUNT ON-IT

Colony counting for Fiji. Ren Dodge, Ludington Lab.

Three tools, run from the **Plugins ▸ Count-On-It** menu:

| Tool | Does | Version |
|---|---|---|
| **Croptactular** | Straighten and crop plate photographs, ready for the counters | 3 |
| **Circus** | Count colonies on circular plates | 3 |
| **Gridiron** | Count colonies arrayed in a rectangular grid, well by well | 3 |

The 2beta macros are still installed alongside the rewritten ones so the two can
be compared on the same plates. They appear in the menu as *Circus 2beta* and so
on.

---

## Installing

Copy the built `.ijm` files into Fiji:

```
Fiji.app/plugins/Count-On-It/
```

and restart Fiji, or use **Help ▸ Refresh Menus**. A `.ijm` file in the plugins
folder becomes a menu entry named after the file, so nothing else is needed.

Needs **ImageJ 1.53 or newer** (`String.trim`, `String.join` and
`Dialog.addDirectory` do not exist before that). The tools check on startup and
say so rather than failing part way through. Any operating system; nothing in
the macros assumes one.

---

## Using it

### Croptactular

Per image: draw a line along a straight edge, **SPACE**; adjust the crop
rectangle, **SPACE**. **SHIFT** adds a note. The previous image's line and
rectangle are loaded each time, so SPACE alone accepts them unchanged.

The image turns so your line ends up pointing **left to right**, so the
direction matters: draw the same edge right-to-left and the plate flips 180°,
which is the quick way to right an upside-down photograph. A vertical line turns
it 90°.

### Circus

Set the parameters once; they apply to every plate in the batch and are recorded
with every count. Per plate: put the circle on the plate, **OK**; set the
threshold, **OK**; correct the selection by hand if you need to, **OK**; then
Continue, Redo, or Save and exit.

Once the circle is set the image is cropped to 1.1× it, so the bench and the
plate holder are gone before anything is measured.

**Correcting a plate by hand.** To remove an outline, click it (or its row in
the ROI Manager) and press Delete there. To add a colony the tool missed, mark
it with the **multi-point tool**. Added colonies are drawn in green. The total
is rebuilt from what is in the ROI Manager when you press OK.

**What the colours mean on the receipt:**

| | |
|---|---|
| yellow `+` | one colony |
| red `(+n)` | a clump the counter estimated as *n* colonies |
| cyan `-` | a particle rejected as too small or too elongated |
| magenta `~` | discarded — a reflection off the plate rim (Circus), or in no well at all (Gridiron) |
| orange `#` | in a well refused as too full to count — Gridiron only |
| green `+` | added by hand |

**Settings** are remembered while Fiji stays open and go back to the built-in
defaults after a relaunch — batch entire folder, min size 25, Open iterations 3.

### Gridiron

For plates where the colonies are arrayed in a grid of wells or spots. It
reports a number **per well**, not per plate.

Per plate: put the rectangle round the whole grid — the wells preview inside it
as you size the box — **SPACE**; set the threshold, **OK**; correct by hand,
**OK**; then Continue, Redo, or Save and exit. The image is cropped to the
rectangle, so the grid is the whole frame before anything is measured.

The rectangle defaults to the **whole image**, since Croptactular has already
straightened and cropped each plate — SPACE alone accepts it. A box you adjust
carries to the next image.

**Gap and border decide what is counted, not just what is drawn.** A particle
must fall inside a drawn well rectangle; anything in a gap, in the border, or
off the grid belongs to no well and is counted nowhere. `coiCellRect` is the one
definition of where a well is, used both to draw the grid and to decide
membership, so what you see outlined is exactly what is counted.

**A well too full to count reports `N/A`.** A confluent well has no colony
boundaries left inside it, so dividing its area by a typical colony is
arithmetic on a number that stopped meaning anything. Gridiron refuses rather
than guesses, and such a well contributes nothing to the plate total.

The test is **how much of the well is covered, by how few blobs**. Neither
figure works alone: twelve separate colonies and three merged lawns reach the
same coverage, and a nearly empty well has few blobs and counts perfectly well.
What separates them is how much of the well each blob covers on average.

```
coverage 0.30 over 11 blobs -> 0.027 each   a dozen colonies    countable
coverage 0.30 over  3 blobs -> 0.100 each   three merged lawns  N/A
```

Two settings, either of which can be 0 to switch the rule off:

- **minimum coverage** (default 0.15) — a floor, so one roomy colony in an
  otherwise empty well is not called confluent on the strength of being a
  single blob.
- **maximum average blob share** (default 3.5% of the well).

Coverage is measured **in pixels**, not by adding up particle areas, because a
lawn that has run across several wells covers all of them though its centroid
is in only one. Refused wells read `N/A` in orange and their particles are drawn
orange with a `#`.

Those two defaults are a starting point, not a measurement. Every row records
`well_coverage` and `particles` — the two figures the refusal is decided from —
so a finished run tells you where to put the thresholds:

```python
df["share"] = df.well_coverage / df.particles.clip(lower=1)
df.sort_values("share")[["well", "well_coverage", "particles", "share"]]
```

Read down that until the wells stop being countable by eye, and set the
threshold there.

The counting is Circus's, shared and unchanged: `coiCountColonies()` runs over
the whole plate at once, so the colony scale and the clump arithmetic are
identical, and the per-particle results are only gathered into wells afterwards.
There is no rim rejection — a rectangular plate has no circular rim for a streak
to follow, so Open iterations is what removes thin reflections here.

Row labels run A to P, so at most 16 rows and 26 columns.

---

## How the counting works

Particles round enough to be single colonies set the scale: their mean area is
what the tool believes one colony to be. Anything larger is divided by that
scale to estimate how many colonies the clump holds.

Everything follows from that scale, so it is reported with every plate —
`scale_particles` and the min/mean/max area of the particles that set it. **A
total resting on one or two small particles is worth a second look**: if what
set the scale was not really a colony, every clump estimate inherits the
mistake.

Colony size is not uniform across a crowded plate: colonies with room grow
large, crowded ones stay small. One mean for the whole plate is then wrong in
both directions — clumps in the crowded middle are divided by an inflated mean
and read low, clumps at the sparse edge read high. The default **local** mode
divides the plate into a grid and takes a typical colony from each part
separately, falling back to the plate mean where a cell holds too few colonies
to trust.

Two rules that 2beta applied invisibly are now choices in the dialog:

- **Clump estimate.** 2beta divided a clump by a *larger than typical* colony
  and subtracted a standard deviation first, which made obvious clumps read low.
  The default now divides by the typical colony area.
- **Small particles.** 2beta discarded anything not round and smaller than the
  smallest round colony, regardless of your Min Size. That is now off by
  default; your Min Size is the size filter.

Both defaults therefore differ from 2beta. To compare the two versions fairly,
set them back.

### Reflections off the rim

A reflection is as bright as a colony and can be the same size, so neither the
threshold nor a size filter separates them. Two things do:

- **Open iterations** removes anything narrower than roughly twice the setting,
  however long it runs. Reflections are a few pixels wide; colonies are not.
- **Discard streaks that follow the rim** removes particles that are near the
  edge, elongated, *and* running along the local tangent. A round colony on the
  rim fails the second test and is kept, which is the point.

Discarded streaks are removed before counting, so they cannot set the colony
scale.

The defaults lean towards **rejecting too much rather than too little**, on the
view that a missed colony can be added back by hand but a false one has to be
spotted first. To reject still more rim material: raise Open iterations, *lower*
the elongation threshold (a lower bar means stubbier streaks still qualify), or
raise the angle tolerance. To protect genuine colonies on the rim, move them the
other way.

---

## Output

Per run, in the folder you choose:

- one receipt JPEG per plate, named after the image plus the suffix
- `Circus-counts_YYYYMMDD-HHMMSS.csv` — a fresh file each run, so a second pass
  never overwrites the first

The counts file records the result **and every setting that produced it**:

```
timestamp, tool, version, image, colonies, particles,
plate_x, plate_y, plate_w, plate_h, plate_mm, threshold_low, threshold_high,
method, channel, min_size, max_size, min_circ, max_aspect, mean_circ,
open_iterations, auto_colonies, manual_added, clump_mode, drop_small,
scale_particles, scale_min_area, scale_mean_area, scale_max_area,
largest_clump, rim_streaks, notes
```

`colonies` is the final number; `auto_colonies` is what the tool made of it
before any hand correction.

Gridiron writes two files per run instead of one:

- `Gridiron-wells_YYYYMMDD-HHMMSS.csv` — **one row per well per plate**, with
  the settings on every row. Written as each plate is accepted, so an
  interrupted batch still leaves its finished plates on disk. This is the one to
  read into pandas.
- `Gridiron-matrix_YYYYMMDD-HHMMSS.csv` — 2beta's layout, wells down and images
  across, for reading and for pasting into a notebook. It can only be written
  once the batch is over, since each image is a column, so a crash loses it
  while the long file survives.

Per well, the long file records `colonies` (a number, or `N/A`), `countable`
(the same fact as 0/1, so a numeric read needs no string handling —
`df[df.countable == 1].colonies.astype(int)`), `auto_colonies` (what a refused
well *would* have reported, kept rather than thrown away), `particles`,
`well_coverage`, `well_scale_colonies` (how many round colonies set that well's
scale) and `largest_clump`. `particles_outside_wells` is per plate: how many
fell in a gap, in the border, or off the grid. **A well whose count rests on one round colony is worth a
second look** — the inspect dialog names the thinnest well on each plate for
exactly that reason.

2beta instead wrote the strings `N/A` or `E3` into wells it judged suspect — too
full, too little round area, a mean colony ten times the plate's — which put
text where a number was expected. Gridiron always reports a number and puts the
evidence beside it.

---

## Working on the code

```
src/COILib.ijm          the shared library - the only copy of each helper
src/Croptactular.ijm    tool bodies, logic only
src/Circus.ijm
src/Gridiron.ijm
build.py                assembles, lints and installs
tests/COILib_test.ijm   the shared library's pure helpers
tests/Gridiron_test.ijm Gridiron's own functions, spliced from src/
dist/                   built output, not in git - rebuild it
```

IJ1 has no `import`, so each tool carries a `//@@COILIB@@` marker and `build.py`
splices the library in at that point. Every shipped `.ijm` is therefore a single
self-contained file while there is still only one copy of each helper in source.
**Edit `src/`, never `dist/` or the copy in Fiji** — both are overwritten.

```bash
python3 build.py              # build into dist/ and lint
python3 build.py --install    # ...and copy into Fiji
python3 tests/run_tests.py    # run the tests headless
```

Fiji is found automatically in the usual place for your operating system. If
yours is elsewhere, set `COI_FIJI=/path/to/Fiji.app` or pass `--fiji`.

### The linters

`build.py` fails the build on three IJ1 parsing traps, each of which reached a
real plate before being understood. They share a cause: the macro language
decides how to parse an expression from how it starts, and gives no useful error
when it guesses wrong.

```ijm
run("Rotate... ", "angle=angle ...")   // variables are NOT substituted in
                                       // option strings - the command gets the
                                       // literal text and falls back to a
                                       // remembered value, silently
v = strfn() + "a"                      // an expression that STARTS with a
if(strfn() == "S")                     // string-returning user function is
return strfn() + "a"                   // parsed numerically:
takes(strfn() + "a")                   // "Numeric return value expected"

t += userfn()                          // "'=' expected" - a bare call is not
                                       // accepted after a compound assignment
```

Write them as `"angle=" + angle`, `"" + strfn() + "a"` (or assign first), and
`t = t + userfn()`.

Four more the linters do **not** catch, found by the tests. Each is silent or
misleading rather than loud, so they are worth knowing by heart:

```ijm
if(c >= 0 && counts[c] > n)   // && does NOT short-circuit. counts[-1] is
                              // evaluated anyway: "Index (-1) out of range".
                              // Nest the ifs.
return userfn()               // an ARRAY does not reliably survive this.
                              // Assign it, then return the variable.
v = "" + a + b + c            // with a, b, c numeric this ADDS. The leading
                              // "" does not carry along the expression.
newArray(n)                   // n ZEROS, not one element holding n.
                              // newArray(-50) is a negative array size.
f(x >= 0)   split(s, ",")[2]  // IJ1 takes neither a comparison as an argument
                              // nor an index on a call. Assign first.
```

### A limitation of the tests

**IJ1 parses a function body only when it is called**, so a function no test
exercises is a function never syntax-checked — a green test run does not mean
the code parses. `run_tests.py` prints the functions nothing exercises after every run, for the
library and for each tool. Gridiron's own functions are spliced out of
`src/Gridiron.ijm` at a `//@@FUNCS_BELOW@@` marker so the definitions under test
are the ones the tool ships, not copies. Those remaining all need a GUI (the ROI
Manager, the Toolbar, the Overlay display) and can only be checked by running the
tools in Fiji.

### Known gaps

- Croptactular overwrites a single `Croptactular-receipt.csv` each run, where
  the counters write a fresh file per run.
- The old-versus-new count comparison on real plates has not been done for
  either counter. To compare fairly, set the clump estimate back to the 2beta
  option and tick the drop-small box, so only the fixed `Analyze Particles`
  filter differs.
- Gridiron's hand-correction path (`coiCellTotalsFromRois`, `coiMarkColonies`,
  `coiSumRoiLabels`) cannot be tested headlessly: the ROI Manager is a window
  and throws `java.awt.HeadlessException`. Check it in Fiji by deleting an
  outline and adding a point, and confirming the right wells change.
- On a dense plate, colonies that have grown together are not always split by
  the watershed. The clump estimate is a fallback for that, not a fix.
