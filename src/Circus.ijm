// =============================================================================
// CIRCUS - colony counting on circular plates, COUNT ON-IT suite
// Ren Dodge, Ludington Lab
//
// Per image:
//   adjust the circle over the plate     -> OK
//   adjust the threshold                 -> OK
//   inspect the overlay, then Continue / Redo / Save and exit
//
// Counting is v2's algorithm, unchanged: particles round enough to be single
// colonies set the scale, and anything much bigger is divided by that scale to
// estimate how many colonies the clump holds. It lives in COILib as
// coiCountColonies() and is covered by unit tests.
//
// WHAT CHANGED FROM 2beta, and why your counts may move:
//   v2 wrote  run("Analyze Particles...", "size=mincolony-maxcolony ...")
//   with mincolony and mincircle as bare names. IJ1 sends those literally, so
//   the filter fell back to whatever Analyze Particles last remembered and your
//   Min Size / Max Size / Min Circ were never applied. They are applied now.
//   Set Scale had the same fault, so the scale bar and any mm measurement were
//   wrong too. Compare a plate against 2beta before trusting a batch.
//
// Source lives in src/. Do not edit the built file in dist/ or in Fiji's
// plugins folder - build.py overwrites both. See src/COILib.ijm for the rules.
// =============================================================================

//@@COILIB@@

CROP_TO    = 1.1;    // crop to this multiple of the plate circle
BAND       = 200;    // px of black band under the receipt image

// --------------------------------------------------------------- parameters --

coiRequireIJ(1.53);

// Two screens, as Gridiron has: the first holds what changes between batches,
// and everything else keeps its remembered value unless the advanced tick is
// set. Read first so that leaving the second screen shut keeps those values
// rather than zeroing them.
maxSize     = coiRecall("circus.maxsize", "Infinity");
minCirc     = coiRecallNum("circus.mincirc", 0.5);
maxAspect   = coiRecallNum("circus.maxaspect", 2.5);
meanCirc    = coiRecallNum("circus.meancirc", 0.85);
clumpPick   = coiRecall("circus.clump", "same part of the plate");
if(indexOf(clumpPick, "same part") < 0) clumpPick = "whole plate";
else                                    clumpPick = "same part of the plate";
gridCells   = coiRecallNum("circus.cells", 4);
perCell     = coiRecallNum("circus.percell", 5);
openIters   = coiRecallNum("circus.open", 3);
rimReject   = coiRecallNum("circus.rimreject", 1);
rimElong    = coiRecallNum("circus.rimelong", 1.5);
rimTol      = coiRecallNum("circus.rimtol", 35);
longEdge    = coiRecallNum("circus.longedge", 6000);

Dialog.create("CIRCUS " + coiVersion());
	Dialog.addMessage("COUNT ON-IT   " + coiLogoTail(), 15, "#0F6E56");

	Dialog.addString("Username:", coiUserDefault(), 24);

	Dialog.addChoice("Source:", newArray("Batch entire folder",
	                                     "Start from current image",
	                                     "Process single image"),
	                 coiRecall("circus.source", "Batch entire folder"));
	Dialog.addDirectory("Images from:", coiRecall("circus.srcdir", ""));
	Dialog.addDirectory("Receipts to:",  coiRecall("circus.outdir", ""));

	// An AREA, not a diameter, and the number everything else rests on: too
	// small and plate debris both passes the filter and sets the colony scale.
	Dialog.addNumber("Smallest colony (px area):", coiRecallNum("circus.minsize", 300));
	Dialog.addToSameRow();
	Dialog.addCheckbox("set it by drawing", coiRecallNum("circus.bysize", 1));

	Dialog.addNumber("Plate diameter (mm):", coiRecallNum("circus.plate", 88));

	Dialog.addChoice("Channel:", newArray("grays", "red", "green", "blue"),
	                 coiRecall("circus.channel", "grays"));
	Dialog.addToSameRow();
	// "label only" counts nothing: crop, band, note.
	Dialog.addChoice("Method:", newArray("watershed", "puddle", "label only"),
	                 coiRecall("circus.method", "watershed"));

	Dialog.addString("Receipt suffix:", coiRecall("circus.suffix", "-COI-Receipt"), 14);

	Dialog.addCheckbox("Pause on each plate to correct by hand",
	                   coiRecallNum("circus.manual", 1));
	Dialog.addCheckbox("Change the advanced settings", 0);
Dialog.show();

source      = Dialog.getChoice();
channel     = Dialog.getChoice();
method      = Dialog.getChoice();

