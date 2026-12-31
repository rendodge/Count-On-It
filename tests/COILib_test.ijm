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

// -- angles -------------------------------------------------------------------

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
// -- the labelled margin -------------------------------------------------------
// Wide enough for a two-digit column number, narrow enough to stay a border,
// and clamped at both ends so a thumbnail and a 6000 px scan both work.
check("a margin for a typical plate", coiLabelMargin(3000, 2000), 80);
check("a small image gets the floor", coiLabelMargin(300, 200), 24);
check("a middling one scales", coiLabelMargin(1500, 1000), 40);
check("the SHORT side decides", coiLabelMargin(6000, 1000), 40);
// No upper cap: 4% is never absurd, and an 80 px ceiling made the labels
// shrink in relative terms on anything much over 2000 px - which started
// mattering the moment plates stopped being resized to a fixed width.
check("a big scan gets a big margin", coiLabelMargin(6000, 4000), 160);

// The margin itself, on a real image: wide on the left and top for the labels,
// a thin edge on the other two sides. Canvas Size anchors at ONE position, so
// this takes two passes - a check that it ran both.
newImage("margin", "RGB black", 600, 400, 1);
m = coiAddLabelMargin();
check("the margin is the computed width", m, coiLabelMargin(600, 400));
edge = round(m / 3);
check("left and top grew by the margin, right and bottom by a third",
      getWidth(), 600 + m + edge);
check("and the same vertically", getHeight(), 400 + m + edge);
close();

newImage("labels", "RGB black", 600, 400, 1);
Overlay.remove;
coiDrawWellLabels(8, 12, 40, 40, 520, 320);
check("a label per row and per column", Overlay.size, 20);
close();

// A label must never outgrow the well it names. The size comes from the
// margin, but called with a large offset and small cells - which is what
// happened when these were drawn before the crop, with the grid box offset
// in a full-size photograph - it produced type right across the plate.
newImage("huge", "RGB black", 4000, 3000, 1);
Overlay.remove;
coiDrawWellLabels(8, 12, 900, 700, 1200, 800);
check("still one label per row and column", Overlay.size, 20);
close();

// Naming a well back to the tool, the way the receipt and the results file
// name it. The inverse of coiWellLabel.
check("B9 on an 8x12 grid", coiWellIndex("B9", 12, 8), 20);
check("A1 is the first well", coiWellIndex("A1", 12, 8), 0);
check("H12 is the last", coiWellIndex("H12", 12, 8), 95);
check("lower case is fine", coiWellIndex("b9", 12, 8), 20);
check("spaces are fine", coiWellIndex("  B9 ", 12, 8), 20);
check("a column off the grid is rejected", coiWellIndex("B13", 12, 8), -1);
check("a row off the grid is rejected", coiWellIndex("J1", 12, 8), -1);
check("column zero is rejected", coiWellIndex("B0", 12, 8), -1);
check("a bare letter is rejected", coiWellIndex("B", 12, 8), -1);
check("nonsense is rejected", coiWellIndex("hello", 12, 8), -1);
check("empty is rejected", coiWellIndex("", 12, 8), -1);
// Round trip, so the two cannot drift apart.
check("label then index round trips", coiWellIndex(coiWellLabel(3, 7), 12, 8), 3 * 12 + 7);

// A list, however it is typed.
mixed = coiWellList("B9, C3 d11;A1", 12, 8);
check("a list is parsed however it is typed", mixed.length, 4);
check("and in order given", mixed[0], 20);
check("nothing unreadable in a good list", COI_WELLS_BAD, 0);
// A typo must be COUNTED, not silently dropped: an operator who mistypes a
// well would otherwise believe it had been overridden when it had not.
bad = coiWellList("B9 Z9 B99", 12, 8);
check("a typo is dropped", bad.length, 1);
check("and counted", COI_WELLS_BAD, 2);
empty = coiWellList("   ", 12, 8);
check("an empty list is empty", empty.length, 0);
check("and reports no typos", COI_WELLS_BAD, 0);

check("well A1", coiWellLabel(0, 0),  "A1");
check("well B7", coiWellLabel(1, 6),  "B7");
check("well H12", coiWellLabel(7, 11), "H12");

// -- resize -------------------------------------------------------------------
newImage("landscape", "8-bit black", 1000, 500, 1);
coiResizeLongEdge(400, 1);
getDimensions(w, h, c, s, fr);
check("landscape resized", "" + w + "x" + h, "400x200");
close();

newImage("portrait", "8-bit black", 500, 1000, 1);
coiResizeLongEdge(400, 1);
getDimensions(w, h, c, s, fr);
check("portrait rotated to landscape", "" + w + "x" + h, "400x200");
close();

// -- rebuilding the total from ROI labels -------------------------------------
// After the operator deletes or adds outlines by hand, the plate total is
// rebuilt from the labels rather than from the original counts array, which no
// longer lines up with the ROI manager.
check("plus is one colony", coiCountFromLabel("+"), 1);
// Written and read back by the same pair, so a label can always be turned
// back into its count. Writing a STATUS symbol over a particle that still
// counts is what made "force to count" return 0 - the outlines in a refused
// well were relabelled "#", read back as nothing, and the count was gone.
check("one colony writes +", coiCountLabel(1), "+");
check("a clump writes (+n)", coiCountLabel(4), "(+4)");
check("nothing writes -", coiCountLabel(0), "-");
check("one round trips", coiCountFromLabel(coiCountLabel(1)), 1);
check("a clump round trips", coiCountFromLabel(coiCountLabel(12)), 12);
check("nothing round trips", coiCountFromLabel(coiCountLabel(0)), 0);

