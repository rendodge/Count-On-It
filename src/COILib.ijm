// =============================================================================
// COILib - shared library for the COUNT ON-IT suite
// Ren Dodge, Ludington Lab
//
// This file is never shipped on its own. build.py inlines it into each tool, so
// every distributed .ijm is a single self-contained file while there is still
// only one definition of each helper here in source.
//
// Why a build step: IJ1 has no include mechanism. run("Install...") does not
// expose functions to a running macro, and macros/Library.txt would have to be
// installed separately on every machine. Both were tested and rejected.
//
// HOUSE RULE, and the reason most of the v2 bugs existed:
//   NEVER put a bare variable name inside a run() options string.
//   IJ1 passes it literally; the command then falls back to a remembered value
//   and carries on silently. Always concatenate:
//       run("Rotate... ", "angle=" + angle + " interpolation=None");
//   build.py fails the build if it finds a bare identifier in an options string.
// =============================================================================


// ----------------------------------------------------------------- metadata --

function coiVersion(){
	return "3.1.0";
}

function coiStamp(){
	// Sortable timestamp for filenames and CSV rows.
	getDateAndTime(year, month, dow, day, hour, min, sec, msec);
	return "" + year + "-" + IJ.pad(month+1,2) + "-" + IJ.pad(day,2)
	          + " " + IJ.pad(hour,2) + ":" + IJ.pad(min,2) + ":" + IJ.pad(sec,2);
}


function coiFileStamp(){
	// Same instant as coiStamp(), but safe in a filename.
	getDateAndTime(year, month, dow, day, hour, min, sec, msec);
	return "" + year + IJ.pad(month + 1, 2) + IJ.pad(day, 2)
	          + "-" + IJ.pad(hour, 2) + IJ.pad(min, 2) + IJ.pad(sec, 2);
}

function coiUniquePath(dir, base, ext){
	// A path that does not exist yet. Two runs started inside the same second
	// would otherwise share a timestamp and the second would overwrite the
	// first, which is the thing this is here to prevent.
	path = dir + base + ext;
	i = 2;
	while(File.exists(path)){
		path = dir + base + "-" + i + ext;
		i++;
	}
	return path;
}


// -------------------------------------------------------------- preferences --
// Settings survive a Fiji restart, so the 8 x 12 / gap / border values do not
// have to be retyped every launch. Keys are namespaced under "coi.".

function coiPrefGet(key, dflt){
	return call("ij.Prefs.get", "coi." + key, "" + dflt);
}

function coiPrefGetNum(key, dflt){
	v = parseFloat(coiPrefGet(key, dflt));
	if(isNaN(v)) v = dflt;
	return v;
}

function coiPrefSet(key, value){
	call("ij.Prefs.set", "coi." + key, "" + value);
}


// ------------------------------------------------- this launch of Fiji --
// Settings should carry from one run to the next while Fiji is open, but a
// relaunch should start from the built-in defaults rather than from whatever
// was tried last week.
//
// ij.Prefs cannot tell the difference: surviving a restart is the point of it.
// A JVM system property can - it is set in memory and dies with the process.
// An unset property reads back as "0" through call(), so the first run after a
// launch sees no marker and every later run sees one.
//
// This used to read the JVM's start time through eval("script", ...), which
// needs a JavaScript engine. Fiji ships one, but plain ImageJ need not, and a
// future Fiji on a newer Java may not either. call() is part of the macro
// language itself and has no such dependency.

var COI_FRESH = -1;        // -1 not yet determined, 1 new launch, 0 same one

function coiFreshLaunch(){
	if(COI_FRESH >= 0) return COI_FRESH;
	seen = call("java.lang.System.getProperty", "countonit.session");
	if(seen == "ready"){
		COI_FRESH = 0;
	} else {
		COI_FRESH = 1;
		ignored = call("java.lang.System.setProperty", "countonit.session", "ready");
	}
	return COI_FRESH;
}


// ----------------------------------------------------- which ImageJ is this --

function coiIJVersion(){
	// getVersion() is "1.54p" on plain ImageJ but "2.16.0/1.54p" on Fiji, where
	// the first number is Fiji's own. The ImageJ version is the part after the
	// slash. Returns NaN if it cannot be read, and callers carry on.
	v = getVersion();
	at = lastIndexOf(v, "/");
	if(at >= 0) v = substring(v, at + 1);
	digits = "";
	for(i = 0; i < lengthOf(v); i++){
		c = substring(v, i, i + 1);
		if(indexOf("0123456789.", c) >= 0) digits = digits + c;
		else i = lengthOf(v);                   // stop at the first letter
	}
	return parseFloat(digits);
}

function coiRequireIJ(minimum){
	// The suite uses String.trim, String.join and Dialog.addDirectory, none of
	// which exist in older ImageJ. Say so plainly rather than failing later
	// with "Unrecognized String function".
	have = coiIJVersion();
	if(isNaN(have)) return;                     // cannot tell: let it run
	if(have < minimum){
		exit("COUNT ON-IT " + coiVersion() + " needs ImageJ " + minimum + " or newer.\n \n" +
		     "This is " + getVersion() + ".\n" +
		     "Use Help > Update ImageJ... and choose a newer version.");
	}
}


// ------------------------------------------------------------ array filters --

function coiKeepWhereZero(values, flags){
	// The entries of `values` whose matching flag is 0. Used to drop the rim
	// reflections before counting, so they cannot set the colony scale.
	//
	// An empty `values` stays empty: callers pass one when the quantity is not
	// in use at all, such as the local colony scale under the other clump
	// modes, and indexing it would be an error rather than a no-op.
	if(values.length == 0) return newArray(0);
	keep = 0;
	for(i = 0; i < flags.length; i++) if(flags[i] == 0) keep++;
	out = newArray(keep);
	j = 0;
	for(i = 0; i < flags.length; i++){
		if(flags[i] == 0){ out[j] = values[i]; j++; }
	}
	return out;
}

function coiScatterWhereZero(kept, flags){
	// The inverse: put per-particle results back where they came from, so they
	// line up with the ROI manager again. Flagged positions stay 0.
	out = newArray(flags.length);
	j = 0;
	for(i = 0; i < flags.length; i++){
		if(flags[i] == 0){ out[i] = kept[j]; j++; }
	}
	return out;
}


function coiRecall(key, dflt){
	// The remembered value while Fiji stays open; the built-in default after a
	// relaunch.
	//
	// Assigned, then returned. `return userfn(...)` is parsed in numeric mode
	// by IJ1, so a string comes back as "Numeric return value expected" and an
	// array as "Array expected". This one only fired on the SECOND run of a
	// tool in a Fiji session, because the first run takes the early return
	// above and never reaches it - which is why it survived a test suite and
	// a day of use. build.py now refuses any `return userfn(...)`.
	if(coiFreshLaunch() == 1) return "" + dflt;
	stored = coiPrefGet(key, dflt);
	return stored;
}

function coiRecallNum(key, dflt){
	if(coiFreshLaunch() == 1) return dflt;
	stored = coiPrefGetNum(key, dflt);
	return stored;
}


// --------------------------------------------------------------- file lists --
// One extension list for the whole suite, and ONE pass over it. v2 counted
// matching files in one pass and copied them in a second pass with a different
// extension list, so .png and .tiff files sized the array but were never put in
// it, leaving empty slots that were later handed to open().

function coiImageExtensions(){
	return newArray(".jpg", ".jpeg", ".tif", ".tiff", ".png", ".gif", ".bmp");
}

function coiIsImage(name){
	lower = toLowerCase(name);
	exts = coiImageExtensions();
	for(i = 0; i < exts.length; i++){
		if(endsWith(lower, exts[i])) return true;
	}
	return false;
}

function coiImageList(dir){
	raw = getFileList(dir);
	out = newArray(0);
	for(i = 0; i < raw.length; i++){
		if(coiIsImage(raw[i])) out = Array.concat(out, raw[i]);
	}
	return out;
}

function coiDirPath(path){
	// Normalise a folder typed or browsed into a dialog field. getDirectory()
	// returns a trailing separator; a text field does not, and without one
	// dir + filename silently concatenates into nonsense.
	path = String.trim(path);
	if(path == "") return "";
	if(!endsWith(path, File.separator)) path = path + File.separator;
	return path;
}

