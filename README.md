# COUNT ON-IT

Colony counting for Fiji. Ren Dodge, Ludington Lab.

Two tools, run from the **Plugins ▸ Count-On-It** menu. Croptactular is
retired — straightening and cropping are steps 1 and 2 of Gridiron now; see
`src/retired/`:

| Tool | Does | Version |
|---|---|---|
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

Needs **ImageJ 1.53 or newer** — the tools check on startup and say so rather
than failing part way through. Any operating system; nothing in the macros
assumes one.

That floor is a **claim, not a tested fact**: development and every test run
happen on the bundled 1.54p, and no older build has been tried. The calls most
likely to set the real floor are `String.trim`, `String.join`,
`Dialog.addDirectory`, `Dialog.addToSameRow`, `getValue()` and the four-argument
`setLocation()`. If the suite is ever used outside this lab, either test on 1.53
or raise `coiRequireIJ` to the version actually used.

---

## Using it

### Circus

Setup is two screens, as Gridiron's is, and the plate is laid out the same way
— left at 70% of the screen width, tool windows down the right. Five steps from
one control panel, **OK or Enter** each time:

```
1  put the circle on the plate     cropped to 1.1x it
2  define the smallest colony      OK keeps it; drag an oval to change
3  set the threshold               carries to the next plate
4  correct it by hand              remove outlines first, then add points
5  check it, then choose           continue / redo / save and exit
```

No live steps: nothing here previews as you drag, so every step can use the
panel. Cropping to 1.1× the circle removes the bench and the plate holder
before anything is measured.

**Overruling a verdict — Gridiron only.** Circus has no wells, so nothing to
refuse and nothing to name; the two fields below are on *Gridiron's* step 5 and
are described here because the rest of this section applies to both tools.
Gridiron's step 5 has three fields: *Force to N/A*, *Force to
count*, and *Force to 0*. The third is for a well with something in it that is
not colonies — a smear, a bubble, a scratch — which is a real zero rather than
an N/A or whatever the particles happen to add up to; it stays **countable**
and contributes 0 to the plate total, which is the whole difference from an
N/A. Its particles are repainted as rejected, because a well printed as 0 with
yellow `+` outlines in it is a receipt that contradicts itself. It is applied
last of the three, so a label typed into more than one field reads as empty.
Type well labels the way the receipt names them — `B9 C3`, commas or
spaces, case doesn't matter. These are applied after everything else, so your
word is final, and the results file records which wells you overruled in its
`override` column rather than folding them in silently: a well a person
overruled is a different kind of result from one the rules decided.

A label that isn't a well on this grid is dropped **and reported** on the next
screen. A typo that silently does nothing would be worse than no feature at
all — you would believe a well had been overridden when it had not.

**Remove first, then add.** Selecting an outline to delete it replaces the
multi-point selection, so any points added beforehand are lost. Step 5 says so.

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
| orange | in a well refused as N/A — Gridiron only; keeps its own `+` or `(+n)` label |
| green `+` | added by hand |

The right of the band names the user and when the photograph was taken.

**Settings** are remembered while Fiji stays open and go back to the built-in
defaults after a relaunch — batch entire folder, min size 25, Open iterations 3.

### Gridiron

For plates where the colonies are arrayed in a grid of wells or spots. It
reports a number **per well**, not per plate.

**The screen is laid out for you.** The plate sits on the left at 70% of the
screen width and centred vertically, and the panel, the Threshold window and the ROI Manager go down
the right-hand column, so nothing you operate covers the plate you are reading.

ImageJ reads a tool window's position from its preferences only when the window
is *created*, so Gridiron closes the Threshold window, the ROI Manager and the
Log at the start of a batch and sets their positions before they reopen. If you
move one, it stays where you put it for the rest of that batch.

