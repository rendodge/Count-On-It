// =============================================================================
// CROPTACULAR - batch straighten and crop, COUNT ON-IT suite
// Ren Dodge, Ludington Lab
//
// Prepares plate photographs for Circus and Gridiron: levels each image against
// a reference line you draw, then crops it to a rectangle, with an optional well
// grid drawn inside the rectangle so you can see where the wells will land.
//
// Per image:
//   draw a line along a straight edge  -> SPACE
//   adjust the crop rectangle          -> SPACE
//
// SHIFT adds a note to this image's row in the receipt, at any point.
//
// The image turns so your line ends up horizontal and pointing left-to-right,
// so the direction you draw in matters: draw the same edge right-to-left and
// the plate flips 180. That is the quick way to right an upside-down image.
// The previous image's line and rectangle are loaded each time, so SPACE alone
// accepts them unchanged.
//
// Source lives in src/. Do not edit the built file in dist/ or in Fiji's plugins
// folder - build.py overwrites both. See src/COILib.ijm for the house rules.
// =============================================================================

//@@COILIB@@

LONG_EDGE = 4000;  // px; images are scaled so their long edge is this
MIN_LINE  = 20;    // px; shorter than this is a slip of the mouse, not a line

// --------------------------------------------------------------- parameters --

coiRequireIJ(1.53);

Dialog.create("CROPTACULAR " + coiVersion());
	Dialog.addMessage("Batch straighten and crop, for Circus and Gridiron.");
	Dialog.addMessage("Per image:  draw a line along a straight edge, SPACE,\n" +
	                  "adjust the crop rectangle, SPACE.\n" +
	                  "SHIFT adds a note. The previous image's line and rectangle\n" +
	                  "are loaded each time, so SPACE alone accepts them.");
	Dialog.addMessage("The image turns so your line points left-to-right.\n" +
	                  "Draw the edge RIGHT-TO-LEFT to flip the plate 180.");
	Dialog.addChoice("Source:", newArray("Batch entire folder",
	                                     "Start from current image",
	                                     "Process single image"),
	                 coiPrefGet("crop.source", "Batch entire folder"));

	// Both folders are chosen here, labelled, rather than through two bare
	// choosers in sequence. macOS draws the native directory panel without a
	// title, so getDirectory("Choose a source directory") shows the operator
	// nothing about which folder is being asked for; v2 worked around that with
	// a waitForUser() popup before each one. Browse still opens the same panel,
	// but the label beside the field says what it is for, and both paths are
	// visible together before anything runs. Leave a field empty to be asked.
	Dialog.addDirectory("Images from:", coiPrefGet("crop.srcdir", ""));
	Dialog.addDirectory("Cropped to:",  coiPrefGet("crop.outdir", ""));

	Dialog.addString("Append to filename:", coiPrefGet("crop.suffix", "_crop"), 12);
	Dialog.addCheckbox("Show well grid inside the crop", coiPrefGetNum("crop.showgrid", 1));
	Dialog.addCheckbox("Resize long edge to " + LONG_EDGE + " px", coiPrefGetNum("crop.resize", 1));
	Dialog.addMessage("Grid preview:");
	Dialog.addNumber("Rows:",    coiPrefGetNum("grid.rows", 8));
	Dialog.addNumber("Columns:", coiPrefGetNum("grid.cols", 12));
	Dialog.addNumber("Gap:",     coiPrefGetNum("grid.gap", 10));
	Dialog.addNumber("Border:",  coiPrefGetNum("grid.border", 30));
Dialog.show();

source   = Dialog.getChoice();
srcField = coiDirPath(Dialog.getString());
outField = coiDirPath(Dialog.getString());
suffix   = Dialog.getString();
showGrid = Dialog.getCheckbox();
doResize = Dialog.getCheckbox();
rows     = Dialog.getNumber();
cols     = Dialog.getNumber();
gap      = Dialog.getNumber();
border   = Dialog.getNumber();

coiPrefSet("crop.source", source);
coiPrefSet("crop.suffix", suffix);
coiPrefSet("crop.showgrid", showGrid);
coiPrefSet("crop.resize", doResize);
coiPrefSet("grid.rows", rows);
coiPrefSet("grid.cols", cols);
coiPrefSet("grid.gap", gap);
coiPrefSet("grid.border", border);

if(rows < 1 || cols < 1) exit("Rows and columns must be at least 1.");


// ------------------------------------------------------------- what to do --