function coiEnsureDir(path){
	if(!File.exists(path)) File.makeDirectory(path);
	return path;
}


// ------------------------------------------------------------ array helpers --

function coiIndexOf(arr, term){
	// Returns -1 when absent. v2's ArrayIndex returned 0, which is
	// indistinguishable from a genuine hit at index 0.
	for(i = 0; i < arr.length; i++){
		if(arr[i] == term) return i;
	}
	return -1;
}

function coiSum(arr){
	s = 0;
	for(i = 0; i < arr.length; i++) s += arr[i];
	return s;
}

function coiMedian(arr){
	// The middle value. Used for the colony scale in place of the mean,
	// because the mean is moved by whatever junk got through the size filter:
	// on a sparse plate a dozen specks off the plate rim dragged "one colony"
	// down to a speck, and every real colony was then divided by it and read
	// as 3, 4 or 5. Half the values have to be wrong before a median moves.
	n = arr.length;
	if(n == 0) return 0;
	sorted = Array.copy(arr);
	Array.sort(sorted);
	half = floor(n / 2);
	if(n % 2 == 1) return sorted[half];
	return (sorted[half - 1] + sorted[half]) / 2;
}

function coiResultsColumn(columnTitle){
	a = newArray(nResults);
	for(i = 0; i < nResults; i++) a[i] = getResult(columnTitle, i);
	return a;
}


// -------------------------------------------------------------- angle maths --

function coiLineAngle(x1, y1, x2, y2){
	// Angle of a line above the horizontal, 0-360.
	dx = x2 - x1;
	dy = y1 - y2;
	if(dx != 0) a = atan(dy / dx);
	else {
		if(dy >= 0) a = PI / 2;
		else a = -PI / 2;
	}
	a = (180 / PI) * a;
	if(dx >= 0 && dy >= 0) q = 0;
	else if(dx < 0) q = 2;
	else q = 3;
	if(q == 2) a = a + 180.0;
	else if(q == 3) a = a + 360.0;
	return a;
}

function coiLineLength(x1, y1, x2, y2){
	return sqrt((x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1));
}

function coiFlattenLine(x1, y1, x2, y2){
	// The reference line laid flat and ALWAYS left-to-right, keeping its length.
	// Gridiron's straighten step treats the direction a line is drawn in as
	// meaningful - drawing right-to-left is how you ask for a 180 flip - so
	// the line left on screen after a rotation has to read as angle 0, or it
	// asks for the same rotation again and the image turns for ever.
	//
	// It is built from the LENGTH, not from x1 and x2. An earlier version
	// returned (x1,y1)-(x2,y1), which for a vertical line (x1 == x2) is a
	// zero-length line - and coiLineAngle reports 90 for that, because dx is 0
	// and it takes the PI/2 branch. So an upward vertical line rotated 90,
	// flattened to nothing, read as 90 again, and span.
	// Anchored at the leftmost end so the flattened line stays roughly where it
	// was drawn rather than jumping to one side.
	len = coiLineLength(x1, y1, x2, y2);
	if(len < 1) len = 1;
	left = minOf(x1, x2);
	return newArray(left, y1, left + len, y1);
}


// ---------------------------------------------------------------- CSV output --
// Appended row by row rather than written at the end, so a batch that dies
// half way still leaves the work it completed.

function coiCsvEscape(s){
	s = "" + s;
	if(indexOf(s, ",") >= 0 || indexOf(s, "\"") >= 0){
		s = replace(s, "\"", "\"\"");
		s = "\"" + s + "\"";
	}
	return s;
}

function coiCsvStart(path, header){
	if(File.exists(path)) dummy = File.delete(path);
	File.append(header, path);
}

function coiCsvAppend(path, row){
	File.append(row, path);
}


// ------------------------------------------------- who, when, what changed --
// The username typed on the first screen and the photograph's capture time go
// on every receipt and in every results file, and the changes column says what
// a person altered. Why they altered it belongs in the notes.

var COI_USER  = "";      // as typed on the first screen
var COI_TAKEN = "";      // capture time of the photograph now open

function coiUserDefault(){
	// The last name entered, and unlike the counting settings it survives a
	// relaunch.
	name = coiPrefGet("username", "");
	return name;
}

function coiUserSet(typed){
	COI_USER = String.trim(typed);
	coiPrefSet("username", COI_USER);
	return COI_USER;
}

function coiLogin(){
	// The computer account, beside the typed name: a remembered name is easily
	// left standing for the next person.
	login = getInfo("user.name");
	return "" + login;
}

function coiSaveReceipt(dir, base){
	// Never over an existing receipt: counting a plate again adds "-2" and so
	// on. Returns the name used.
	path = coiUniquePath(dir, base, ".jpg");
	saveAs("Jpeg", path);
	used = File.getName(path);
	return used;
}

function coiChange(was, now){
	// "0 -> N/A", or nothing when the reading is what the counter made it.
	if("" + was == "" + now) return "";
	return "" + was + " -> " + now;
}

function coiPlateChange(was, now, added, removed){
	// A round plate's change. One colony added and one removed leaves the total
	// alone but is still a change, so the edits are named as well.
	if(removed < 0) removed = 0;
	if(added + removed == 0 && was == now) return "";
	return "" + was + " -> " + now + " (" + added + " added, " + removed + " removed)";
}

function coiBytes(s, at, n, big){
	// An n-byte unsigned number out of a raw string, -1 past the end of it.
	if(at < 0 || at + n > lengthOf(s)) return -1;
	v = 0;
	for(b = 0; b < n; b++){
		if(big == 1) v = v * 256 + charCodeAt(s, at + b);
		else         v = v * 256 + charCodeAt(s, at + n - 1 - b);
	}
	return v;
}

function coiTiffEntry(s, base, ifd, tag, big){
	// Where the directory at `ifd` keeps `tag`'s value: -1 if it has no such
	// tag, -2 if the directory lies beyond the part of the file that was read.
	n = coiBytes(s, base + ifd, 2, big);
	if(n < 0) return -2;
	for(e = 0; e < n; e++){
		at = base + ifd + 2 + 12 * e;
		id = coiBytes(s, at, 2, big);
		if(id < 0) return -2;
		if(id == tag) return at + 8;
	}
	return -1;
}

function coiExifTaken(s){
	// DateTimeOriginal, the moment the shutter fired. NOT the plain DateTime
	// tag, which editing software rewrites, and not the file's own date, which
	// copying does. "" when the photograph has none, "short" when it lies
	// beyond the part of the file that was read.
	//
	// The same directory structure sits at the start of a TIFF, after "Exif"
	// and two zero bytes in a JPEG, and after "eXIf" in a PNG.
	nul  = fromCharCode(0);
	base = -1;
	if(startsWith(s, "II*" + nul) || startsWith(s, "MM" + nul + "*")) base = 0;
	if(base < 0){
		at = indexOf(s, "Exif" + nul + nul);
		if(at >= 0) base = at + 6;
	}
	if(base < 0){
		at = indexOf(s, "eXIf");
		if(at >= 0) base = at + 4;
	}
	if(base < 0) return "";
	big = 0;
	if(coiBytes(s, base, 1, 1) == 77) big = 1;           // "M"
	at = coiTiffEntry(s, base, coiBytes(s, base + 4, 4, big), 34665, big);
	if(at == -2) return "short";
	if(at < 0) return "";
	at = coiTiffEntry(s, base, coiBytes(s, at, 4, big), 36867, big);
	if(at == -2) return "short";
	if(at < 0) return "";
	at = base + coiBytes(s, at, 4, big);
	if(at + 19 > lengthOf(s)) return "short";
	t = substring(s, at, at + 19);
	if(!matches(t, "[12][0-9]{3}:[0-9]{2}:[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}")) return "";
	return "" + substring(t, 0, 4) + "-" + substring(t, 5, 7) + "-" + substring(t, 8, 19);
}

function coiCaptureTime(path){
	// Said plainly when there is none, rather than passing off another date.
	size = File.length(path);
	part = File.openAsRawString(path, minOf(size, 262144));
	when = coiExifTaken(part);
	if(when == "short" && size > 262144){
		// A TIFF may keep its directory at the far end.
		part = File.openAsRawString(path, size);
		when = coiExifTaken(part);
	}
	if(when == "" || when == "short") when = "not available";
	COI_TAKEN = when;
	return when;
}


