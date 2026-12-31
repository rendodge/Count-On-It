// =============================================================================
// GRIDIRON - colony counting on gridded plates, COUNT ON-IT suite
// Ren Dodge, Ludington Lab
//
// For plates where colonies are arrayed in a rectangular grid of wells or
// spots - 8 x 12 by default, but any uniform grid. Reports a number per well.
//
// Per image:
//   put the rectangle round the whole grid   -> SPACE   (the grid previews live)
//   adjust the threshold                     -> OK
//   correct the selection by hand            -> OK      (optional)
//   then Continue / Redo / Save and exit
//
// The counting is Circus's, unchanged and shared: coiCountColonies() runs over
// the whole plate at once so the colony scale and the clump arithmetic are
// identical, and the per-particle results are only gathered into their wells
// afterwards. Changing Gridiron cannot make it disagree with Circus.
//
// WHAT CHANGED FROM 2beta, and why your counts will move:
//
//  1. v2 wrote run("Analyze Particles...", "size=mincolony-Infinity
//     circularity=mincircle-1.00 ...") with bare variable names. IJ1 sends
//     those through literally, so Min Size and Min Circ NEVER reached Analyze
//     Particles - the filter used whatever it last remembered. They apply now.
//     mincircle was never even assigned in v2, so that half of the string was
//     meaningless whatever ImageJ did with it.
//
//  2. v2's per-well "rejection rules" replaced a count with the strings "N/A"
//     or "E3" when a well looked suspect - a well too full, a well whose round
//     colonies made up less than a tenth of its area, a well whose mean colony
//     was ten times the plate's. Those strings then went into the results
//     table where a number was expected. Gridiron reports a number for every
//     well and puts the evidence beside it instead: how many round colonies
//     set that well's scale, and the largest clump it had to divide. A well
//     resting on one particle is visible in the output rather than silently
//     blanked.
//
//  3. Clumps are divided by a typical colony from the SAME WELL by default,
//     not from the whole plate. Colony size varies across a plate, and a well
//     is the natural neighbourhood. A well with too few round colonies to
//     trust falls back to the plate mean.
//
// Compare a plate against 2beta before trusting a batch.
//
// Source lives in src/. Do not edit the built file in dist/ or in Fiji's
// plugins folder - build.py overwrites both. See src/COILib.ijm for the rules.
// =============================================================================

//@@COILIB@@

BAND      = 200;    // px of black band under the receipt image
MIN_BOX   = 50;     // px; a rectangle smaller than this is a slip of the mouse
BOX_INSET = 100;    // px; the margin the step-2 box starts with, so its handles
                    // are reachable instead of being jammed against the frame
MIN_LINE  = 20;     // px; shorter than this is a slip, not a straightening line

// Degrees the last plate was turned by, carried on. `var`, because
// straightenPanel sets it: IJ1 lets a function READ a plain top-level variable
// but an assignment there makes a local one, and the carried turn was lost.
var seedAngle = 0;

// --------------------------------------------------------------- parameters --

coiRequireIJ(1.53);

// Two screens, because one was 31 rows tall and ran off a laptop display with
// the OK button below the bottom edge. The first holds what changes between
// batches; everything else keeps its remembered value unless the advanced tick
// is set. Fields are paired with addToSameRow so the setup screen is 10 rows.

// Everything the advanced screen owns is read first, so that leaving it shut
// keeps the stored values rather than zeroing them.
// A FRACTION of the array width now, not an absolute. A value of 1 or more is
// a px figure stored by an older version; there is no width to convert it with
// at this point, so it falls back to the default rather than being read as a
// fraction and swallowing the plate.
gapFrac     = coiRecallNum("grid.gap", 0.005);
if(gapFrac >= 1) gapFrac = 0.005;
gap         = 0;                    // px, derived once the array width is known
border      = coiRecallNum("grid.border", 1);
maxSize     = coiRecall("grid.maxsize", "Infinity");
minCirc     = coiRecallNum("grid.mincirc", 0.5);
maxAspect   = coiRecallNum("grid.maxaspect", 2.5);
meanCirc    = coiRecallNum("grid.meancirc", 0.85);
// The stored value may be the OLD, longer label ("a typical colony in the same
// well"), which is not in the new choice list. Normalised here so an upgrade
// does not silently fall through to the wrong mode.
clumpPick   = coiRecall("grid.clump", "same well");
if(indexOf(clumpPick, "same well") < 0) clumpPick = "whole plate";
else                                    clumpPick = "same well";
perCell     = coiRecallNum("grid.percell", 1);
openIters   = coiRecallNum("grid.open", 3);
mergedAbove = coiRecallNum("grid.mergedabove", 6);
maxMerged   = coiRecallNum("grid.maxmerged", 0.5);
maxSingle   = coiRecallNum("grid.maxsingle", 0.15);
maxCount    = coiRecallNum("grid.maxcount", 35);
plateMM     = coiRecallNum("grid.platemm", 110);
longEdge    = coiRecallNum("grid.longedge", 6000);
colDefault  = gridDefaultColumns();
colWanted   = coiRecall("grid.columns", colDefault);

Dialog.create("GRIDIRON " + coiVersion());
	Dialog.addMessage("COUNT ON-IT   " + coiLogoTail(), 15, "#0F6E56");

	Dialog.addString("Username:", coiUserDefault(), 24);

	Dialog.addChoice("Source:", newArray("Batch entire folder",
	                                     "Start from current image",
	                                     "Process single image"),
	                 coiRecall("grid.source", "Batch entire folder"));
	Dialog.addDirectory("Images from:", coiRecall("grid.srcdir", ""));
	Dialog.addDirectory("Receipts to:", coiRecall("grid.outdir", ""));

	Dialog.addNumber("Rows:", coiRecallNum("grid.rows", 8));
	Dialog.addToSameRow();
	Dialog.addNumber("Columns:", coiRecallNum("grid.cols", 12));

	// A plain ceiling on what one well can plausibly hold. Above it the well
	// is refused rather than reported, on the view that a count of 60 in a
	// 96-well spot is a measurement of a lawn, not of colonies. On the first
	// screen because it is a property of the ASSAY, not a tuning knob - and
	// `Force to count` at step 5 overrules it for any well you disagree about.
	// 0 switches it off.
	Dialog.addNumber("Reject a well above this many colonies:", maxCount);

	// The one number that matters most, and an AREA rather than a diameter -
	// a colony 25 px across is about 490 px of area. Set it by drawing instead
	// of typing wherever possible.
	Dialog.addNumber("Smallest colony (px area):", coiRecallNum("grid.minsize", 300));
	Dialog.addToSameRow();
	Dialog.addCheckbox("set it by drawing", coiRecallNum("grid.bysize", 1));

	Dialog.addChoice("Channel:", newArray("grays", "red", "green", "blue"),
	                 coiRecall("grid.channel", "grays"));
	Dialog.addToSameRow();
	// "grid only" counts nothing: straighten, crop, grid, band, note.
	Dialog.addChoice("Method:", newArray("watershed", "puddle", "grid only"),
	                 coiRecall("grid.method", "watershed"));

	Dialog.addString("Receipt suffix:", coiRecall("grid.suffix", "-COI-Receipt"), 14);

	Dialog.addCheckbox("Pause on each plate to correct by hand",
	                   coiRecallNum("grid.manual", 1));
	Dialog.addCheckbox("Change the advanced settings", 0);
Dialog.show();

source      = Dialog.getChoice();
channel     = Dialog.getChoice();
method      = Dialog.getChoice();

coiUserSet(Dialog.getString());
srcField    = coiDirPath(Dialog.getString());
outField    = coiDirPath(Dialog.getString());
suffix      = Dialog.getString();

rows        = Dialog.getNumber();
cols        = Dialog.getNumber();
maxCount    = Dialog.getNumber();
minSize     = Dialog.getNumber();

sizeByEye   = Dialog.getCheckbox();
allowManual = Dialog.getCheckbox();
advanced    = Dialog.getCheckbox();