The board is the **Log** window for a mundane reason: a window made with
`Text Window...` lands wherever ImageJ chooses, usually dead centre over the
plate, and no macro call moves a non-image window. ImageJ only restores a
position for windows it keeps a preference key for, and `log.loc` is one of
them. There are more than the three this once claimed: a real `IJ_Prefs.txt`
also carries `results.loc`, `line.loc`, `fonts.loc`, `b&c.loc`, `cp.loc` and
`debug.loc`, and the suite now uses `results.loc` too. Read the file rather
than assuming the set. Nothing else in the suite prints, so the Log is free — but it
*is* cleared on every update, so anything else in it will go.

Setup is **two screens**: the first holds what changes between batches, and
everything else keeps its remembered value unless you tick *Change the advanced
settings*. The first screen is ten rows, so the OK button stays on a laptop
display.

Gridiron then runs from **one control panel** that steps through the job, in a fixed
position and at a fixed size, carrying the instructions for the step you are
on. **OK or Enter** advances it. The panel is non-blocking, so the image, the
Threshold window and the ROI Manager all stay usable while it is up.

```
1  straighten the plate           turns as you let go; SPACE accepts
2  put the grid on the array      grid follows the box; SPACE accepts
3  define the smallest colony     OK keeps it; drag an oval to change
4  set the threshold              carries to the next plate
5  correct it by hand             remove outlines first, then add points
6  check it, then choose          continue / redo / save and exit
```

**Steps 1 and 2 are live**, and the only two without the control panel. A
dialog pauses the macro while it is open, so nothing can turn or redraw; these
two use the **Log window as an instructions board** instead, which pauses
nothing, and commit on **SPACE**.
Both act on the mouse-*release* edge, so nothing happens under the cursor half
way through a drag.

**Straightening and cropping are part of counting now**, not a separate tool.
Step 1 levels the plate — the image turns **as you release the mouse**, so
your line points *left to right*.

**The turn carries to the next plate.** A batch is one tray photographed over
and over, so the second plate is almost always off by what the first one was
off by. That angle is applied before you see the plate, and the board says so
(*"Carried 2.3 from the last plate"*). Most images then need SPACE alone, and
the rest are corrected from close by rather than from scratch — a line you draw
adds to the carried figure rather than replacing it. It is set on the way out
of the step, so abandoning a plate part way carries nothing forward. Drawing the same edge right-to-left flips it
180, which is the quick way to right an upside-down photograph. An
already-level line, or none at all, turns nothing, so SPACE alone skips it.
Step 2's rectangle then does the cropping.

The plate sits top left at 70% of the screen width, centred vertically.

The image is cropped to the rectangle. It is then downscaled **only if** its
long edge exceeds a ceiling — an advanced setting, 6000 px by default, so it
normally never fires.

A ceiling rather than a target, because resampling costs exactly the detail
that is hardest to spare: halving the long edge halves every colony diameter
and softens every edge before the threshold sees it, which hurts small colonies
surviving the mask and the watershed splitting colonies that touch. Enlarging a
smaller image is worse than useless — no new detail, more pixels to grind
through, and the debris grows with everything else.

The reason to normalise — carrying pixel settings between plates — is handled
instead by measuring the colony on each plate and deriving the gap, the blur
and the Open iterations from it.

A **black margin** is then added with
the row letters down the left and the column numbers across the top. The labels
go up as soon as the grid is applied, so the wells can be named while you are
still working on the plate — which is what the *force this well* fields at step
4 are typed from.

**Everything drawn on the plate scales with its resolution** — band height,
all the type, the grid stroke and the colony outlines. They were sized for a
3000 px image, which was safe while every plate was resized to exactly that;
now that plates keep their own resolution they are multiplied by
`width / 3000`, clamped to a quarter and four times. A receipt therefore reads
the same whatever it was shot at.

The labels are drawn in the overlay, not into the pixels: drawn into the image
they would be thresholded and counted as particles.

**Z-order, and why the counts used to hide.** ImageJ paints the ROI Manager's
*Show All* list **above** the overlay, and nothing reorders those two layers. So
while the manager was drawing the outlines, the per-well counts sat behind them
and a crowded well hid its own number. Once the hand correction is over the
outlines are moved into the overlay with *From ROI Manager* and the manager's
display is switched off — and within a single overlay the order is the order
things were added, so the counts are drawn last and land on top. The manager
still draws the outlines *during* step 5, where you need to click them.

