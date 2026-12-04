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

// -- grid ---------------------------------------------------------------------
newImage("grid", "8-bit black", 1200, 800, 1);
makeRectangle(100, 100, 960, 640);
b = coiDrawGrid(8, 12, 10, 30, "cyan");
check("grid cell count", Overlay.size, 96);
check("grid returns bounds", "" + b[0] + "," + b[1] + "," + b[2] + "," + b[3], "100,100,960,640");
check("selection restored", selectionType(), 0);
close();

// -----------------------------------------------------------------------------
print("");
if(FAILED == 0) print("ALL " + RAN + " CHECKS PASSED");
else print(FAILED + " of " + RAN + " CHECKS FAILED");