// ------------------------------------------------------------- image prep --

function coiPxScale(width){
	// Everything drawn onto a plate - band height, type, line widths - was
	// sized for a 3000 px image, which was safe while every image was resized
	// to exactly that. Now that plates keep their own resolution, those are
	// multiplied by this so a receipt looks the same whatever it was shot at.
	//
	// Clamped at both ends: a thumbnail still needs legible type, and nothing
	// is served by a 400 pt number on a huge scan.
	if(width <= 0) return 1;
	s = width / 3000;
	if(s < 0.25) s = 0.25;
	if(s > 4) s = 4;
	return s;
}

function coiCapLongEdge(target, landscape){
	// Downscale ONLY if the image is bigger than the cap; never enlarge.
	//
	// Resampling costs information: halving the long edge halves every colony
	// diameter and softens every edge before the threshold sees it, which hurts
	// exactly the two things that are hardest here - small colonies surviving
	// the mask, and the watershed splitting colonies that touch. Enlarging is
	// worse than useless: no new detail, more pixels to grind through, and the
	// debris grows with everything else.
	//
	// So the figure is a ceiling on work, not a target to normalise to. What
	// made normalising attractive - carrying pixel settings between plates -
	// is handled instead by measuring the colony on each plate and expressing
	// the gap, blur and Open relative to it.
	getDimensions(w, h, ch, sl, fr);
	if(maxOf(w, h) <= target) return maxOf(w, h);
	out = coiResizeLongEdge(target, landscape);
	return out;
}

function coiResizeLongEdge(target, landscape){
	// Scale so the long edge is `target` px, keeping aspect. v2 passed
	// "height=hh" with hh as a bare name, so this never ran at all.
	//
	// `landscape` turns a portrait image a quarter turn. That is right when
	// this runs on a freshly opened photograph and WRONG once the operator has
	// straightened one: they have just chosen an orientation, and a 12 x 8
	// array cropped portrait would be turned on its side - rows and columns
	// swapped - with no indication why.
	if(target < 1) return 0;
	getDimensions(w, h, ch, sl, fr);
	if(w >= h){
		newW = target;
		newH = round(target * h / w);
	} else {
		newW = round(target * w / h);
		newH = target;
	}
	run("Size...", "width=" + newW + " height=" + newH + " depth=1 average interpolation=Bilinear");
	if(landscape != 0){
		if(newH > newW) run("Rotate 90 Degrees Right");
	}
	return maxOf(newW, newH);
}

function coiPickChannel(title, channel){
	// Returns the title of the window to go on working with.
	//
	// Only the two unwanted CHANNEL windows are closed, by name. An earlier
	// version closed everything that was not the chosen channel, which would
	// also have taken the untouched copy the receipt is composed against.
	if(channel == "grays"){
		if(bitDepth() == 24) run("8-bit");
		return title;
	}
	if(bitDepth() != 24) return title;      // already single-channel

	run("Split Channels");
	all  = newArray("red", "green", "blue");
	keep = title + " (" + channel + ")";
	for(i = 0; i < all.length; i++){
		other = title + " (" + all[i] + ")";
		if(other != keep && isOpen(other)){ selectWindow(other); close(); }
	}
	if(!isOpen(keep)) exit("Could not find the " + channel + " channel of " + title + ".");
	selectWindow(keep);
	return keep;
}


// ------------------------------------------------- interactive grid overlay --
// Draws the well grid inside the current rectangular selection. Shared by the
// cropper and the grid counter so the geometry only exists once.

function coiCellRect(i, j, cols, rows, gap, border, ox, oy, w, h){
	// The drawn rectangle of well (i, j): outer edges take the border inset,
	// inner edges half the gap.
	//
	// The ONE definition of where a well is. coiDrawGrid draws these and
	// coiAssignCells decides membership from them, so what the operator sees
	// outlined is exactly what gets counted - the two cannot drift apart.
	if(cols < 1) cols = 1;
	if(rows < 1) rows = 1;
	cw = w / cols;
	ch = h / rows;
	x  = ox + cw * i;
	y  = oy + ch * j;

	if(i == 0){ x0 = x + border; wid = cw - border - gap / 2; }
	else if(i == cols - 1){ x0 = x + gap / 2; wid = cw - border - gap / 2; }
	else { x0 = x + gap / 2; wid = cw - gap; }

	if(j == 0){ y0 = y + border; hei = ch - border - gap / 2; }
	else if(j == rows - 1){ y0 = y + gap / 2; hei = ch - border - gap / 2; }
	else { y0 = y + gap / 2; hei = ch - gap; }

	return newArray(x0, y0, wid, hei);
}

function coiDrawGrid(rows, cols, gap, border, colour){
	// Draws the well grid inside the current rectangular selection.
	//
	// Does NOT clear the overlay first. Gridiron draws the grid on top of the
	// pasted colour copy of the plate, and an Overlay.remove here would delete
	// that copy; the caller clears it when it wants a clean slate.
	getSelectionBounds(ox, oy, ow, oh);
	gw = round(3 * coiPxScale(getWidth()));
	if(gw < 1) gw = 1;
	run("Overlay Options...", "stroke=" + colour + " width=" + gw + " fill=none");

	for(j = 0; j < rows; j++){
		for(i = 0; i < cols; i++){
			r = coiCellRect(i, j, cols, rows, gap, border, ox, oy, ow, oh);
			makeRectangle(r[0], r[1], r[2], r[3]);
			run("Add Selection...");
		}
	}
	run("Select None");
	makeRectangle(ox, oy, ow, oh);
	return newArray(ox, oy, ow, oh);
}

function coiGapPixels(fraction, width){
	// The gap between wells, as a fraction of the array's width rather than an
	// absolute. A plate photographed closer, or scanned at a different size,
	// has the same gap as a PROPORTION and a quite different one in pixels -
	// so a fixed figure was wrong for every plate but the one it was set on.
	if(fraction <= 0) return 0;
	if(width <= 0) return 0;
	g = round(fraction * width);
	if(g < 0) g = 0;
	return g;
}

function coiSameBox(ax, ay, aw, ah, bx, by, bw, bh){
	// Are two rectangles the same? Used to tell whether the grid preview on
	// screen was drawn round the selection as it stands now - a step cannot
	// accept a grid the operator has not actually seen.
	//
	// Written with && rather than nested ifs: IJ1 does not short-circuit, but
	// these are plain numeric comparisons with nothing to guard against.
	if(ax == bx && ay == by && aw == bw && ah == bh) return 1;
	return 0;
}

function coiAssignCells(xs, ys, cols, rows, gap, border, ox, oy, w, h){
	// Which well each particle belongs to, or -1 for none.
	//
	// A particle must fall INSIDE the drawn rectangle of a well. Anything in a
	// gap, in the border, or off the grid entirely is -1 and is not counted
	// anywhere - growth between the wells belongs to neither of them, and
	// growth outside the array is not part of the experiment.
	//
	// The earlier version clamped every particle to the nearest well, which
	// quietly credited border growth and stray colonies below the last row to
	// wells they were not in.
	if(cols < 1) cols = 1;
	if(rows < 1) rows = 1;
	out = newArray(xs.length);
	for(k = 0; k < xs.length; k++){
		c  = coiCellIndex(xs[k], ys[k], cols, rows, ox, oy, w, h);
		cj = floor(c / cols);
		ci = c - cj * cols;
		r  = coiCellRect(ci, cj, cols, rows, gap, border, ox, oy, w, h);
		inside = (xs[k] >= r[0]) && (xs[k] < r[0] + r[2]) &&
		         (ys[k] >= r[1]) && (ys[k] < r[1] + r[3]);
		if(inside) out[k] = c;
		else       out[k] = -1;
	}
	return out;
}

function coiWellIndex(label, cols, rows){
	// "B9" -> the well's index, or -1 if it is not a well on this grid. The
	// inverse of coiWellLabel, so the operator can name wells the way the
	// receipt and the results file name them.
	s = toUpperCase(String.trim(label));
	if(lengthOf(s) < 2) return -1;
	letters = "ABCDEFGHIJKLMNOP";
	r = indexOf(letters, substring(s, 0, 1));
	if(r < 0) return -1;
	if(r >= rows) return -1;
	c = parseInt(substring(s, 1, lengthOf(s)));
	if(isNaN(c)) return -1;
	if(c < 1) return -1;
	if(c > cols) return -1;
	return r * cols + (c - 1);
}