coiUserSet(Dialog.getString());
srcField    = coiDirPath(Dialog.getString());
outField    = coiDirPath(Dialog.getString());
suffix      = Dialog.getString();

minSize     = Dialog.getNumber();
plateMM     = Dialog.getNumber();

sizeByEye   = Dialog.getCheckbox();
allowManual = Dialog.getCheckbox();
advanced    = Dialog.getCheckbox();

if(advanced){
	Dialog.create("CIRCUS - advanced");
		Dialog.addMessage("Particle filter:", 12);
		Dialog.addString("Max size (px):", maxSize, 10);
		Dialog.addToSameRow();
		Dialog.addNumber("Min circularity:", minCirc);
		Dialog.addNumber("Max aspect ratio:", maxAspect);
		Dialog.addToSameRow();
		Dialog.addNumber("Open iterations at a 300 px colony:", openIters);

		Dialog.addMessage("Counting:", 12);
		Dialog.addNumber("Round enough to be one colony:", meanCirc);
		// Colony size varies across a crowded plate - roomy edges grow large
		// colonies, the crowded middle small ones - so one figure for the
		// whole plate reads clumps low in the middle and high at the edge.
		Dialog.addChoice("Size a clump against:",
		                 newArray("same part of the plate", "whole plate"), clumpPick);
		Dialog.addToSameRow();
		Dialog.addNumber("grid cells across:", gridCells);
		Dialog.addNumber("colonies needed per cell:", perCell);

		Dialog.addMessage("Reflections off the rim:", 12);
		// A reflection runs ALONG the rim; a colony sitting on the rim points
		// nowhere in particular. Elongated particles near the edge whose long
		// axis follows the tangent are discarded, so rim colonies survive.
		Dialog.addCheckbox("Discard streaks that follow the rim", rimReject);
		// LOWER rejects more; HIGHER tolerance rejects more.
		Dialog.addNumber("streak this elongated (lower = reject more):", rimElong);
		Dialog.addToSameRow();
		Dialog.addNumber("within this many degrees:", rimTol);

		Dialog.addNumber("Downscale the plate only if wider than (px):", longEdge);
	Dialog.show();

	clumpPick   = Dialog.getChoice();
	maxSize     = String.trim(Dialog.getString());
	minCirc     = Dialog.getNumber();
	maxAspect   = Dialog.getNumber();
	openIters   = Dialog.getNumber();
	meanCirc    = Dialog.getNumber();
	gridCells   = Dialog.getNumber();
	perCell     = Dialog.getNumber();
	rimElong    = Dialog.getNumber();
	rimTol      = Dialog.getNumber();
	longEdge    = Dialog.getNumber();
	rimReject   = Dialog.getCheckbox();
}

labelOnly = 0;
nSteps    = 5;
if(method == "label only"){ labelOnly = 1; nSteps = 2; }

clumpMode = "typical";
if(startsWith(clumpPick, "same part")) clumpMode = "local";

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

coiPrefSet("circus.source", source);
coiPrefSet("circus.minsize", minSize);
coiPrefSet("circus.maxsize", maxSize);
coiPrefSet("circus.mincirc", minCirc);
coiPrefSet("circus.maxaspect", maxAspect);
coiPrefSet("circus.meancirc", meanCirc);
coiPrefSet("circus.clump", clumpPick);
coiPrefSet("circus.cells", gridCells);
coiPrefSet("circus.percell", perCell);
coiPrefSet("circus.open", openIters);
coiPrefSet("circus.rimreject", rimReject);
coiPrefSet("circus.rimelong", rimElong);
coiPrefSet("circus.rimtol", rimTol);
coiPrefSet("circus.longedge", longEdge);
coiPrefSet("circus.bysize", sizeByEye);
coiPrefSet("circus.method", method);
coiPrefSet("circus.channel", channel);
coiPrefSet("circus.manual", allowManual);
coiPrefSet("circus.plate", plateMM);
coiPrefSet("circus.suffix", suffix);

if(maxSize == "") maxSize = "Infinity";
if(plateMM <= 0) exit("Plate diameter must be greater than 0.");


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
coiPrefSet("circus.srcdir", srcDir);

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
coiPrefSet("circus.outdir", outDir);