if(source == "Start from current image" || source == "Process single image"){
	if(nImages == 0) exit("Open an image first, or choose \"Batch entire folder\".");
	srcDir  = getDirectory("image");
	openImg = getTitle();
	if(srcDir == "") exit("That image has no folder on disk. Save it first.");
} else {
	srcDir = srcField;
	if(srcDir == "") srcDir = getDirectory("Choose the folder of images to crop");
	if(!File.isDirectory(srcDir)) exit("Not a folder:\n" + srcDir);
	openImg = "";
}

coiPrefSet("crop.srcdir", srcDir);

list = coiImageList(srcDir);
if(list.length == 0) exit("No image files in:\n" + srcDir);

if(source == "Start from current image"){
	at = coiIndexOf(list, openImg);
	if(at < 0) exit("Could not find " + openImg + " in its own folder.");
	list = Array.slice(list, at, list.length);
	close();
} else if(source == "Process single image"){
	at = coiIndexOf(list, openImg);
	if(at < 0) exit("Could not find " + openImg + " in its own folder.");
	list = newArray(openImg);
	close();
}

outDir = outField;
if(outDir == "") outDir = getDirectory("Choose where the cropped images go");
coiEnsureDir(outDir);
if(!File.isDirectory(outDir)) exit("Could not create the output folder:\n" + outDir);
if(outDir == srcDir) exit("The output folder must not be the source folder,\n" +
                          "or cropped images will be picked up on the next run.");
coiPrefSet("crop.outdir", outDir);

csv = outDir + "Croptactular-receipt.csv";
coiCsvStart(csv, "timestamp,tool,version,source_file,output_file,angle_applied," +
                 "crop_x,crop_y,crop_w,crop_h,rows,cols,gap,border,long_edge,notes");


// --------------------------------------------------------------- the batch --

// Progress goes to ImageJ's status bar, not a table window: nothing opens that
// the operator then has to close. The run is still recorded, in the CSV below.
lastLine = newArray(0);   // carried between images so SPACE alone accepts
lastRect = newArray(0);
notes    = "";

for(n = 0; n < list.length; n++){

	counter = "[" + (n+1) + "/" + list.length + "] ";

	setBatchMode("hide");
	open(srcDir + list[n]);
	if(doResize) coiResizeLongEdge(LONG_EDGE);
	setBatchMode("exit and display");

	notes = "";

	straight = straightenStep(lastLine,
		"CROPTACULAR " + counter + "straightening - draw a line, press SPACE when ready");
	lastLine = Array.slice(straight, 0, 4);
	angle    = straight[4];

	lastRect = cropStep(lastRect, rows, cols, gap, border, showGrid,
		"CROPTACULAR " + counter + "cropping - press SPACE when the box is set");

	makeRectangle(lastRect[0], lastRect[1], lastRect[2], lastRect[3]);
	run("Crop");
	Overlay.remove;
	run("Select None");

	outName = File.nameWithoutExtension + suffix;
	saveAs("Jpeg", outDir + outName);
	close();

	// The leading "" is load-bearing. An argument to a user-defined function
	// that BEGINS with a call to another user-defined function is parsed in
	// numeric mode by IJ1, so a string return fails with "Numeric return value
	// expected". A literal first puts the parser in string mode. build.py now
	// refuses to build this mistake.
	row = "" + coiCsvEscape(coiStamp()) + ",Croptactular," + coiVersion() + "," +
	      coiCsvEscape(list[n]) + "," + coiCsvEscape(outName + ".jpg") + "," +
	      d2s(angle, 3) + "," +
	      lastRect[0] + "," + lastRect[1] + "," + lastRect[2] + "," + lastRect[3] + "," +
	      rows + "," + cols + "," + gap + "," + border + "," +
	      (doResize * LONG_EDGE) + "," + coiCsvEscape(notes);
	coiCsvAppend(csv, row);
}

showStatus("CROPTACULAR done - " + list.length + " image(s), receipt in " + outDir);


// ------------------------------------------------------------------ steps --