**The photograph is never destroyed.** Thresholding replaces the pixels with a
black-and-white mask, so the segmentation runs on a *copy* that is discarded
afterwards, and the receipt is drawn straight onto the original. A copy is
unavoidable either way — what matters is which one survives.

Steps 5 and 6 carry a **colour legend**, each line written in the colour it
describes. It lists only what the tool actually draws: Circus has no wells, so
no `N/A` and no orange, and its magenta means a reflection off the rim rather
than growth outside a well. The hues are darkened versions of the overlay colours — pure yellow
and pure cyan are unreadable as text on a light dialog — but they are the same
hues in the same order. Every step names the **tool** it has already selected
for you.

Anything typed in *Notes* at step 6 is printed on the band, bottom right of the
receipt, as well as going into the results file. A note too long to fit beside
the filename is truncated with an ellipsis rather than allowed to collide; the
full text is in the CSV either way.

IJ1 cannot change a dialog once it is on screen, so the panel is re-created at
each step rather than updated — which is why every step pads its instructions
to the same number of lines. A dialog's OK answers to Enter natively, which
`isKeyDown()` cannot — it accepts only alt, shift, space and control. That is
why the two steps that cannot use a dialog commit on SPACE instead.

**Steps 1 and 2 are the two without the control panel**, and deliberately. A
dialog pauses the macro while it is open, so nothing can redraw and the grid
could only refresh when you pressed OK. Instead the instructions go in a text
board, which pauses nothing: the loop keeps polling and **the grid follows the
box every time you release the mouse**. It commits on **SPACE** rather than
Enter, which is the price of not having a dialog.

The redraw happens on the mouse-release edge, so the grid never appears under
the cursor half way through a drag. The preview shows the grid only — the row
and column labels belong in the black margin, which does not exist until after
the crop.

The rectangle starts **inset 100 px from every edge and at the array's own
proportion** — `cols:rows`, so the default 8 × 12 tray gives the 4:6 shape you
are looking for — centred in the frame. A full-frame box put its handles on the
edge of the image where they are awkward to grab, and said nothing about the
shape being aimed at. A box you adjust carries to the next image, so the seed
shape only matters for the first one.

The arithmetic is `gridSeedBox`, split out from the drawing so it can be
tested: a frame too small to take the inset keeps a usable box rather than
collapsing, and a nonsense proportion falls back to square rather than dividing
by zero.

**Gap 0.005, border 1 px.** The gap is a *fraction of the array width*, not an
absolute: a plate photographed closer has the same gap as a proportion and a
quite different one in pixels, so a fixed figure is right only for the plate it
was set on. At a 3000 px array, 0.005 is 15 px.

The border was wide when cropping was a separate tool and the frame could still
hold plate rim; step 2 crops to the array now, so 1 px is just the grid line.
The gap stays, because growth *between* wells belongs to neither of them.

They decide what is counted, not just what is drawn: a particle must fall
inside a drawn well rectangle, so growth in a gap or in the border belongs to
no well and is counted nowhere. That is a useful second line against plate-rim
debris, but **not the first one** — the smallest-colony size is. `coiCellRect`
is the one definition of where a well is, used both to draw the grid and to
decide membership, so what you see outlined is exactly what is counted.

Wells too merged to count report **`N/A`** — see *How the counting works*
below for the rule and the two settings behind it.

If a well is refused that you wanted counted, or counted that you wanted
refused, the two figures the rule divides are in every row of the results:

```python
df["merged_share"] = df.merged_blobs / df.particles.clip(lower=1)
df.sort_values("merged_share")[["well", "colonies", "particles", "merged_blobs"]]
```

Row labels run A to P, so at most 16 rows and 26 columns.

---

## How the counting works