check("clump of three", coiCountFromLabel("(+3)"), 3);
check("clump of twelve", coiCountFromLabel("(+12)"), 12);
check("rejected is none", coiCountFromLabel("-"), 0);
check("rim reflection is none", coiCountFromLabel("~"), 0);
// The old status label, kept as a check because a file written before this
// fix will contain them and they must still read as nothing rather than throw.
check("the old refused-well symbol is none", coiCountFromLabel("#"), 0);
check("unnamed is none", coiCountFromLabel("0042-0123"), 0);
check("empty is none", coiCountFromLabel(""), 0);
check("malformed clump is none", coiCountFromLabel("(+abc)"), 0);

// -- the two rules v2 applied invisibly, now gone -----------------------------
// Both are removed rather than exposed as options, because six test plates
// showed both to be wrong in the same direction - they made the counter guess
// where it had no basis to.
//
//   v2 divided a clump by (max + mean)/2 after subtracting a standard
//   deviation, which read a blob of four as 2. There is now one estimator:
//   blob area over a typical colony.
//
//   v2 also dropped anything not round that was smaller than the smallest
//   round colony, whatever Min Size said, which is why small colonies vanished
//   unexplained. The operator's minimum colony size is now the only size rule.
ones = newArray(1, 1, 1);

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
// One scale for the whole plate is median(100,100,100,400,400,400) = 250.
//   left clump  300 / 250 -> 300 < 1.5*250, so 1   (should be 3)
//   right clump 1200 / 250 = 5                     (should be 3)
whole = coiCountColonies(ga, gc, gs, 0.85, 9, 50, 1.5, 4.0, newArray(0));
check("one plate-wide scale undercounts the small side", whole[3], 1);
check("one plate-wide scale overcounts the large side", whole[7], 5);

// Two cells across: left colonies median 100, right median 400.
local = coiLocalColonyAreas(ga, gc, gx, gy, 0.85, 50, 2, 2, 2, 0, 0, 1000, 500);
check("local scale on the small side", local[3], 100);
check("local scale on the large side", local[7], 400);

near = coiCountColonies(ga, gc, gs, 0.85, 9, 50, 1.5, 4.0, local);
check("local scale counts the small clump", near[3], 3);
check("local scale counts the large clump", near[7], 3);

// One round colony in a well is enough to size that well, which is the default:
// colony size varies well to well and the plate median is only a fallback.
one = coiLocalColonyAreas(ga, gc, gx, gy, 0.85, 50, 2, 2, 1, 0, 0, 1000, 500);
check("a single colony sizes its own well", one[3], 100);
check("and the other well keeps its own size", one[7], 400);

// A cell with too few round colonies to trust falls back to the plate median
// rather than inventing a scale from one particle.
sparse = coiLocalColonyAreas(ga, gc, gx, gy, 0.85, 50, 2, 2, 99, 0, 0, 1000, 500);
check("too few per cell falls back to the plate median", sparse[0], 250);

// A plate-rim speck is round, so without the minimum colony size it would set
// the scale for its own well. Area 5 at the far left, with the real colonies.
// arr1(), not newArray(v): newArray(5) is FIVE ZEROS and newArray(0.99) is an
// EMPTY array, so the four fixtures came out different lengths. Third time.
spx = Array.concat(gx, arr1(60));
spy = Array.concat(gy, arr1(90));
spa = Array.concat(ga, arr1(5));
spc = Array.concat(gc, arr1(0.99));
guarded = coiLocalColonyAreas(spa, spc, spx, spy, 0.85, 50, 2, 2, 2, 0, 0, 1000, 500);
check("a speck cannot set a well's scale", guarded[3], 100);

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

// -- resizing, and the orientation trap ----------------------------------------
// The landscape flag turns a portrait image a quarter turn. Right for a freshly
// opened photograph, WRONG once the operator has straightened one - a 12 x 8
// array cropped portrait would come back with its rows and columns swapped.
newImage("port", "8-bit black", 500, 1000, 1);
got = coiResizeLongEdge(600, 1);
check("landscape turns a portrait image", getWidth(), 600);
check("and the short edge follows", getHeight(), 300);
close();

newImage("port2", "8-bit black", 500, 1000, 1);
got = coiResizeLongEdge(600, 0);
check("without the flag it stays portrait", getHeight(), 600);
check("with the short edge scaled", getWidth(), 300);
close();

newImage("land", "8-bit black", 1000, 500, 1);
got = coiResizeLongEdge(600, 0);
check("a landscape image is unaffected by the flag", getWidth(), 600);
check("the long edge is returned", got, 600);
close();

newImage("same", "8-bit black", 400, 200, 1);
got = coiResizeLongEdge(0, 0);
check("a zero target does nothing", getWidth(), 400);
check("and says so", got, 0);
close();