// A fresh file per run. Every pass over a folder is a separate attempt with
// its own settings, and the previous one is often what you want to compare
// against, so nothing is overwritten.
if(labelOnly == 1){
	// Nothing is counted, so no counts file. One row per plate holds each
	// note in full, since the band cuts a long one short.
	csv = coiUniquePath(outDir, "Circus-labels_" + coiFileStamp(), ".csv");
	coiCsvStart(csv, "timestamp,version,image,capture_time,receipt,plate_mm,username,login,notes");
} else {
	csv = coiUniquePath(outDir, "Circus-counts_" + coiFileStamp(), ".csv");
	coiCsvStart(csv, "timestamp,tool,version,image,capture_time,colonies,changes,particles," +
	                 "plate_x,plate_y,plate_w,plate_h,plate_mm,threshold_low,threshold_high," +
	                 "method,channel,min_size,max_size,min_circ,max_aspect,mean_circ,open_iterations,"
	                 + "auto_colonies,manual_added,clump_mode,scale_particles,scale_min_area,scale_median_area,"
	                 + "scale_max_area,largest_clump,rim_streaks,receipt,username,login,notes");
}


// --------------------------------------------------------------- the batch --

run("Colors...", "selection=yellow");

// The plate on the left, the panel and the tool windows down the right.
// Closing these first is what makes the placement stick: ImageJ reads the
// stored position when a window is created.
IMAGE_WIDTH = 0.7;
coiCloseWindow("Threshold");
coiCloseWindow("ROI Manager");
coiCloseWindow("Log");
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