**You tell it what a colony is; it does not guess.** The *smallest colony* size
is the single most important setting, and the easiest to get wrong by typing.
Step 3 offers it on **every plate**: OK or Enter keeps the current figure, or
drag an oval over the smallest thing you would call a colony on that plate and
it is measured directly.

Colony size varies from plate to plate as much as it does across one, so a
batch mixing a sparse plate with a confluent one should not share a figure
measured on whichever came first. Where nothing has changed the step costs one
keypress.

**If colonies you can see are not being counted, this is the first thing to
check — it is an *area*, not a diameter.** A colony 25 px across is about 490
px of area and passes a 300 px minimum; one 15 px across is about 175 and is
dropped silently.

### Smoothing is scaled to the colony

The blur and the Open both act on the **binary mask**, so they add and remove a
fixed number of pixels at every edge — drastic for a small colony, trivial for
a large one. Sigma 2 and three Open iterations round the edges of a 300 px
colony nicely and erase a 25 px one outright.

Both are therefore scaled to the smallest-colony size, on *radius* rather than
area since blur and erosion are lengths:

```
smallest colony 300 px  ->  sigma 2.0, Open 3     (the original settings)
                100 px  ->  sigma 0.9, Open 1
                 25 px  ->  no blur,   Open 0
```

So *Open iterations* in the advanced screen is the value at a 300 px colony,
not an absolute. Tell the tool your colonies are small and it stops smoothing
them away.

That one number does two jobs: anything smaller is not a colony and counts
nothing, and nothing smaller can contribute to the colony *scale*.

**The scale is the median area of the round colonies** at or above that size —
median, not mean, so a minority of junk cannot move it. Everything else follows:

- **shape decides before size.** A particle round enough to be a colony stays
  one colony until it is 4× the scale, because colonies vary in size and two
  that have merged are rarely round;
- a particle that is **not** round is one colony below 1.5× the scale, and is
  divided above that;
- with nothing round enough to measure, **nothing is divided** — every particle
  big enough to be a colony counts as exactly one.

Why shape comes first: area goes as the *square* of diameter, so a colony only
a quarter wider than the median is already 1.6× its area. Judged on size alone
that was reported as **two** — red `(+2)` on plainly single colonies, while
merged pairs the watershed had split read correctly as 1 + 1.

Both halves matter. Six test plates failed because the old rule inferred
everything from the particles it was given and had no notion of what a colony
is: debris off the plate rim is round, so on a sparse plate the debris *was* the
scale, and the plate's one real colony came back as 5. And anything not
perfectly round was divided however small it was, so a slightly oval colony was
never allowed to be 1.

The scale is reported with every plate — `plate_scale_colonies` and
`plate_scale_median_area`. **A total resting on one or two particles is worth a
second look.**

Colony size also varies well to well: colonies with room grow large, crowded
ones stay small. The default **same well** mode sizes each well's clumps
against that well's own typical colony, and **one round colony is enough** —
the plate median is only a fallback for a well with nothing round in it at all.

The cost of that is a lone "colony" which is really a merged pair: it doubles
that well's scale and halves its clump estimates. Debris can no longer do this
(it is below the minimum colony size) but a merged pair can. Raise *round
colonies needed* to 2 or 3 if a well's count looks halved.

Two rules 2beta applied invisibly are **gone**, not exposed as options — both
made the counter guess where it had no basis to. It divided a clump by a
*larger than typical* colony with a standard deviation subtracted, which read a
blob of four as 2; and it discarded anything not round and smaller than the
smallest round colony whatever your Min Size said, which is why small colonies
vanished unexplained. There is now one estimator and one size rule, so a
faithful 2beta comparison is no longer possible from the dialog.

### Wells too merged to count — `N/A`

A confluent well has no colony boundaries left in it, so dividing its area by a
typical colony is arithmetic on a number that stopped meaning anything. Such a
well reports `N/A`, contributes nothing to the plate total, and its particles
are drawn orange.

What decides it is the **shape** of the growth, not how much there is and not
how many pieces the watershed made. Six plates were needed to establish that:

