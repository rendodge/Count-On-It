// Unit tests for COILib. Headless-safe: nothing here needs a window.
//
//   python3 tests/run_tests.py
//
// Exercises the pure helpers only. The interactive loops (straightenStep,
// cropStep) cannot be tested this way and must be checked by hand in Fiji.

//@@COILIB@@

var FAILED = 0;
var RAN = 0;

function check(label, got, want){
	RAN = RAN + 1;
	if("" + got == "" + want){
		print("  ok    " + label);
	} else {
		print("  FAIL  " + label + "   got <" + got + ">  want <" + want + ">");
		FAILED = FAILED + 1;
	}
}

print("COILib " + coiVersion() + " tests");

// -- file recognition ---------------------------------------------------------
check("jpg accepted",        coiIsImage("plate.jpg"),   1);
check("JPG accepted",        coiIsImage("plate.JPG"),   1);
check("tiff accepted",       coiIsImage("plate.tiff"),  1);
check("png accepted",        coiIsImage("plate.png"),   1);
check("txt rejected",        coiIsImage("notes.txt"),   0);
check("folder rejected",     coiIsImage("subdir/"),     0);
check("no extension",        coiIsImage("README"),      0);

// The v2 bug: counted in one pass, copied in another with a different list.
// Start from an empty directory so the run is repeatable. File.saveString is
// used rather than File.open because File.open refuses a non-text extension
// that already exists, which made this test pass once and fail afterwards.
tmp = coiEnsureDir(getDirectory("temp") + "coitest/");
stale = getFileList(tmp);
for(i = 0; i < stale.length; i++) dummy = File.delete(tmp + stale[i]);

File.saveString("", tmp + "a.jpg");
File.saveString("", tmp + "b.png");
File.saveString("", tmp + "c.TIFF");
File.saveString("", tmp + "d.txt");
found = coiImageList(tmp);
check("image list length", found.length, 3);
empties = 0;
for(i = 0; i < found.length; i++){ if(found[i] == "") empties++; }
check("no empty slots", empties, 0);

// -- directory paths ----------------------------------------------------------
// Dialog.addDirectory returns raw text with no trailing separator; getDirectory
// returns one. Without normalising, dir + filename concatenates into nonsense.
sep = File.separator;
check("adds separator",   coiDirPath("/a/b"),        "/a/b" + sep);
check("keeps separator",  coiDirPath("/a/b" + sep),  "/a/b" + sep);
check("trims spaces",     coiDirPath("  /a/b  "),    "/a/b" + sep);
check("empty stays empty", coiDirPath(""),           "");
check("spaces are empty",  coiDirPath("   "),        "");

// -- this launch of Fiji ------------------------------------------------------
// Each test run is a new JVM, so the first call must report a fresh launch,
// and it must be stable afterwards (the answer is cached - asking twice and
// getting different answers would reset half a dialog).
check("a new JVM is a fresh launch", coiFreshLaunch(), 1);
check("the answer is stable", coiFreshLaunch(), 1);

// On a fresh launch the built-in default wins over anything remembered.
coiPrefSet("testkey", 999);
check("fresh launch ignores the remembered value", coiRecallNum("testkey", 7), 7);
check("fresh launch ignores remembered text", coiRecall("testkey2", "builtin"), "builtin");

// ...but the value really is in Prefs, and would be used in a continuing
// session. Proven by reading it directly rather than through coiRecall.
check("the remembered value is still there", coiPrefGetNum("testkey", 0), 999);

// -- which ImageJ is this -----------------------------------------------------
// getVersion() is "1.54p" on plain ImageJ and "2.16.0/1.54p" on Fiji, where
// the leading number is Fiji's own - a naive parseFloat gets Fiji's version,
// or NaN, and would gate on the wrong thing.
v = coiIJVersion();
runningOk = (v >= 1.5 && v < 3);
check("ImageJ version parses to something sane", runningOk, 1);
notFiji = (v < 2);
check("version is not Fiji's own", notFiji, 1);

// -- keeping and scattering by flag -------------------------------------------
vals  = newArray(10, 20, 30, 40);
flags = newArray(0, 1, 0, 1);          // 1 = a rim reflection, dropped
kept  = coiKeepWhereZero(vals, flags);
check("kept values", String.join(kept, ","), "10,30");
back  = coiScatterWhereZero(newArray(7, 9), flags);
check("scattered back into place", String.join(back, ","), "7,0,9,0");