function straightenStep(seed, status){
	setTool("line");
	if(seed.length == 4) makeLine(seed[0], seed[1], seed[2], seed[3]);

	// Seed the return values BEFORE the loop. In v2 these were assigned only
	// inside the rotation branch, so an already-level line, or SPACE after a
	// stray click, reached the return with them undefined and killed the macro.
	if(selectionType() == 5) getLine(lx1, ly1, lx2, ly2, lw);
	else { lx1 = 0; ly1 = 0; lx2 = getWidth(); ly2 = 0; }

	applied = 0;
	tick = 0;

	while(IJ.getToolName() == "line"){

		// Re-assert the instruction. ImageJ overwrites the status bar with the
		// cursor position on every mouse move, so a message set once before the
		// loop is gone the moment the operator moves the mouse. Every 10th turn
		// (~200 ms) is often enough to read and cheap enough not to matter; the
		// coordinates still show through while the mouse is actually moving.
		if(tick % 10 == 0) showStatus(status);
		tick++;

		// SPACE and SHIFT are handled whether or not a line is drawn, so
		// clicking the selection away cannot trap the operator here.
		if(isKeyDown("space")){
			setTool("rectangle");
			// Clear the straightening line on the way out. The return values were
			// captured above, so nothing is lost. Without this the line stays as
			// the active selection into the crop step - invisible on later images
			// only because the carried-over rectangle replaces it, but plainly
			// left behind on the first image, where there is no rectangle yet.
			run("Select None");
			coiAwaitKeyRelease("space");
		}
		else if(isKeyDown("shift")){
			notes = askNotes();
		}
		else if(selectionType() == 5){
			getLine(x1, y1, x2, y2, lw);
			a = coiLineAngle(x1, y1, x2, y2);
			if(a == 360) a = 0;

			// The angle is used as drawn, 0-360, NOT folded onto the nearest
			// horizontal. The image turns so the line ends up pointing
			// left-to-right, so drawing the edge right-to-left reads as 180 and
			// flips the plate - the quick way to right an upside-down image.
			//
			// Hold off while the mouse button is down. A settle timer was tried
			// here and is wrong: pausing part way through drawing a line looks
			// exactly like having finished one, so the image rotated mid-drag.
			getCursorLoc(cx, cy, cz, modifiers);

			// Ignore anything too short to be a deliberate line: a bare click
			// reads as 90, because coiLineAngle takes the vertical branch when
			// dx is 0, and would otherwise quarter-turn the image on a slip.
			if((a != 0) && (modifiers != 16)
			            && (coiLineLength(x1, y1, x2, y2) >= MIN_LINE)){
				getLine(lx1, ly1, lx2, ly2, lw);
				run("Rotate... ", "angle=" + a + " interpolation=Bilinear enlarge");
				applied = applied + a;
				wait(100);

				// Lay the line flat and left-to-right so it reads as 0 next time
				// round; otherwise a 180 flip would ask to flip again, for ever.
				// Built from the line's LENGTH, because a vertical line has
				// x1 == x2 and an endpoint copy gives a zero-length line, which
				// also reads as 90.
				flat = coiFlattenLine(lx1, ly1, lx2, ly2);
				makeLine(flat[0], flat[1], flat[2], flat[3]);
			}
		}
		wait(20);
	}
	return newArray(lx1, ly1, lx2, ly2, applied);
}


function cropStep(seed, rows, cols, gap, border, showGrid, status){
	setTool("rectangle");
	if(seed.length == 4) makeRectangle(seed[0], seed[1], seed[2], seed[3]);

	wasDown = false;
	tick = 0;

	while(IJ.getToolName() == "rectangle"){

		if(tick % 10 == 0) showStatus(status);
		tick++;

		if(isKeyDown("space")){
			if(selectionType() == 0){
				setTool("line");
				coiAwaitKeyRelease("space");
			} else {
				showStatus("Draw a crop rectangle before pressing SPACE");
			}
		}
		else if(isKeyDown("shift")){
			notes = askNotes();
		}
		else {
			// Draw the grid on the RELEASE and nowhere else: the button was down
			// the last time round this loop and is up now. Nothing is drawn while
			// the drag is in progress, so the grid cannot appear under the cursor
			// half way through sizing the box.
			getCursorLoc(cx, cy, cz, modifiers);
			isDown = (modifiers == 16) || (modifiers == 32) || (modifiers == 48);

			if(wasDown && !isDown && selectionType() == 0){
				getSelectionBounds(x, y, w, h);
				// coiDrawGrid no longer clears the overlay (Gridiron draws on top
				// of one), so the previous grid is removed here.
				if((w * h) != 0 && showGrid){
					Overlay.remove;
					coiDrawGrid(rows, cols, gap, border, "cyan");
				}
			}
			wasDown = isDown;
		}
		wait(20);
	}

	getSelectionBounds(fx, fy, fw, fh);
	return newArray(fx, fy, fw, fh);
}


function askNotes(){
	// The note is carried into this image's CSV row; nothing is displayed.
	coiAwaitKeyRelease("shift");
	Dialog.create("Note");
	Dialog.addString("Note for this image:", notes, 40);
	Dialog.show();
	text = Dialog.getString();
	showStatus("note saved: " + text);
	return text;
}
