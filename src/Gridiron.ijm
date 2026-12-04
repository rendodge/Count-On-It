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

LONG_EDGE = 3000;   // px; images are scaled so their long edge is this
BAND      = 200;    // px of black band under the receipt image
MIN_BOX   = 50;     // px; a rectangle smaller than this is a slip of the mouse

// --------------------------------------------------------------- parameters --

coiRequireIJ(1.53);

Dialog.create("GRIDIRON " + coiVersion());
	Dialog.addMessage("Counts colonies well by well on a gridded plate.");
	Dialog.addMessage("Per image:  put the rectangle round the whole grid, SPACE,\n" +
	                  "set the threshold, OK, correct by hand, OK.\n" +
	                  "The grid previews inside the rectangle as you size it.");

	Dialog.addChoice("Source:", newArray("Batch entire folder",
	                                     "Start from current image",
	                                     "Process single image"),
	                 coiRecall("grid.source", "Batch entire folder"));
	Dialog.addDirectory("Images from:", coiRecall("grid.srcdir", ""));
	Dialog.addDirectory("Receipts to:", coiRecall("grid.outdir", ""));

	Dialog.addMessage("The grid:");
	Dialog.addNumber("Rows:", coiRecallNum("grid.rows", 8));
	Dialog.addNumber("Columns:", coiRecallNum("grid.cols", 12));
	// These decide what is counted, not just what is drawn. A particle must
	// fall INSIDE a drawn well rectangle; growth in a gap, in the border, or
	// off the grid belongs to no well and is counted nowhere.
	Dialog.addNumber("Gap between wells (px, excluded from counting):",
	                 coiRecallNum("grid.gap", 10));
	Dialog.addNumber("Border inset at the edges (px, excluded from counting):",
	                 coiRecallNum("grid.border", 30));

	Dialog.addMessage("Particle filter:");
	Dialog.addNumber("Min size (px):", coiRecallNum("grid.minsize", 25));
	Dialog.addString("Max size (px):", coiRecall("grid.maxsize", "Infinity"), 10);
	Dialog.addNumber("Min circularity:", coiRecallNum("grid.mincirc", 0.5));
	Dialog.addNumber("Max aspect ratio:", coiRecallNum("grid.maxaspect", 2.5));

	Dialog.addMessage("Counting:");
	// v2 hard-coded this at 0.85 where nobody could see it, yet it decides
	// which particles set the scale for every clump estimate on the plate.
	Dialog.addNumber("Round enough to be one colony (circularity):",
	                 coiRecallNum("grid.meancirc", 0.85));
	Dialog.addChoice("Estimate clumps by dividing by:",
	                 newArray("a typical colony in the same well",
	                          "a typical colony on the plate",
	                          "a large colony on the plate (2beta)"),
	                 coiRecall("grid.clump", "a typical colony in the same well"));
	Dialog.addNumber("   same well: round colonies needed before trusting it:",
	                 coiRecallNum("grid.percell", 3));
	// v2 silently applied a SECOND size filter: anything not round and smaller
	// than the smallest round colony was dropped, whatever Min Size said.
	Dialog.addCheckbox("Drop particles smaller than the smallest round colony (2beta)",
	                   coiRecallNum("grid.dropsmall", 0));
	// Reflections and scratches are as bright as colonies, so no threshold
	// separates them - but they are only a few pixels WIDE however long they
	// run, and a morphological Open deletes anything thinner than its
	// structuring element. 0 disables it, which is what 2beta did.
	Dialog.addNumber("Open iterations (removes thin reflections):",
	                 coiRecallNum("grid.open", 3));

	Dialog.addMessage("Growth too dense to count:");
	// Confluent growth and merged lawns have no colony structure left in them,
	// so dividing their area by a typical colony is arithmetic on a number that
	// does not mean anything. Two independent rules refuse the guess instead;
	// 0 disables either.
	//
	// By AREA, which needs no scale and so cannot be thrown off by one: a blob
	// covering this much of a well is a lawn, not a countable clump.
	Dialog.addNumber("Reject a blob covering this much of a well (0 = off):",
	                 coiRecallNum("grid.maxfrac", 0.35));
	// By ESTIMATE, which catches a long merged streak that covers little of any
	// one well but would still be reported as a confident large number.
	Dialog.addNumber("Reject a blob estimated above this many colonies (0 = off):",
	                 coiRecallNum("grid.maxclump", 20));

	Dialog.addChoice("Selection method:", newArray("watershed", "puddle"),
	                 coiRecall("grid.method", "watershed"));
	Dialog.addChoice("Channel:", newArray("grays", "red", "green", "blue"),
	                 coiRecall("grid.channel", "grays"));
	Dialog.addCheckbox("Pause on each plate to correct the selection by hand",
	                   coiRecallNum("grid.manual", 1));
	Dialog.addNumber("Grid width (mm, for the scale bar):",
	                 coiRecallNum("grid.platemm", 110));
	Dialog.addString("Receipt suffix:", coiRecall("grid.suffix", "-COI-Receipt"), 16);