seedX = -1; seedY = -1; seedW = -1; seedH = -1;   // circle as drawn, carried on
plateX = -1; plateY = -1; plateW = -1; plateH = -1;   // the same circle after the crop
lowCut = -1; highCut = -1;
notes  = "";
grand  = 0;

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
		// A ceiling on work, not a target: resampling costs the detail that
		// is hardest to spare, and enlarging a smaller plate gains nothing.
		// 1: a portrait photograph is turned landscape, which is safe here
		// because Circus never asks the operator to choose an orientation.
		coiCapLongEdge(longEdge, 1);
		setBatchMode("exit and display");
		coiPlaceImage(IMAGE_WIDTH);

		title = getTitle();
		// Label only keeps a typed note through a start-over. A counting run
		// cannot: the counter writes notes of its own, and a redo may make
		// them untrue.
		if(labelOnly == 0) notes = "";

		// --- 1. the plate ---------------------------------------------------
		if(seedW <= 0){
			getDimensions(iw, ih, ich, isl, ifr);
			makeOval((iw / 2) - 0.45 * ih, 0.05 * ih, 0.9 * ih, 0.9 * ih);
		} else {
			// The circle as it was DRAWN on the previous image. The cropped
			// coordinates would be meaningless here - this image is uncropped.
			makeOval(seedX, seedY, seedW, seedH);
		}
		setTool("oval");
		coiPanelOpen("CIRCUS", 1, nSteps, "Put the circle on the plate",
		    counter + list[n] + "\n \n" +
		    "TOOL   ( )   oval  (already selected)\n \n" +
		    "Drag the circle so it sits on the plate itself,\n" +
		    "not the dish rim. The image is cropped to 1.1x it,\n" +
		    "so the bench and the holder go before anything is\n" +
		    "measured.\n \n" +
		    "The circle carries to the next plate.");
		Dialog.show();
		if(selectionType() != 1 && selectionType() != 0)
			exit("A circular selection is needed to mark the plate.");
		getSelectionBounds(seedX, seedY, seedW, seedH);

		// Crop to a margin around the plate, so the bench, the plate holder and
		// the labels are gone before anything is measured. Clamped to the image,
		// and the plate circle is shifted into the cropped frame afterwards.
		getDimensions(iw, ih, ich, isl, ifr);
		boxW  = seedW * CROP_TO;
		boxH  = seedH * CROP_TO;
		cropX = maxOf(0, round(seedX + seedW / 2 - boxW / 2));
		cropY = maxOf(0, round(seedY + seedH / 2 - boxH / 2));
		cropW = minOf(iw - cropX, round(boxW));
		cropH = minOf(ih - cropY, round(boxH));
		run("Select None");
		makeRectangle(cropX, cropY, cropW, cropH);
		run("Crop");
		run("Select None");

		plateX = seedX - cropX;  plateY = seedY - cropY;
		plateW = seedW;          plateH = seedH;

		run("Select None");
		coiPlaceImage(IMAGE_WIDTH);

		// --- label only: the plate is finished here ---------------------------
		if(labelOnly == 1){
			Overlay.remove;
			coiStampReceipt(list[n], "Not counted", BAND);
			coiPlaceImage(IMAGE_WIDTH);
			coiPanelOpen("CIRCUS", 2, nSteps, "Add a note, or start over",
			    counter + list[n] + "\n" +
			    "Cropped and labelled. Nothing is counted in\n" +
			    "label only.\n \n" +
			    "A note is printed bottom right on the band, and\n" +
			    "saved in full in the labels file.\n \n" +
			    "Start over reopens the photograph with the circle\n" +
			    "where you left it.");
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

			// "-label" on the end, so it reads apart from the counted receipt
			// of the same plate.
			receipt = coiSaveReceipt(outDir, stem + suffix + "-label");
			when = coiStamp();
			row  = coiCsvEscape(when);
			row  = row + "," + coiVersion();
			row  = row + "," + coiCsvEscape(list[n]);
			row  = row + "," + COI_TAKEN;
			row  = row + "," + coiCsvEscape(receipt);
			row  = row + "," + plateMM;
			row  = row + "," + coiCsvEscape(COI_USER);
			row  = row + "," + coiCsvEscape(coiLogin());
			row  = row + "," + coiCsvEscape(notes);
			coiCsvAppend(csv, row);
			if(next == "Save and exit"){
				run("Close All");
				showStatus("CIRCUS stopped after " + (n+1) + " image(s), label only. Notes in " + csv);
				exit();
			}
			continue;
		}

		// --- 2. what a colony is ----------------------------------------------
		// Offered on every plate. OK alone keeps the current figure, so the
		// cost on an unchanged plate is one keypress.
		if(sizeByEye){
			minSize = circusColonySize(minSize, counter + list[n]);
			coiPrefSet("circus.minsize", minSize);
		}

		// The photograph stays untouched and becomes the receipt; a copy is
		// destroyed to find the particles. A copy is unavoidable either way,
		// because Convert to Mask replaces the pixels - what matters is which
		// one survives. The old arrangement segmented the original and pasted
		// a saved photograph back over the mask to build the receipt.
		plateTitle = title;
		run("Duplicate...", "title=COI-work");
		workTitle = getTitle();

		// --- 2b. channel ------------------------------------------------------
		// On the copy, so the receipt keeps its colour.
		workTitle = coiPickChannel(workTitle, channel);
		selectWindow(workTitle);
		coiPlaceImage(IMAGE_WIDTH);

		// --- 3. threshold ----------------------------------------------------
		selectWindow(workTitle);
		run("Remove Overlay");
		if(lowCut < 0) setAutoThreshold("Default dark");
		else           setThreshold(lowCut, highCut);
		run("Threshold...");
		coiPanelOpen("CIRCUS", 3, 5, "Set the threshold",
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

		// --- 4. find the particles -------------------------------------------
		makeOval(plateX, plateY, plateW, plateH);
		if(method == "watershed") circusWatershed();
		else                      circusPuddle();

		// --- 5. count them ----------------------------------------------------
		biggest = 0;
		nStreaks = 0;
		// Kept because the Results window is closed before the hand-correction
		// step: closing it discards the table, and this is the figure written
		// to the `particles` column of every CSV row.
		nParticles = nResults;
		if(nResults == 0){
			counts = newArray(0);
			streaks = newArray(0);
			total  = 0;
			notes  = "no particles found";
		} else {
			areas   = coiResultsColumn("Area");
			circs   = coiResultsColumn("Circ.");
			aspects = coiResultsColumn("AR");
			partX   = coiResultsColumn("X");
			partY   = coiResultsColumn("Y");

			// A typical colony area for each particle's own part of the plate.
			// Empty unless "local" is chosen, and ignored by the other modes.
			localScale = newArray(0);
			if(clumpMode == "local"){
				localScale = coiLocalColonyAreas(areas, circs, partX, partY, meanCirc,
				                                 minSize, gridCells, gridCells, perCell,
				                                 plateX, plateY, plateW, plateH);
			}

			// Reflections are removed BEFORE counting, so they cannot set the
			// scale that every clump estimate is divided by. That was how an
			// empty plate came out as dozens of colonies.
			streaks = newArray(nResults);
			if(rimReject){
				streaks = coiFlagRimStreaks(partX, partY,
				                            aspects, coiResultsColumn("Angle"),
				                            plateX + plateW / 2, plateY + plateH / 2,
				                            plateW / 2, 0.8, rimElong, rimTol);
				kept = coiCountColonies(coiKeepWhereZero(areas, streaks),
				                        coiKeepWhereZero(circs, streaks),
				                        coiKeepWhereZero(aspects, streaks),
				                        meanCirc, maxAspect, minSize, SPLIT_ABOVE, ROUND_SPLIT,
				                        coiKeepWhereZero(localScale, streaks));
				// Back into their original positions, so the labels line up
				// with the ROI manager.
				counts = coiScatterWhereZero(kept, streaks);
			} else {
				counts = coiCountColonies(areas, circs, aspects, meanCirc, maxAspect,
				                          minSize, SPLIT_ABOVE, ROUND_SPLIT, localScale);
			}
			nStreaks = coiSum(streaks);
			total   = coiSum(counts);
			for(k = 0; k < counts.length; k++) if(counts[k] > biggest) biggest = counts[k];
			if(total <= 0) notes = "colonies not detected";
			coiMarkColonies(counts, streaks);
		}

		// --- 6. compose the overlay --------------------------------------------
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
		makeOval(plateX, plateY, plateW, plateH);
		run("Overlay Options...", "stroke=black width=3 fill=none");
		Overlay.addSelection;

		// --- 6b. corrections by hand -------------------------------------------
		// The counter gets the easy cases right and the hard ones wrong, and
		// only the operator can tell which is which. Deletions and additions are
		// made on the ROI manager, then the total is rebuilt from the labels -
		// the counts array no longer lines up once outlines have been removed.
		autoTotal = total;
		manualAdded = 0;
		changed = "";
		if(allowManual){
			nBefore = roiManager("count");
			run("Select None");
			setTool("multipoint");
			roiManager("Show All with labels");
			coiPanelOpen("CIRCUS", 4, 5, "Correct it by hand",
			    counter + list[n] + "\n" +
			    "Counted " + total + ".\n \n" +
			    "TOOL   .:   multi-point  (already selected)\n \n" +
			    "1  REMOVE FIRST - click an outline, or its row in\n" +
			    "   the ROI Manager on the right, then Delete there\n" +
			    "2  THEN ADD - click each colony that was missed\n \n" +
			    "That order matters: selecting an outline replaces\n" +
			    "the multi-point selection, so points added before\n" +
			    "a deletion are lost.");
			coiPanelLegend("a reflection off the rim", false);
			Dialog.show();

			// Points left on the image become colonies, drawn at the size the
			// counter believes a colony to be so the receipt reads sensibly.
			if(selectionType() == 10){
				getSelectionCoordinates(addX, addY);
				manualAdded = addX.length;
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
			total = coiSumRoiLabels();
			nRemoved = nBefore + manualAdded - roiManager("count");
			changed = coiPlateChange(autoTotal, total, manualAdded, nRemoved);
			roiManager("Show All with labels");
		}

		// --- 6c. the band, applied last ----------------------------------------
		// After the corrections, so the printed number is the final one, and so
		// the canvas is not resized underneath the ROIs while they are edited.
		run("Set Scale...", "distance=" + plateW + " known=" + plateMM + " unit=mm");
		coiStampReceipt(list[n], "Colonies counted = " + total, BAND);

		// --- 7. accept, redo, or stop ------------------------------------------
		// A count that is not a number must never reach the counts file.
		if(isNaN(total)){
			exit("Circus could not count " + list[n] + ".\n \n" +
			     "The colony total came out as NaN, which means the particle\n" +
			     "measurements were not what the counter expected. Nothing has\n" +
			     "been written for this image. Please report this.");
		}

		// Non-blocking, so the image window stays usable while this is open -
		// you can select it, zoom, and scroll the overlay before deciding.
		coiPanelOpen("CIRCUS", 5, 5, "Check it, then choose",
		    counter + list[n] + "\n" +
		    "Counted " + total + " from " + nParticles + " particles.\n" +
		    "Automatic " + autoTotal + ", added by hand " + manualAdded + ".\n \n" +
		    "Scale: " + COI_SCALE_N + " round colony(s), median area " +
		    d2s(COI_SCALE_MEAN, 0) + ".\n" +
		    nStreaks + " discarded as reflections off the rim.\n \n" +
		    "A total resting on one or two round colonies is\n" +
		    "worth a second look.");
		coiPanelLegend("a reflection off the rim", false);
		Dialog.addChoice("Next:", newArray("Continue", "Redo this image", "Save and exit"));
		Dialog.addString("Notes:", notes, 24);
		Dialog.show();
		next  = Dialog.getChoice();
		notes = Dialog.getString();

		if(next == "Redo this image"){
			redo = true;
			continue;
		}

		// Printed on the band as Gridiron prints it: the note is where the
		// reason for a correction goes.
		coiStampNote(notes);
		receipt = coiSaveReceipt(outDir, stem + suffix);

		row = "" + coiCsvEscape(coiStamp()) + ",Circus," + coiVersion() + "," +
		      coiCsvEscape(list[n]) + "," + COI_TAKEN + "," + total + "," +
		      coiCsvEscape(changed) + "," + nParticles + "," +
		      plateX + "," + plateY + "," + plateW + "," + plateH + "," + plateMM + "," +
		      lowCut + "," + highCut + "," +
		      coiCsvEscape(method) + "," + coiCsvEscape(channel) + "," +
		      minSize + "," + coiCsvEscape(maxSize) + "," + minCirc + "," +
		      maxAspect + "," + meanCirc + "," + openIters + "," +
		      autoTotal + "," + manualAdded + "," + coiCsvEscape(clumpMode) + "," +
		      COI_SCALE_N + "," + d2s(COI_SCALE_MIN, 1) + "," + d2s(COI_SCALE_MEAN, 1) + "," +
		      d2s(COI_SCALE_MAX, 1) + "," + biggest + "," + nStreaks + "," +
		      coiCsvEscape(receipt) + "," + coiCsvEscape(COI_USER) + "," +
		      coiCsvEscape(coiLogin()) + "," + coiCsvEscape(notes);
		coiCsvAppend(csv, row);
		grand = grand + total;

		if(next == "Save and exit"){
			run("Close All");
			showStatus("CIRCUS stopped after " + (n+1) + " image(s). Counts in " + csv);
			exit();
		}
	}
}