// -- drawing sizes follow the resolution --------------------------------------
// Band height, type and line widths were all sized for a 3000 px image, which
// was safe while every plate was resized to exactly that. They are multiplied
// by this now, so a receipt reads the same whatever it was shot at.
check("the old reference size is unity", coiPxScale(3000), 1);
check("a double-size plate doubles", coiPxScale(6000), 2);
check("a half-size plate halves", coiPxScale(1500), 0.5);
// Clamped at both ends: a thumbnail still needs legible type, and nothing is
// served by a 400 pt number on a huge scan.
check("tiny images are floored", coiPxScale(100), 0.25);
check("huge ones are capped", coiPxScale(60000), 4);
check("a missing width is neutral", coiPxScale(0), 1);

// -- the cap: downscale only, never enlarge ------------------------------------
// Resampling costs information - halving the long edge halves every colony
// diameter - so the figure is a ceiling on work, not a size to normalise to.
newImage("big", "8-bit black", 6000, 3000, 1);
capped = coiCapLongEdge(4000, 0);
check("an oversized image comes down", getWidth(), 4000);
check("and reports its new long edge", capped, 4000);
close();

newImage("small", "8-bit black", 1500, 1000, 1);
left = coiCapLongEdge(4000, 0);
check("a smaller image is NOT enlarged", getWidth(), 1500);
check("and keeps its height", getHeight(), 1000);
check("reporting the edge it already had", left, 1500);
close();

newImage("exact", "8-bit black", 4000, 2000, 1);
same = coiCapLongEdge(4000, 0);
check("one exactly at the cap is untouched", getWidth(), 4000);
check("and reports it", same, 4000);
close();

// -- the gap as a fraction of the array ---------------------------------------
// A plate photographed closer has the same gap as a PROPORTION and a quite
// different one in pixels, so a fixed figure was right only for the plate it
// was set on.
check("half a percent of 3000", coiGapPixels(0.005, 3000), 15);
check("and of a smaller frame", coiGapPixels(0.005, 1200), 6);
check("rounded, not truncated", coiGapPixels(0.005, 2500), 13);
check("zero fraction means no gap", coiGapPixels(0, 3000), 0);
check("a negative fraction means no gap", coiGapPixels(-0.1, 3000), 0);
check("no width means no gap", coiGapPixels(0.005, 0), 0);

// -- has this box already been previewed? -------------------------------------
// The grid preview cannot follow the drag, because the macro is paused while
// the panel is up. So instead the step refuses to ACCEPT a box it has not
// drawn the grid round - this is the comparison that decides.
check("the same box", coiSameBox(10, 20, 30, 40, 10, 20, 30, 40), 1);
check("moved", coiSameBox(11, 20, 30, 40, 10, 20, 30, 40), 0);
check("resized", coiSameBox(10, 20, 31, 40, 10, 20, 30, 40), 0);
check("taller", coiSameBox(10, 20, 30, 41, 10, 20, 30, 40), 0);
// The sentinel the step starts from must never match a real selection, or the
// first box would be accepted without ever being drawn.
check("nothing has been shown yet", coiSameBox(0, 0, 100, 100, -1, -1, -1, -1), 0);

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

// -- refusing a well that cannot be counted ------------------------------------
// Six test plates to establish this. What separates a countable well from an
// uncountable one is the SHAPE of the growth, not how much there is and not
// how many pieces the watershed made:
//
//   plate 1 row C   few, large, ROUND, separate     -> countable (was refused)
//   plate 2         dozens of IRREGULAR fragments   -> refuse    (was counted)
//   plate 2 lawns   one huge IRREGULAR mass         -> refuse
//   plate 2 others  a handful of ROUND colonies     -> countable (was refused)
//
// Coverage cannot make that split; piece count cannot either, in either
// direction. A merged mass is a piece that is not round AND much larger than
// one colony, and a well is refused when most of its growth is in such pieces.
//
// scale 100, and the bar is 6 colonies, so "merged" means above 600.
mArea = newArray(100, 120, 900,  110, 1200,  400);
mCirc = newArray(0.9, 0.9, 0.4,  0.9,  0.9,  0.4);
mass  = coiFlagMergedMass(mArea, mCirc, 0.85, 100, 6);
check("a round colony is never a merged mass", mass[0], 0);
check("big and irregular is a merged mass", mass[2], 1);
check("big but ROUND is just a big colony", mass[4], 0);
// THE REASON THE BAR MOVED FROM 3 TO 6. A clump of four colonies is 4x one
// colony, and dividing exactly that is what the counter is FOR. At 3 a well
// of ordinary clumps was mostly "merged" and refused.
check("an ordinary clump of four is not a merged mass", mass[5], 0);
strict = coiFlagMergedMass(mArea, mCirc, 0.85, 100, 3);
check("at the old bar of 3 it was", strict[5], 1);

// Small and irregular is a colony that merely looks untidy, not a lawn.
small = coiFlagMergedMass(arr1(150), arr1(0.5), 0.85, 100, 6);
check("small and irregular is not a merged mass", small[0], 0);

