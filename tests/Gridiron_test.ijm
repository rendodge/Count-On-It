// Unit tests for Gridiron's own functions, as opposed to the shared library.
//
//   python3 tests/run_tests.py       (runs this after COILib_test.ijm)
//
// IJ1 parses a function body only when it is CALLED, so a function no test
// exercises has never been syntax-checked - three parse errors have reached the
// GUI that way. The runner splices src/COILib.ijm in at the first marker and
// everything after //@@FUNCS_BELOW@@ in src/Gridiron.ijm in at the second, so
// these are the SAME definitions the tool ships, not copies.
//
// gridStep, gridironWatershed and gridironPuddle drive the GUI and can only be
// checked by running Gridiron in Fiji. Calling them here would hang the run.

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

// IJ1 will not take a comparison as a function argument ("')' expected"), so
// the substring tests go through this rather than inlining the comparison.
function has(text, needle){
	at = indexOf(text, needle);
	if(at >= 0) return 1;
	return 0;
}

print("Gridiron " + coiVersion() + " tests");

// The globals the functions below read out of the tool's top level.
rows = 2; cols = 3; border = 0; gap = 0;
lowCut = 40; highCut = 255;
method = "watershed"; channel = "grays";
minSize = 25; maxSize = "Infinity"; minCirc = 0.5; maxAspect = 2.5;
meanCirc = 0.85; openIters = 3; clumpMode = "local";
plateMM = 110; notes = "a note, with a comma";
minSize = 300; mergedAbove = 6; maxMerged = 0.5;
maxSingle = 0.15; maxCount = 0; nOutside = 4;

// -- overriding the verdict by hand --------------------------------------------
// The rules decide, then the operator overrules, and the file says which.
check("a forced N/A is named", overrideWord(1), "forced-na");
check("a forced count is named", overrideWord(2), "forced-count");
check("an untouched well is blank", overrideWord(0), "");

// A mistyped well label must never pass unnoticed - the operator would believe
// a well had been overridden when nothing happened.
check("nothing forced says nothing", forcedLine(0, 0), "");
check("forced wells are reported", has(forcedLine(3, 0), "3 well(s) forced"), 1);
check("a bad label is shouted about", has(forcedLine(1, 2), "NOT RECOGNISED"), 1);
check("even when nothing was forced", has(forcedLine(0, 1), "NOT RECOGNISED"), 1);

// -- what a well is worth ------------------------------------------------------
// One definition, so the receipt, the long file and the matrix cannot disagree
// about a refused well.
check("a counted well is its number", wellValue(7, 0), "7");
check("a refused well is N/A", wellValue(7, 1), "N/A");
check("zero is still a count", wellValue(0, 0), "0");

// A refused well contributes nothing to the plate total: its partial figure
// would make the total look like a count when it is not one.
check("refused wells are left out of the total",
      countableTotal(newArray(3, 8, 2, 5), newArray(0, 1, 0, 0)), 10);
check("all refused totals zero",
      countableTotal(newArray(3, 8), newArray(1, 1)), 0);
check("none refused totals everything",
      countableTotal(newArray(3, 8), newArray(0, 0)), 11);

// -- where the evidence is thinnest -------------------------------------------
// A clump estimate inherits whatever the colony scale got wrong, so the well
// resting on the fewest round colonies is the one to look at. Wells that
// counted nothing are not candidates - there is no estimate to distrust - and
// neither are refused wells, for the same reason.
scaleCounts = newArray(5, 1, 9, 0, 4, 7);
counts      = newArray(3, 8, 2, 0, 1, 6);
msg = thinnestWell(scaleCounts, counts, newArray(0, 0, 0, 0, 0, 0));
check("thinnest well found", has(msg, "well A2"), 1);
check("thinnest well reports its count", has(msg, "counted 8"), 1);
check("thinnest well reports the evidence", has(msg, "from 1 round"), 1);
check("empty wells are not candidates", has(msg, "well B1"), 0);

// With A2 refused the next-thinnest countable well is reported instead.
skipped = thinnestWell(scaleCounts, counts, newArray(0, 1, 0, 0, 0, 0));
check("refused wells are not candidates either", has(skipped, "well A2"), 0);
check("the next thinnest is reported", has(skipped, "well B2"), 1);

empty = thinnestWell(newArray(0, 0, 0, 0, 0, 0), newArray(0, 0, 0, 0, 0, 0),
                     newArray(0, 0, 0, 0, 0, 0));