if(advanced){
	Dialog.create("GRIDIRON - advanced");
		// The border was 40 px when cropping was a separate tool and the frame
		// could still hold plate rim. Step 2 crops to the array now, so there
		// is nothing at the edge to inset away - 1 px is the grid line itself.
		// The gap stays: growth BETWEEN wells belongs to neither of them.
		Dialog.addMessage("Grid insets (px):", 12);
		Dialog.addNumber("Gap (fraction of width):", gapFrac);
		Dialog.addToSameRow();
		Dialog.addNumber("Border:", border);

		Dialog.addMessage("Particle filter:", 12);
		Dialog.addString("Max size (px):", maxSize, 10);
		Dialog.addToSameRow();
		Dialog.addNumber("Min circularity:", minCirc);
		Dialog.addNumber("Max aspect ratio:", maxAspect);
		Dialog.addToSameRow();
			Dialog.addNumber("Open iterations at a 300 px colony:", openIters);

		Dialog.addMessage("Counting:", 12);
		Dialog.addNumber("Round enough to be one colony:", meanCirc);
		Dialog.addChoice("Size a clump against:",
		                 newArray("same well", "whole plate"), clumpPick);
		Dialog.addToSameRow();
		Dialog.addNumber("colonies needed per well:", perCell);

		Dialog.addMessage("Wells that cannot be counted (0 = never):", 12);
		Dialog.addNumber("A piece is merged above this many colonies:", mergedAbove);
		Dialog.addNumber("Refuse a well this merged:", maxMerged);
		Dialog.addToSameRow();
		Dialog.addNumber("or one colony this big:", maxSingle);

		Dialog.addNumber("Grid width (mm, for the scale bar):", plateMM);
		// A ceiling, not a target: nothing is enlarged to meet it. Set it
		// above your usual plate and it never fires.
		Dialog.addNumber("Downscale the array only if wider than (px):", longEdge);
	Dialog.show();

	clumpPick   = Dialog.getChoice();
	maxSize     = String.trim(Dialog.getString());
	gapFrac     = Dialog.getNumber();
	border      = Dialog.getNumber();
	minCirc     = Dialog.getNumber();
	maxAspect   = Dialog.getNumber();
	openIters   = Dialog.getNumber();
	meanCirc    = Dialog.getNumber();
	perCell     = Dialog.getNumber();
	mergedAbove = Dialog.getNumber();
	maxMerged   = Dialog.getNumber();
	maxSingle   = Dialog.getNumber();
	plateMM     = Dialog.getNumber();
	longEdge    = Dialog.getNumber();

	// Its own screen rather than more rows on the one above. Forty-four
	// checkboxes added to a dialog that is already twenty rows deep pushes the
	// OK button off a laptop display - which has happened here before. Each
	// screen stays short instead.
	colNames = gridColumnNames();
	colNow   = gridColumnKeep(colWanted);
	colTicks = newArray(colNames.length);
	// Not colTicks[i] = colNow[i] == 1: IJ1 will not take a comparison assigned
	// into an array element, and the macro stops here.
	for(i = 0; i < colNames.length; i++){
		colTicks[i] = false;
		if(colNow[i] == 1) colTicks[i] = true;
	}
	Dialog.create("GRIDIRON - results columns");
		Dialog.addMessage("Columns in the results file:", 12, "#0F6E56");
		Dialog.addCheckboxGroup(15, 3, colNames, colTicks);
		Dialog.addMessage("Unticking everything falls back to the default columns,\n" +
		                  "so the file is never written without columns.", 11, "#5F5E5A");
	Dialog.show();
	picked = "";
	nPicked = 0;
	for(i = 0; i < colNames.length; i++){
		if(Dialog.getCheckbox()){
			if(nPicked > 0) picked = picked + ",";
			picked = picked + colNames[i];
			nPicked = nPicked + 1;
		}
	}
	colWanted = picked;
}

// Parsed once, here, so every header and every row of the run is built from
// the same mask - they cannot drift apart.
COL_KEEP = gridColumnKeep(colWanted);

gridOnly = 0;
nSteps   = 6;
if(method == "grid only"){ gridOnly = 1; nSteps = 3; }

clumpMode = "typical";
if(startsWith(clumpPick, "same well")) clumpMode = "local";

coiPrefSet("grid.columns", colWanted);
coiPrefSet("grid.source", source);
coiPrefSet("grid.clump", clumpPick);
coiPrefSet("grid.method", method);
coiPrefSet("grid.channel", channel);
coiPrefSet("grid.maxsize", maxSize);
coiPrefSet("grid.suffix", suffix);
coiPrefSet("grid.rows", rows);
coiPrefSet("grid.cols", cols);
coiPrefSet("grid.gap", gapFrac);
coiPrefSet("grid.border", border);
coiPrefSet("grid.minsize", minSize);
coiPrefSet("grid.mincirc", minCirc);
coiPrefSet("grid.maxaspect", maxAspect);
coiPrefSet("grid.meancirc", meanCirc);
coiPrefSet("grid.percell", perCell);
coiPrefSet("grid.open", openIters);
coiPrefSet("grid.mergedabove", mergedAbove);
coiPrefSet("grid.maxmerged", maxMerged);
coiPrefSet("grid.maxsingle", maxSingle);
coiPrefSet("grid.maxcount", maxCount);
coiPrefSet("grid.platemm", plateMM);
coiPrefSet("grid.longedge", longEdge);
coiPrefSet("grid.bysize", sizeByEye);
coiPrefSet("grid.manual", allowManual);

// Shape decides before size: see coiCountColonies. A particle that is NOT
// round is one colony below SPLIT_ABOVE times a typical colony; a ROUND one
// is one colony right up to ROUND_SPLIT, because colonies vary in size and a
// merged pair is rarely round.
//
// SPLIT_ABOVE stays at 1.5: a NON-round blob half again the size of a colony
// really is likely to be two that merged, and raising it would undercount
// exactly the clumps the estimator exists for. The fault was never this
// number - it was applying it to round particles as well.
SPLIT_ABOVE = 1.5;
ROUND_SPLIT = 4.0;
// The binary smoothing is scaled against these. SMOOTH_REF is the colony size
// the stated Open iterations and BLUR_AT_REF belong to; at SMOOTH_FLOOR there
// is no smoothing at all, because at that size there is no colony left after
// any. Both are areas in px.
SMOOTH_REF   = 300;
SMOOTH_FLOOR = 16;
BLUR_AT_REF  = 2;
if(maxSize == "") maxSize = "Infinity";
maxArea = gridMaxArea(maxSize);
rows = round(rows);
cols = round(cols);
if(rows < 1 || cols < 1) exit("The grid needs at least one row and one column.");
// coiWellLabel runs out of letters past 16 rows; say so now rather than
// producing blank labels half way through a batch.
if(rows > 16) exit("Gridiron labels rows A to P, so at most 16 rows.\n" +
                   "You asked for " + rows + ".");
if(cols > 26) exit("At most 26 columns.\nYou asked for " + cols + ".");
if(plateMM <= 0) exit("Grid width must be greater than 0.");
if(longEdge < 200) exit("The downscale ceiling must be at least 200 px.\nYou asked for " + longEdge + ".");

cells = rows * cols;


// ------------------------------------------------------------- what to do --

if(source == "Start from current image" || source == "Process single image"){
	if(nImages == 0) exit("Open an image first, or choose \"Batch entire folder\".");
	srcDir  = getDirectory("image");
	openImg = getTitle();
	if(srcDir == "") exit("That image has no folder on disk. Save it first.");
	close();
} else {
	srcDir = srcField;
	if(srcDir == "") srcDir = getDirectory("Choose the folder of plate images");
	if(!File.isDirectory(srcDir)) exit("Not a folder:\n" + srcDir);
	openImg = "";
}
coiPrefSet("grid.srcdir", srcDir);

list = coiImageList(srcDir);
if(list.length == 0) exit("No image files in:\n" + srcDir);

if(source == "Start from current image"){
	at = coiIndexOf(list, openImg);
	if(at < 0) exit("Could not find " + openImg + " in its own folder.");
	list = Array.slice(list, at, list.length);
} else if(source == "Process single image"){
	at = coiIndexOf(list, openImg);
	if(at < 0) exit("Could not find " + openImg + " in its own folder.");
	list = newArray(openImg);
}

outDir = outField;
if(outDir == "") outDir = getDirectory("Choose where the receipts go");
coiEnsureDir(outDir);
if(!File.isDirectory(outDir)) exit("Could not create the output folder:\n" + outDir);
if(outDir == srcDir) exit("The receipts folder must not be the source folder,\n" +
                          "or receipts will be counted on the next run.");
coiPrefSet("grid.outdir", outDir);

// One file, fresh per run so a second pass never overwrites the first, and
// written a row at a time as each plate is accepted - so an interrupted batch
// still leaves everything counted so far on disk.
//
// There was a second file in 2beta's layout, wells down and images across. It
// is gone: it could only be written once the batch was over, which is exactly
// when a crash loses it, and one row per well reshapes into that layout in a
// line of pandas:
//     df.pivot(index="well", columns="image", values="colonies")
stamp = coiFileStamp();
if(gridOnly == 1){
	// Nothing was counted, so there are no wells to list - a wells file full
	// of zeros would read as a result. One row per plate instead, because the
	// note on the band is cut short when it is long and has to be whole
	// somewhere.
	csv = coiUniquePath(outDir, "Gridiron-grids_" + stamp, ".csv");
	coiCsvStart(csv, gridOnlyHeader());
} else {
	csv = coiUniquePath(outDir, "Gridiron-wells_" + stamp, ".csv");
	coiCsvStart(csv, gridHeader());
}


// --------------------------------------------------------------- the batch --

run("Colors...", "selection=yellow");

// The plate on the left, the panel and the tool windows down the right.
// Closing these first is what makes the placement stick: ImageJ reads the
// stored position when the window is created, so one already open would
// simply stay where it was.
IMAGE_WIDTH = 0.7;
coiCloseWindow("Threshold");
coiCloseWindow("ROI Manager");
coiCloseWindow("Log");                 // the instructions board for steps 1-2
coiCloseWindow("Results");
coiDockRight("threshold", 0.42);
coiDockRight("manager", 0.68);
coiDockRight("log", 0.04);
// Analyze Particles re-creates the Results window on every plate, and its
// saved position is wherever it was last dragged - top left by default, which
// is exactly where the plate is. It shares the ROI Manager's slot because it
// is closed again a few lines after it appears; what matters is only that it
// never opens over the image.
coiDockRight("results", 0.68);

