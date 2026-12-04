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

LONG_EDGE  = 3000;   // px; Circus worked at 3000, Croptactular at 4000
CROP_TO    = 1.1;    // crop to this multiple of the plate circle
BAND       = 200;    // px of black band under the receipt image

// --------------------------------------------------------------- parameters --

coiRequireIJ(1.53);

Dialog.create("CIRCUS " + coiVersion());
	Dialog.addMessage("Counts colonies on circular plates.");
	Dialog.addMessage("Set the parameters once; they are applied to every image\n" +
	                  "in the batch and recorded in the results file.");

	Dialog.addChoice("Source:", newArray("Batch entire folder",
	                                     "Start from current image",
	                                     "Process single image"),
	                 coiRecall("circus.source", "Batch entire folder"));
	Dialog.addDirectory("Images from:", coiRecall("circus.srcdir", ""));
	Dialog.addDirectory("Receipts to:",  coiRecall("circus.outdir", ""));

	Dialog.addMessage("Particle filter:");
	Dialog.addNumber("Min size (px):", coiRecallNum("circus.minsize", 25));
	Dialog.addString("Max size (px):", coiRecall("circus.maxsize", "Infinity"), 10);
	Dialog.addNumber("Min circularity:", coiRecallNum("circus.mincirc", 0.5));
	Dialog.addNumber("Max aspect ratio:", coiRecallNum("circus.maxaspect", 2.5));

	Dialog.addMessage("Counting:");
	// v2 hard-coded this at 0.85 where nobody could see it, yet it decides which
	// particles set the scale for every clump estimate on the plate.
	Dialog.addNumber("Round enough to be one colony (circularity):",
	                 coiRecallNum("circus.meancirc", 0.85));

	// How a blob is turned into a number of colonies. v2 divided by a
	// larger-than-typical colony and subtracted a standard deviation first,
	// which is why a blob plainly holding four came out as 2.
	Dialog.addChoice("Estimate clumps by dividing by:",
	                 newArray("local colony area", "typical colony area",
	                          "large colony area (2beta)"),
	                 coiRecall("circus.clump", "local colony area"));
	// Colony size varies across a crowded plate - roomy edges grow large
	// colonies, the crowded middle small ones - so one mean for the whole plate
	// reads clumps low in the middle and high at the edge. "local" takes the
	// typical colony from each part of the plate separately.
	Dialog.addNumber("   local: grid cells across the plate:",
	                 coiRecallNum("circus.cells", 4));
	Dialog.addNumber("   local: colonies needed per cell:",
	                 coiRecallNum("circus.percell", 5));

	// v2 silently applied a SECOND size filter: anything not round and smaller
	// than the smallest round colony was dropped, whatever Min Size said.
	Dialog.addCheckbox("Drop particles smaller than the smallest round colony (2beta)",
	                   coiRecallNum("circus.dropsmall", 0));

	// Reflections off the plate rim are as bright as colonies, so no threshold
	// separates them - but they are only a few pixels WIDE however long they
	// run, and a morphological Open deletes anything thinner than its
	// structuring element. 0 disables it, which is what 2beta did.
	Dialog.addNumber("Open iterations (removes thin reflections):",
	                 coiRecallNum("circus.open", 3));

	// Reflections off the plate wall run ALONG the rim; a colony sitting on the
	// rim does not point anywhere in particular. Elongated particles near the
	// edge whose long axis follows the tangent are discarded, so rim colonies
	// survive and rim streaks do not.
	Dialog.addCheckbox("Discard streaks that follow the rim",
	                   coiRecallNum("circus.rimreject", 1));
	// LOWER rejects more: a lower bar means stubbier particles still count as
	// streaks. Raise it to protect oval colonies sitting on the rim.
	Dialog.addNumber("   streak must be this elongated (lower = reject more):",
	                 coiRecallNum("circus.rimelong", 1.5));
	// HIGHER rejects more: more slack between the particle and the rim line.
	Dialog.addNumber("   within this many degrees of the rim (higher = reject more):",
	                 coiRecallNum("circus.rimtol", 35));


	Dialog.addChoice("Selection method:", newArray("watershed", "puddle"),
	                 coiRecall("circus.method", "watershed"));
	Dialog.addChoice("Channel:", newArray("grays", "red", "green", "blue"),
	                 coiRecall("circus.channel", "grays"));
	Dialog.addCheckbox("Pause on each plate to correct the selection by hand",
	                   coiRecallNum("circus.manual", 1));
	Dialog.addNumber("Plate diameter (mm):", coiRecallNum("circus.plate", 88));
	Dialog.addString("Receipt suffix:", coiRecall("circus.suffix", "-COI-Receipt"), 16);