// Well 0: two round colonies and nothing merged     -> countable
// Well 1: one round colony beside a big lawn        -> refuse
// Well 2: large round colonies, nothing merged      -> countable (plate 1 row C)
wArea   = newArray(100, 120,   110, 2000,   900, 950);
wMerged = newArray(  0,   0,     0,    1,     0,   0);
wCell   = newArray(  0,   0,     1,    1,     2,   2);
refused = coiFlagUnresolvedWells(wArea, wMerged, wCell, 3, 0.5);
check("a well of colonies is countable", refused[0], 0);
check("a well that is mostly lawn is refused", refused[1], 1);
check("large round colonies are countable", refused[2], 0);

// An empty well is countable - it is a zero, not an unknown.
blank = coiFlagUnresolvedWells(newArray(0), newArray(0), newArray(0), 2, 0.5);
check("an empty well is a zero, not N/A", blank[0], 0);

// Particles belonging to no well are ignored, not credited to well 0.
homeless = coiFlagUnresolvedWells(arr1(5000), arr1(1), arr1(-1), 2, 0.5);
check("a particle in no well refuses nothing", homeless[0], 0);

// -- a well one colony has grown out to fill ----------------------------------
// Independent of shape, and needed BECAUSE such growth is usually round: an
// overgrown spot is perfectly circular, so the merged-mass rule never sees it
// and the well reported "1". A count of 1 there is worse than N/A - the
// colonies merged into one body before anyone could count them.
//
// Wells of 10000 px. Well 0 holds one piece covering 40%; well 1 holds three
// pieces covering 60% between them but none over 25%.
oArea = newArray(4000,   2500, 2000, 1500);
oCell = newArray(    0,      1,    1,    1);
oWell = newArray(10000, 10000);
big   = coiFlagOversizedWells(oArea, oCell, 2, oWell, 0.3);
check("one colony filling the well refuses it", big[0], 1);
check("several pieces covering more do not", big[1], 0);
check("zero share disables the rule",
      coiSum(coiFlagOversizedWells(oArea, oCell, 2, oWell, 0)), 0);
// A particle in no well must not throw or refuse anything.
safe = coiFlagOversizedWells(arr1(9999), arr1(-1), 2, oWell, 0.3);
check("a particle in no well refuses nothing", coiSum(safe), 0);

// -- overgrown spots that threshold as RINGS -----------------------------------
// The rim takes the stain and the flat centre does not, so the particle is an
// annulus: its AREA is only the rim, small enough to pass a share-of-the-well
// test, while the thing covers the whole well. Solidity is area over convex
// area, so area / solidity gives the disc back.
//
// A ring of outer radius r with the middle 80% hollow has area 0.36 of the
// disc, and therefore solidity 0.36.
ringArea = 3600;
ringSolid = 0.36;
fp = coiFootprints(arr1(ringArea), arr1(ringSolid));
check("a ring's footprint is the disc it encloses", round(fp[0]), 10000);
// A solid colony is its own footprint.
solid = coiFootprints(arr1(5000), arr1(1.0));
check("a solid piece is unchanged", solid[0], 5000);

// Judged on area the ring passes; judged on footprint it does not.
wells10k = arr1(10000);
byArea = coiFlagOversizedWells(arr1(ringArea), arr1(0), 1, wells10k, 0.5);
check("by raw area the ring slips through", byArea[0], 0);
byPrint = coiFlagOversizedWells(fp, arr1(0), 1, wells10k, 0.5);
check("by footprint it is refused", byPrint[0], 1);

// Degenerate solidity must not invent a footprint: a missing column reads NaN,
// and a hairline ring would otherwise divide by almost nothing.
missing = coiFootprints(arr1(700), arr1(0/0));
check("missing solidity falls back to area", missing[0], 700);
zero = coiFootprints(arr1(700), arr1(0));
check("zero solidity falls back to area", zero[0], 700);
impossible = coiFootprints(arr1(700), arr1(1.4));
check("impossible solidity falls back to area", impossible[0], 700);
hair = coiFootprints(arr1(700), arr1(0.001));
check("a hairline ring is floored at ten times", hair[0], 7000);
short = coiFootprints(newArray(500, 600), newArray(0));
check("a short solidity array is survivable", short[1], 600);

// The drawn rectangle is what a share is measured against, so edge wells -
// which take the border inset - are smaller than middle ones. A 4x4 grid on
// 400x400 with gap 20, border 40: middle cells 80x80, corner cells 50x50.
ca = coiCellAreas(4, 4, 20, 40, 0, 0, 400, 400);
check("a middle well's area", ca[5], 6400);
check("a corner well is smaller", ca[0], 2500);
check("one area per well", ca.length, 16);

// 0 switches the rule off entirely.
never = coiFlagUnresolvedWells(wArea, wMerged, wCell, 3, 0);
check("zero fraction disables the rule", coiSum(never), 0);