seedX = -1; seedY = -1; seedW = -1; seedH = -1;   // rectangle, carried on
gridX = 0; gridY = 0;                            // grid origin in the margined frame
lowCut = -1; highCut = -1;
notes  = "";
grand  = 0;
plates = 0;

for(n = 0; n < list.length; n++){

	counter = "[" + (n+1) + "/" + list.length + "] ";
	redo    = true;
	notes   = "";

	while(redo){
		redo = false;
		run("Close All");
		if(roiManager("count") > 0) roiManager("reset");
		run("Clear Results");

		setBatchMode("hide");
		open(srcDir + list[n]);
		stem = File.nameWithoutExtension;
		coiCaptureTime(srcDir + list[n]);
		setBatchMode("exit and display");
		coiPlaceImage(IMAGE_WIDTH);

		title = getTitle();
		// Grid only keeps a typed note through a start-over. A counting run
		// cannot: the counter writes notes of its own ("no particles found")
		// and a redo may make them untrue.
		if(gridOnly == 0) notes = "";

		// --- 1. straighten ---------------------------------------------------
		// Was a separate tool. A plate photographed at an angle has to be
		// levelled before a rectangular grid can sit on it, and running two
		// tools over the same folder to do that was busywork.
		straightenPanel(counter + list[n], nSteps);

		// --- 2. the grid ------------------------------------------------------
		box = gridPanel(counter + list[n], nSteps);
		run("Select None");
		makeRectangle(box[0], box[1], box[2], box[3]);
		run("Crop");
		run("Select None");
		seedX = box[0]; seedY = box[1]; seedW = box[2]; seedH = box[3];

		// A CEILING on work, not a target. Downscales a very large plate and
		// leaves everything else alone, because resampling costs exactly the
		// detail that is hardest to spare here: halving the long edge halves
		// every colony diameter and softens every edge before the threshold
		// sees it. Carrying pixel settings between plates - the reason to
		// normalise - is handled instead by measuring the colony on each plate
		// and deriving the gap, blur and Open from it.
		//
		// 0: do NOT turn a portrait result landscape. The operator has just
		// straightened this image, and a 12 x 8 array cropped portrait would
		// come back with its rows and columns swapped.
		coiCapLongEdge(longEdge, 0);

		// The crop leaves the array filling the frame; the margin then puts a
		// labelled black border round it, so the grid origin is the margin
		// rather than 0,0. Every coordinate below is in the margined frame.
		getDimensions(gw, gh, gch, gsl, gfr);
		gridW = gw;  gridH = gh;
		gap   = coiGapPixels(gapFrac, gridW);
		gridX = coiAddLabelMargin();
		gridY = gridX;

		// --- grid only: the plate is finished here ----------------------------
		if(gridOnly == 1){
			Overlay.remove;
			makeRectangle(gridX, gridY, gridW, gridH);
			coiDrawGrid(rows, cols, gap, border, "cyan");
			run("Select None");
			coiDrawWellLabels(rows, cols, gridX, gridY, gridW, gridH);
			run("Set Scale...", "distance=" + gridW + " known=" + plateMM + " unit=mm");
			coiStampReceipt(list[n], "Grid only   (" + rows + " x " + cols + " wells)", BAND);
			coiPlaceImage(IMAGE_WIDTH);

			coiPanelOpen("GRIDIRON", 3, nSteps, "Add a note, or start over",
			    counter + list[n] + "\n" +
			    "Straightened, cropped, and the grid is on.\n" +
			    "Nothing is counted in grid only.\n \n" +
			    "A note is printed bottom right on the band, and\n" +
			    "saved in full in the grids file.\n \n" +
			    "Start over reopens the photograph and goes back to\n" +
			    "straightening. It begins from the turn and the box\n" +
			    "you just used, so you only correct what was off.");
			Dialog.addChoice("Next:", newArray("Continue", "Start over", "Save and exit"));
			Dialog.addString("Notes:", notes, 24);
			Dialog.show();
			next  = Dialog.getChoice();
			notes = Dialog.getString();
			if(next == "Start over"){
				redo = true;
				continue;
			}
			coiStampNote(notes);

			// "-grid" on the end, so it reads apart from the counted receipt
			// of the same plate.
			receipt = coiSaveReceipt(outDir, stem + suffix + "-grid");
			coiCsvAppend(csv, gridOnlyRow(list[n], receipt));
			plates = plates + 1;
			if(next == "Save and exit"){
				run("Close All");
				showStatus("GRIDIRON stopped after " + plates + " plate(s), grid only. Notes in " + csv);
				exit();
			}
			continue;
		}

		// --- 3. what a colony is -------------------------------------------
		// Typing a pixel area is guesswork, and getting it wrong is what made
		// every other number wrong: too small and plate-rim debris passes the
		// filter AND sets the colony scale. Drawing round the smallest colony
		// is a direct measurement.
		//
		// Offered on EVERY plate, not just the first: colony size varies from
		// plate to plate as much as it does across one, and a batch that mixes
		// a sparse plate with a confluent one should not share a figure
		// measured on whichever happened to come first. OK alone keeps it, so
		// the cost of the step on an unchanged plate is one keypress.
		if(sizeByEye){
			minSize = colonyPanel(minSize);
			coiPrefSet("grid.minsize", minSize);
		}

		// Cropping and the margin change the shape, so the window is placed
		// again, and the labels go up straight away - they are what the
		// "force this well" fields at step 4 are typed from.
		coiPlaceImage(IMAGE_WIDTH);
		coiDrawWellLabels(rows, cols, gridX, gridY, gridW, gridH);

		// The photograph stays untouched and becomes the receipt; a copy is
		// destroyed to find the particles.
		//
		// A copy is unavoidable either way, because Convert to Mask replaces
		// the pixels and a receipt of black-and-white blobs is no use. What
		// changed is WHICH one survives. The old arrangement segmented the
		// original and kept a copy of the photograph, then pasted that
		// photograph back over the mask twice to build the receipt - so the
		// saved image was a mask with a picture laid on it, and coiDrawGrid
		// had to be careful never to clear the overlay that picture lived in.
		plateTitle = title;
		run("Duplicate...", "title=COI-work");
		workTitle = getTitle();

		// --- 3b. channel ------------------------------------------------------
		// On the copy, so the receipt keeps its colour.
		workTitle = coiPickChannel(workTitle, channel);
		selectWindow(workTitle);
		coiPlaceImage(IMAGE_WIDTH);

		// --- 4. threshold ----------------------------------------------------
		selectWindow(workTitle);
		run("Remove Overlay");
		if(lowCut < 0) setAutoThreshold("Default dark");
		else           setThreshold(lowCut, highCut);
		run("Threshold...");
		coiPanelOpen("GRIDIRON", 4, 6, "Set the threshold",
		    counter + list[n] + "\n \n" +
		    "In the Threshold window on the right, move the sliders\n" +
		    "until the colonies are red and the agar is not.\n \n" +
		    "Faint colonies need the LOWER slider pulled down; if\n" +
		    "the agar starts filling in, you have gone too far.\n \n" +
		    "A colony exists from here on only if it is red NOW.\n" +
		    "The setting carries to the next plate.");
		Dialog.show();
		getThreshold(lowCut, highCut);
		if(lowCut < 0) exit("No threshold was set.");
		setThreshold(lowCut, highCut);

		// --- 4b. find the particles -------------------------------------------
		if(method == "watershed") gridironWatershed();
		else                      gridironPuddle();

		// --- 4c. count, then gather into wells --------------------------------
		cellCounts   = newArray(cells);
		cellParts    = newArray(cells);
		cellScale    = newArray(cells);
		cellBiggest  = newArray(cells);
		cellMerged   = newArray(cells);
		cellShare    = newArray(cells);
		cellOverride = newArray(cells);
		cellNA       = newArray(cells);
		nOutside = 0;
		nForced  = 0;
		badLabels = 0;
		total = 0;
		// Kept because the Results window is closed before the hand-correction
		// step: closing it discards the table, and step 6 still reports this.
		nParticles = nResults;
		if(nResults == 0){
			notes = "no particles found";
		} else {
			areas   = coiResultsColumn("Area");
			circs   = coiResultsColumn("Circ.");
			aspects = coiResultsColumn("AR");
			partX   = coiResultsColumn("X");
			partY   = coiResultsColumn("Y");
			// Area over convex area. An overgrown spot that thresholded as a
			// ring has a small area but a well-filling footprint.
			solids  = coiResultsColumn("Solidity");

			// Which well each particle is in, gap and border excluded. Anything
			// with no well is dropped before counting, so growth in the border
			// cannot set the colony scale that every clump estimate is divided
			// by.
			cellOf = coiAssignCells(partX, partY, cols, rows, gap, border,
			                        gridX, gridY, gridW, gridH);
			wellAreas = coiCellAreas(cols, rows, gap, border,
			                                 gridX, gridY, gridW, gridH);
			rejected = newArray(nResults);
			for(k = 0; k < nResults; k++){
				if(cellOf[k] < 0){ rejected[k] = 1; nOutside = nOutside + 1; }
			}
			// A piece over the maximum size is not a colony, so it counts
			// nothing and has no say in the scale - but it is growth, and the
			// well holding it cannot be counted. Analyze Particles used to
			// drop these, and a well with only a lawn in it then read 0.
			tooBig = coiFlagAbove(areas, maxArea);
			for(k = 0; k < nResults; k++){
				if(tooBig[k] == 1 && rejected[k] == 0) rejected[k] = 2;
			}
			// A piece too ragged for the circularity limit counts nothing
			// either. It used to be dropped the same way, so a well with only
			// that in it read 0. It is weighed below as growth that cannot be
			// counted: a well that is mostly ragged is refused, and one
			// scratch beside plenty of colonies is not. 3 marks it cyan.
			ragged = gridRagged(circs);
			for(k = 0; k < nResults; k++){
				if(ragged[k] == 1 && rejected[k] == 0) rejected[k] = 3;
			}
			outside = newArray(nResults);
			for(k = 0; k < nResults; k++) if(rejected[k] == 1) outside[k] = 1;

			keptAreas = coiKeepWhereZero(areas, rejected);
			keptCircs = coiKeepWhereZero(circs, rejected);
			keptAsp   = coiKeepWhereZero(aspects, rejected);
			keptCell  = coiKeepWhereZero(cellOf, rejected);

			// A typical colony area from each particle's own WELL. Empty unless
			// the well-local mode is chosen, and ignored by the other modes.
			localScale = newArray(0);
			if(clumpMode == "local"){
				localScale = coiLocalAreasByCell(keptAreas, keptCircs, keptCell,
				                                 cells, meanCirc, minSize, perCell);
			}

			// The whole plate at once - the same call Circus makes, so the two
			// tools cannot drift apart.
			kept   = coiCountColonies(keptAreas, keptCircs, keptAsp,
			                          meanCirc, maxAspect, minSize,
			                          SPLIT_ABOVE, ROUND_SPLIT, localScale);
			counts = coiScatterWhereZero(kept, rejected);

			ones       = newArray(nResults);
			roundFlags = coiIndicator(circs, meanCirc);
			for(k = 0; k < nResults; k++){
				if(rejected[k] != 0) roundFlags[k] = 0;
				else                 ones[k] = 1;
			}

			cellCounts  = coiCellSums(counts, cellOf, cells);
			cellParts   = coiCellSums(ones, cellOf, cells);
			cellScale   = coiCellSums(roundFlags, cellOf, cells);
			cellBiggest = coiCellMaxima(counts, cellOf, cells);

			// Which wells cannot be counted: most of their growth in pieces
			// that are not round and are much larger than one colony.
			merged = coiFlagMergedMass(areas, circs, meanCirc,
			                           COI_SCALE_MEAN, mergedAbove);
			for(k = 0; k < nResults; k++) if(rejected[k] != 0) merged[k] = 0;
			for(k = 0; k < nResults; k++) if(rejected[k] == 3) merged[k] = 1;
			cellMerged = coiCellSums(merged, cellOf, cells);
			inWell = coiKeepWhereZero(cellOf, outside);
			cellNA = coiFlagUnresolvedWells(coiKeepWhereZero(areas, outside),
			                                coiKeepWhereZero(merged, outside),
			                                inWell, cells, maxMerged);

			// A spot grown out to fill its well. Independent of shape, because
			// such growth is usually ROUND and the merged rule never sees it.
			prints    = coiFootprints(areas, solids);

			// The share the rule is thresholded against, kept per well so it
			// can be read back off a finished run.
			shares = newArray(nResults);
			for(k = 0; k < nResults; k++){
				c = cellOf[k];
				if(c < 0) continue;
				if(wellAreas[c] <= 0) continue;
				shares[k] = prints[k] / wellAreas[c];
			}
			cellShare = coiCellMaxima(shares, cellOf, cells);

			oversized = coiFlagOversizedWells(coiKeepWhereZero(prints, outside),
			                                  inWell, cells, wellAreas, maxSingle);
			for(c = 0; c < cells; c++) if(oversized[c] == 1) cellNA[c] = 1;
			bigPieces = coiCellSums(tooBig, cellOf, cells);
			for(c = 0; c < cells; c++) if(bigPieces[c] > 0) cellNA[c] = 1;
			// The plain backstop, for anyone who would rather say outright
			// that above some number is not a count.
			if(maxCount > 0){
				for(c = 0; c < cells; c++) if(cellCounts[c] > maxCount) cellNA[c] = 1;
			}

			// A refused well contributes nothing to the plate total, and its
			// particles are drawn orange so the receipt shows what was refused.
			for(k = 0; k < nResults; k++){
				if(rejected[k] == 1) continue;
				if(cellNA[cellOf[k]] == 1) rejected[k] = 2;
			}

			total = countableTotal(cellCounts, cellNA);
			if(coiSum(cellNA) == 0){
				if(total <= 0) notes = "colonies not detected";
			}
			coiMarkColonies(counts, rejected);
		}
		nRefused = coiSum(cellNA);
		autoCounts = Array.copy(cellCounts);
		autoTotal  = total;
		autoNA     = Array.copy(cellNA);

		// --- 6. compose the overlay -------------------------------------------
		// Straight onto the photograph. The ROIs are in the same coordinates
		// as the copy they were found on, so they land correctly.
		coiCloseWindow(workTitle);
		// Everything the Results table held is in arrays by now, and from here
		// on the operator needs the plate, not a table of particle rows on top
		// of it. IJ1 macros can send a window toFront but not toBack, so the
		// only way to get it out of the way is to close it.
		coiCloseWindow("Results");
		selectWindow(plateTitle);
		coiPlaceImage(IMAGE_WIDTH);
		Overlay.remove;
		roiManager("Show All with labels");
		makeRectangle(gridX, gridY, gridW, gridH);
		coiDrawGrid(rows, cols, gap, border, "cyan");
		run("Select None");
		coiDrawWellLabels(rows, cols, gridX, gridY, gridW, gridH);
		drawCellCounts(cellCounts, cellNA, gridX, gridY, gridW, gridH);
		// The scale is set LAST, with the band, so that nothing downstream can
		// measure under it. Setting it here, before the hand-correction step,
		// is what turned the ROI areas into mm2 and quietly cleared every N/A.

		// --- 5. corrections by hand ------------------------------------------
		// The counter gets the easy wells right and the hard ones wrong, and
		// only the operator can tell which is which. Edits are made on the ROI
		// manager, then every well total is rebuilt from the ROI labels - the
		// counts array no longer lines up once outlines have been removed.
		manualDelta = 0;
		if(allowManual){
			run("Select None");
			setTool("multipoint");
			roiManager("Show All with labels");
			coiPanelOpen("GRIDIRON", 5, 6, "Correct it by hand",
			    counter + list[n] + "\n" +
			    "Counted " + total + " over " + (cells - nRefused) +
			    " countable wells of " + cells + ".\n \n" +
			    "TOOL   .:   multi-point  (already selected)\n \n" +
			    "1  REMOVE FIRST - click an outline, or its row in\n" +
			    "   the ROI Manager on the right, then Delete there\n" +
			    "2  THEN ADD - click each colony that was missed\n \n" +
			    "That order matters: selecting an outline replaces\n" +
			    "the multi-point selection, so points added before\n" +
			    "a deletion are lost.\n \n" +
			    "Judged again on OK, so clearing a lawn out of a\n" +
			    "refused well can make it countable. The three\n" +
			    "fields below beat every rule, this plate only.");
			// Overriding the verdict itself. Deleting outlines can turn an
			// N/A back into a count, but there was no way to go the other way
			// - to say "whatever the rules make of this well, I cannot count
			// it". Named the way the receipt and the results file name wells.
			coiPanelLegend("outside every well", true);
			Dialog.addString("Force to N/A (e.g. B9 C3):", "", 18);
			Dialog.addString("Force to count:", "", 18);
			// A well with growth in it that is not colonies - a smear, a
			// bubble, a scratch - is a real zero, not an N/A and not whatever
			// the particles add up to. Neither of the other two says that.
			Dialog.addString("Force to 0:", "", 18);
			Dialog.show();
			forceNA    = Dialog.getString();
			forceCount = Dialog.getString();
			forceZero  = Dialog.getString();

			// Points left on the image become colonies, drawn at the size the
			// counter believes a colony to be so the receipt reads sensibly.
			if(selectionType() == 10){
				getSelectionCoordinates(addX, addY);
				spot = 12;
				if(COI_SCALE_MEAN > 0) spot = sqrt(COI_SCALE_MEAN / PI);
				for(a = 0; a < addX.length; a++){
					makeOval(addX[a] - spot, addY[a] - spot, 2 * spot, 2 * spot);
					roiManager("add");
					roiManager("Select", roiManager("count") - 1);
					roiManager("Rename", "+");
					roiManager("Set Color", "green");
				}
				run("Select None");
			}
			// Everything is rebuilt from the ROI manager as it now stands, and
			// the wells are JUDGED AGAIN: deleting the lawn out of a refused
			// well should make it countable, and the operator has no other way
			// to say so.
			roiCell   = coiRoiCellIndices(cols, rows, gap, border,
			                              gridX, gridY, gridW, gridH);
			roiLabels = coiRoiLabelCounts();
			roiOnes   = newArray(roiLabels.length);
			for(a = 0; a < roiOnes.length; a++) roiOnes[a] = 1;

			cellCounts = coiCellSums(roiLabels, roiCell, cells);
			cellParts  = coiCellSums(roiOnes, roiCell, cells);
			// The wells are judged again from what is left. Deleting the lawn
			// out of a refused well should make it countable, and the operator
			// has no other way to say so.
			//
			// Merged masses are MEASURED again rather than read off a label.
			// They used to be found by looking for the "#" the marker wrote,
			// which stopped existing when that symbol was removed - and it
			// would have been wrong anyway for an outline the operator had
			// just added or reshaped.
			roiAreas = newArray(roiLabels.length);
			roiCircs = newArray(roiLabels.length);
			roiPrints = newArray(roiLabels.length);
			for(a = 0; a < roiLabels.length; a++){
				roiManager("Select", a);
				// getRawStatistics, NOT getStatistics: once Set Scale has run,
				// getStatistics returns CALIBRATED area - mm2 here - while the
				// colony scale, the well areas and every threshold they are
				// compared against are in pixels. That mismatch made every
				// outline look microscopic, so nothing was ever a merged mass
				// or an oversized spot, and every N/A well silently became
				// countable the moment the hand-correction step ran.
				getRawStatistics(pxArea);
				roiAreas[a] = pxArea;
				// A hand-drawn point or oval has no meaningful circularity;
				// NaN reads as "not round" everywhere else, so it is forced
				// to 1 here - a colony the operator added is a colony.
				cc = getValue("Circ.");
				if(isNaN(cc)) cc = 1;
				roiCircs[a] = cc;
				// Convex area of the selection, so a ring left in place after
				// hand editing is still judged on the ground it covers.
				roiPrints[a] = pxArea;
				// Only for selection types that can BE concave: a rectangle
				// (0), an oval (1) and a point (10) already are their own
				// hull, and Convex Hull on one is at best a waste and at
				// worst an error that would stop the macro mid-plate.
				st = selectionType();
				if(st == 2 || st == 3 || st == 4 || st == 9){
					run("Convex Hull");
					getRawStatistics(hullArea);
					if(hullArea > pxArea) roiPrints[a] = hullArea;
					roiManager("Select", a);
				}
			}
			run("Select None");
			roiMerged = coiFlagMergedMass(roiAreas, roiCircs, meanCirc,
			                              COI_SCALE_MEAN, mergedAbove);
			// Only outlines worth nothing: a colony the counter or the operator
			// counted is not ragged growth, whatever its outline measures.
			ragged = gridRagged(roiCircs);
			for(a = 0; a < ragged.length; a++){
				if(ragged[a] == 1 && roiLabels[a] == 0) roiMerged[a] = 1;
			}
			cellNA   = coiFlagUnresolvedWells(roiAreas, roiMerged, roiCell,
			                                  cells, maxMerged);
			wellAreas = coiCellAreas(cols, rows, gap, border,
			                                 gridX, gridY, gridW, gridH);
			oversized = coiFlagOversizedWells(roiPrints, roiCell, cells,
			                                  wellAreas, maxSingle);
			for(c = 0; c < cells; c++) if(oversized[c] == 1) cellNA[c] = 1;
			// Same rule on what is left, so deleting the big outline makes
			// the well countable again.
			tooBig    = coiFlagAbove(roiAreas, maxArea);
			bigPieces = coiCellSums(tooBig, roiCell, cells);
			for(c = 0; c < cells; c++) if(bigPieces[c] > 0) cellNA[c] = 1;
			if(maxCount > 0){
				for(c = 0; c < cells; c++) if(cellCounts[c] > maxCount) cellNA[c] = 1;
			}

			// Last, so the operator's word beats every rule. Recorded in
			// `override` rather than folded in silently: a well a human
			// overruled is a different kind of result from one the rules
			// decided, and whoever reads the file should be able to tell.
			badLabels = 0;
			naList = coiWellList(forceNA, cols, rows);
			badLabels = badLabels + COI_WELLS_BAD;
			for(a = 0; a < naList.length; a++){
				cellNA[naList[a]] = 1;
				cellOverride[naList[a]] = 1;
			}
			okList = coiWellList(forceCount, cols, rows);
			badLabels = badLabels + COI_WELLS_BAD;
			for(a = 0; a < okList.length; a++){
				cellNA[okList[a]] = 0;
				cellOverride[okList[a]] = 2;
			}
			// Last of the three, so "this well is empty" beats both of the
			// others if a label is typed into more than one field. A forced
			// zero is COUNTABLE - it contributes a real 0 to the plate total,
			// which is the whole difference between it and an N/A.
			zeroed = newArray(cells);
			zeroList = coiWellList(forceZero, cols, rows);
			badLabels = badLabels + COI_WELLS_BAD;
			for(a = 0; a < zeroList.length; a++){
				cellNA[zeroList[a]] = 0;
				cellCounts[zeroList[a]] = 0;
				cellOverride[zeroList[a]] = 3;
				zeroed[zeroList[a]] = 1;
			}
			nForced = naList.length + okList.length + zeroList.length;

			nRefused = coiSum(cellNA);
			// Repaint, so a well forced any of the three ways looks like its
			// verdict: orange for refused, and a zeroed well's particles in
			// the rejected colour, since the receipt would otherwise show
			// outlines marked + above a well that reads 0.
			coiRecolourWells(roiCell, cellNA, zeroed);

			total       = countableTotal(cellCounts, cellNA);
			manualDelta = total - autoTotal;
			// The numbers printed on the receipt must be the corrected ones.
			//
			// Z-ORDER. ImageJ paints the ROI Manager's "Show All" list ABOVE
			// the overlay, so while the manager was drawing the outlines the
			// well counts sat behind them and a crowded well hid its own
			// number. Nothing reorders those two layers.
			//
			// So once the editing is over, the outlines are moved INTO the
			// overlay and the manager's display is switched off. Within one
			// overlay the order is the order things were added, so the counts
			// go on last and land on top. "From ROI Manager" replaces the
			// overlay outright, which is why it runs FIRST and the grid, the
			// well labels and the counts are all drawn after it.
			roiManager("Show None");
			Overlay.remove;
			if(roiManager("count") > 0){
				run("From ROI Manager");
				// The outlines carry their count as a name; without these the
				// + and (+n) marks would vanish with the manager's display.
				Overlay.drawLabels(true);
				Overlay.useNamesAsLabels(true);
			}
			makeRectangle(gridX, gridY, gridW, gridH);
			coiDrawGrid(rows, cols, gap, border, "cyan");
			run("Select None");
			coiDrawWellLabels(rows, cols, gridX, gridY, gridW, gridH);
			drawCellCounts(cellCounts, cellNA, gridX, gridY, gridW, gridH);
		}

		// --- 6c. the band, applied last ---------------------------------------
		// After the corrections, so the printed total is the final one, and so
		// the canvas is not resized underneath the ROIs while they are edited.
		run("Set Scale...", "distance=" + gridW + " known=" + plateMM + " unit=mm");
		coiStampReceipt(list[n], "Colonies counted = " + total +
		                "   (" + rows + " x " + cols + " wells, " +
		                nRefused + " N/A)", BAND);

		// --- 6. accept, redo, or stop -----------------------------------------
		// A count that is not a number must never reach the results file.
		if(isNaN(total)){
			exit("Gridiron could not count " + list[n] + ".\n \n" +
			     "The colony total came out as NaN, which means the particle\n" +
			     "measurements were not what the counter expected. Nothing has\n" +
			     "been written for this image. Please report this.");
		}

		// Non-blocking, so the image window stays usable while this is open -
		// you can select it, zoom, and scroll the overlay before deciding.
		thinnest = thinnestWell(cellScale, cellCounts, cellNA);
		coiPanelOpen("GRIDIRON", 6, 6, "Check it, then choose",
		    counter + list[n] + "\n" +
		    "Counted " + total + " over " + (cells - nRefused) +
		    " countable wells of " + cells + ",\n" +
		    "from " + nParticles + " particles. Automatic total " + autoTotal +
		    ", hand " + manualDelta + ".\n \n" +
		    "Scale: " + COI_SCALE_N + " round colony(s), median area " +
		    d2s(COI_SCALE_MEAN, 0) + ".\n" +
		    nRefused + " well(s) N/A; " + nOutside + " particle(s) outside a well.\n" +
		    forcedLine(nForced, badLabels) + thinnest);
		coiPanelLegend("outside every well", true);
		Dialog.addChoice("Next:", newArray("Continue", "Redo this image", "Save and exit"));
		Dialog.addString("Notes:", notes, 24);
		Dialog.show();
		next  = Dialog.getChoice();
		notes = Dialog.getString();
		// Onto the band, bottom right. The band already exists - it is stamped
		// before this step so the printed total is the final one - so the note
		// is added to it rather than the whole thing being stamped twice.
		coiStampNote(notes);

		if(next == "Redo this image"){
			redo = true;
			continue;
		}

		receipt = coiSaveReceipt(outDir, stem + suffix);
		writeWellRows(list[n], cellCounts, autoCounts, cellParts, cellScale,
		              cellBiggest, cellMerged, cellShare, cellOverride, cellNA,
		              gridChanges(autoCounts, autoNA, cellCounts, cellNA));
		grand = grand + total;
		plates = plates + 1;

		if(next == "Save and exit"){
			run("Close All");
			showStatus("GRIDIRON stopped after " + plates + " plate(s). Results in " + csv);
			exit();
		}
	}
}