| | few large separate colonies | a dense confluent mass | one smooth lawn |
|---|---|---|---|
| coverage | middling | high | high |
| pieces | few | **many** (watershed cuts it up) | few |
| **piece shape** | **round** | **irregular** | **irregular** |
| verdict | count | refuse | refuse |

Coverage cannot separate those columns, and piece count fails in both
directions — large separate colonies are few pieces and perfectly countable,
while a lawn is cut into dozens and looks busy. Shape does separate them:
colonies that merely touch cut into *round* pieces, a lawn cuts into irregular
ones, and a lawn's pieces are each much larger than one colony. So:

```
a merged mass  =  not round  AND  more than 6x one colony
a well is N/A  =  more than half its growth area is merged mass
                   (or ragged: below the minimum circularity)
```

The bar was a hidden 3, which is too low to mean "merged" — a clump of four
colonies is 4× one colony, and dividing exactly that kind of clump is what the
counter is *for*. At 3, a well of ordinary clumps came out mostly merged and
was refused. Both numbers are now settings; either at 0 switches the rule off.

### Wells one colony has grown out to fill

A second rule, independent of shape, because such growth is usually **round**
and the merged-mass rule never sees it: a spot that has grown out to fill its
well is not a colony count of 1. Its colonies merged into one body before
anyone could count them, and reporting 1 is worse than reporting nothing.

```
a well is N/A  =  any ONE piece covers more than 0.15 of the well
```

**Measured on footprint, not area, so rings are caught.** An overgrown spot
often thresholds as a *ring* — the rim takes the stain and the flat centre does
not. Its area is then only the annulus, small enough to pass a share test,
while the thing itself fills the well. Solidity is area over convex area, so
area ÷ solidity gives back the disc the ring encloses, and that is what the
share is measured on. A ring with the middle 80% hollow has an area of 0.36 of
its disc and a solidity of 0.36 — judged on area it slips through, judged on
footprint it does not.

Every row records `largest_footprint_share` — exactly the figure the rule is
thresholded against — so if a well is judged wrongly you can read off where the
threshold should sit instead of guessing:

```python
df.sort_values("largest_footprint_share")[["well", "colonies", "largest_footprint_share"]]
```

The share is measured against the well's **drawn rectangle**, so edge and
corner wells — which take the border inset on one or two sides — are smaller
than the middle ones and are judged against their own area. 0 switches it off.

**Max size**, on the advanced screen, is a third. A piece above it is not a
colony, so it counts nothing and does not affect the scale, and the well it is
in reports `N/A`. Before 3.0.2 such a piece was dropped before counting, so a
well holding only a lawn read 0. *Infinity* means no maximum.