// Local scale from a ready-made assignment// Local scale from a ready-made assignment, which is how Gridiron gets its
// wells. A particle with no well still contributes to the plate mean and
// receives it, since dropping it would move the scale for everything else.
ba = newArray(100, 100, 400, 400, 1000);
bc = newArray(0.9, 0.9, 0.9, 0.9, 0.9);
bo = newArray(0, 0, 1, 1, -1);
byCell = coiLocalAreasByCell(ba, bc, bo, 2, 0.85, 50, 2);
// A particle with no well must not be used to INDEX the per-well arrays: IJ1
// evaluates both sides of &&, so a guard like `c >= 0 && counts[c] > n` dies on
// counts[-1]. This fixture has one, so the check is that it runs at all.
check("by-cell scale, first well",  byCell[0], 100);
check("by-cell scale, second well", byCell[2], 400);
check("homeless particle gets the plate median", byCell[4], 400);

// Well-local clump scale: the SAME call Circus makes, with the well grid
// instead of a coarse square one. Left column colonies average 100, right 400.
wa = newArray(100, 100, 100, 300,   400, 400, 400, 1200);
wc = newArray(0.9, 0.9, 0.9, 0.4,   0.9, 0.9, 0.9, 0.4);
wx = newArray(10, 20, 30, 25,   900, 910, 920, 915);
wy = newArray(10, 10, 10, 10,   10,  10,  10,  10);
wells = coiLocalColonyAreas(wa, wc, wx, wy, 0.85, 50, 2, 1, 2, 0, 0, 1000, 500);
check("well-local scale, left well",  wells[3], 100);
check("well-local scale, right well", wells[7], 400);

// -- how the scale was set ----------------------------------------------------
// A plate of rim reflections counted as dozens of colonies because a few
// fragments passed the roundness test and defined what "one colony" meant.
// The counter cannot tell a fragment from a colony, so it reports how thin the
// evidence was and leaves the judgement to the operator.
sc = coiCountColonies(newArray(100,100,100,900), newArray(0.9,0.9,0.9,0.3), newArray(1,1,1,1), 0.85, 2.5, 50, 1.5, 4.0, newArray(0));
check("scale particle count reported", COI_SCALE_N, 3);
check("scale mean area reported", COI_SCALE_MEAN, 100);
check("scale min area reported", COI_SCALE_MIN, 100);
check("scale max area reported", COI_SCALE_MAX, 100);

sc = coiCountColonies(newArray(500,900), newArray(0.9,0.3), newArray(1,1), 0.85, 2.5, 50, 1.5, 4.0, newArray(0));
check("thin scale is visible", COI_SCALE_N, 1);

sc = coiCountColonies(newArray(300,400), newArray(0.2,0.3), newArray(1,1), 0.85, 2.5, 50, 1.5, 4.0, newArray(0));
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
// The scientific core, REWRITTEN after six test plates. Each check below is a
// failure that reached a real receipt.
//
//   coiCountColonies(areas, circs, aspects, minMeanCirc, maxAspect,
//                    minColonyArea, splitAbove, localScales)

function counted(areas, circs, aspects, minArea){
	c = coiCountColonies(areas, circs, aspects, 0.85, 2.5, minArea, 1.5, 4.0,
	                     newArray(0));
	return String.join(c, ",");
}

ones = newArray(1, 1, 1);

// Three colonies of 100 and a clump of 900. Scale = median(100,100,100) = 100,
// so the clump is 900/100 = 9.
check("round colonies count 1 each",
      counted(newArray(100,100,100,900), newArray(0.9,0.9,0.9,0.3), newArray(1,1,1,1), 50),
      "1,1,1,9");

// Too elongated to be colonies at all.
check("aspect filter rejects",
      counted(newArray(100,100,100,900), newArray(0.9,0.9,0.9,0.3), newArray(1,1,1,3), 50),
      "1,1,1,0");

// THE FAILURE THAT STARTED THIS. Plate 3 (IMG_6513): the plate rim fell inside
// the grid and its specks were counted - 64 of them across row A alone. Specks
// are round, so under the old MEAN rule they WERE the colony scale, and the
// plate's one real colony, several times their size, came back as 5.
//
// Two things stop it now: the minimum colony area removes the specks from the
// count AND from the scale, and a particle below 1.5x the scale is one colony
// whatever its shape.
rimA = newArray( 20, 20, 20, 20, 20,  600, 650, 700, 620,  660, 2400);
// Leading zeros required: IJ1 does not accept ".95" as a number.
rimC = newArray(0.95,0.95,0.95,0.95,0.95, 0.9, 0.9, 0.9, 0.9, 0.80, 0.35);
rimS = newArray(  1,  1,  1,  1,  1,    1,   1,   1,   1,    1,    1);
rim  = coiCountColonies(rimA, rimC, rimS, 0.85, 2.5, 300, 1.5, 4.0, newArray(0));
// Summed, not concatenated: "" + a + b + c is added NUMERICALLY by IJ1.
specks = rim[0] + rim[1] + rim[2] + rim[3] + rim[4];
check("plate-rim specks are not colonies", specks, 0);
check("specks do not set the scale", COI_SCALE_N, 4);
check("the scale is the median colony", COI_SCALE_MEAN, 635);   // (620+650)/2
check("a round colony counts one", rim[5], 1);
// 660 is not round (0.80 < 0.85) but is only 1.04x the scale. The old rule
// divided it and reported 3, 4, 5 or 9 for a single colony on four plates.
check("a slightly oval colony is still ONE colony", rim[9], 1);
// 2400 is 3.8x a colony, which IS worth dividing.
check("a real clump is still divided", rim[10], 4);