var COI_WELLS_BAD = 0;        // labels the last coiWellList could not read

function coiWellList(text, cols, rows){
	// "B9, C3 d11" -> their indices. Separators are spaces, commas and
	// semicolons, so none of the obvious ways of typing a list is wrong.
	//
	// Anything unreadable is dropped AND counted in COI_WELLS_BAD, because a
	// typo that silently does nothing is worse than no feature at all - the
	// operator would believe a well had been overridden when it had not.
	COI_WELLS_BAD = 0;
	out = newArray(0);
	if(String.trim(text) == "") return out;
	parts = split(text, " ,;");
	for(i = 0; i < parts.length; i++){
		if(String.trim(parts[i]) == "") continue;
		at = coiWellIndex(parts[i], cols, rows);
		if(at >= 0) out = Array.concat(out, at);
		else        COI_WELLS_BAD = COI_WELLS_BAD + 1;
	}
	return out;
}

function coiLabelMargin(w, h){
	// How wide a labelled margin should be for an image of this size. Big
	// enough for a two-digit column number, small enough to stay a border.
	// 4% of the short side is never absurd at either end, so there is only a
	// floor - a thumbnail still needs room for a two-digit number. The old
	// 80 px cap made the labels shrink, relatively, on anything above about
	// 2000 px, which mattered the moment plates stopped being resized.
	m = round(minOf(w, h) * 0.04);
	if(m < 24) m = 24;
	return m;
}

function coiAddLabelMargin(){
	// A black margin round the plate: wide on the left and top for the row
	// letters and column numbers, a thin edge on the other two sides so it
	// reads as a border rather than an offset. Returns the left/top margin.
	//
	// Done in two passes because ImageJ's Canvas Size anchors the old image at
	// ONE position - Bottom-Right grows the left and top, Top-Left then grows
	// the right and bottom.
	w = getWidth();
	h = getHeight();
	m = coiLabelMargin(w, h);
	edge = round(m / 3);
	setBackgroundColor(0, 0, 0);
	run("Canvas Size...", "width=" + (w + m) + " height=" + (h + m) +
	    " position=Bottom-Right");
	run("Canvas Size...", "width=" + (w + m + edge) + " height=" + (h + m + edge) +
	    " position=Top-Left");
	return m;
}

function coiDrawWellLabels(rows, cols, ox, oy, w, h){
	// Column numbers across the top margin, row letters down the left one, in
	// the overlay rather than the pixels - drawn into the image they would be
	// thresholded and counted as particles.
	if(cols < 1) cols = 1;
	if(rows < 1) rows = 1;
	cw = w / cols;
	ch = h / rows;
	// Sized from the margin it sits in, but ALSO capped by the cell, so a
	// label can never be wider than the well it names. Without that cap this
	// trusted ox/oy to be the margin; called before the margin existed, with
	// the grid box offset in a full-size photograph, it produced 400 pt
	// numerals across the plate.
	pt = round(minOf(ox, oy) * 0.62);
	cap = round(minOf(cw, ch) * 0.8);
	if(pt > cap) pt = cap;
	if(pt < 12) pt = 12;
	setColor("white");
	setFont("SansSerif", pt, "bold");
	for(i = 0; i < cols; i++){
		s = "" + (i + 1);
		// Roughly centred: IJ1 has no text-width call for the overlay, and a
		// digit is about 0.55 of the point size.
		wide = lengthOf(s) * pt * 0.55;
		Overlay.drawString(s, ox + cw * i + cw / 2 - wide / 2, oy - round(pt * 0.25));
	}
	for(j = 0; j < rows; j++){
		letters = "ABCDEFGHIJKLMNOP";
		Overlay.drawString(substring(letters, j, j + 1),
		                   ox - pt * 0.95, oy + ch * j + ch / 2 + pt * 0.35);
	}
	Overlay.show();
}

function coiWellLabel(row, col){
	// 0-based row/col -> A1, B7, ...
	letters = "ABCDEFGHIJKLMNOP";
	return substring(letters, row, row + 1) + (col + 1);
}


// ------------------------------------------------------------- the panel --
// One control panel that steps through the job, rather than a different dialog
// at each stage.
//
// IJ1 cannot MUTATE a dialog once it is shown - there is no API for it - so
// "one panel that updates" is built by re-creating it at a FIXED screen
// position with a FIXED height. The operator sees one panel whose contents
// change; mechanically it is a sequence of dialogs that land on top of one
// another.
//
// Dialog.createNonBlocking leaves the image windows usable while the panel is
// up, so the rectangle, the threshold and the ROI manager can all be worked on
// with the instructions still on screen. And a dialog's OK answers to ENTER
// natively - the thing isKeyDown() could never do, which is why the older
// steps had to use SPACE.

// ------------------------------------------------------------ screen layout --
// The plate on the left, everything you operate on the right. Without this the
// Threshold window and the panel land wherever ImageJ last left them, which is
// usually on top of the plate you are trying to look at.

var COI_PANEL_X = -1;
var COI_PANEL_Y = -1;

function coiRightX(){
	// Left edge of the right-hand column.
	return round(screenWidth * 0.72);
}

function coiFitBox(iw, ih, screenW, screenH, fraction){
	// The window size for an image of iw x ih: `fraction` of the screen width,
	// aspect kept, clamped so it still fits the screen height. Returns
	// (width, height), or (0, 0) when there is nothing sensible to compute.
	//
	// Split out of coiPlaceImage so the arithmetic can be TESTED. The GUI half
	// cannot be - there is no window to move headless - and keeping them
	// together meant neither was.
	if(iw <= 0) return newArray(0, 0);
	if(ih <= 0) return newArray(0, 0);
	// Headless reports a screen of 0, and a 1980s display is not worth
	// supporting: either way, better to leave the window alone than to resize
	// it to something negative.
	if(screenW < 200) return newArray(0, 0);
	if(screenH < 200) return newArray(0, 0);

	w = round(screenW * fraction);
	h = round(w * ih / iw);
	maxH = screenH - 120;               // menu bar, title bar, dock
	if(h > maxH){
		h = maxH;
		w = round(h * iw / ih);
	}
	if(w < 1) return newArray(0, 0);
	if(h < 1) return newArray(0, 0);
	return newArray(w, h);
}

function coiPlaceImage(fraction){
	// The active image, top left, at this fraction of the screen width.
	getDimensions(iw, ih, ich, isl, ifr);
	box = coiFitBox(iw, ih, screenWidth, screenHeight, fraction);
	if(box[0] < 1) return 0;            // nothing sensible to do
	// Hard left, centred top to bottom: a wide plate then sits level with the
	// panel instead of hugging the menu bar.
	top = round((screenHeight - box[1]) / 2);
	if(top < 0) top = 0;
	setLocation(0, top, box[0], box[1]);
	run("Scale to Fit");
	return box[0];
}

function coiDockRight(prefKey, yFraction){
	// ImageJ reads a tool window's position from its preference when the
	// window is CREATED, not continuously - so this has to run BEFORE the
	// window opens, and the caller closes any existing one first. The format
	// is a single "x,y" string under <key>.loc, as written by
	// ij.Prefs.saveLocation; confirmed against a real IJ_Prefs.txt rather
	// than assumed.
	y = round(screenHeight * yFraction);
	call("ij.Prefs.set", prefKey + ".loc", "" + coiRightX() + "," + y);
}

function coiCloseWindow(title){
	// Works for tool windows as well as images.
	if(isOpen(title)){
		selectWindow(title);
		run("Close");
	}
}

function coiPanelLines(){
	// Every panel is padded to this many instruction lines, so the box does
	// not resize from step to step.
	return 8;
}

function coiPanelPad(text){
	lines = coiPanelLines();
	n = 1;
	for(i = 0; i < lengthOf(text); i++){
		if(substring(text, i, i + 1) == "\n") n++;
	}
	out = text;
	while(n < lines){ out = out + "\n "; n++; }
	return out;
}

function coiLogoTail(){
	// Built with fromCharCode rather than a literal: a degree sign typed into
	// the source is a non-ASCII byte that has to survive every editor and
	// encoding between here and someone else's Fiji.
	deg = fromCharCode(176);
	return "><(((" + deg + ">        <" + deg + ")))><";
}