run("Close All");
if(gridOnly == 1)
	showStatus("GRIDIRON done - " + plates + " plate(s), grid only. Notes in " + csv);
else
	showStatus("GRIDIRON done - " + plates + " plate(s), " + grand + " colonies. Results in " + csv);


// tests/Gridiron_test.ijm splices in everything past the marker below, so the
// functions after it are parse-checked and the pure ones are tested. Keep every
// function below it, and keep the marker the last thing on its own line - the
// splice is a plain string split, so trailing text would become code.
//@@FUNCS_BELOW@@

// ------------------------------------------------------------------ steps --

function straightenPanel(label, steps){
	// Step 1, live like step 2 and for the same reason: a dialog pauses the
	// macro, and nothing can turn the plate while one is open.
	//
	// The image turns so the line ends up pointing LEFT TO RIGHT, so the
	// direction drawn matters - the same edge drawn right-to-left reads as 180
	// and flips the plate, which is the quick way to right an upside-down
	// photograph.
	//
	// Applied on the mouse-RELEASE edge. The original held off while the
	// button was down instead, after a settle timer turned the image mid-drag:
	// a pause part way through drawing a line looks exactly like a finished
	// one. The release edge has no such ambiguity.
	setTool("line");

	// A batch is one tray photographed over and over, so the SECOND plate is
	// almost always off by what the first one was off by. Apply that turn
	// before the operator sees the plate: most images then need SPACE alone,
	// and the ones that do not are corrected from close by rather than from
	// scratch. The angles add up, so a correction here is a correction to the
	// carried figure, not a replacement for it.
	applied = 0;
	carried = 0;
	if(seedAngle != 0){
		run("Rotate... ",
		    "angle=" + seedAngle + " interpolation=Bilinear enlarge");
		wait(100);
		coiPlaceImage(IMAGE_WIDTH);
		applied = seedAngle;
		carried = seedAngle;
	}

	wasDown = false;
	tick    = 0;
	drawn   = false;
	status  = "GRIDIRON " + label + ": line along a straight edge, then SPACE";

	while(true){
		tick = tick + 1;

		getCursorLoc(cx, cy, cz, modifiers);
		isDown = (modifiers == 16) || (modifiers == 32) || (modifiers == 48);
		settled = false;
		if(!isDown){
			if(wasDown) settled = true;
			if(!drawn)  settled = true;
		}
		wasDown = isDown;

		if(settled){
			turned = 0;
			if(selectionType() == 5){
				getLine(x1, y1, x2, y2, lineW);
				a = coiLineAngle(x1, y1, x2, y2);
				if(a == 360) a = 0;
				// A bare click reads as 90 - coiLineAngle takes the vertical
				// branch when dx is 0 - and would quarter-turn the plate.
				if(a != 0){
					if(coiLineLength(x1, y1, x2, y2) >= MIN_LINE){
						run("Rotate... ",
						    "angle=" + a + " interpolation=Bilinear enlarge");
						wait(100);
						// Laid flat so it reads as 0 next time round;
						// otherwise a 180 flip asks to flip again, for ever.
						// Built from the LENGTH, because a vertical line has
						// x1 == x2 and an endpoint copy is zero-length, which
						// also reads as 90.
						flat = coiFlattenLine(x1, y1, x2, y2);
						makeLine(flat[0], flat[1], flat[2], flat[3]);
						coiPlaceImage(IMAGE_WIDTH);
						applied = applied + a;
						turned  = a;
					}
				}
			}

			note = "   Nothing turned yet.";
			if(carried != 0)
				note = "   Carried " + d2s(carried, 1) + " from the last plate.";
			if(turned != 0)  note = "   Turned " + d2s(turned, 1) + " degrees.";
			if(applied != 0) note = note + "  Total " + d2s(applied, 1) + ".";

			coiBoardShow("GRIDIRON", 1, steps, "Straighten the plate", label,
			    "   Drag along a straight edge of the array - the lid\n" +
			    "   rim or the top row of wells, whichever is\n" +
			    "   straighter. The plate turns as you let go.\n" +
			    " \n" +
			    "   It turns so your line points LEFT TO RIGHT, so\n" +
			    "   drawing that edge RIGHT-TO-LEFT flips it 180.\n" +
			    " \n" +
			    "   press SPACE to accept. Draw nothing to skip.\n" +
			    " \n" + note);
			drawn = true;
		}

		// Tested OUTSIDE any selection guard, so clicking the line away
		// cannot trap the operator here.
		if(isKeyDown("space")){
			coiAwaitKeyRelease("space");
			break;
		}

		if(tick % 10 == 0) showStatus(status);
		wait(20);
	}

	// What the NEXT plate starts from: everything this one ended up turned by,
	// the carried part included. Set on the way out rather than as it is
	// applied, so abandoning a plate mid-straighten carries nothing forward.
	seedAngle = applied;

	// NOT closed here: step 2 rewrites the same board. Closing it between the
	// two would flicker, and would lose the spot if the operator had dragged
	// it somewhere they preferred.
	run("Select None");
}