// SHAPE DECIDES BEFORE SIZE, which is the fix for red (+2) on plainly single
// colonies. Area goes as the SQUARE of diameter, so a colony a quarter wider
// than the median is already 1.6x its area - and under the old flat 1.5x rule
// with rounding that was reported as TWO.
//
// Scale 600. A round colony of 960 is 1.6x by area, 1.26x across.
shapeA = newArray(600, 600, 600,  960,  960, 2400);
shapeC = newArray(0.9, 0.9, 0.9, 0.92,  0.4,  0.4);
shapeS = newArray(  1,   1,   1,    1,    1,    1);
shape  = coiCountColonies(shapeA, shapeC, shapeS, 0.85, 2.5, 300, 1.5, 4.0,
                          newArray(0));
check("a round colony half again as big is still ONE", shape[3], 1);
// SPLIT_ABOVE stays 1.5. A non-round blob half again a colony's size really
// is likely to be two merged, and raising the bar to spare round colonies
// would have undercut exactly the clumps the estimator exists for.
// The same area, NOT round, is a clump and is divided.
check("the same size not round is divided", shape[4], 2);
// A round particle does divide eventually - past ROUND_SPLIT.
check("a round one four times over does divide", shape[5], 4);
// The old rule, for the record: a flat 1.5 bar reported the round one as 2.
oldWay = coiCountColonies(shapeA, shapeC, shapeS, 0.85, 2.5, 300, 1.5, 1.5,
                          newArray(0));
check("the old flat bar called it two", oldWay[3], 2);

// The median is what makes that hold. A mean over the same four colonies plus
// one merged pair is dragged upward; the median is not.
check("median resists an outlier",
      coiMedian(newArray(600, 620, 650, 700, 5000)), 650);
check("median of an even count averages the middle",
      coiMedian(newArray(10, 20, 30, 40)), 25);
check("median of one", coiMedian(arr1(7)), 7);
check("median of nothing", coiMedian(newArray(0)), 0);
check("median does not reorder its input",
      "" + coiMedian(newArray(3, 1, 2)), "2");

// Nothing round enough to measure a colony by. There is then no honest basis
// for dividing, so everything big enough counts as exactly one. v2 returned
// all zeros here; an earlier draft of this divided by the minimum size and
// turned one colony into two.
check("no scale means no division",
      counted(newArray(300,4000), newArray(0.2,0.3), newArray(1,1), 50), "1,1");
check("no scale is reported as none", COI_SCALE_N, 0);

// Below the operator's minimum colony size is not a colony, however round.
check("below the minimum colony size counts nothing",
      counted(newArray(600,600,40), newArray(0.9,0.9,0.95), ones, 300), "1,1,0");

// A particle exactly at minMeanCirc counts as one and also sets the scale -
// the asymmetric '>' / '>=' pair carried from v2 is gone.
check("exactly at minMeanCirc counts as one",
      counted(newArray(600,600,600), newArray(0.9,0.9,0.85), ones, 300), "1,1,1");

// Zero areas would divide by zero; guarded so the result stays finite.
zeroed = coiCountColonies(newArray(0,0), newArray(0.9,0.3), newArray(1,1),
                          0.85, 2.5, 0, 1.5, 4.0, newArray(0));
check("zero areas stay finite", isNaN(zeroed[1]), 0);

empty = newArray(0);        // genuinely empty: length 0
emptyOut = coiCountColonies(empty, empty, empty, 0.85, 2.5, 300, 1.5, 4.0, empty);
check("empty input", emptyOut.length, 0);

// A per-particle scale overrides the plate one.
scaled = coiCountColonies(newArray(600, 2000), newArray(0.9, 0.3), newArray(1,1),
                          0.85, 2.5, 300, 1.5, 4.0, newArray(600, 500));
check("a local scale is used where given", scaled[1], 4);   // 2000/500

// -- the control panel ---------------------------------------------------------
// The panel is re-created at each step rather than mutated, because IJ1 has no
// API to change a dialog that is already up. So every step must pad to the
// SAME number of instruction lines or the box visibly resizes between steps,
// which is the whole illusion.
function lineCount(s){
	n = 1;
	for(i = 0; i < lengthOf(s); i++){ if(substring(s, i, i + 1) == "\n") n++; }
	return n;
}
want = coiPanelLines();
check("a short message is padded out", lineCount(coiPanelPad("one")), want);
check("a two-line message too", lineCount(coiPanelPad("one\ntwo")), want);
check("an already-full message is untouched",
      lineCount(coiPanelPad("1\n2\n3\n4\n5\n6\n7\n8")), want);
// A message longer than the panel is left alone rather than truncated - the
// box grows, which is better than losing an instruction.
check("an over-long message keeps every line",
      lineCount(coiPanelPad("1\n2\n3\n4\n5\n6\n7\n8\n9\n10")), 10);
check("the text itself survives", startsWith(coiPanelPad("hello"), "hello"), 1);