check("nothing counted says so", has(empty, "No well reported"), 1);

function dupes(a){
	n = 0;
	for(i = 0; i < a.length; i++){
		for(j = i + 1; j < a.length; j++){
			if(a[i] == a[j]) n = n + 1;
		}
	}
	return n;
}

// -- the results files ---------------------------------------------------------
// This is where the "Numeric return value expected" trap bit Croptactular: an
// expression that STARTS with a string-returning function. Both writers build
// rows that way, so both are exercised rather than trusted.
tmp = coiEnsureDir(getDirectory("temp") + "coigrid/");
stale = getFileList(tmp);
for(i = 0; i < stale.length; i++) dummy = File.delete(tmp + stale[i]);

// The column mask is a global set from the dialog in the tool body, which the
// splice does not bring in. Every positional check below assumes the full set,
// so turn them all on; the mask itself is tested separately further down.
allCols = gridColumnNames();
COL_KEEP = newArray(allCols.length);
for(i = 0; i < allCols.length; i++) COL_KEEP[i] = 1;

csv = tmp + "wells.csv";
// The shipped header, spliced in from src/Gridiron.ijm with the functions, so
// a column added to it and not to writeWellRows fails here.
coiCsvStart(csv, gridHeader());
notes = "plain";
writeWellRows("plate-one.jpg", counts, counts, newArray(1,2,3,4,5,6),
              scaleCounts, newArray(1,1,1,1,1,1),
              newArray(0, 0, 2, 0, 0, 0),
              newArray(0.04, 0.05, 0.82, 0.03, 0.02, 0.06),
              newArray(0, 0, 1, 2, 0, 0), newArray(0,0,1,0,0,0));
lines = split(File.openAsString(csv), "\n");
check("a row per well plus the header", lines.length, 7);
// Assigned first: IJ1 will not index the result of a call in place
// ("')' expected" at the '[').
third = split(lines[3], ",");
// A refused well: N/A in `colonies`, 0 in `countable`, and auto_colonies still
// carrying the figure it would have reported.
check("refused well reads N/A", third[7], "N/A");
check("refused well is not countable", third[8], "0");
check("refused well keeps its would-be count", third[9], "2");
check("merged blobs reach the row", third[11], "2");
check("the measured footprint share reaches the row", third[12], "0.820");
check("an overridden well says so", third[13], "forced-na");
fourth = split(lines[4], ",");
check("the other direction too", fourth[13], "forced-count");
// The third override: a well the operator declares empty. Countable, unlike
// an N/A, and a real 0 in the plate total.
check("a forced zero says so", overrideWord(3), "forced-zero");
check("no override is blank", overrideWord(0), "");
check("an unknown code is blank, not a crash", overrideWord(9), "");
check("particles outside wells reaches the row", third[16], "4");

head = split(lines[0], ",");
first = split(lines[1], ",");
check("row has as many fields as the header", first.length, head.length);
check("a countable well is a number", first[7], "3");
check("a countable well says so", first[8], "1");
check("an untouched well leaves override blank", first[13], "");
check("image in the row", first[3], "plate-one.jpg");
check("well label in the row", first[4], "A1");
check("row index is 1-based", first[5], "1");
check("column index is 1-based", first[6], "1");
check("colonies in the row", first[7], "3");
check("last row is the last well", "" + first.length, "" + head.length);
last = split(lines[6], ",");
check("last well label", last[4], "B3");
check("last well row index", last[5], "2");
check("last well column index", last[6], "3");

// A comma in a filename or a note must not become a new field. coiCsvEscape
// quotes a field only when it contains a comma or a quote, so split(",") cannot
// read it back - the raw text is checked instead.
csv = tmp + "commas.csv";
notes = "a note, with a comma";
coiCsvStart(csv, "header");
writeWellRows("plate, one.jpg", counts, counts, newArray(1,2,3,4,5,6),
              scaleCounts, newArray(1,1,1,1,1,1), newArray(6), newArray(6),
              newArray(6), newArray(6));
raw = split(File.openAsString(csv), "\n");
check("comma in the filename is quoted", has(raw[1], "\"plate, one.jpg\""), 1);
check("comma in the note is quoted", has(raw[1], "\"a note, with a comma\""), 1);
notes = "plain";

// -- which columns reach the file ---------------------------------------------
// The matrix file is gone; what replaced it is a mask over the one file, so
// the mask is what gets tested. Header and row are built from the same array
// in the same order, which is the property worth holding on to.
names = gridColumnNames();
check("every column name is unique", dupes(names), 0);