function gridPanel(label, steps){
	// Step 2, and the one step that does NOT use the control panel.
	//
	// A dialog pauses the macro at Dialog.show(), so while one is open nothing
	// can redraw and the grid could only refresh on OK. Here the instructions
	// go in a text board instead, which pauses nothing, and the loop keeps
	// polling: the grid follows the box every time the mouse is released.
	//
	// Drawn on the RELEASE edge - button was down last time round, up now - so
	// the grid never appears under the cursor half way through a drag. A
	// settle timer was tried for this years ago and is wrong: a pause mid-drag
	// looks exactly like a finished one.
	getDimensions(iw, ih, ich, isl, ifr);
	if(seedW <= 0){
		// The box used to start as the whole frame, which has two problems:
		// its handles sit on the edge of the image where they are awkward to
		// grab, and a full-frame box says nothing about the shape you are
		// looking for. It now starts inset and at the ARRAY'S OWN proportion -
		// cols:rows, so the default 8 x 12 gives the 4:6 shape of the tray -
		// which usually needs nudging rather than drawing.
		aspect = 1;
		if(rows > 0) aspect = cols / rows;
		seed = gridSeedBox(iw, ih, BOX_INSET, aspect, MIN_BOX);
		makeRectangle(seed[0], seed[1], seed[2], seed[3]);
	} else {
		bx = maxOf(0, minOf(seedX, iw - 1));
		by = maxOf(0, minOf(seedY, ih - 1));
		makeRectangle(bx, by, minOf(seedW, iw - bx), minOf(seedH, ih - by));
	}
	setTool("rectangle");

	shownX = -1; shownY = -1; shownW = -1; shownH = -1;
	wasDown = false;
	tick    = 0;
	status  = "GRIDIRON " + label + ": box the whole array, then SPACE";
	size    = "";

	while(true){
		tick = tick + 1;

		getCursorLoc(cx, cy, cz, modifiers);
		isDown = (modifiers == 16) || (modifiers == 32) || (modifiers == 48);
		settled = false;
		if(!isDown){
			if(wasDown)      settled = true;    // just let go of the mouse
			if(shownW < 0)   settled = true;    // nothing drawn yet
		}
		wasDown = isDown;

		if(settled){
			if(selectionType() == 0){
				getSelectionBounds(bx, by, bw, bh);
				same = coiSameBox(bx, by, bw, bh, shownX, shownY, shownW, shownH);
				if(same == 0){
					// Scaled to the box being drawn: the crop has not happened
					// yet, so the array width is whatever is inside it.
					gap = coiGapPixels(gapFrac, bw);
					Overlay.remove;
					coiDrawGrid(rows, cols, gap, border, "cyan");
					shownX = bx; shownY = by; shownW = bw; shownH = bh;
					size = "   Box " + bw + " x " + bh + " px, gap " + gap + " px.";
					if(bw < MIN_BOX || bh < MIN_BOX)
						size = "   That box is too small.";
					coiBoardShow("GRIDIRON", 2, steps, "Put the grid on the array",
					    label,
					    "   Drag so the box covers the WHOLE array, edge\n" +
					    "   wells included. The plate is cropped to it.\n" +
					    " \n" +
					    "   The grid follows the box each time you let go\n" +
					    "   of the mouse.\n" +
					    " \n" +
					    "   press SPACE to accept.\n" +
					    " \n" + size);
				}
			} else {
				coiBoardShow("GRIDIRON", 2, steps, "Put the grid on the array",
				    label,
				    "   Drag a rectangle round the whole array.\n" +
				    " \n" +
				    "   press SPACE to accept.");
			}
		}

		// Tested OUTSIDE the selection guard, so clicking the selection away
		// cannot trap the operator here with no way to continue.
		if(isKeyDown("space")){
			coiAwaitKeyRelease("space");
			if(selectionType() == 0){
				getSelectionBounds(bx, by, bw, bh);
				if(bw >= MIN_BOX){
					if(bh >= MIN_BOX) break;
				}
			}
			showStatus("Draw a box round the whole array first");
		}

		// ImageJ overwrites the status bar with the cursor position on every
		// mouse move, so it has to be re-asserted.
		if(tick % 10 == 0) showStatus(status);
		wait(20);
	}

	coiBoardClose();
	getSelectionBounds(fx, fy, fw, fh);
	Overlay.remove;
	return newArray(fx, fy, fw, fh);
}