allFlagged = coiKeepWhereZero(vals, newArray(1, 1, 1, 1));
check("everything flagged keeps nothing", allFlagged.length, 0);
emptyVals = coiKeepWhereZero(newArray(0), flags);
check("an empty values array stays empty", emptyVals.length, 0);
noneFlagged = coiKeepWhereZero(vals, newArray(0, 0, 0, 0));
check("nothing flagged keeps everything", String.join(noneFlagged, ","), "10,20,30,40");

// -- a fresh file per run -----------------------------------------------------
stamp = coiFileStamp();
check("file stamp length", lengthOf(stamp), 15);          // YYYYMMDD-HHMMSS
check("file stamp has no colon", indexOf(stamp, ":"), -1);
check("file stamp has no space", indexOf(stamp, " "), -1);
check("file stamp separator", substring(stamp, 8, 9), "-");

utmp = coiEnsureDir(getDirectory("temp") + "coiuniq/");
ustale = getFileList(utmp);
for(i = 0; i < ustale.length; i++) dummy = File.delete(utmp + ustale[i]);

first = coiUniquePath(utmp, "run", ".csv");
check("first path is the plain one", first, utmp + "run.csv");
File.saveString("x", first);
second = coiUniquePath(utmp, "run", ".csv");
check("second path avoids the first", second, utmp + "run-2.csv");
File.saveString("x", second);
third = coiUniquePath(utmp, "run", ".csv");
check("third path avoids both", third, utmp + "run-3.csv");

// -- arrays -------------------------------------------------------------------
a = newArray("x", "y", "z");
check("indexOf first",   coiIndexOf(a, "x"),  0);
check("indexOf last",    coiIndexOf(a, "z"),  2);
check("indexOf absent", coiIndexOf(a, "q"), -1);   // v2 returned 0 here
n = newArray(1, 2, 3, 4);
check("sum",  coiSum(n),  10);
check("mean", coiMean(n), 2.5);

// -- angles -------------------------------------------------------------------
check("level line",      d2s(coiNormalizeAngle(coiLineAngle(0, 50, 100, 50)), 2), "0.00");
check("tilt L->R",       d2s(coiNormalizeAngle(coiLineAngle(0, 53, 100, 50)), 2), "1.72");
check("tilt R->L same",  d2s(coiNormalizeAngle(coiLineAngle(100, 50, 0, 53)), 2), "1.72");
check("180 folds to 0",  d2s(coiNormalizeAngle(180), 2), "0.00");
check("270 folds to -90", d2s(coiNormalizeAngle(270), 2), "-90.00");
check("91 folds",        d2s(coiNormalizeAngle(91), 2), "-89.00");
check("358.3 folds",     d2s(coiNormalizeAngle(358.3), 2), "-1.70");

// Croptactular uses the raw 0-360 angle, so direction is meaningful: an edge
// drawn right-to-left asks for a 180 flip.
check("backwards level line is 180", d2s(coiLineAngle(100, 50, 0, 50), 2), "180.00");
check("backwards tilt is ~181.7",    d2s(coiLineAngle(100, 50, 0, 53), 2), "181.72");

// ...which makes the flattened line critical: if the line left on screen after
// a 180 flip still read as 180, the image would flip back and forth for ever.
fl = coiFlattenLine(100, 50, 0, 50);
check("flatten reverses a backwards line", "" + fl[0] + "," + fl[2], "0,100");
check("flattened backwards line reads 0",
      d2s(coiLineAngle(fl[0], fl[1], fl[2], fl[3]), 2), "0.00");
fl = coiFlattenLine(0, 50, 100, 53);
check("flatten levels a forwards line",
      d2s(coiLineAngle(fl[0], fl[1], fl[2], fl[3]), 2), "0.00");

// REGRESSION, found by RD in the GUI: an upward vertical line rotated for ever.
// x1 == x2, so a flatten built from x1/x2 gave a zero-length line, and
// coiLineAngle calls that 90 (dx is 0, so it takes the PI/2 branch). It read as
// 90 again on the next poll and rotated again. The flatten must keep the LENGTH.
check("zero-length line reads as 90", d2s(coiLineAngle(7, 7, 7, 7), 2), "90.00");
check("vertical line reads as 90",    d2s(coiLineAngle(50, 200, 50, 100), 2), "90.00");

fl = coiFlattenLine(50, 200, 50, 100);          // upward vertical, length 100
check("flattened vertical is not zero-length",
      d2s(coiLineLength(fl[0], fl[1], fl[2], fl[3]), 0), "100");
check("flattened vertical reads 0",
      d2s(coiLineAngle(fl[0], fl[1], fl[2], fl[3]), 2), "0.00");