function coiPanelLegend(magentaMeaning, hasRefused){
	// What the colours on the receipt mean, each line written in its own
	// colour. One Dialog.addMessage per line, because a message carries a
	// single colour. Messages are not fields, so a conditional one does not
	// disturb the retrieval order.
	//
	// Parameterised rather than fixed, because the same magenta means
	// different things in the two tools - "outside every well" has no meaning
	// on a round plate, and only Gridiron refuses a well as N/A. A legend
	// listing a colour the tool never draws is worse than a shorter one.
	//
	// The hues are DARKENED versions of the overlay colours - pure yellow and
	// pure cyan are unreadable as text on a light dialog. They are the same
	// hues in the same order, which is what a legend has to get right.
	Dialog.addMessage("What the colours mean:", 12, "#5F5E5A");
	Dialog.addMessage("+        one colony",            12, "#8A6400");
	Dialog.addMessage("(+n)     a clump counted as n",  12, "#A32D2D");
	Dialog.addMessage("-        too small or too thin", 12, "#0F6E56");
	Dialog.addMessage("~        " + magentaMeaning,     12, "#993556");
	if(hasRefused){
		Dialog.addMessage("N/A      not countable",     12, "#9A5B00");
	}
	Dialog.addMessage("+        added by hand",         12, "#3B6D11");
}

function coiPanelOpen(tool, stepNo, stepCount, stepName, instructions){
	// Opens the panel and leaves it open for the caller to add its own fields
	// before calling Dialog.show().
	if(COI_PANEL_X < 0){
		COI_PANEL_X = coiRightX();
		COI_PANEL_Y = round(screenHeight * 0.04);
	}
	Dialog.createNonBlocking(tool);
	Dialog.setLocation(COI_PANEL_X, COI_PANEL_Y);
	Dialog.addMessage("COUNT ON-IT", 20, "#0F6E56");
	Dialog.addMessage(coiLogoTail(), 12, "#5DCAA5");
	Dialog.addMessage(tool + "   -   step " + stepNo + " of " + stepCount, 13, "#5F5E5A");
	Dialog.addMessage(stepName, 14, "#0C447C");
	Dialog.addMessage(coiPanelPad(instructions), 12);
}


// ------------------------------------------------------------- the board --
// A non-blocking instructions box, for the one step that cannot use a dialog.
//
// A dialog pauses the macro at Dialog.show(), so nothing can redraw while it
// is open - which is why the grid preview could only refresh on OK. A named
// text window does not pause anything: the macro keeps polling, the grid
// follows the box, and the instructions stay on screen beside it.
//
// The cost is that there is no OK button, so the step commits on SPACE rather
// than Enter, and the window is plainer than a dialog.

// It is the LOG window. A window made with run("Text Window...") lands wherever
// ImageJ feels like - usually dead centre, over the plate - and there is no
// macro call that moves a non-image window. ImageJ only restores a position
// for windows it keeps a preference key for, and "log.loc" is one of the
// three that exist (the others being the Threshold window and the ROI
// Manager, both already docked the same way).
//
// So the board is the Log, placed before it opens. Nothing else in the suite
// prints, so it is free to use - but it IS cleared on every update, so
// anything else in there goes.

var COI_BOARD = "Log";

function coiBoardShow(tool, stepNo, stepCount, stepName, label, instructions){
	// No positioning here. The caller docks it once at the start of a batch,
	// so that dragging the board somewhere else makes it STAY there - ImageJ
	// saves a window's position when it closes, and setting the preference on
	// every update would overwrite that every time.
	print("\\Clear");
	print("COUNT ON-IT     " + coiLogoTail() + "   " + tool + "   ");
	print("");
	print("step " + stepNo + " of " + stepCount + "   " + stepName + "   ");
	print("");
	print(label);
	print(" ");
	print(instructions);
	return 1;
}

function coiBoardClose(){
	coiCloseWindow(COI_BOARD);
}


// ---------------------------------------------- waiting for a key to lift --
// The board's step commits on SPACE, and without this the same press is still
// down when the next step starts and commits that one too.

function coiAwaitKeyRelease(key){
	while(isKeyDown(key)) wait(20);
}


// Every other step uses a dialog. Every step is a panel, and a dialog's
// OK answers to Enter natively - which is what the polled loops could never
// do, since IJ1's isKeyDown() accepts only alt/shift/space/control and raises
// "Invalid key" for anything else. coiAwaitKeyRelease went with them.

function coiSmoothScale(minColonyArea, refArea, floorArea){
	// How much binary smoothing a plate can take, as a multiplier on the
	// reference settings. 0 at floorArea, 1 at refArea.
	//
	// Both the blur and the Open act on the BINARY mask, so they are pure
	// morphology - they add and remove a fixed number of PIXELS at the edge
	// of every object. A fixed amount is therefore drastic for a small colony
	// and trivial for a large one: a blur of sigma 2 followed by
	// re-thresholding erases a 4 px object outright while barely rounding a
	// 20 px one. That is why colonies the operator could plainly see were
	// never reaching the Results table.
	//
	// Scaled on RADIUS, not area, because blur and erosion are lengths. The
	// colony radius for an area A is sqrt(A/PI).
	if(refArea <= floorArea) return 1;
	if(minColonyArea < 0) return 0;
	r  = sqrt(minColonyArea / PI);
	r0 = sqrt(floorArea / PI);
	r1 = sqrt(refArea / PI);
	f = (r - r0) / (r1 - r0);
	if(f < 0) f = 0;
	// Allowed above 1 for genuinely large colonies, where more smoothing is
	// harmless and helps the watershed, but capped so one absurd setting
	// cannot erode a plate away. The ceiling is 6 rather than 2 because images
	// are no longer normalised to 3000 px: on a full-resolution plate a colony
	// can be several times a 300 px one and still want smoothing in proportion.
	if(f > 6) f = 6;
	return f;
}

function coiOpenAway(iterations){
	// Morphological opening on the current binary image: erode n times, then
	// dilate n times. Anything narrower than about 2n pixels disappears
	// completely however long it is; anything wider survives at close to its
	// original area. That is what separates a colony from a reflection off the
	// plate rim, which is just as bright and so cannot be thresholded away.
	//
	// It also cuts the thin necks between touching colonies, which helps the
	// watershed. The cost is that colony areas shrink slightly, and areas feed
	// the clump estimate - so raise this only as far as it takes to clear the
	// reflections, and keep it the same across a batch you intend to compare.
	if(iterations <= 0) return;
	run("Options...", "iterations=" + iterations + " count=1");
	run("Open");
}


// ---------------------------------------------------------- colony counting --
// The scientific core, ported from v2's colonycounter() with its arithmetic
// unchanged. The one real change is that it takes ARRAYS instead of reading the
// Results table, which makes it a pure function and therefore testable - v2's
// version could only be exercised by running the whole tool on a real plate.
//
// The idea: particles round enough to be single colonies set the scale. A
// particle much larger than that is a clump, and its area is divided by a
// typical colony area to estimate how many colonies it holds.

function coiLocalColonyAreas(areas, circs, xs, ys, minMeanCirc, minColonyArea,
                            cols, rows, minPerCell, ox, oy, w, h){
	// A typical colony area FOR EACH PARTICLE, taken from the round colonies in
	// its own part of the plate rather than from the whole plate at once.
	//
	// Colony size is not uniform: colonies with room grow large, crowded ones
	// stay small, so a dense plate has a size gradient across it. One mean for
	// the whole plate is then wrong in both directions - clumps in the crowded
	// middle are divided by an inflated mean and read low, clumps out at the
	// sparse edge are divided by a deflated mean and read high.
	//
	// The plate is divided into a coarse grid and each cell gets the mean area
	// of the round colonies in it. A cell with too few to be trustworthy falls
	// back to the whole-plate mean, so a sparse corner cannot invent a scale
	// from one particle.
	cellOf = newArray(areas.length);
	for(i = 0; i < areas.length; i++)
		cellOf[i] = coiCellIndex(xs[i], ys[i], cols, rows, ox, oy, w, h);
	// Assigned first rather than returned directly: IJ1 does not reliably carry
	// an ARRAY back through `return userfn(...)` - the caller gets something
	// that fails on indexing with "Array expected".
	out = coiLocalAreasByCell(areas, circs, cellOf, cols * rows, minMeanCirc,
	                          minColonyArea, minPerCell);
	return out;
}