Dialog.show();

source     = Dialog.getChoice();
srcField   = coiDirPath(Dialog.getString());
outField   = coiDirPath(Dialog.getString());
minSize    = Dialog.getNumber();
maxSize    = String.trim(Dialog.getString());
minCirc    = Dialog.getNumber();
maxAspect  = Dialog.getNumber();
meanCirc   = Dialog.getNumber();
clumpPick  = Dialog.getChoice();
gridCells  = Dialog.getNumber();
perCell    = Dialog.getNumber();
dropSmall  = Dialog.getCheckbox();
clumpMode  = "typical";
if(startsWith(clumpPick, "large")) clumpMode = "large";
if(startsWith(clumpPick, "local")) clumpMode = "local";
openIters  = Dialog.getNumber();
rimReject  = Dialog.getCheckbox();
rimElong   = Dialog.getNumber();
rimTol     = Dialog.getNumber();
method     = Dialog.getChoice();
channel    = Dialog.getChoice();
allowManual = Dialog.getCheckbox();
plateMM    = Dialog.getNumber();
suffix     = Dialog.getString();

coiPrefSet("circus.source", source);
coiPrefSet("circus.minsize", minSize);
coiPrefSet("circus.maxsize", maxSize);
coiPrefSet("circus.mincirc", minCirc);
coiPrefSet("circus.maxaspect", maxAspect);
coiPrefSet("circus.meancirc", meanCirc);
coiPrefSet("circus.clump", clumpPick);
coiPrefSet("circus.cells", gridCells);
coiPrefSet("circus.percell", perCell);
coiPrefSet("circus.dropsmall", dropSmall);
coiPrefSet("circus.open", openIters);
coiPrefSet("circus.rimreject", rimReject);
coiPrefSet("circus.rimelong", rimElong);
coiPrefSet("circus.rimtol", rimTol);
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
csv = coiUniquePath(outDir, "Circus-counts_" + coiFileStamp(), ".csv");
coiCsvStart(csv, "timestamp,tool,version,image,colonies,particles," +
                 "plate_x,plate_y,plate_w,plate_h,plate_mm,threshold_low,threshold_high," +
                 "method,channel,min_size,max_size,min_circ,max_aspect,mean_circ,open_iterations,"
                 + "auto_colonies,manual_added,clump_mode,drop_small,scale_particles,scale_min_area,scale_mean_area,"
                 + "scale_max_area,largest_clump,rim_streaks,notes");


// --------------------------------------------------------------- the batch --

run("Colors...", "selection=yellow");