// The logo is built with fromCharCode, not a literal degree sign: a non-ASCII
// byte in the source has to survive every editor between here and someone
// else's Fiji.
logo = coiLogoTail();
at = indexOf(logo, "><(((");
hasFish = 0;
if(at >= 0) hasFish = 1;
check("the logo has its fish", hasFish, 1);
check("and a tail on the other side", endsWith(logo, ")))><"), 1);

// -- screen layout -------------------------------------------------------------
// coiDockRight writes a tool window's position where ImageJ will read it when
// the window is next CREATED. The format is a single "x,y" string under
// <key>.loc - checked against a real IJ_Prefs.txt rather than assumed, so this
// test is the record of that format.
coiDockRight("coitestwin", 0.5);
docked = call("ij.Prefs.get", "coitestwin.loc", "");
parts = split(docked, ",");
check("a docked position has two parts", parts.length, 2);
check("the x is the right-hand column", parseInt(parts[0]), coiRightX());
check("the y is a number", isNaN(parseInt(parts[1])), 0);

// Closing a window that is not open must be a no-op, not an error: the batch
// start closes the Threshold and ROI Manager windows whether or not they are up.
coiCloseWindow("no such window at all");
check("closing a missing window is harmless", 1, 1);
newImage("closeme", "8-bit black", 20, 20, 1);
coiCloseWindow("closeme");
check("closing an open window closes it", isOpen("closeme"), 0);

// Placing the image. The arithmetic is coiFitBox, which is pure; coiPlaceImage
// is the GUI half and is only CALLED here so its body is parsed - which is
// exactly what was missing when `is` (an IJ1 built-in) was used for the slice
// count and the function failed on a real plate with "Variable expected".
//
// A 2000x1000 image on a 1600x1000 screen at 0.6: 960 wide, so 480 high.
box = coiFitBox(2000, 1000, 1600, 1000, 0.6);
check("width is the fraction of the screen", box[0], 960);
check("height keeps the aspect", box[1], 480);

// A tall image hits the height clamp and the width comes back down with it.
// Screen height 1000 leaves 880; a 1000x2000 image is then 440 wide.
tall = coiFitBox(1000, 2000, 1600, 1000, 0.6);
check("a tall image is clamped to the screen height", tall[1], 880);
check("and narrows to keep its aspect", tall[0], 440);

// Nothing sensible to compute: leave the window alone rather than resize it to
// something negative. Headless reports a screen of 0, which is how this was
// found - the first version returned a NEGATIVE width there.
noScreen = coiFitBox(400, 200, 0, 0, 0.6);
check("no screen means no placement", noScreen[0], 0);
noImage = coiFitBox(0, 0, 1600, 1000, 0.6);
check("no image means no placement", noImage[0], 0);
noFrac = coiFitBox(400, 200, 1600, 1000, 0);
check("a zero fraction means no placement", noFrac[0], 0);

newImage("placeme", "8-bit black", 400, 200, 1);
placed = coiPlaceImage(0.6);           // parses the body; no window headless
check("placing is survivable with no window", isNaN(placed), 0);
close();

// -- the operator's note on the band -------------------------------------------
// Right-aligned, and truncated rather than allowed to run into the filename on
// the left - a collided note would be unreadable, while one ending in an
// ellipsis at least says there is more, and the full text is in the CSV.
newImage("band", "RGB black", 1200, 400, 1);
Overlay.remove;
check("an empty note draws nothing", coiStampNote("   "), 0);
check("and leaves the overlay alone", Overlay.size, 0);
check("a note draws", coiStampNote("contaminated, top left"), 1);
check("one line for one note", Overlay.size, 1);
Overlay.remove;
long = "this note is far too long to fit beside the filename and the timestamp" +
       " and therefore has to be cut off somewhere sensible";
check("an over-long note still draws", coiStampNote(long), 1);
check("still one line", Overlay.size, 1);
close();

// -- smoothing scaled to the colony -------------------------------------------
// The blur and the Open act on the BINARY mask, so they add and remove a fixed
// number of pixels at every edge: drastic for a small colony, trivial for a
// large one. Sigma 2 and three Open iterations - fine for a 300 px colony -
// erase a 25 px one outright, which is why colonies the operator could plainly
// see never reached the Results table.
//
// Scaled on RADIUS, since blur and erosion are lengths, not areas.
check("the reference size is unchanged", coiSmoothScale(300, 300, 16), 1);
check("the floor size gets nothing", coiSmoothScale(16, 300, 16), 0);
check("below the floor also gets nothing", coiSmoothScale(4, 300, 16), 0);
mid = coiSmoothScale(100, 300, 16);
check("a middling colony gets part of it", d2s(mid, 2), "0.45");
// Radius, not area: by area 100/300 would be 0.33, and blurring by a third
// of the reference would still flatten a colony a third the size.
check("scaled on radius, not area", d2s(mid * 2, 1), "0.9");   // sigma
small = coiSmoothScale(25, 300, 16);
check("a small colony gets almost none", d2s(small * 2, 1), "0.2");
check("and no Open iterations at all", round(3 * small), 0);
// More is harmless on a large colony, but capped so one absurd setting cannot
// erode a plate away.
big = coiSmoothScale(1200, 300, 16);
more = 0;
if(big > 1) more = 1;
check("a large colony gets more", more, 1);
check("but not without limit", coiSmoothScale(900000, 300, 16), 6);
check("a degenerate range is a no-op", coiSmoothScale(50, 16, 16), 1);