fl = coiFlattenLine(50, 100, 50, 200);          // downward vertical
check("flattened downward vertical reads 0",
      d2s(coiLineAngle(fl[0], fl[1], fl[2], fl[3]), 2), "0.00");

fl = coiFlattenLine(9, 9, 9, 9);                // degenerate click
check("flattened click is still horizontal",
      d2s(coiLineAngle(fl[0], fl[1], fl[2], fl[3]), 2), "0.00");

check("line length 3-4-5", d2s(coiLineLength(0, 0, 3, 4), 1), "5.0");
check("click length is 0", d2s(coiLineLength(5, 5, 5, 5), 1), "0.0");

// -- csv ----------------------------------------------------------------------
check("csv plain",       coiCsvEscape("abc"),       "abc");
check("csv comma",       coiCsvEscape("a,b"),       "\"a,b\"");
check("csv quote",       coiCsvEscape("say \"hi\""), "\"say \"\"hi\"\"\"");
csv = tmp + "t.csv";
coiCsvStart(csv, "one,two");
coiCsvAppend(csv, "1,2");
coiCsvAppend(csv, "3,4");
lines = split(File.openAsString(csv), "\n");
check("csv rows", lines.length, 3);
check("csv header", lines[0], "one,two");

// -- wells --------------------------------------------------------------------
check("well A1", coiWellLabel(0, 0),  "A1");
check("well B7", coiWellLabel(1, 6),  "B7");
check("well H12", coiWellLabel(7, 11), "H12");

// -- resize -------------------------------------------------------------------
newImage("landscape", "8-bit black", 1000, 500, 1);
coiResizeLongEdge(400);
getDimensions(w, h, c, s, fr);
check("landscape resized", "" + w + "x" + h, "400x200");
close();

newImage("portrait", "8-bit black", 500, 1000, 1);
coiResizeLongEdge(400);
getDimensions(w, h, c, s, fr);
check("portrait rotated to landscape", "" + w + "x" + h, "400x200");
close();

// -- rebuilding the total from ROI labels -------------------------------------
// After the operator deletes or adds outlines by hand, the plate total is
// rebuilt from the labels rather than from the original counts array, which no
// longer lines up with the ROI manager.
check("plus is one colony", coiCountFromLabel("+"), 1);
check("clump of three", coiCountFromLabel("(+3)"), 3);
check("clump of twelve", coiCountFromLabel("(+12)"), 12);
check("rejected is none", coiCountFromLabel("-"), 0);
check("rim reflection is none", coiCountFromLabel("~"), 0);
check("unnamed is none", coiCountFromLabel("0042-0123"), 0);
check("empty is none", coiCountFromLabel(""), 0);
check("malformed clump is none", coiCountFromLabel("(+abc)"), 0);

// -- the two rules v2 applied invisibly ---------------------------------------
ones = newArray(1, 1, 1);

// Why a blob plainly holding four colonies was reported as 2: v2 divides a big
// clump by (max + mean) / 2 - a LARGER than typical colony - after subtracting
// a standard deviation. circAreas = [80,120]: mean 100, sd 28.2843, MLG 110.
//   2beta:   round((500 - 28.2843) / 110) = 4
//   typical: round(500 / 100)              = 5
check("2beta divides clumps by a large colony",
      counted(newArray(80,120,500), newArray(0.9,0.9,0.4), ones), "1,1,4");
check("typical divides by the mean colony",
      countedTypical(newArray(80,120,500), newArray(0.9,0.9,0.4), ones), "1,1,5");

// Why small colonies vanish: v2 drops anything not round that is smaller than
// the smallest round colony, whatever Min Size said. 40 is below the smallest
// round colony (80), so 2beta zeroes it; keeping it counts it as one.
check("2beta drops the small particle",
      counted(newArray(80,120,40), newArray(0.9,0.9,0.4), ones), "1,1,0");
check("keeping small particles counts it",
      countedKeepSmall(newArray(80,120,40), newArray(0.9,0.9,0.4), ones), "1,1,1");

// -- a colony scale that varies across the plate ------------------------------
// Real plates have a size gradient: colonies with room grow large, crowded ones
// stay small. One mean for the whole plate is then wrong in both directions.
//
// This plate has small colonies (area 100) on the left and large ones (400) on
// the right, and one clump on each side. Each clump is three colonies of its
// own local size: 300 on the left, 1200 on the right.
// All eight sit in the TOP half, so a 2x2 grid separates them left from right
// and nothing straddles a cell boundary.
gx = newArray( 50, 100, 150,  50,   850, 900, 950, 850);
gy = newArray( 50,  60,  70,  80,    50,  60,  70,  80);
ga = newArray(100, 100, 100, 300,   400, 400, 400, 1200);
gc = newArray(0.9, 0.9, 0.9, 0.4,   0.9, 0.9, 0.9, 0.4);
gs = newArray(1, 1, 1, 1, 1, 1, 1, 1);