seedX = -1; seedY = -1; seedW = -1; seedH = -1;   // circle as drawn, carried on
plateX = -1; plateY = -1; plateW = -1; plateH = -1;   // the same circle after the crop
lowCut = -1; highCut = -1;
notes  = "";
grand  = 0;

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
		showStatus("CIRCUS " + counter + "put the circle on the plate, then OK");
		waitForUser("CIRCUS  " + counter + list[n],
		            "Adjust the circle so it sits on the plate,\nthen press OK.");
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

		// A clean copy to compose the receipt against.
		run("Select None");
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
		showStatus("CIRCUS " + counter + "set the threshold so colonies are red, then OK");
		waitForUser("CIRCUS  " + counter + list[n],
		            "Set the threshold so the colonies are picked out,\nthen press OK.");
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
				                                 gridCells, gridCells, perCell,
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
				                        meanCirc, maxAspect, clumpMode, dropSmall,
				                        coiKeepWhereZero(localScale, streaks));
				// Back into their original positions, so the labels line up
				// with the ROI manager.
				counts = coiScatterWhereZero(kept, streaks);
			} else {
				counts = coiCountColonies(areas, circs, aspects, meanCirc, maxAspect,
				                          clumpMode, dropSmall, localScale);
			}
			nStreaks = coiSum(streaks);
			total   = coiSum(counts);
			for(k = 0; k < counts.length; k++) if(counts[k] > biggest) biggest = counts[k];
			if(total <= 0) notes = "colonies not detected";
			coiMarkColonies(counts, streaks);
		}

		// --- 6. compose the overlay --------------------------------------------
		selectWindow(title);
		roiManager("Show All with labels");
		run("Add Image...", "image=" + overlayTitle + " x=0 y=0 opacity=100");
		makeOval(plateX, plateY, plateW, plateH);
		run("Overlay Options...", "stroke=black width=3 fill=none");
		Overlay.addSelection;
		run("Set Scale...", "distance=" + plateW + " known=" + plateMM + " unit=mm");

		// --- 6b. corrections by hand -------------------------------------------
		// The counter gets the easy cases right and the hard ones wrong, and
		// only the operator can tell which is which. Deletions and additions are
		// made on the ROI manager, then the total is rebuilt from the labels -
		// the counts array no longer lines up once outlines have been removed.
		autoTotal = total;
		manualAdded = 0;
		if(allowManual){
			run("Select None");
			setTool("multipoint");
			roiManager("Show All with labels");
			showStatus("CIRCUS " + counter + "correct the selection, then OK");
			waitForUser("CIRCUS  " + counter + list[n],
			    "Counted " + total + ". Correct it if you need to:\n \n" +
			    "  REMOVE  - click an outline, or its row in the ROI Manager,\n" +
			    "            and press Delete there\n" +
			    "  ADD     - with the multi-point tool, click each colony that\n" +
			    "            was missed\n \n" +
			    "Then press OK.");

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
			roiManager("Show All with labels");
		}

		// --- 6c. the band, applied last ----------------------------------------
		// After the corrections, so the printed number is the final one, and so
		// the canvas is not resized underneath the ROIs while they are edited.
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
		showStatus("CIRCUS " + counter + "inspect the overlay, zoom as needed");
		Dialog.createNonBlocking("CIRCUS  " + counter + list[n]);
		Dialog.addMessage("Counted " + total + " colonies from " + nResults + " particles.\n" +
		                  "Automatic count was " + autoTotal + "; " + manualAdded + " added by hand.\n" +
		                  nStreaks + " discarded as reflections off the rim (magenta).\n" +
		                  "Scale set by " + COI_SCALE_N + " round particle(s): area " +
		                  d2s(COI_SCALE_MIN, 0) + " / " + d2s(COI_SCALE_MEAN, 0) + " / " +
		                  d2s(COI_SCALE_MAX, 0) + " (min/mean/max).");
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

		row = "" + coiCsvEscape(coiStamp()) + ",Circus," + coiVersion() + "," +
		      coiCsvEscape(list[n]) + "," + total + "," + nResults + "," +
		      plateX + "," + plateY + "," + plateW + "," + plateH + "," + plateMM + "," +
		      lowCut + "," + highCut + "," +
		      coiCsvEscape(method) + "," + coiCsvEscape(channel) + "," +
		      minSize + "," + coiCsvEscape(maxSize) + "," + minCirc + "," +
		      maxAspect + "," + meanCirc + "," + openIters + "," +
		      autoTotal + "," + manualAdded + "," + coiCsvEscape(clumpMode) + "," + dropSmall + "," +
		      COI_SCALE_N + "," + d2s(COI_SCALE_MIN, 1) + "," + d2s(COI_SCALE_MEAN, 1) + "," +
		      d2s(COI_SCALE_MAX, 1) + "," + biggest + "," + nStreaks + "," +
		      coiCsvEscape(notes);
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
showStatus("CIRCUS done - " + list.length + " plate(s), " + grand + " colonies. Counts in " + csv);


// ------------------------------------------------------------------ steps --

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
	    " circularity=" + minCirc + "-1.00 show=Overlay display add");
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
	run("Add Image...", "image=" + overlayTitle + " x=0 y=0 opacity=50");
	run("Threshold...");
	waitForUser("CIRCUS", "Puddle: set the second threshold on the\n" +
	                      "reinflated blobs, then press OK.");
	getThreshold(puddleLow, puddleHigh);
	setThreshold(puddleLow, puddleHigh);
	run("Convert to Mask");
	makeOval(plateX, plateY, plateW, plateH);
	run("Set Measurements...",
	    "area centroid center perimeter shape fit display redirect=None decimal=3");
	run("Analyze Particles...",
	    "size=" + minSize + "-" + maxSize + " show=Overlay display add");
}