function colonyPanel(current){
	// Step 2, on every plate. Drag an oval over the smallest colony and its
	// area becomes the minimum; OK with nothing drawn keeps what is there.
	//
	// The selection is cleared on entry precisely so that OK alone is the
	// "unchanged" answer - otherwise a selection left over from the previous
	// step would be measured and silently become the new minimum.
	run("Select None");
	setTool("oval");
	area = current;

	again = true;
	while(again){
		coiPanelOpen("GRIDIRON", 3, 6, "Define the smallest colony",
		    "Currently " + d2s(area, 0) + " px of area.\n" +
		    "OK or Enter keeps it.\n \n" +
		    "TOOL   ( )   oval  (already selected)\n \n" +
		    "To change it, drag an oval over the SMALLEST thing\n" +
		    "you would call a colony on THIS plate.\n \n" +
		    "Below it is debris: not counted, and not allowed to\n" +
		    "set the colony scale. If colonies you can SEE are\n" +
		    "going uncounted, check this first - it is an AREA,\n" +
		    "not a width.");
		Dialog.addCheckbox("Measure again", false);
		Dialog.show();
		again = Dialog.getCheckbox();

		if(selectionType() == 0 || selectionType() == 1){
			getRawStatistics(picked);     // pixels: minSize is a pixel area
			if(picked > 0) area = picked;
		}
	}

	run("Select None");
	if(area < 1) area = current;
	return area;
}