Dialog.show();

// Retrieved per type, each in the order it was added: IJ1 keeps one queue for
// choices, one for strings (addDirectory included), one for numbers and one for
// checkboxes, not a single queue in dialog order.
source      = Dialog.getChoice();
clumpPick   = Dialog.getChoice();
method      = Dialog.getChoice();
channel     = Dialog.getChoice();

srcField    = coiDirPath(Dialog.getString());
outField    = coiDirPath(Dialog.getString());
maxSize     = String.trim(Dialog.getString());
suffix      = Dialog.getString();

rows        = Dialog.getNumber();
cols        = Dialog.getNumber();
gap         = Dialog.getNumber();
border      = Dialog.getNumber();
minSize     = Dialog.getNumber();
minCirc     = Dialog.getNumber();
maxAspect   = Dialog.getNumber();
meanCirc    = Dialog.getNumber();
perCell     = Dialog.getNumber();
openIters   = Dialog.getNumber();
maxWellFrac = Dialog.getNumber();
maxClump    = Dialog.getNumber();
plateMM     = Dialog.getNumber();

dropSmall   = Dialog.getCheckbox();
allowManual = Dialog.getCheckbox();

clumpMode = "typical";
if(startsWith(clumpPick, "a typical colony in the same well")) clumpMode = "local";
if(startsWith(clumpPick, "a large"))                           clumpMode = "large";

coiPrefSet("grid.source", source);
coiPrefSet("grid.clump", clumpPick);
coiPrefSet("grid.method", method);
coiPrefSet("grid.channel", channel);
coiPrefSet("grid.maxsize", maxSize);
coiPrefSet("grid.suffix", suffix);
coiPrefSet("grid.rows", rows);
coiPrefSet("grid.cols", cols);
coiPrefSet("grid.gap", gap);
coiPrefSet("grid.border", border);
coiPrefSet("grid.minsize", minSize);
coiPrefSet("grid.mincirc", minCirc);
coiPrefSet("grid.maxaspect", maxAspect);
coiPrefSet("grid.meancirc", meanCirc);
coiPrefSet("grid.percell", perCell);
coiPrefSet("grid.open", openIters);
coiPrefSet("grid.maxfrac", maxWellFrac);
coiPrefSet("grid.maxclump", maxClump);
coiPrefSet("grid.platemm", plateMM);
coiPrefSet("grid.dropsmall", dropSmall);
coiPrefSet("grid.manual", allowManual);

if(maxSize == "") maxSize = "Infinity";
rows = round(rows);
cols = round(cols);
if(rows < 1 || cols < 1) exit("The grid needs at least one row and one column.");
// coiWellLabel runs out of letters past 16 rows; say so now rather than
// producing blank labels half way through a batch.
if(rows > 16) exit("Gridiron labels rows A to P, so at most 16 rows.\n" +
                   "You asked for " + rows + ".");
if(cols > 26) exit("At most 26 columns.\nYou asked for " + cols + ".");
if(plateMM <= 0) exit("Grid width must be greater than 0.");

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

// Two files, both fresh per run so a second pass never overwrites the first.
//
// The long one is written a row at a time as each plate is accepted, so an
// interrupted batch still leaves everything counted so far on disk. It is the
// one to read into pandas.
//
// The wide one is 2beta's layout - wells down, images across - and can only be
// written once the batch is over, since a column is an image. It is for reading
// and for pasting into a notebook.
stamp    = coiFileStamp();
csv      = coiUniquePath(outDir, "Gridiron-wells_" + stamp, ".csv");
widePath = coiUniquePath(outDir, "Gridiron-matrix_" + stamp, ".csv");
coiCsvStart(csv, gridHeader());