There is also a plain ceiling — **reject a well above this many colonies**,
default **35**, on the first screen rather than the advanced one because it is
a property of the assay rather than a tuning knob. A count of 60 in one spot of
a 96-well array is a measurement of a lawn, not of colonies. `Force to count`
at step 5 overrules it for any well you disagree about, and 0 switches it off.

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
timestamp, tool, version, image, capture_time, colonies, changes, particles,
plate_x, plate_y, plate_w, plate_h, plate_mm, threshold_low, threshold_high,
method, channel, min_size, max_size, min_circ, max_aspect, mean_circ,
open_iterations, auto_colonies, manual_added, clump_mode,
scale_particles, scale_min_area, scale_median_area, scale_max_area,
largest_clump, rim_streaks, receipt, username, login, notes
```

`colonies` is the final number; `auto_colonies` is what the tool made of it
before any hand correction.

With *Method* set to **label only** Circus counts nothing: it crops to the
circle, stamps the band *Not counted*, and takes a note. It writes
`Circus-labels_YYYYMMDD-HHMMSS.csv` instead, one row per plate, and adds
`-label` to the image name.

Gridiron writes **one** file per run:

- `Gridiron-wells_YYYYMMDD-HHMMSS.csv` — one row per well per plate. Written as
  each plate is accepted, so an interrupted batch still leaves its finished
  plates on disk.

With *Method* set to **grid only** nothing is counted: the plate is straightened,
cropped, gridded and stamped with the band, then step 3 of 3 takes a note or
starts the plate over. It writes `Gridiron-grids_YYYYMMDD-HHMMSS.csv` instead,
one row per plate, and adds `-grid` to the image name so a counted receipt of
the same plate is never overwritten.

### Traceability

- **`username`** is typed on the first screen. The last one is remembered, a
  relaunch included, and it is printed on every receipt.
- **`login`** is the computer account, recorded beside it because a remembered
  name is easily left standing for the next person.
- **`capture_time`** is the photograph's own `DateTimeOriginal`, read from JPEG,
  TIFF or PNG metadata. Not the plain `DateTime` tag, which editors rewrite,
  nor the file's date, which copying changes: with no capture time it says
  `not available`.
- **`changes`** is what the correction step altered: `A1: 0 -> N/A` in the
  well's own row for Gridiron, `14 -> 15 (2 added, 1 removed)` for a Circus
  plate. Reasons go in `notes`. A pass that was redone is not recorded.
- **A receipt is never written over.** Counting a plate again saves `-2`, `-3`
  and so on, and `receipt` says which belongs to the row.

This supports a lab that needs traceable records. It is not a 21 CFR Part 11
audit trail: the files can be edited, and access control is the lab's.

**Which columns it has is yours to choose.** The advanced screen is followed by
a second short screen of checkboxes, one per column. Eight are ticked by
default — `image`, `capture_time`, `well`, `colonies`, `changes`, `username`,
`login`, `notes` — which is what a counting run
is actually for; everything else is provenance, there when it is wanted. The
choice is remembered like any other setting.

Header and row are built from the same ordered list through the same mask, so
they cannot drift apart, and the order is always the list's rather than the
order you ticked them in. Unticking everything falls back to the defaults:
a file with no columns is not a result.

The 2beta-style matrix file — wells down, images across — is **gone**. It could
only be written once the batch was over, which is exactly when a crash loses
it, and one row per well reshapes into that layout in a line:

```python
df.pivot(index="well", columns="image", values="colonies")
```

Per well, the file can record `colonies` (a number, or `N/A`), `countable`
(the same fact as 0/1, so a numeric read needs no string handling —
`df[df.countable == 1].colonies.astype(int)`), `auto_colonies` (what a refused
well *would* have reported, kept rather than thrown away), `particles`,
`merged_blobs`, `well_scale_colonies` (how many round colonies set that well's
scale) and `largest_clump`. `particles_outside_wells` is per plate: how many
fell in a gap, in the border, or off the grid. **A well whose count rests on one
round colony is worth a second look** — the inspect dialog names the thinnest
well on each plate for exactly that reason.

2beta instead wrote the strings `N/A` or `E3` into wells it judged suspect — too
full, too little round area, a mean colony ten times the plate's — which put
text where a number was expected. Gridiron always reports a number and puts the
evidence beside it.

---

## Working on the code

```
src/COILib.ijm          the shared library - the only copy of each helper
src/Circus.ijm          tool bodies, logic only
src/Gridiron.ijm
src/retired/            kept in the tree, out of the build and the menu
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

`build.py` fails the build on the IJ1 traps below, each of which reached a
real plate before being understood. They share a cause: the macro language
decides how to parse an expression from how it starts, and gives no useful error
when it guesses wrong.