run("Close All");
if(labelOnly == 1)
	showStatus("CIRCUS done - " + list.length + " plate(s), label only. Notes in " + csv);
else
	showStatus("CIRCUS done - " + list.length + " plate(s), " + grand + " colonies. Counts in " + csv);


// ------------------------------------------------------------------ steps --

function circusColonySize(current, label){
	// Step 2, on every plate. Drag an oval over the smallest colony and its
	// area becomes the minimum; OK with nothing drawn keeps what is there.
	//
	// The selection is cleared on entry precisely so that OK alone is the
	// "unchanged" answer - otherwise the plate circle from step 1 would be
	// measured and silently become the new minimum.
	run("Select None");
	setTool("oval");
	area = current;

	again = true;
	while(again){
		coiPanelOpen("CIRCUS", 2, 5, "Define the smallest colony",
		    label + "\n \n" +
		    "Currently " + d2s(area, 0) + " px of area.\n" +
		    "OK or Enter keeps it.\n \n" +
		    "TOOL   ( )   oval  (already selected)\n \n" +
		    "To change it, drag an oval over the SMALLEST thing\n" +
		    "you would call a colony on THIS plate. Below it is\n" +
		    "debris: not counted, and not allowed to set the\n" +
		    "colony scale.");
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

function circusWatershed(){
	run("Remove Overlay");
	setOption("BlackBackground", false);
	run("Convert to Mask");
	run("Gaussian Blur...", "sigma=2");
	run("Make Binary");
	coiOpenAway(openIters);
	makeOval(plateX, plateY, plateW, plateH);
	run("Watershed");
	// Set here rather than once at the start, as v2 did, so the columns the
	// counter reads are guaranteed to exist for this call.
	run("Set Measurements...",
	    "area centroid center perimeter shape fit display redirect=None decimal=3");
	// Every value here was a bare variable name in v2, so none of them reached
	// Analyze Particles and the filter silently used remembered values.
	run("Analyze Particles...",
	    "size=" + minSize + "-" + maxSize +
	    " circularity=" + minCirc + "-1.00 show=Nothing display add");
}

function circusPuddle(){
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
	run("Add Image...", "image=" + plateTitle + " x=0 y=0 opacity=50");
	run("Threshold...");
	coiPanelOpen("CIRCUS", 3, 5, "Set the second threshold",
	    "Puddle method.\n \n" +
	    "The speckle has been eroded away and what survived\n" +
	    "reinflated. Set the threshold on those blobs.\n \n" +
	    "Touching colonies read as one blob here, by design.");
	Dialog.show();
	getThreshold(puddleLow, puddleHigh);
	setThreshold(puddleLow, puddleHigh);
	run("Convert to Mask");
	makeOval(plateX, plateY, plateW, plateH);
	run("Set Measurements...",
	    "area centroid center perimeter shape fit display redirect=None decimal=3");
	run("Analyze Particles...",
	    "size=" + minSize + "-" + maxSize + " show=Nothing display add");
}