wideNames = newArray(0);                 // image names, one per accepted plate
wideCells = newArray(cells);             // ",n,n,n..." accumulated per well
for(c = 0; c < cells; c++) wideCells[c] = "";


// --------------------------------------------------------------- the batch --

run("Colors...", "selection=yellow");

seedX = -1; seedY = -1; seedW = -1; seedH = -1;   // rectangle, carried on
lowCut = -1; highCut = -1;
notes  = "";
grand  = 0;
plates = 0;

for(n = 0; n < list.length; n++){

	counter = "[" + (n+1) + "/" + list.length + "] ";
	redo    = true;

	while(redo){
		redo = false;
		run("Close All");
		if(roiManager("count") > 0) roiManager("reset");
		run("Clear Results");

		setBatchMode("hide");
		open(srcDir + list[n]);
		coiResizeLongEdge(LONG_EDGE);
		setBatchMode("exit and display");
		run("Maximize");
		run("Scale to Fit");

		title = getTitle();
		notes = "";

		// --- 1. the grid ----------------------------------------------------
		box = gridStep(counter + list[n]);
		run("Select None");
		makeRectangle(box[0], box[1], box[2], box[3]);
		run("Crop");
		run("Select None");
		seedX = box[0]; seedY = box[1]; seedW = box[2]; seedH = box[3];

		// After the crop the grid is the whole image, so the origin is 0,0 and
		// every particle coordinate is already in grid space.
		getDimensions(gw, gh, gch, gsl, gfr);
		gridW = gw;  gridH = gh;

		// A clean copy to compose the receipt against.
		run("Duplicate...", "title=Overlay_" + title);
		overlayTitle = getTitle();
		selectWindow(title);

		// --- 2. channel ------------------------------------------------------
		title = coiPickChannel(title, channel);

		// --- 3. threshold ----------------------------------------------------
		selectWindow(title);
		run("Remove Overlay");
		if(lowCut < 0) setAutoThreshold("Default dark");
		else           setThreshold(lowCut, highCut);
		run("Threshold...");
		showStatus("GRIDIRON " + counter + "set the threshold so colonies are red, then OK");
		waitForUser("GRIDIRON  " + counter + list[n],
		            "Set the threshold so the colonies are picked out,\nthen press OK.");
		getThreshold(lowCut, highCut);
		if(lowCut < 0) exit("No threshold was set.");
		setThreshold(lowCut, highCut);

		// --- 4. find the particles -------------------------------------------
		if(method == "watershed") gridironWatershed();
		else                      gridironPuddle();

		// --- 5. count, then gather into wells --------------------------------
		cellCounts   = newArray(cells);
		cellParts    = newArray(cells);
		cellScale    = newArray(cells);
		cellBiggest  = newArray(cells);
		cellCrowded  = newArray(cells);
		cellFrac     = newArray(cells);
		nOutside = 0;
		nCrowded = 0;
		total = 0;
		if(nResults == 0){
			notes = "no particles found";
		} else {
			areas   = coiResultsColumn("Area");
			circs   = coiResultsColumn("Circ.");
			aspects = coiResultsColumn("AR");
			partX   = coiResultsColumn("X");
			partY   = coiResultsColumn("Y");

			// Which well each particle is in, gap and border excluded.
			cellOf   = coiAssignCells(partX, partY, cols, rows, gap, border,
			                          0, 0, gridW, gridH);
			wellArea = (gridW / cols) * (gridH / rows);

			// Rejections in two passes, because the second rule needs a count
			// and the first does not.
			//
			// Pass 1 is geometric and settles before anything is counted, so a
			// lawn or a stray colony in the border cannot set the colony scale
			// that every clump estimate is then divided by:
			//    1 = in a gap, in the border, or off the grid
			//    2 = covering too much of a well to be countable
			rejected = newArray(nResults);
			for(k = 0; k < nResults; k++){
				if(cellOf[k] < 0) rejected[k] = 1;
				else if(maxWellFrac > 0 && areas[k] > maxWellFrac * wellArea)
					rejected[k] = 2;
			}

			keptAreas = coiKeepWhereZero(areas, rejected);
			keptCircs = coiKeepWhereZero(circs, rejected);
			keptAsp   = coiKeepWhereZero(aspects, rejected);
			keptCell  = coiKeepWhereZero(cellOf, rejected);

			// A typical colony area from each particle's own WELL. Empty unless
			// the well-local mode is chosen, and ignored by the other modes.
			localScale = newArray(0);
			if(clumpMode == "local"){
				localScale = coiLocalAreasByCell(keptAreas, keptCircs, keptCell,
				                                 cells, meanCirc, perCell);
			}

			// The whole plate at once - the same call Circus makes, so the two
			// tools cannot drift apart. No rim rejection: a rectangular plate
			// has no circular rim for a streak to follow, and Open iterations
			// is what removes thin reflections here.
			kept   = coiCountColonies(keptAreas, keptCircs, keptAsp,
			                          meanCirc, maxAspect, clumpMode, dropSmall,
			                          localScale);
			counts = coiScatterWhereZero(kept, rejected);

			// Pass 2: a blob the counter would report as a large, confident
			// number. It covers little of any one well - a merged streak
			// across several - but the number is a division, not a count, and
			// past some size that division means nothing.
			if(maxClump > 0){
				for(k = 0; k < nResults; k++){
					if(rejected[k] == 0 && counts[k] > maxClump){
						rejected[k] = 2;
						counts[k]   = 0;
					}
				}
			}

			// Per-particle tallies, all respecting the rejections.
			ones       = newArray(nResults);
			roundFlags = coiIndicator(circs, meanCirc);
			crowded    = newArray(nResults);
			for(k = 0; k < nResults; k++){
				if(rejected[k] == 1) nOutside = nOutside + 1;
				if(rejected[k] == 2){ crowded[k] = 1; nCrowded = nCrowded + 1; }
				if(rejected[k] != 0) roundFlags[k] = 0;
				else                 ones[k] = 1;
			}

			cellCounts  = coiCellSums(counts, cellOf, cells);
			cellParts   = coiCellSums(ones, cellOf, cells);
			cellScale   = coiCellSums(roundFlags, cellOf, cells);
			cellCrowded = coiCellSums(crowded, cellOf, cells);
			cellBiggest = coiCellMaxima(counts, cellOf, cells);

			// How much of its well the largest particle covered, rejected ones
			// included. This is what the area rule is thresholded against, so
			// recording it makes the threshold tunable from a run that has
			// already happened instead of by eye: sort the file by this column
			// and see where countable wells stop and lawns begin.
			fracs = newArray(nResults);
			for(k = 0; k < nResults; k++) fracs[k] = areas[k] / wellArea;
			cellFrac = coiCellMaxima(fracs, cellOf, cells);

			total = coiSum(cellCounts);
			if(total <= 0) notes = "colonies not detected";
			coiMarkColonies(counts, rejected);
		}
		autoCounts = Array.copy(cellCounts);
		autoTotal  = total;

		// --- 6. compose the overlay -------------------------------------------
		selectWindow(title);
		roiManager("Show All with labels");
		run("Add Image...", "image=" + overlayTitle + " x=0 y=0 opacity=100");
		run("Select All");
		coiDrawGrid(rows, cols, gap, border, "cyan");
		run("Select None");
		drawCellCounts(cellCounts, cellCrowded, gridW, gridH);
		run("Set Scale...", "distance=" + gridW + " known=" + plateMM + " unit=mm");

		// --- 6b. corrections by hand ------------------------------------------
		// The counter gets the easy wells right and the hard ones wrong, and
		// only the operator can tell which is which. Edits are made on the ROI
		// manager, then every well total is rebuilt from the ROI labels - the
		// counts array no longer lines up once outlines have been removed.
		manualDelta = 0;
		if(allowManual){
			run("Select None");
			setTool("multipoint");
			roiManager("Show All with labels");
			showStatus("GRIDIRON " + counter + "correct the selection, then OK");
			waitForUser("GRIDIRON  " + counter + list[n],
			    "Counted " + total + " over " + cells + " wells.\n" +
			    "Correct it if you need to:\n \n" +
			    "  REMOVE  - click an outline, or its row in the ROI Manager,\n" +
			    "            and press Delete there\n" +
			    "  ADD     - with the multi-point tool, click each colony that\n" +
			    "            was missed\n \n" +
			    "Then press OK.");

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
			cellCounts  = coiCellTotalsFromRois(cols, rows, gap, border,
			                                    0, 0, gridW, gridH);
			total       = coiSum(cellCounts);
			manualDelta = total - autoTotal;
			// The numbers printed on the receipt must be the corrected ones.
			Overlay.remove;
			run("Add Image...", "image=" + overlayTitle + " x=0 y=0 opacity=100");
			run("Select All");
			coiDrawGrid(rows, cols, gap, border, "cyan");
			run("Select None");
			drawCellCounts(cellCounts, cellCrowded, gridW, gridH);
			roiManager("Show All with labels");
		}

		// --- 6c. the band, applied last ---------------------------------------
		// After the corrections, so the printed total is the final one, and so
		// the canvas is not resized underneath the ROIs while they are edited.
		coiStampReceipt(list[n], "Colonies counted = " + total +
		                "   (" + rows + " x " + cols + " wells)", BAND);

		// --- 7. accept, redo, or stop -----------------------------------------
		// A count that is not a number must never reach the results file.
		if(isNaN(total)){
			exit("Gridiron could not count " + list[n] + ".\n \n" +
			     "The colony total came out as NaN, which means the particle\n" +
			     "measurements were not what the counter expected. Nothing has\n" +
			     "been written for this image. Please report this.");
		}

		// Non-blocking, so the image window stays usable while this is open -
		// you can select it, zoom, and scroll the overlay before deciding.
		thinnest = thinnestWell(cellScale, cellCounts);
		showStatus("GRIDIRON " + counter + "inspect the overlay, zoom as needed");
		Dialog.createNonBlocking("GRIDIRON  " + counter + list[n]);
		Dialog.addMessage("Counted " + total + " colonies over " + cells +
		                  " wells, from " + nResults + " particles.\n" +
		                  "Automatic total was " + autoTotal + "; hand corrections " +
		                  manualDelta + ".\n" +
		                  "Plate scale set by " + COI_SCALE_N + " round particle(s), " +
		                  "mean area " + d2s(COI_SCALE_MEAN, 0) + ".\n" +
		                  nOutside + " ignored as outside a well (magenta); " +
		                  nCrowded + " too dense to count (orange).\n" +
		                  thinnest);
		Dialog.addChoice("Next:", newArray("Continue", "Redo this image", "Save and exit"));
		Dialog.addString("Notes:", notes, 24);
		Dialog.show();
		next  = Dialog.getChoice();
		notes = Dialog.getString();

		if(next == "Redo this image"){
			redo = true;
			continue;
		}

		saveAs("Jpeg", outDir + File.nameWithoutExtension + suffix);
		writeWellRows(list[n], cellCounts, autoCounts, cellParts, cellScale,
		              cellBiggest, cellCrowded, cellFrac);
		wideNames = Array.concat(wideNames, list[n]);
		for(c = 0; c < cells; c++) wideCells[c] = wideCells[c] + "," + cellCounts[c];
		grand = grand + total;
		plates = plates + 1;

		if(next == "Save and exit"){
			run("Close All");
			written = writeMatrix(widePath, wideNames, wideCells);
			showStatus("GRIDIRON stopped after " + plates + " plate(s). Results in " + csv);
			exit();
		}
	}
}