// One mean for the whole plate is (100+100+100+400+400+400)/6 = 250.
//   left clump  300 / 250 = 1   (should be 3)
//   right clump 1200 / 250 = 5  (should be 3)
whole = coiCountColonies(ga, gc, gs, 0.85, 9, "typical", false, newArray(0));
check("one plate-wide scale undercounts the small side", whole[3], 1);
check("one plate-wide scale overcounts the large side", whole[7], 5);

// Two cells across: left colonies average 100, right average 400.
local = coiLocalColonyAreas(ga, gc, gx, gy, 0.85, 2, 2, 2, 0, 0, 1000, 500);
check("local scale on the small side", local[3], 100);
check("local scale on the large side", local[7], 400);

near = coiCountColonies(ga, gc, gs, 0.85, 9, "local", false, local);
check("local scale counts the small clump", near[3], 3);
check("local scale counts the large clump", near[7], 3);

// A cell with too few round colonies to trust falls back to the plate mean
// rather than inventing a scale from one particle.
sparse = coiLocalColonyAreas(ga, gc, gx, gy, 0.85, 2, 2, 99, 0, 0, 1000, 500);
check("too few per cell falls back to the plate mean", sparse[0], 250);

check("cell index top left", coiCellIndex(10, 10, 2, 2, 0, 0, 1000, 500), 0);
check("cell index top right", coiCellIndex(900, 10, 2, 2, 0, 0, 1000, 500), 1);
check("cell index bottom left", coiCellIndex(10, 400, 2, 2, 0, 0, 1000, 500), 2);
check("cell index clamps outside", coiCellIndex(-50, 9999, 2, 2, 0, 0, 1000, 500), 2);

// Gridiron's cells are the wells of the plate, so the grid is NOT square. The
// 8 x 12 numbering runs left to right then top to bottom, as the well labels do.
check("8x12 cell A1",  coiCellIndex(5,   5,   12, 8, 0, 0, 1200, 800), 0);
check("8x12 cell A12", coiCellIndex(1195, 5,  12, 8, 0, 0, 1200, 800), 11);
check("8x12 cell B1",  coiCellIndex(5,   105, 12, 8, 0, 0, 1200, 800), 12);
check("8x12 cell H12", coiCellIndex(1195, 795, 12, 8, 0, 0, 1200, 800), 95);
// The origin is honoured: Circus passes the plate's bounding box, Gridiron 0,0.
check("offset origin", coiCellIndex(105, 105, 2, 2, 100, 100, 200, 200), 0);
check("offset origin far cell", coiCellIndex(295, 295, 2, 2, 100, 100, 200, 200), 3);

// -- where a well actually is --------------------------------------------------
// coiCellRect is the ONE definition, used both to draw the grid and to decide
// which particles are in it, so what is outlined is what gets counted.
// A 2 x 2 grid on a 100 x 100 frame, gap 10, border 20:
//   column 0 spans x 20 .. 45   (border in, half the gap out)
//   column 1 spans x 55 .. 80
r00 = coiCellRect(0, 0, 2, 2, 10, 20, 0, 0, 100, 100);
check("cell rect x", r00[0], 20);
check("cell rect y", r00[1], 20);
check("cell rect width", r00[2], 25);
check("cell rect height", r00[3], 25);
r11 = coiCellRect(1, 1, 2, 2, 10, 20, 0, 0, 100, 100);
check("far cell rect x", r11[0], 55);
check("far cell rect width", r11[2], 25);
// No gap, no border: the cells tile the frame exactly.
tile = coiCellRect(1, 1, 2, 2, 0, 0, 0, 0, 100, 100);
check("no insets tiles the frame", "" + tile[0] + "," + tile[2], "50,50");