dflt = gridDefaultColumns();
keep = gridColumnKeep(dflt);
on = 0;
for(i = 0; i < keep.length; i++) on = on + keep[i];
check("four columns on by default", on, 4);
COL_KEEP = keep;
h = gridHeader();
check("default header, in column order", h, "image,well,colonies,notes");

// An unknown name is ignored rather than fatal: the list lives in preferences
// and outlives any one version of the column set.
keep = gridColumnKeep("well,not_a_column,colonies");
COL_KEEP = keep;
h = gridHeader();
check("unknown names are dropped", h, "well,colonies");

// A file with no columns is not a result. Unticking everything falls back.
keep = gridColumnKeep("");
COL_KEEP = keep;
h = gridHeader();
check("empty selection falls back to the defaults", h, "image,well,colonies,notes");
keep = gridColumnKeep("nothing,real,here");
COL_KEEP = keep;
h = gridHeader();
check("all-unknown falls back too", h, "image,well,colonies,notes");

// The whole point: a masked row still lines up with its masked header.
csv = tmp + "masked.csv";
COL_KEEP = gridColumnKeep("well,colonies,particles,notes");
notes = "plain";
coiCsvStart(csv, gridHeader());
writeWellRows("plate-one.jpg", counts, counts, newArray(1,2,3,4,5,6),
              scaleCounts, newArray(1,1,1,1,1,1),
              newArray(0, 0, 2, 0, 0, 0),
              newArray(0.04, 0.05, 0.82, 0.03, 0.02, 0.06),
              newArray(0, 0, 1, 2, 0, 0), newArray(0,0,1,0,0,0));
mlines = split(File.openAsString(csv), "\n");
mhead = split(mlines[0], ",");
mrow  = split(mlines[1], ",");
check("masked header has four fields", mhead.length, 4);
check("masked row matches its header", mrow.length, mhead.length);
check("masked header reads in column order", mlines[0], "well,colonies,particles,notes");
check("masked row keeps the well", mrow[0], "A1");
check("masked row keeps the count", mrow[1], "3");
check("masked row keeps the particle count", mrow[2], "1");
check("masked row keeps the note", mrow[3], "plain");

// Order follows gridColumnNames(), never the order they were typed.
COL_KEEP = gridColumnKeep("notes,well");
h = gridHeader();
check("selection order does not matter", h, "well,notes");

// -- the per-well numbers on the receipt ---------------------------------------
// Needs an image to draw on, but nothing interactive.
newImage("receipt", "RGB black", 600, 400, 1);
Overlay.remove;
drawCellCounts(newArray(1, 2, 3, 4, 5, 6), newArray(0, 0, 0, 0, 0, 0), 40, 40, 520, 320);
check("one label per well", Overlay.size, 6);

// A refused well is labelled too - N/A rather than a number.
Overlay.remove;
drawCellCounts(newArray(1, 2, 3, 4, 5, 6), newArray(0, 1, 0, 0, 0, 0), 40, 40, 520, 320);
check("refused wells still get a label", Overlay.size, 6);
close();

// A 24-column grid must still produce legible, clamped type rather than a
// zero-point font.
newImage("tiny", "RGB black", 240, 160, 1);
Overlay.remove;
tinyCounts = newArray(6);
drawCellCounts(tinyCounts, newArray(6), 20, 20, 200, 120);
check("labels drawn on a small plate too", Overlay.size, 6);
close();

// -- what cannot be tested here ------------------------------------------------
// coiRoiCellIndices, coiRoiLabelCounts, coiMarkColonies and coiSumRoiLabels
// read the ROI manager; askColonySize and gridStep poll the keyboard.
// Reaching them headlessly was tried: roiManager() throws
// java.awt.HeadlessException, because the manager is a window. Everything they
// FEED is pure and tested above - coiCellSums, coiFlagUnresolvedWells,
// coiFlagMergedMass, coiCountColonies, wellValue, countableTotal - so what is
// untested is the reading, not the judgement.
//
// Check in Fiji: put a plate through with "Pause on each plate" ticked, delete
// the growth out of a refused well and confirm it stops saying N/A, and add a
// point and confirm the right well changes by one.

// -----------------------------------------------------------------------------
print("");
if(FAILED == 0) print("ALL " + RAN + " CHECKS PASSED");
else print(FAILED + " of " + RAN + " CHECKS FAILED");