run("Close All");
written = writeMatrix(widePath, wideNames, wideCells);
showStatus("GRIDIRON done - " + plates + " plate(s), " + grand + " colonies. Results in " + csv);


// tests/Gridiron_test.ijm splices in everything past the marker below, so the
// functions after it are parse-checked and the pure ones are tested. Keep every
// function below it, and keep the marker the last thing on its own line - the
// splice is a plain string split, so trailing text would become code.
//@@FUNCS_BELOW@@

// ------------------------------------------------------------------ steps --

function gridStep(label){
	// Place the rectangle that bounds the WHOLE grid, with the wells previewed
	// inside it. SPACE commits.
	//
	// A key-polled loop rather than waitForUser, because the grid has to be
	// redrawn as the box is resized and a modal dialog gives no chance to do
	// that. The rest of Gridiron uses waitForUser, where nothing needs
	// redrawing and the ROI manager has to stay usable.
	//
	// Two rules this loop keeps, which v2 broke: the key is tested OUTSIDE any
	// selectionType() guard, so clicking the selection away cannot trap the
	// operator with no way to continue; and the grid is drawn on the mouse
	// RELEASE and nowhere else, so it never appears under the cursor half way
	// through sizing the box.
	// The whole image by default: Croptactular has already straightened and
	// cropped each plate, so the frame IS the grid and there is nothing to trim.
	// SPACE alone accepts it. A box adjusted on one image carries to the next,
	// clamped to the frame in case the images are not all the same size.
	getDimensions(iw, ih, ich, isl, ifr);
	if(seedW <= 0){
		makeRectangle(0, 0, iw, ih);
	} else {
		bx = maxOf(0, minOf(seedX, iw - 1));
		by = maxOf(0, minOf(seedY, ih - 1));
		makeRectangle(bx, by, minOf(seedW, iw - bx), minOf(seedH, ih - by));
	}
	setTool("rectangle");
	Overlay.remove;
	coiDrawGrid(rows, cols, gap, border, "cyan");

	status = "GRIDIRON " + label + ": box the whole grid, SPACE to accept";
	showStatus(status);

	wasDown = false;
	tick    = 0;
	done    = false;
	while(!done){
		tick = tick + 1;
		if(tick % 10 == 0) showStatus(status);     // ImageJ overwrites the bar

		if(isKeyDown("space")){
			if(selectionType() == 0){
				getSelectionBounds(bx, by, bw, bh);
				if(bw >= MIN_BOX && bh >= MIN_BOX){
					coiAwaitKeyRelease("space");
					done = true;
				} else {
					showStatus("That box is too small - draw one round the whole grid");
					coiAwaitKeyRelease("space");
				}
			} else {
				showStatus("Draw a rectangle round the grid before pressing SPACE");
				coiAwaitKeyRelease("space");
			}
		} else {
			getCursorLoc(cx, cy, cz, modifiers);
			isDown = (modifiers == 16) || (modifiers == 32) || (modifiers == 48);
			if(wasDown && !isDown && selectionType() == 0){
				getSelectionBounds(bx, by, bw, bh);
				if((bw * bh) != 0){
					Overlay.remove;
					coiDrawGrid(rows, cols, gap, border, "cyan");
				}
			}
			wasDown = isDown;
		}
		wait(20);
	}

	getSelectionBounds(fx, fy, fw, fh);
	Overlay.remove;
	return newArray(fx, fy, fw, fh);
}