// -- which well a particle is in -----------------------------------------------
// The rule the plate image forced: growth in a gap, in the border, or off the
// grid belongs to NO well. Clamping it to the nearest one credited border
// growth and stray colonies below the last row to wells they were not in.
ax = newArray(30, 60, 50,  5, 95, 30);
ay = newArray(30, 60, 30, 30, 95, 50);
//              A1   B2  gap  border  outside  gap
owned = coiAssignCells(ax, ay, 2, 2, 10, 20, 0, 0, 100, 100);
check("inside the first well", owned[0], 0);
check("inside the last well", owned[1], 3);
check("in the gap belongs to no well", owned[2], -1);
check("in the border belongs to no well", owned[3], -1);
check("past the border belongs to no well", owned[4], -1);
check("in the horizontal gap belongs to no well", owned[5], -1);

// With no gap and no border every particle lands in a well.
tight = coiAssignCells(ax, ay, 2, 2, 0, 0, 0, 0, 100, 100);
outs = 0;
for(i = 0; i < tight.length; i++){ if(tight[i] < 0) outs++; }
check("no insets means nothing is excluded", outs, 0);

// -- gathering per-particle results into wells --------------------------------
// A 2 x 2 grid. Four particles, one per well, plus a second in the first well
// and one that belongs to no well at all.
pv = newArray(1, 3, 5, 7, 2, 99);
pc = newArray(0, 1, 2, 3, 0, -1);
sums = coiCellSums(pv, pc, 4);
check("cell sums first well",  sums[0], 3);
check("cell sums second well", sums[1], 3);
check("cell sums third well",  sums[2], 5);
check("cell sums fourth well", sums[3], 7);
check("cell sums length", sums.length, 4);
check("a particle in no well is counted nowhere", coiSum(sums), 18);

maxes = coiCellMaxima(pv, pc, 4);
check("cell maxima keeps the largest clump", maxes[0], 2);
check("cell maxima elsewhere", maxes[3], 7);
check("cell maxima ignores the homeless particle", maxes[0], 2);

// An empty plate gives a zero for every well, not an empty array: Gridiron
// writes a row per well whatever happened.
none = coiCellSums(newArray(0), newArray(0), 96);
check("no particles still gives every well", none.length, 96);
check("no particles sums to zero", coiSum(none), 0);

// How much evidence each well's scale rests on: how many of its particles were
// round enough to be single colonies.
ind = coiIndicator(newArray(0.9, 0.4, 0.86, 0.85), 0.85);
// Checked one at a time: "" + a + b + c is added NUMERICALLY by IJ1.
check("indicator above threshold", ind[0], 1);
check("indicator below threshold", ind[1], 0);
check("indicator just above", ind[2], 1);
check("indicator is strict at the threshold", ind[3], 0);

// -- refusing a well that is too full to count ---------------------------------
// The distinction that matters, and the one coverage alone cannot make: a
// crowded but RESOLVED well against a confluent one. Both reach the same
// coverage; what separates them is how much of the well each blob covers.
//
//   0.30 over 11 blobs -> 0.027 each, a dozen separate colonies: countable
//   0.30 over  3 blobs -> 0.100 each, three merged masses:       refused
cov   = newArray(0.30, 0.30, 0.05, 0.90, 0.14, 0.15);
blobs = newArray(11,   3,    1,    0,    1,    1);
full  = coiFlagFullWells(cov, blobs, 0.15, 0.035);
check("crowded but resolved is countable", full[0], 0);
check("same coverage from few blobs is refused", full[1], 1);
check("a sparse well is never refused", full[2], 0);
check("covered with nothing resolved in it is refused", full[3], 1);
// The coverage floor is what stops one roomy colony in an empty well - a single
// blob, so a high share - from being called confluent. It is a floor, not a
// threshold on its own: at the floor the share still has to fail.
check("below the coverage floor is kept", full[4], 0);
check("at the coverage floor the share still decides", full[5], 1);

// Either setting at 0 turns the whole rule off, so nothing is ever refused.
offA = coiFlagFullWells(cov, blobs, 0, 0.035);
offB = coiFlagFullWells(cov, blobs, 0.15, 0);
check("zero coverage floor disables the rule", coiSum(offA), 0);
check("zero share disables the rule", coiSum(offB), 0);

// Local scale from a ready-made assignment, which is how Gridiron gets its
// wells. A particle with no well still contributes to the plate mean and
// receives it, since dropping it would move the scale for everything else.
ba = newArray(100, 100, 400, 400, 1000);
bc = newArray(0.9, 0.9, 0.9, 0.9, 0.9);
bo = newArray(0, 0, 1, 1, -1);
byCell = coiLocalAreasByCell(ba, bc, bo, 2, 0.85, 2);
// A particle with no well must not be used to INDEX the per-well arrays: IJ1
// evaluates both sides of &&, so a guard like `c >= 0 && counts[c] > n` dies on
// counts[-1]. This fixture has one, so the check is that it runs at all.
check("by-cell scale, first well",  byCell[0], 100);
check("by-cell scale, second well", byCell[2], 400);
check("homeless particle gets the plate mean", byCell[4], 400);