function coiLocalAreasByCell(areas, circs, cellOf, nCells, minMeanCirc,
                             minColonyArea, minPerCell){
	// The same thing from a ready-made assignment, so Gridiron can use the
	// wells themselves - gap and border excluded - rather than a clamped grid.
	// A particle with no well still contributes to the plate mean and still
	// receives it, since dropping it would change the scale for everything.
	n = areas.length;
	out = newArray(n);
	if(n == 0) return out;
	if(nCells < 1) nCells = 1;

	// Medians, not means, for the same reason the plate scale is a median: a
	// couple of merged pairs in a well must not redefine what a colony is there.
	counts = newArray(nCells);
	for(i = 0; i < n; i++){
		if(circs[i] <= minMeanCirc)   continue;      // not a single colony
		if(areas[i] < minColonyArea)  continue;      // debris, not a colony
		c = cellOf[i];
		if(c < 0) continue;
		counts[c] += 1;
	}

	plate = newArray(n);
	pn = 0;
	for(i = 0; i < n; i++){
		if(circs[i] <= minMeanCirc)   continue;
		if(areas[i] < minColonyArea)  continue;
		plate[pn] = areas[i];
		pn++;
	}
	plateScale = 0;
	if(pn > 0) plateScale = coiMedian(Array.trim(plate, pn));

	// One pass per cell that has enough colonies to be trusted. Cells are few
	// (96 at most) and particles are few, so the cost does not matter.
	cellScale = newArray(nCells);
	for(c = 0; c < nCells; c++){
		cellScale[c] = plateScale;
		if(counts[c] < minPerCell) continue;
		mine = newArray(counts[c]);
		m = 0;
		for(i = 0; i < n; i++){
			if(circs[i] <= minMeanCirc)   continue;
			if(areas[i] < minColonyArea)  continue;
			if(cellOf[i] != c) continue;
			mine[m] = areas[i];
			m++;
		}
		if(m > 0) cellScale[c] = coiMedian(Array.trim(mine, m));
	}

	for(i = 0; i < n; i++){
		c = cellOf[i];
		// Nested, not `c >= 0 && ...`: IJ1 does NOT short-circuit &&, so it
		// evaluates cellScale[-1] and dies with "Index (-1) out of range".
		out[i] = plateScale;
		if(c >= 0) out[i] = cellScale[c];
	}
	return out;
}

function coiCellIndex(x, y, cols, rows, ox, oy, w, h){
	// Which grid cell a point falls in, numbered left to right then top to
	// bottom, and clamped to the grid so a particle just outside the frame
	// still lands in the nearest cell rather than off the end of an array.
	//
	// Separate rows and cols because Gridiron's cells ARE the wells of the
	// plate - 8 x 12 and not square - while Circus only wants a coarse square
	// grid to take a local colony size from. One function serves both.
	if(w <= 0 || h <= 0) return 0;
	if(cols < 1) cols = 1;
	if(rows < 1) rows = 1;
	cx = floor((x - ox) / w * cols);
	cy = floor((y - oy) / h * rows);
	if(cx < 0) cx = 0;  if(cx >= cols) cx = cols - 1;
	if(cy < 0) cy = 0;  if(cy >= rows) cy = rows - 1;
	return cy * cols + cx;
}


// ------------------------------------------------------- per-cell summaries --
// Gridiron reports a number per well, not per plate. The colony counting itself
// is unchanged - coiCountColonies() still runs over the whole plate at once, so
// the scale and the clump arithmetic are identical to Circus's - and these only
// gather the per-particle results into their wells afterwards.
//
// Particles are placed by their centroid into the PLAIN grid division, ignoring
// the gap and border insets the grid is drawn with. A colony sitting in the gap
// between two wells therefore counts for the nearer one rather than vanishing.

function coiCellSums(values, cellOf, nCells){
	// Sum per well. Particles with no well (-1 from coiAssignCells) are left
	// out of every total rather than credited to the nearest one.
	out = newArray(maxOf(1, nCells));
	for(k = 0; k < values.length; k++){
		if(cellOf[k] < 0) continue;
		out[cellOf[k]] = out[cellOf[k]] + values[k];
	}
	return out;
}

function coiCellMaxima(values, cellOf, nCells){
	out = newArray(maxOf(1, nCells));
	for(k = 0; k < values.length; k++){
		if(cellOf[k] < 0) continue;
		if(values[k] > out[cellOf[k]]) out[cellOf[k]] = values[k];
	}
	return out;
}

function coiFlagAbove(values, limit){
	// 1 where a value is over the limit. A limit of 0 or less is no limit.
	out = newArray(values.length);
	if(limit <= 0) return out;
	for(i = 0; i < values.length; i++) if(values[i] > limit) out[i] = 1;
	return out;
}

function coiIndicator(values, threshold){
	// 1 where the value is strictly above the threshold, 0 elsewhere. Fed to
	// coiCellSums to count, per well, how many particles were round enough to
	// set the colony scale - the figure that says how much the well's estimate
	// rests on.
	out = newArray(values.length);
	for(i = 0; i < values.length; i++) if(values[i] > threshold) out[i] = 1;
	return out;
}

function coiRoiCellIndices(cols, rows, gap, border, ox, oy, w, h){
	// Which well each ROI in the manager sits in, by the SAME gap/border rule
	// the automatic pass uses - so a colony added by hand between two wells is
	// credited to neither of them.
	//
	// GUI-bound: the ROI manager is a window and throws HeadlessException, so
	// the test suite cannot reach this. Everything it feeds is pure and tested.
	n  = roiManager("count");
	cx = newArray(n);
	cy = newArray(n);
	for(i = 0; i < n; i++){
		roiManager("Select", i);
		getSelectionBounds(rx, ry, rw, rh);
		cx[i] = rx + rw / 2;
		cy[i] = ry + rh / 2;
	}
	run("Select None");
	// Assigned, then returned: IJ1 does not reliably carry an array back
	// through `return userfn(...)`.
	out = coiAssignCells(cx, cy, cols, rows, gap, border, ox, oy, w, h);
	return out;
}

function coiRoiLabelCounts(){
	// What each ROI in the manager is worth, read from the label coiMarkColonies
	// wrote. This is how a plate is re-totalled after the operator has deleted
	// and added outlines.
	n = roiManager("count");
	out = newArray(n);
	for(i = 0; i < n; i++){
		roiManager("Select", i);
		out[i] = coiCountFromLabel(selectionName);
	}
	run("Select None");
	return out;
}

var COI_SCALE_N    = 0;   // how many particles set the scale, last call
var COI_SCALE_MIN  = 0;   // smallest of them
var COI_SCALE_MEAN = 0;   // their mean area
var COI_SCALE_MAX  = 0;   // largest of them

// How a particle becomes a number of colonies.
//
// REWRITTEN after six test plates. v2's arithmetic - which this carried
// faithfully until now - inferred everything from the particles it was given
// and had no idea of what a colony actually is, so it failed in both
// directions at once:
//
//   * The scale came from the MEAN area of the round particles. Junk off the
//     plate rim is round, so on a sparse plate the junk WAS the scale, and
//     single colonies several times its size came back as 3, 4, 5 and 9.
//   * Anything not round was divided by that scale however small it was, so a
//     slightly oval colony - one colony, plainly - was never allowed to be 1.
//
// Both are fixed by two changes:
//
//   * The scale is the MEDIAN of the round particles at or above the minimum
//     colony size, so a minority of specks cannot move it.
//   * A particle smaller than splitAbove x the scale is ONE colony, round or
//     not. Division is reserved for blobs that are plainly several colonies.
//
// Particles below minColonyArea are not colonies at all and count 0. That is
// the operator's statement of what a colony is, not something inferred.