function gridironWatershed(){
	run("Remove Overlay");
	setOption("BlackBackground", false);
	run("Convert to Mask");
	run("Gaussian Blur...", "sigma=2");
	run("Make Binary");
	coiOpenAway(openIters);
	run("Select None");
	run("Watershed");
	// Set here rather than once at the start, as v2 did, so the columns the
	// counter reads are guaranteed to exist for this call.
	run("Set Measurements...",
	    "area centroid center perimeter shape fit display redirect=None decimal=3");
	// Every value here was a bare variable name in v2, so none of them reached
	// Analyze Particles and the filter silently used remembered values.
	run("Analyze Particles...",
	    "size=" + minSize + "-" + maxSize +
	    " circularity=" + minCirc + "-1.00 show=Overlay display add");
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
	run("Gaussian Blur...", "sigma=5");
	run("Add Image...", "image=" + overlayTitle + " x=0 y=0 opacity=50");
	run("Threshold...");
	waitForUser("GRIDIRON", "Puddle: set the second threshold on the\n" +
	                        "reinflated blobs, then press OK.");
	getThreshold(puddleLow, puddleHigh);
	setThreshold(puddleLow, puddleHigh);
	run("Convert to Mask");
	run("Select None");
	run("Set Measurements...",
	    "area centroid center perimeter shape fit display redirect=None decimal=3");
	run("Analyze Particles...",
	    "size=" + minSize + "-" + maxSize + " show=Overlay display add");
}