// Well-local clump scale: the SAME call Circus makes, with the well grid
// instead of a coarse square one. Left column colonies average 100, right 400.
wa = newArray(100, 100, 100, 300,   400, 400, 400, 1200);
wc = newArray(0.9, 0.9, 0.9, 0.4,   0.9, 0.9, 0.9, 0.4);
wx = newArray(10, 20, 30, 25,   900, 910, 920, 915);
wy = newArray(10, 10, 10, 10,   10,  10,  10,  10);
wells = coiLocalColonyAreas(wa, wc, wx, wy, 0.85, 2, 1, 2, 0, 0, 1000, 500);
check("well-local scale, left well",  wells[3], 100);
check("well-local scale, right well", wells[7], 400);

// -- how the scale was set ----------------------------------------------------
// A plate of rim reflections counted as dozens of colonies because a few
// fragments passed the roundness test and defined what "one colony" meant.
// The counter cannot tell a fragment from a colony, so it reports how thin the
// evidence was and leaves the judgement to the operator.
sc = coiCountColonies(newArray(100,100,100,900), newArray(0.9,0.9,0.9,0.3), newArray(1,1,1,1), 0.85, 2.5, "large", true, newArray(0));
check("scale particle count reported", COI_SCALE_N, 3);
check("scale mean area reported", COI_SCALE_MEAN, 100);
check("scale min area reported", COI_SCALE_MIN, 100);
check("scale max area reported", COI_SCALE_MAX, 100);

sc = coiCountColonies(newArray(500,900), newArray(0.9,0.3), newArray(1,1), 0.85, 2.5, "large", true, newArray(0));
check("thin scale is visible", COI_SCALE_N, 1);

sc = coiCountColonies(newArray(300,400), newArray(0.2,0.3), newArray(1,1), 0.85, 2.5, "large", true, newArray(0));
check("no scale at all", COI_SCALE_N, 0);

// -- reflections off the plate rim --------------------------------------------
// Plate centre (500,500), radius 400. The rim band is the outer 80%.
// ImageJ ellipse angles are anticlockwise from the x-axis with y upwards, so
// at 3 o'clock the rim runs vertically (90 deg) and at 12 o'clock horizontally.
check("tangent at 3 o'clock is vertical", d2s(coiTangentAngle(900, 500, 500, 500), 1), "90.0");
check("tangent at 12 o'clock is horizontal", d2s(coiTangentAngle(500, 100, 500, 500), 1), "0.0");
check("tangent at 9 o'clock is vertical", d2s(coiTangentAngle(100, 500, 500, 500), 1), "90.0");

check("angle gap is undirected", d2s(coiAngleGap(10, 170), 1), "20.0");
check("angle gap caps at 90", d2s(coiAngleGap(0, 90), 1), "90.0");
check("angle gap of equal lines", d2s(coiAngleGap(45, 45), 1), "0.0");

// One elongated streak lying along the rim at 3 o'clock, and a round colony
// right beside it. Only the streak should be flagged.
fx = newArray(900, 905);        // both out at the rim
fy = newArray(500, 460);
fa = newArray(6.0, 1.1);        // streak is elongated, colony is not
fang = newArray(90, 90);        // both "pointing" along the tangent
flags = coiFlagRimStreaks(fx, fy, fa, fang, 500, 500, 400, 0.8, 2.0, 25);
check("streak along the rim is flagged", flags[0], 1);
check("round colony on the rim is kept", flags[1], 0);

// newArray(900) makes NINE HUNDRED ZEROS, not a one-element array - a single
// numeric argument is a length in IJ1. These tests need one-element arrays.
function arr1(v){ a = newArray(1); a[0] = v; return a; }

// An elongated particle at the rim pointing ACROSS it is not a reflection.
flags = coiFlagRimStreaks(arr1(900), arr1(500), arr1(6.0), arr1(0),
                          500, 500, 400, 0.8, 2.0, 25);
check("elongated but radial is kept", flags[0], 0);

// The same streak in the middle of the plate is not a rim artefact.
flags = coiFlagRimStreaks(arr1(520), arr1(500), arr1(6.0), arr1(90),
                          500, 500, 400, 0.8, 2.0, 25);
check("streak in the centre is kept", flags[0], 0);