// No key is down in a headless run, so this returns at once. Called to PARSE
// it: step 2 commits on SPACE and this is what stops the same press carrying
// into the next step.
coiAwaitKeyRelease("space");
check("waiting for a key nobody pressed returns", 1, 1);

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

// -- settings on a LATER run in the same Fiji session --------------------------
// RD hit "Numeric return value expected" the second time he launched a tool.
// The first run of a session takes coiRecall's early return and never reaches
// the line below it, so a whole branch of this had never executed - not in the
// suite and not in a day of use.
//
// COI_FRESH is the cached answer. Clearing it makes the next call re-read the
// JVM property, which the first call already set, so the second-run branch
// runs here exactly as it does in Fiji.
first = coiFreshLaunch();
check("the first call is a fresh launch", first, 1);
COI_FRESH = -1;
check("a later call is not", coiFreshLaunch(), 0);

coiPrefSet("testrecall", "remembered");
coiPrefSet("testrecallnum", 42);
COI_FRESH = 0;
check("a later run recalls the stored string", coiRecall("testrecall", "dflt"),
      "remembered");
check("a later run recalls the stored number", coiRecallNum("testrecallnum", 7), 42);
check("a later run still falls back when nothing is stored",
      coiRecall("nosuchkey", "dflt"), "dflt");
COI_FRESH = 1;
check("a fresh launch ignores what is stored", coiRecall("testrecall", "dflt"), "dflt");
check("a fresh launch ignores a stored number", coiRecallNum("testrecallnum", 7), 7);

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

// -- who, when, what changed ------------------------------------------------------
coiUserSet("  Ren Dodge ");
check("username: trimmed", COI_USER, "Ren Dodge");
check("username: remembered", coiUserDefault(), "Ren Dodge");
COI_USER = "";
login = coiLogin();
ok = lengthOf(login) > 0;
check("login: found", ok, 1);

check("change: none is blank", coiChange("4", "4"), "");
check("change: before and after", coiChange("0", "N/A"), "0 -> N/A");
check("plate change: none is blank", coiPlateChange(14, 14, 0, 0), "");
check("plate change: up", coiPlateChange(14, 15, 2, 1), "14 -> 15 (2 added, 1 removed)");
check("plate change: a swap still shows", coiPlateChange(14, 14, 1, 1),
      "14 -> 14 (1 added, 1 removed)");

here = getDirectory("temp") + "coi-receipts-" + coiFileStamp() + File.separator;
File.makeDirectory(here);
newImage("receipt", "8-bit black", 20, 20, 1);
one = coiSaveReceipt(here, "p.1-R");
two = coiSaveReceipt(here, "p.1-R");
close("*");
check("receipt: named", one, "p.1-R.jpg");
check("receipt: never written over", two, "p.1-R-2.jpg");
check("no capture time is said plainly", coiCaptureTime(here + one), "not available");
ok = File.delete(here + one); ok = File.delete(here + two); ok = File.delete(here);

// A photograph's directory, built by hand in both byte orders. `gap` pushes
// the date out past what was read.
function unhex(hex){
	out = "";
	for(q = 0; q < lengthOf(hex); q += 2) out = out + fromCharCode(parseInt(substring(hex, q, q + 2), 16));
	return out;
}
taken = "2026:12:30 14:02:11" + fromCharCode(0);
//        MM * ifd=8     1 entry  8769 long 1 -> 26   end        1 entry 9003 ascii 20 -> 44  end
mm = unhex("4d4d002a00000008" + "0001" + "8769000400000001" + "0000001a" + "00000000" +
         "0001" + "9003000200000014" + "0000002c" + "00000000");
ii = unhex("49492a0008000000" + "0100" + "6987040001000000" + "1a000000" + "00000000" +
         "0100" + "0390020014000000" + "2c000000" + "00000000");
check("exif: big-endian TIFF", coiExifTaken(mm + taken), "2026-12-30 14:02:11");
check("exif: little-endian TIFF", coiExifTaken(ii + taken), "2026-12-30 14:02:11");
nul = fromCharCode(0);
jpeg = "xxxxExif" + nul + nul + mm + taken;
check("exif: inside a JPEG", coiExifTaken(jpeg), "2026-12-30 14:02:11");
png = "xxxxeXIf" + ii + taken;
check("exif: inside a PNG", coiExifTaken(png), "2026-12-30 14:02:11");
check("exif: cut off before the date", coiExifTaken(mm), "short");
check("exif: cut off before the directory", coiExifTaken(substring(mm, 0, 8)), "short");
blank = "0000:00:00 00:00:00" + nul;
check("exif: an unset camera clock is no date", coiExifTaken(mm + blank), "");
check("exif: no metadata at all", coiExifTaken("plain bytes"), "");

// -----------------------------------------------------------------------------
print("");
if(FAILED == 0) print("ALL " + RAN + " CHECKS PASSED");
else print(FAILED + " of " + RAN + " CHECKS FAILED");