// -------------------------------------------------------------- the receipt --

function drawCellCounts(counts, crowded, w, h){
	// The per-well number, at the top left of each well. Sized to the cell, so
	// it stays legible whether the plate is 2 x 3 or 16 x 24.
	//
	// A well holding growth too dense to count gets a trailing "!", because its
	// number is then a FLOOR - the countable colonies only, with the orange
	// blob left out. Without the mark a half-confluent well would read as a
	// confident low count.
	cw = w / cols;
	ch = h / rows;
	pt = round(minOf(cw, ch) / 4);
	if(pt < 12) pt = 12;
	if(pt > 72) pt = 72;
	setFont("SansSerif", pt, "bold");
	for(j = 0; j < rows; j++){
		for(i = 0; i < cols; i++){
			c = j * cols + i;
			label = "" + counts[c];
			if(crowded[c] > 0){
				label = label + "!";
				setColor("orange");
			} else {
				setColor("cyan");
			}
			Overlay.drawString(label, cw * i + border, ch * j + border + pt);
		}
	}
	Overlay.show();
}

function thinnestWell(scaleCounts, counts){
	// The well whose estimate rests on the fewest round colonies, among those
	// that reported any colonies at all. A clump estimate inherits whatever the
	// scale got wrong, so the operator should know where the evidence is
	// thinnest rather than have to hunt for it.
	worst = -1;
	at    = -1;
	for(c = 0; c < scaleCounts.length; c++){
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

function gridHeader(){
	// Beside writeWellRows on purpose, and below the splice marker, so the test
	// suite checks the SHIPPED header against the shipped row. A column added
	// to one and not the other then fails a test rather than a spreadsheet.
	return "timestamp,tool,version,image,well,row,col,colonies,auto_colonies," +
	       "particles,well_scale_colonies,largest_clump,crowded_blobs," +
	       "largest_blob_well_fraction," +
	       "particles_outside_wells,grid_rows,grid_cols,threshold_low,threshold_high," +
	       "method,channel,min_size,max_size,min_circ,max_aspect,mean_circ," +
	       "open_iterations,max_well_fraction,max_clump,clump_mode,drop_small," +
	       "plate_scale_colonies,plate_scale_mean_area,grid_mm,notes";
}

function writeWellRows(image, counts, autos, parts, scaleCounts, biggest,
                       crowded, fracs){
	// One row per well, appended as each plate is accepted so an interrupted
	// batch still leaves its finished plates on disk.
	settings = "," + nOutside + "," + rows + "," + cols + "," + lowCut + "," + highCut + "," +
	           coiCsvEscape(method) + "," + coiCsvEscape(channel) + "," +
	           minSize + "," + coiCsvEscape(maxSize) + "," + minCirc + "," +
	           maxAspect + "," + meanCirc + "," + openIters + "," +
	           maxWellFrac + "," + maxClump + "," +
	           coiCsvEscape(clumpMode) + "," + dropSmall + "," +
	           COI_SCALE_N + "," + d2s(COI_SCALE_MEAN, 1) + "," + plateMM + "," +
	           coiCsvEscape(notes);
	when = coiStamp();
	for(j = 0; j < rows; j++){
		for(i = 0; i < cols; i++){
			c = j * cols + i;
			row = "" + coiCsvEscape(when) + ",Gridiron," + coiVersion() + "," +
			      coiCsvEscape(image) + "," + coiWellLabel(j, i) + "," +
			      (j + 1) + "," + (i + 1) + "," +
			      counts[c] + "," + autos[c] + "," + parts[c] + "," +
			      scaleCounts[c] + "," + biggest[c] + "," + crowded[c] + "," +
			      d2s(fracs[c], 3) + settings;
			coiCsvAppend(csv, row);
		}
	}
}

function writeMatrix(path, names, cellsText){
	// 2beta's layout: a row per well, a column per image. Only writable once
	// the batch is over, since each image is a column.
	if(names.length == 0) return 0;
	header = "well";
	for(i = 0; i < names.length; i++) header = header + "," + coiCsvEscape(names[i]);
	coiCsvStart(path, header);
	for(j = 0; j < rows; j++){
		for(i = 0; i < cols; i++){
			c = j * cols + i;
			coiCsvAppend(path, "" + coiWellLabel(j, i) + cellsText[c]);
		}
	}
	return names.length;
}