function gridironWatershed(){
	run("Remove Overlay");
	setOption("BlackBackground", false);
	run("Convert to Mask");

	// Both of these act on the BINARY mask, so they add and remove a fixed
	// number of pixels at every edge - drastic for a small colony, trivial
	// for a large one. Scaled to the colony size the operator set, so the
	// amount of rounding is the same FRACTION of a colony on every plate.
	//
	//   smallest colony 300 px  ->  sigma 2.0, Open 3   (as it always was)
	//                   100 px  ->  sigma 0.9, Open 1
	//                    25 px  ->  no blur,   Open 0
	smooth = coiSmoothScale(minSize, SMOOTH_REF, SMOOTH_FLOOR);
	sigma  = BLUR_AT_REF * smooth;
	// Below this the blur cannot move a binary edge at all, so the pass is
	// skipped rather than run for nothing.
	if(sigma >= 0.3){
		run("Gaussian Blur...", "sigma=" + sigma);
		run("Make Binary");
	}
	coiOpenAway(round(openIters * smooth));
	run("Select None");
	run("Watershed");
	// Set here rather than once at the start, as v2 did, so the columns the
	// counter reads are guaranteed to exist for this call.
	run("Set Measurements...",
	    "area centroid center perimeter shape fit display redirect=None decimal=3");
	// Every value here was a bare variable name in v2, so none of them reached
	// Analyze Particles and the filter silently used remembered values.
	//
	// show=Nothing: the outlines it would draw go into the overlay of the
	// image it runs on, and that image is the copy we throw away. The receipt
	// is drawn from the ROI manager, which is what "add" fills.
	run("Analyze Particles...",
	    "size=" + minSize + "-Infinity" +      // the maximum is applied per well
	    " circularity=0.00-1.00 show=Nothing display add");   // see gridRagged
}

function gridironPuddle(){
	setOption("BlackBackground", false);   // as in the watershed path
	// Erode away the speckle, reinflate what survives, and threshold again, so
	// touching colonies read as one blob rather than being split.
	run("Convert to Mask");
	run("Make Binary");
	run("Erode");
	run("Open");
	run("Remove Overlay");
	if(roiManager("count") > 0) roiManager("reset");
	// Scaled for the same reason as the watershed path.
	puddleBlur = 5 * coiSmoothScale(minSize, SMOOTH_REF, SMOOTH_FLOOR);
	if(puddleBlur >= 0.3) run("Gaussian Blur...", "sigma=" + puddleBlur);
	// The one paste left, and a deliberate one: the reinflated blobs are
	// easier to judge against the plate underneath them.
	run("Add Image...", "image=" + plateTitle + " x=0 y=0 opacity=50");
	run("Threshold...");
	coiPanelOpen("GRIDIRON", 4, 6, "Set the second threshold",
	    "Puddle method.\n \n" +
	    "The speckle has been eroded away and what survived\n" +
	    "reinflated. Set the threshold on those blobs.\n \n" +
	    "Touching colonies read as one blob here, by design.");
	Dialog.show();
	getThreshold(puddleLow, puddleHigh);
	setThreshold(puddleLow, puddleHigh);
	run("Convert to Mask");
	run("Select None");
	run("Set Measurements...",
	    "area centroid center perimeter shape fit display redirect=None decimal=3");
	run("Analyze Particles...",
	    "size=" + minSize + "-Infinity show=Nothing display add");
}


// -------------------------------------------------------------- the receipt --

function wellValue(count, refused){
	// What a well is worth in the output: a number, or N/A where the counter
	// refused to guess. One definition, so the receipt, the long file and the
	// matrix always agree.
	if(refused == 1) return "N/A";
	return "" + count;
}

function countableTotal(counts, refused){
	// The plate total counts only the wells that were countable. A refused
	// well contributes nothing rather than its partial figure, which would
	// make the total look like a count when it is not one.
	total = 0;
	for(c = 0; c < counts.length; c++){
		if(refused[c] == 1) continue;
		total = total + counts[c];
	}
	return total;
}

function drawCellCounts(counts, refused, ox, oy, w, h){
	// The per-well figure, at the top left of each well. Sized to the cell, so
	// it stays legible whether the plate is 2 x 3 or 16 x 24. A refused well
	// reads N/A in orange.
	cw = w / cols;
	ch = h / rows;
	// A quarter of the smaller cell dimension, so it already scales with the
	// plate. The CAP did not, and bit the moment images stopped being resized
	// to 3000: at full resolution every well number sat at 72 pt while the
	// wells around it were twice the size.
	pt = round(minOf(cw, ch) / 4);
	cap = round(72 * coiPxScale(w));
	if(pt < 12) pt = 12;
	if(pt > cap) pt = cap;
	setFont("SansSerif", pt, "bold");
	// The grid line this has to clear, same figure coiDrawGrid uses.
	stroke = round(3 * coiPxScale(w));
	if(stroke < 1) stroke = 1;
	for(j = 0; j < rows; j++){
		for(i = 0; i < cols; i++){
			c = j * cols + i;
			if(refused[c] == 1) setColor("orange");
			else                setColor("cyan");
			label = wellValue(counts[c], refused[c]);
			// Inset from the cell's own lines. The number used to be drawn at
			// the corner, so with the border inset down to 1 px it sat on top
			// of both the left and the top line and was hard to read against
			// the cyan. The pad scales with the type and always clears the
			// stroke, which scales with the plate.
			pad = round(pt * 0.3);
			if(pad < stroke + 2) pad = stroke + 2;
			Overlay.drawString(label, ox + cw * i + border + pad,
			                   oy + ch * j + border + pad + pt);
		}
	}
	Overlay.show();
}

function forcedLine(forced, bad){
	// A mistyped well label must never pass unnoticed: the operator would
	// believe a well had been overridden when nothing happened.
	if(bad > 0)
		return "" + forced + " well(s) forced by hand. " + bad +
		       " LABEL(S) NOT RECOGNISED.\n";
	if(forced > 0) return "" + forced + " well(s) forced by hand.\n";
	return "";
}

function thinnestWell(scaleCounts, counts, refused){
	// The well whose estimate rests on the fewest round colonies, among those
	// that reported any colonies at all. A clump estimate inherits whatever the
	// scale got wrong, so the operator should know where the evidence is
	// thinnest rather than have to hunt for it.
	worst = -1;
	at    = -1;
	for(c = 0; c < scaleCounts.length; c++){
		if(refused[c] == 1) continue;        // no estimate to distrust
		if(counts[c] <= 0) continue;
		if(worst < 0 || scaleCounts[c] < worst){ worst = scaleCounts[c]; at = c; }
	}
	if(at < 0) return "No well reported any colonies.";
	wj = floor(at / cols);
	wi = at - wj * cols;
	return "Thinnest evidence: well " + coiWellLabel(wj, wi) + " counted " +
	       counts[at] + " from " + worst + " round colony(s).";
}


// ---------------------------------------------------------------- results --

function overrideWord(code){
	// Plain words rather than a number, since this column exists to be read by
	// a person deciding whether to trust a well.
	if(code == 1) return "forced-na";
	if(code == 2) return "forced-count";
	if(code == 3) return "forced-zero";
	return "";
}

function gridChanges(wasCounts, wasNA, nowCounts, nowNA){
	// For each well, "A1: 0 -> N/A" if the correction step changed its reading
	// and nothing if not. Each goes in its own well's row, so reading down the
	// column gives the plate's whole list.
	out = newArray(nowCounts.length);
	for(c = 0; c < nowCounts.length; c++){
		was  = wellValue(wasCounts[c], wasNA[c]);
		now  = wellValue(nowCounts[c], nowNA[c]);
		diff = coiChange(was, now);
		out[c] = "";
		if(diff != ""){
			wj = floor(c / cols);
			wi = c - wj * cols;
			out[c] = "" + coiWellLabel(wj, wi) + ": " + diff;
		}
	}
	return out;
}