// Just inside the band edge, and just outside it.
flags = coiFlagRimStreaks(arr1(500+319), arr1(500), arr1(6.0), arr1(90),
                          500, 500, 400, 0.8, 2.0, 25);
check("inside the rim band boundary is kept", flags[0], 0);
flags = coiFlagRimStreaks(arr1(500+321), arr1(500), arr1(6.0), arr1(90),
                          500, 500, 400, 0.8, 2.0, 25);
check("outside the rim band boundary is flagged", flags[0], 1);

// A streak at 12 o'clock runs horizontally.
flags = coiFlagRimStreaks(arr1(500), arr1(100), arr1(6.0), arr1(0),
                          500, 500, 400, 0.8, 2.0, 25);
check("streak at the top of the plate is flagged", flags[0], 1);

// -- opening away thin reflections --------------------------------------------
// A colony and a reflection off the plate rim are equally bright, so no
// threshold separates them. They differ in WIDTH, and an Open deletes anything
// narrower than its structuring element however long it runs.
function objectPixels(v){
	n = 0; getDimensions(w, h, c, s, f);
	for(y = 0; y < h; y++){ for(x = 0; x < w; x++){ if(getPixel(x, y) == v) n++; } }
	return n;
}
newImage("reflect", "8-bit black", 400, 200, 1);
setForegroundColor(255, 255, 255);
makeOval(40, 80, 30, 30);         run("Fill", "slice");   // colony, 30 px across
makeRectangle(100, 95, 280, 4);   run("Fill", "slice");   // reflection, 4 px wide
run("Select None");
setThreshold(128, 255);
setOption("BlackBackground", false);
run("Convert to Mask");
obj = getPixel(55, 95);
pxBefore = objectPixels(obj);
coiOpenAway(3);
pxAfter = objectPixels(obj);
// IJ1 will not take a bare comparison as a call argument - assign it first.
bothPresent = (pxBefore > 1500);
streakGone  = (pxAfter < 900);
colonyKept  = (pxAfter > 600);
check("streak and colony both present before", bothPresent, 1);
check("streak gone after Open", streakGone, 1);
check("colony survives Open", colonyKept, 1);
coiOpenAway(0);                                            // must be a no-op
check("zero iterations changes nothing", objectPixels(obj), pxAfter);
close();

// -- grid ---------------------------------------------------------------------
newImage("grid", "8-bit black", 1200, 800, 1);
makeRectangle(100, 100, 960, 640);
Overlay.remove;
b = coiDrawGrid(8, 12, 10, 30, "cyan");
check("grid cell count", Overlay.size, 96);
check("grid returns bounds", "" + b[0] + "," + b[1] + "," + b[2] + "," + b[3], "100,100,960,640");
check("selection restored", selectionType(), 0);
close();

// -- colony counting ----------------------------------------------------------
// The scientific core. Expectations below are hand-computed from v2's
// arithmetic, not read back from this implementation. ImageJ's
// Array.getStatistics uses the SAMPLE (n-1) standard deviation - verified -
// which matters for the clump branch.
function counted(areas, circs, aspects){        // 2beta rules
	c = coiCountColonies(areas, circs, aspects, 0.85, 2.5, "large", true, newArray(0));
	return String.join(c, ",");
}
function totalled(areas, circs, aspects){
	c = coiCountColonies(areas, circs, aspects, 0.85, 2.5, "large", true, newArray(0));
	return coiSum(c);
}
function countedTypical(areas, circs, aspects){
	c = coiCountColonies(areas, circs, aspects, 0.85, 2.5, "typical", true, newArray(0));
	return String.join(c, ",");
}
function countedKeepSmall(areas, circs, aspects){
	c = coiCountColonies(areas, circs, aspects, 0.85, 2.5, "large", false, newArray(0));
	return String.join(c, ",");
}

ones = newArray(1, 1, 1);

// Three round colonies and one big clump. circAreas = [100,100,100]:
// mean 100, sd 0, so MSM = MLG = 100. The clump is 900, not below MLG*0.5,
// so round((900 - 0) / 100) = 9.
check("round colonies count 1 each",
      counted(newArray(100,100,100,900), newArray(0.9,0.9,0.9,0.3), newArray(1,1,1,1)),
      "1,1,1,9");
check("clump total", totalled(newArray(100,100,100,900), newArray(0.9,0.9,0.9,0.3), newArray(1,1,1,1)), 12);

// Same plate, but the clump is too elongated to be colonies at all.
check("aspect filter rejects",
      counted(newArray(100,100,100,900), newArray(0.9,0.9,0.9,0.3), newArray(1,1,1,3)),
      "1,1,1,0");