```ijm
notAFunction()                         // an undefined identifier is reported
                                       // at RUN time too; build.py knows
                                       // ImageJ's own function names, read
                                       // out of ij-*.jar
f(a, b, c)                             // wrong argument count is reported at
                                       // RUN time, and only when the line
                                       // executes - so in a GUI-bound
                                       // function it surfaces on a real plate
is = 3;   round = 4;   split = 5;      // IJ1 built-ins. Assigning to one
                                       // shadows the function: `round` broke
                                       // round(), `is` broke getDimensions
                                       // with "Variable expected" at the
                                       // CALLER's line
Dialog.getNumber()                     // pops the next number in the order the
                                       // fields were ADDED, not where they sit
                                       // in the dialog. Insert a field in the
                                       // middle and every later retrieval of
                                       // that type silently shifts by one.
run("Rotate... ", "angle=angle ...")   // variables are NOT substituted in
                                       // option strings - the command gets the
                                       // literal text and falls back to a
                                       // remembered value, silently
f(a >= b)                              // a comparison as an ARGUMENT:
                                       // "')' expected". `if` and `while` take
                                       // a condition; a call does not. Caught
                                       // only after it had cost two runs.
seedAngle = applied;                   // inside a function this makes a LOCAL
                                       // variable unless the name was declared
                                       // with `var`. Reading a plain top-level
                                       // variable works, so it looks fine. NOT
                                       // caught by the linter.
a[i] = b[i] == 1;                      // a comparison assigned into an array
                                       // ELEMENT stops the macro. Assigned to
                                       // a plain variable it is fine.
newArray(strfn(), "a")                 // a string-returning function in
                                       // newArray's FIRST slot is parsed
                                       // numerically. A later slot is fine.
v = strfn() + "a"                      // an expression that STARTS with a
if(strfn() == "S")                     // string-returning user function is
return strfn() + "a"                   // parsed numerically:
takes(strfn() + "a")                   // "Numeric return value expected"

t += userfn()                          // "'=' expected" - a bare call is not
                                       // accepted after a compound assignment
return userfn()                        // a return expression is parsed in
                                       // NUMERIC mode, so a string gives
                                       // "Numeric return value expected" and
                                       // an array "Array expected" - reported
                                       // at the CALLER's line
```

Write them as `"angle=" + angle`, `"" + strfn() + "a"` (or assign first),
`t = t + userfn()`, and `v = userfn(); return v;`.

Three more the linters do **not** catch, found by the tests. Each is silent or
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
split(s, ",")[2]              // IJ1 will not take an index on a call.
                              // Assign first.
```

### Two limitations of the tests

The test files get the same static checks as the tools — they have had both an
arity bug and a built-in used as a variable, and in a test those surface as a
confusing failure rather than an obvious one.

**A function with an early return has a branch the suite may never enter.**
`coiRecall` returns early on a fresh launch, and in a headless run every launch
is a fresh one — so the line below that early return had never executed, in the
suite or in use, until it failed on a second run in Fiji. It is now exercised
in both states by clearing `COI_FRESH` between calls. Adding a linter rule was
the smaller half of that fix.



**IJ1 parses a function body only when it is called**, so a function no test
exercises is a function never syntax-checked — a green test run does not mean
the code parses. `run_tests.py` prints the functions nothing exercises after every run, for the
library and for each tool. Gridiron's own functions are spliced out of
`src/Gridiron.ijm` at a `//@@FUNCS_BELOW@@` marker so the definitions under test
are the ones the tool ships, not copies. Those remaining all need a GUI (the ROI
Manager, the Toolbar, the Overlay display) and can only be checked by running the
tools in Fiji.

### Known gaps

- The old-versus-new count comparison on real plates was never done, and the
  2beta options it needed have since been removed as wrong. The six test plates
  in `DOCUMENTATION/WF-Claude-Notebook.txt` are the record of what was checked
  instead.
- The diffuse spreading growth and fine speckle on some plates never reach the
  threshold at all, so no rule downstream can see them. Not yet decided whether
  they should be caught.
- Gridiron's hand-correction path (`coiCellTotalsFromRois`, `coiMarkColonies`,
  `coiSumRoiLabels`) cannot be tested headlessly: the ROI Manager is a window
  and throws `java.awt.HeadlessException`. Check it in Fiji by deleting an
  outline and adding a point, and confirming the right wells change.
- On a dense plate, colonies that have grown together are not always split by
  the watershed. The clump estimate is a fallback for that, not a fix.