function coiCountColonies(areas, circs, aspects, minMeanCirc, maxAspect,
                          minColonyArea, splitAbove, roundSplit, localScales){
	out = newArray(areas.length);          // zeros
	COI_SCALE_N = 0; COI_SCALE_MIN = 0; COI_SCALE_MEAN = 0; COI_SCALE_MAX = 0;
	if(areas.length == 0) return out;

	// What one colony looks like: round, and big enough to be one.
	cand = newArray(areas.length);
	n = 0;
	for(i = 0; i < areas.length; i++){
		if(circs[i] < minMeanCirc)     continue;
		if(areas[i] < minColonyArea)   continue;
		cand[n] = areas[i];
		n++;
	}

	if(n > 0){
		cand = Array.trim(cand, n);
		Array.getStatistics(cand, aMin, aMax, aMean, aSD);
		scale = coiMedian(cand);
		COI_SCALE_N = n; COI_SCALE_MIN = aMin; COI_SCALE_MAX = aMax;
		COI_SCALE_MEAN = scale;            // the median, which is what is used
		if(scale <= 0) scale = 1;
	} else {
		// Nothing round enough to measure one colony by. There is then no
		// honest basis for dividing anything, so every particle big enough to
		// be a colony counts as exactly one. v2 returned all zeros here and
		// an earlier draft of this divided by the minimum size, which turned
		// one colony into two.
		scale = 0;
	}
	if(splitAbove < 1) splitAbove = 1;
	if(roundSplit < splitAbove) roundSplit = splitAbove;

	for(i = 0; i < areas.length; i++){
		if(areas[i] < minColonyArea){ out[i] = 0; continue; }   // not a colony
		if(aspects[i] > maxAspect){   out[i] = 0; continue; }   // too elongated

		s = scale;
		if(i < localScales.length){
			if(localScales[i] > 0) s = localScales[i];          // this well's own
		}
		if(s <= 0){ out[i] = 1; continue; }                     // no scale: one

		// SHAPE decides first, then size.
		//
		// A ROUND particle is one colony until it is very much larger than
		// one, because colonies vary in size and two that have merged are
		// rarely round. Area goes as the SQUARE of diameter, so a colony only
		// a quarter wider than the median is already 1.6x its area - which,
		// under a flat 1.5x rule with rounding, was reported as TWO. That is
		// what put red (+2) on plainly single colonies while merged pairs the
		// watershed had split read correctly as 1 + 1.
		//
		// A particle that is NOT round is judged on size alone, since that is
		// what a clump looks like.
		bar = splitAbove;
		if(circs[i] >= minMeanCirc) bar = roundSplit;
		if(bar < 1) bar = 1;

		if(areas[i] < bar * s){
			out[i] = 1;
		} else {
			out[i] = round(areas[i] / s);
			if(out[i] < 1) out[i] = 1;
		}
	}
	return out;
}


// ------------------------------------------- growth that cannot be counted --
// What separates a well that can be counted from one that cannot is the SHAPE
// of the growth in it, not how much of it there is and not how many pieces the
// watershed made.
//
// Six test plates settled this. Coverage cannot do it: a dozen separate
// colonies and three merged lawns cover the same ground. Piece count cannot
// either, in either direction: large well-separated colonies are few pieces
// and perfectly countable, while a confluent lawn is cut by the watershed into
// dozens of pieces and looks busy. But the PIECES differ - colonies that merely
// touch cut into round pieces, a lawn cuts into irregular ones - and a lawn's
// pieces are each much larger than one colony. So:
//
//   a merged mass = not round, AND much bigger than one colony
//   a well is refused when most of its growth area is in merged masses

function coiFlagMergedMass(areas, circs, minMeanCirc, scale, bigMultiple){
	out = newArray(areas.length);
	if(scale <= 0) return out;
	for(i = 0; i < areas.length; i++){
		if(circs[i] >= minMeanCirc)            continue;   // round: a colony
		if(areas[i] > bigMultiple * scale) out[i] = 1;
	}
	return out;
}

function coiCellAreas(cols, rows, gap, border, ox, oy, w, h){
	// The area of each well's DRAWN rectangle. Edge and corner wells take the
	// border inset on one or two sides, so they are smaller than the middle
	// ones and a single figure would be wrong for them.
	out = newArray(maxOf(1, cols * rows));
	for(j = 0; j < rows; j++){
		for(i = 0; i < cols; i++){
			r = coiCellRect(i, j, cols, rows, gap, border, ox, oy, w, h);
			out[j * cols + i] = r[2] * r[3];
		}
	}
	return out;
}

function coiFootprints(areas, solidities){
	// How much GROUND each piece covers, hole included - its convex area.
	//
	// An overgrown spot often thresholds as a RING: the rim takes the stain
	// and the flat centre does not. Its area is then only the annulus, small
	// enough to pass a share-of-the-well test, while the thing itself covers
	// the whole well. Solidity is area over convex-hull area, so area divided
	// by solidity gives the hull back - the disc the ring encloses.
	//
	// Solidity is one of ImageJ's shape descriptors and comes free with the
	// measurements already requested. If the column is missing it reads NaN,
	// and NaN must be caught EXPLICITLY: every comparison against it is false,
	// so it falls straight THROUGH the guards below and into the division,
	// making every footprint NaN. That then compares false against the
	// threshold and silently switches the whole rule off - which is how a
	// missing column would have become "no well is ever refused", with nothing
	// to show for it. Found by a test, not by a plate.
	out = newArray(areas.length);
	for(i = 0; i < areas.length; i++){
		out[i] = areas[i];
		if(i >= solidities.length) continue;
		s = solidities[i];
		if(isNaN(s)) continue;
		if(s <= 0) continue;
		if(s > 1) continue;
		// Floored: a hairline ring would otherwise divide by almost nothing
		// and claim a footprint many times the plate.
		if(s < 0.1) s = 0.1;
		out[i] = areas[i] / s;
	}
	return out;
}

function coiFlagOversizedWells(areas, cellOf, nCells, wellAreas, maxShare){
	// 1 where ONE piece of growth covers too much of its well.
	//
	// A spot that has grown out to fill its well is not a colony count of 1 -
	// it is a well whose colonies merged into one body before anyone could
	// count them, and reporting 1 is worse than reporting nothing. This is
	// independent of shape: such growth is often perfectly round, so the
	// merged-mass rule does not see it.
	//
	// `areas` here should be FOOTPRINTS from coiFootprints, not raw areas, so
	// that a spot which thresholded as a ring is judged on the ground it
	// covers rather than on the width of its rim.
	out = newArray(maxOf(1, nCells));
	if(maxShare <= 0) return out;
	for(i = 0; i < areas.length; i++){
		c = cellOf[i];
		if(c < 0) continue;
		if(c >= wellAreas.length) continue;
		if(wellAreas[c] <= 0) continue;
		if(areas[i] > maxShare * wellAreas[c]) out[c] = 1;
	}
	return out;
}

function coiFlagUnresolvedWells(areas, merged, cellOf, nCells, maxMergedFraction){
	// 1 where most of a well's growth is in merged masses, so the well's number
	// would be a division rather than a count.
	if(nCells < 1) nCells = 1;
	total  = newArray(nCells);
	lumped = newArray(nCells);
	for(i = 0; i < areas.length; i++){
		c = cellOf[i];
		if(c < 0) continue;
		total[c] += areas[i];
		if(merged[i] == 1) lumped[c] += areas[i];
	}
	out = newArray(nCells);
	if(maxMergedFraction <= 0) return out;             // rule switched off
	for(c = 0; c < nCells; c++){
		if(total[c] <= 0) continue;
		if(lumped[c] / total[c] > maxMergedFraction) out[c] = 1;
	}
	return out;
}


// ------------------------------------------------- reflections off the rim --
// A reflection off the plate wall and a colony sitting on the rim are the same
// brightness and can be the same size, so neither thresholding nor a size
// filter separates them. What separates them is ORIENTATION: a reflection is a
// streak running ALONG the rim, while a colony is compact and points nowhere in
// particular. So a particle is treated as a reflection when all three hold:
//
//   it lies in the outer band of the plate,
//   it is elongated,
//   and its long axis follows the local tangent.
//
// A round colony on the rim fails the second test and is kept, which is the
// whole point - the rim is where the interesting colonies often are.

function coiAngleGap(a, b){
	// Smallest angle between two undirected lines, 0-90 degrees.
	d = abs(a - b) % 180;
	if(d > 90) d = 180 - d;
	return d;
}

function coiTangentAngle(x, y, cx, cy){
	// Direction of the rim at a point, in ImageJ's ellipse-angle convention
	// (degrees anticlockwise from the x-axis, y measured upwards).
	radial = atan2(-(y - cy), x - cx) * 180 / PI;
	t = radial + 90;
	while(t < 0)    t += 180;
	while(t >= 180) t -= 180;
	return t;
}