// circAreas = [80,120]: mean 100, sample sd 28.2843, MSM 90, MLG 110.
// 500 is not below MLG*0.5 (55), so round((500 - 28.2843) / 110) = 4.
check("clump uses sd and MLG",
      counted(newArray(80,120,500), newArray(0.9,0.9,0.4), ones), "1,1,4");

// 40 is below 55, so round(40 / 90) = 0; it is also below the smallest round
// colony, so it stays 0 rather than being rescued to 1.
check("speck below the smallest colony is dropped",
      counted(newArray(80,120,40), newArray(0.9,0.9,0.4), ones), "1,1,0");

// 80 is not below 55, so round((80 - 28.2843) / 110) = 0 - but it is as big as
// the smallest round colony, so the rescue branch makes it 1.
check("area at the minimum is rescued to 1",
      counted(newArray(80,120,80), newArray(0.9,0.9,0.4), ones), "1,1,1");

// The thresholds are asymmetric in v2 and kept so: a particle exactly at
// minMeanCirc is EXCLUDED from the scale ('>') but still counts as one ('>=').
check("exactly at minMeanCirc still counts as one",
      counted(newArray(100,100,100), newArray(0.9,0.9,0.85), ones), "1,1,1");

// Nothing round enough to set a scale: v2 returned all zeros, and the caller
// reports "colonies not detected".
check("no round particles gives no counts",
      counted(newArray(300,400), newArray(0.2,0.3), newArray(1,1)), "0,0");

// .length cannot be taken off a call directly in IJ1 - assign first.
// REGRESSION, found by RD on a real plate: with exactly ONE round particle the
// sample standard deviation divides by n-1 = 0 and returns NaN, which made
// every clump NaN and the plate total NaN. v2 had the same hole. One sample has
// no spread, so the sd is taken as 0.
// circAreas = [500]: mean 500, sd NaN -> 0, MSM = MLG = 500.
// The clump at 900 is not below MLG*0.5 (250), so round((900 - 0) / 500) = 2.
check("one round particle does not give NaN",
      counted(newArray(500,900), newArray(0.9,0.3), newArray(1,1)), "1,2");
check("one round particle totals",
      totalled(newArray(500,900), newArray(0.9,0.3), newArray(1,1)), 3);

// Zero areas would divide by zero; guarded so the result stays finite.
zeroed = coiCountColonies(newArray(0,0), newArray(0.9,0.3), newArray(1,1), 0.85, 2.5, "large", true, newArray(0));
check("zero areas stay finite", isNaN(zeroed[1]), 0);

empty = newArray(0);        // genuinely empty: length 0
emptyOut = coiCountColonies(empty, empty, empty, 0.85, 2.5, "large", true, newArray(0));
check("empty input", emptyOut.length, 0);

// -- smoke calls --------------------------------------------------------------
// Not assertions about behaviour so much as a guarantee that these bodies are
// PARSED. IJ1 parses a function only when it is called, so an untested
// function is an unchecked one, and three parse errors have reached the GUI
// that way.
st = coiStamp();
check("stamp looks like a date", lengthOf(st), 19);
exts = coiImageExtensions();
check("extension list", exts.length, 7);
check("pref default", coiPrefGet("nosuchkey", "fallback"), "fallback");

// Called only so its body is PARSED. Any ImageJ able to run this suite is well
// past 1.0, so it cannot exit here; the real check is that it compiles.
coiRequireIJ(1.0);
// Assigned first: IJ1 will not take a comparison as a function argument
// ("')' expected").
ijv = coiIJVersion();
ok153 = (ijv >= 1.53);
check("this ImageJ is 1.53 or newer", ok153, 1);

run("Clear Results");
setResult("Area", 0, 11); setResult("Area", 1, 22);
updateResults();
col = coiResultsColumn("Area");
check("results column read", "" + col[0] + "," + col[1], "11,22");
run("Clear Results");

newImage("rgb", "RGB black", 60, 60, 1);
kept = coiPickChannel("rgb", "green");
check("channel split returns a title", kept, "rgb (green)");
close("*");

newImage("gray", "8-bit black", 60, 60, 1);
same = coiPickChannel("gray", "grays");
check("grays keeps the title", same, "gray");
close("*");

// -----------------------------------------------------------------------------
print("");
if(FAILED == 0) print("ALL " + RAN + " CHECKS PASSED");
else print(FAILED + " of " + RAN + " CHECKS FAILED");