function gridHeader(){
	// Beside writeWellRows on purpose, and below the splice marker, so the test
	// suite checks the SHIPPED header against the shipped row. A column added
	// to one and not the other then fails a test rather than a spreadsheet.
	// `colonies` is N/A for a refused well, as asked for. `countable` is the
	// same fact as 0/1, so a numeric read needs no string handling:
	//     df[df.countable == 1].colonies.astype(int)
	// `well_coverage` and `particles` are the two figures the refusal is
	// decided from, so the thresholds can be set from a finished run.
	names = gridColumnNames();
	h = gridJoin(names, COL_KEEP);
	return h;
}

function gridRagged(circs){
	// 1 where a piece is below the minimum circularity. The puddle method has
	// never applied that limit: its blobs are reinflated and touching colonies
	// are meant to read as one.
	out = newArray(circs.length);
	if(method == "puddle") return out;
	for(i = 0; i < circs.length; i++) if(circs[i] < minCirc) out[i] = 1;
	return out;
}

function gridMaxArea(text){
	// The maximum colony size as a number, -1 for no maximum. The field is
	// text so it can say "Infinity"; anything that is not a positive number
	// means the same.
	if(toLowerCase(String.trim(text)) == "infinity") return -1;
	v = parseFloat(text);
	if(isNaN(v)) return -1;
	if(v <= 0)   return -1;
	return v;
}

function gridOnlyHeader(){
	// Beside gridOnlyRow, so a test can hold the two together.
	return "timestamp,version,image,capture_time,receipt,grid_rows,grid_cols,grid_mm," +
	       "username,login,notes";
}

function gridOnlyRow(image, receipt){
	when  = coiStamp();
	line  = coiCsvEscape(when);
	line  = line + "," + coiVersion();
	line  = line + "," + coiCsvEscape(image);
	line  = line + "," + COI_TAKEN;
	line  = line + "," + coiCsvEscape(receipt);
	line  = line + "," + rows + "," + cols + "," + plateMM;
	line  = line + "," + coiCsvEscape(COI_USER);
	line  = line + "," + coiCsvEscape(coiLogin());
	line  = line + "," + coiCsvEscape(notes);
	return line;
}

function gridSeedBox(iw, ih, inset, aspect, minBox){
	// The step-2 rectangle a plate starts with: the largest box of the given
	// width:height proportion that fits inside the image with `inset` pixels
	// clear on every side, centred.
	//
	// Pure arithmetic, deliberately: the drawing half cannot be tested - there
	// is no image headless - and keeping the two together meant neither was.
	// `minBox` is passed in rather than read from MIN_BOX: that is a constant
	// in the tool BODY, and the test suite splices in the functions only, so a
	// function reaching for it is undefined the moment it is tested.
	// Returns (x, y, w, h).
	if(iw <= 0) return newArray(0, 0, 0, 0);
	if(ih <= 0) return newArray(0, 0, 0, 0);
	if(aspect <= 0) aspect = 1;

	room = inset;
	// An image too small to inset at all keeps the whole frame rather than
	// collapsing to nothing. Half the SHORT side is the most that can come off
	// each edge and still leave something in the middle.
	if(room < 0) room = 0;
	shortest = minOf(iw, ih);
	if(room * 2 > shortest - minBox) room = maxOf(0, floor((shortest - minBox) / 2));

	availW = iw - 2 * room;
	availH = ih - 2 * room;
	if(availW < minBox) availW = iw;
	if(availH < minBox) availH = ih;

	// Fit the proportion inside what is available: whichever dimension runs
	// out first decides the size.
	w = availW;
	h = w / aspect;
	if(h > availH){
		h = availH;
		w = h * aspect;
	}
	w = floor(w);
	h = floor(h);
	x = floor((iw - w) / 2);
	y = floor((ih - h) / 2);
	return newArray(x, y, w, h);
}

function gridColumnNames(){
	// The one definition of what a results file can hold, and the order it is
	// written in. writeWellRows builds its values in exactly this order, and
	// the test suite checks the two against each other - a name added here and
	// not there fails a test rather than a spreadsheet.
	return newArray(
		"timestamp", "tool", "version", "image", "capture_time", "well", "row",
		"col", "colonies", "changes", "countable", "auto_colonies", "particles", "merged_blobs",
		"largest_footprint_share", "override", "well_scale_colonies",
		"largest_clump", "particles_outside_wells", "grid_rows", "grid_cols",
		"threshold_low", "threshold_high", "method", "channel", "min_size",
		"max_size", "min_circ", "max_aspect", "mean_circ", "open_iterations",
		"min_colony_area", "merged_above", "max_merged_fraction",
		"max_single_share", "max_colonies", "clump_mode",
		"plate_scale_colonies", "plate_scale_median_area", "grid_mm",
		"receipt", "username", "login", "notes");
}

function gridDefaultColumns(){
	// What a counting run is actually for. Everything else is provenance, and
	// is there when it is wanted rather than by default.
	return "image,capture_time,well,colonies,changes,username,login,notes";
}

function gridColumnKeep(wanted){
	// A comma-separated list of names -> a 0/1 mask parallel to
	// gridColumnNames(). An unrecognised name is ignored rather than failing:
	// the list survives in preferences across versions, and a column dropped
	// in a later release should not stop the tool from running.
	names = gridColumnNames();
	keep  = newArray(names.length);
	picked = split(wanted, ",");
	any = 0;
	for(i = 0; i < names.length; i++){
		keep[i] = 0;
		for(j = 0; j < picked.length; j++){
			one = String.trim(picked[j]);
			if(one == names[i]){
				keep[i] = 1;
				any = any + 1;
			}
		}
	}
	// A file with no columns at all is not a result, it is a bug report. Fall
	// back rather than write one.
	if(any == 0){
		fallback = gridDefaultColumns();
		back = split(fallback, ",");
		for(i = 0; i < names.length; i++){
			for(j = 0; j < back.length; j++){
				if(back[j] == names[i]) keep[i] = 1;
			}
		}
	}
	return keep;
}

function gridJoin(values, keep){
	// Join the values whose mask bit is set, in order.
	out = "";
	n = 0;
	for(i = 0; i < values.length; i++){
		if(keep[i] == 1){
			if(n > 0) out = out + ",";
			out = out + values[i];
			n = n + 1;
		}
	}
	return out;
}

function writeWellRows(image, counts, autos, parts, scaleCounts, biggest,
                       mergedBlobs, shares, overrides, refused, changes){
	// One row per well, appended as each plate is accepted so an interrupted
	// batch still leaves its finished plates on disk.
	//
	// Every value is built as a STRING, in gridColumnNames() order, and the
	// mask decides what reaches the file. Building the whole row and then
	// dropping columns - rather than testing the mask while concatenating -
	// is what keeps this in step with the header for free.
	// Every one of these is a CALL that returns a string, and IJ1 parses an
	// expression - an argument included - from how it starts: a
	// string-returning user function in newArray's first slot is read in
	// numeric mode and fails with "Numeric return value expected". They are
	// assigned first. The run-long ones are hoisted out of the loop while we
	// are here.
	when       = coiStamp();
	whenCell   = coiCsvEscape(when);
	versionNow = coiVersion();
	imageCell  = coiCsvEscape(image);
	methodCell = coiCsvEscape(method);
	chanCell   = coiCsvEscape(channel);
	maxCell    = coiCsvEscape(maxSize);
	clumpCell  = coiCsvEscape(clumpMode);
	notesCell  = coiCsvEscape(notes);
	receiptCell = coiCsvEscape(receipt);
	userCell   = coiCsvEscape(COI_USER);
	loginCell  = coiCsvEscape(coiLogin());
	scaleCell  = d2s(COI_SCALE_MEAN, 1);
	for(j = 0; j < rows; j++){
		for(i = 0; i < cols; i++){
			c = j * cols + i;
			wellCell  = coiWellLabel(j, i);
			countCell = wellValue(counts[c], refused[c]);
			shareCell = d2s(shares[c], 3);
			overCell  = overrideWord(overrides[c]);
			vals = newArray(
				whenCell,
				"Gridiron",
				versionNow,
				imageCell,
				COI_TAKEN,
				wellCell,
				"" + (j + 1),
				"" + (i + 1),
				countCell,
				changes[c],
				"" + (1 - refused[c]),
				"" + autos[c],
				"" + parts[c],
				"" + mergedBlobs[c],
				shareCell,
				overCell,
				"" + scaleCounts[c],
				"" + biggest[c],
				"" + nOutside,
				"" + rows,
				"" + cols,
				"" + lowCut,
				"" + highCut,
				methodCell,
				chanCell,
				"" + minSize,
				maxCell,
				"" + minCirc,
				"" + maxAspect,
				"" + meanCirc,
				"" + openIters,
				"" + minSize,
				"" + mergedAbove,
				"" + maxMerged,
				"" + maxSingle,
				"" + maxCount,
				clumpCell,
				"" + COI_SCALE_N,
				scaleCell,
				"" + plateMM,
				receiptCell,
				userCell,
				loginCell,
				notesCell);
			row = gridJoin(vals, COL_KEEP);
			coiCsvAppend(csv, row);
		}
	}
}