function coiFlagRimStreaks(xs, ys, aspects, angles, cx, cy, plateR,
                           bandFrac, minElongation, angleTol){
	// 1 where the particle looks like a reflection, 0 where it does not.
	flags = newArray(xs.length);
	for(i = 0; i < xs.length; i++){
		dx = xs[i] - cx;
		dy = ys[i] - cy;
		r  = sqrt(dx * dx + dy * dy);

		if(plateR <= 0)                   continue;   // nothing to measure against
		if(r < bandFrac * plateR)         continue;   // not near the rim
		if(aspects[i] < minElongation)    continue;   // compact: a colony

		gap = coiAngleGap(angles[i], coiTangentAngle(xs[i], ys[i], cx, cy));
		if(gap <= angleTol) flags[i] = 1;
	}
	return flags;
}

// ------------------------------------------------------------- the receipt --

function coiCountLabel(count){
	// What an outline is worth, written the way coiCountFromLabel reads it
	// back. The LABEL is the record of the count, so it must never be
	// replaced by a status symbol for a particle that still counts - doing
	// exactly that is what made "force to count" return 0: the outlines in a
	// refused well were relabelled "#", the step 4 rebuild read every one as
	// nothing, and there was no count left to restore.
	if(count == 0) return "-";
	if(count == 1) return "+";
	return "(+" + count + ")";
}

function coiMarkColonies(counts, streaks){
	// Colour the ROIs by what the counter made of each, and label them with
	// what they are WORTH. Status that does not change the count - orange for
	// "in a well I refused" - is carried by colour alone, so the number
	// survives and the operator can overrule the refusal.
	//
	//   cyan    '-'     rejected as too small or too elongated
	//   yellow  '+'     one colony
	//   red     '(+n)'  a clump counted as n
	//   magenta '~'     no well, or a rim reflection: worth nothing either way
	//   orange  as-is   in a well refused as uncountable
	roiManager("UseNames", "true");
	lw = round(2 * coiPxScale(getWidth()));
	if(lw < 1) lw = 1;
	roiManager("Set Line Width", lw);
	for(i = 0; i < roiManager("count"); i++){
		roiManager("Select", i);
		roiManager("Rename", "");
		roiManager("Set Color", "white");
	}
	for(i = 0; i < roiManager("count"); i++){
		if(i >= counts.length) return;     // guard: v2 indexed blind
		roiManager("Select", i);

		// Nested, not `i < streaks.length && streaks[i] == 1`: IJ1 does NOT
		// short-circuit, so the index was evaluated even when the guard was
		// false and the guard protected nothing. It has never fired - the two
		// arrays are the same length in both callers - but a guard that does
		// not guard is worse than none, because it reads as though it does.
		flag = 0;
		if(i < streaks.length) flag = streaks[i];

		if(flag == 1){
			roiManager("Rename", "~");            // rim reflection, or no well
			roiManager("Set Color", "magenta");
			continue;
		}

		roiManager("Rename", coiCountLabel(counts[i]));
		if(flag == 2){
			roiManager("Set Color", "orange");    // in a refused well
		} else if(counts[i] == 0){
			roiManager("Set Color", "cyan");
		} else if(counts[i] == 1){
			roiManager("Set Color", "yellow");
		} else {
			roiManager("Set Color", "red");
		}
	}
}

function coiRecolourWells(roiCell, refusedByCell, zeroedByCell){
	// After the operator has overruled a well, repaint its outlines so the
	// receipt agrees with the verdict. Labels are left alone - they are the
	// count, and the count did not change.
	//
	// `zeroedByCell` marks wells the operator declared empty. Their particles
	// are painted as rejected: a well printed as 0 with yellow + outlines in
	// it is a receipt that contradicts itself, and the receipt is the record.
	for(i = 0; i < roiManager("count"); i++){
		if(i >= roiCell.length) return;
		c = roiCell[i];
		if(c < 0) continue;
		if(c >= refusedByCell.length) continue;
		roiManager("Select", i);
		nm = selectionName;
		zero = 0;
		if(c < zeroedByCell.length) zero = zeroedByCell[c];
		if(zero == 1){
			roiManager("Set Color", "cyan");
		} else if(refusedByCell[c] == 1){
			roiManager("Set Color", "orange");
		} else if(nm == "-"){
			roiManager("Set Color", "cyan");
		} else if(nm == "+"){
			// Green is one added by hand, and stays green: the receipt has to
			// show which colonies a person put there.
			hue = Roi.getStrokeColor;
			if(hue != "green") roiManager("Set Color", "yellow");
		} else if(startsWith(nm, "(+")){
			roiManager("Set Color", "red");
		}
	}
	run("Select None");
}

function coiCountFromLabel(name){
	// The ROI labels coiMarkColonies writes are the record of what the counter
	// decided, so after the operator has deleted or added outlines by hand the
	// total can be rebuilt from them. "+" is one colony, "(+n)" is a clump of
	// n, and anything else - "-" rejected, "~" a rim reflection - is none.
	if(name == "+") return 1;
	if(startsWith(name, "(+") && endsWith(name, ")")){
		v = parseInt(substring(name, 2, lengthOf(name) - 1));
		if(isNaN(v)) return 0;
		return v;
	}
	return 0;
}

function coiSumRoiLabels(){
	// Rebuild the plate total from whatever is in the ROI manager now.
	total = 0;
	for(i = 0; i < roiManager("count"); i++){
		roiManager("Select", i);
		nm = selectionName;
		// Written out rather than '+=': IJ1 rejects a bare user-function call as
		// the right-hand side of a compound assignment ("'=' expected").
		total = total + coiCountFromLabel(nm);
	}
	run("Select None");
	return total;
}

function coiStampNote(note){
	// The operator's note, bottom right of the band. Drawn after the band
	// because the note is typed at the LAST step, by which time the band is
	// already there - adding to it beats stamping the whole thing twice.
	//
	// Right-aligned with getStringWidth, which measures in the current font,
	// and truncated rather than allowed to run into the filename on the left.
	// A note that collided would be unreadable; one that ends in an ellipsis
	// at least says there is more, and the full text is in the results file.
	if(String.trim(note) == "") return 0;
	w = getWidth();
	h = getHeight();
	s = coiPxScale(w);
	setColor("white");
	setFont("SansSerif", round(40 * s), "plain");
	room = round(w * 0.42);                 // the left half belongs to the stamp
	shown = note;
	while(getStringWidth(shown) > room){
		if(lengthOf(shown) < 5) break;
		shown = substring(shown, 0, lengthOf(shown) - 5) + "...";
	}
	Overlay.drawString(shown, w - getStringWidth(shown) - round(20 * s),
	                   h - round(20 * s));
	Overlay.show();
	return 1;
}

function coiStampReceipt(label, headline, bandHeight){
	// Add a black band under the image and write the count and provenance into
	// it, so the saved JPEG says what it is without reference to a spreadsheet.
	setBackgroundColor(0, 0, 0);
	w = getWidth();
	s = coiPxScale(w);
	bandHeight = round(bandHeight * s);
	h = getHeight() + bandHeight;
	run("Canvas Size...", "width=" + w + " height=" + h + " position=Top-Center");

	setColor("white");
	setFont("SansSerif", round(60 * s), "bold");
	Overlay.drawString(headline, round(20 * s), h - bandHeight + round(80 * s));
	setFont("SansSerif", round(40 * s), "plain");
	Overlay.drawString(label + "     " + coiStamp() + "     COUNT ON-IT " + coiVersion(),
	                   round(20 * s), h - round(20 * s));
	// Top right of the band, above the note: who counted it, and when the
	// photograph was taken.
	setFont("SansSerif", round(34 * s), "plain");
	if(COI_USER != ""){
		by = "User: " + COI_USER;
		Overlay.drawString(by, w - getStringWidth(by) - round(20 * s),
		                   h - bandHeight + round(50 * s));
	}
	if(COI_TAKEN != ""){
		taken = "Photo taken: " + COI_TAKEN;
		Overlay.drawString(taken, w - getStringWidth(taken) - round(20 * s),
		                   h - bandHeight + round(95 * s));
	}
	Overlay.show();
	return h;
}
