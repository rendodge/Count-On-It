COUNT ON-IT @VERSION@
Colony counting for Fiji.  Ren Dodge, Ludington Lab.

   ><((( °>        <° )))><


WHAT IS IN THIS FOLDER
----------------------

   Count-On-It/              the two macros - this is the folder you install
   COUNT-ON-IT-Manual.pdf    how to use them, 13 pages
   README-FIRST.txt          this file


INSTALLING - ABOUT FIVE MINUTES
-------------------------------

1. Get Fiji, if you do not have it, from  https://fiji.sc
   Drag it to Applications (macOS), or unzip it anywhere (Windows, Linux).

   ImageJ 1.53 or newer is needed. Current Fiji ships 1.54p, so a fresh
   download is fine. The macros check the version when they start and say so
   plainly rather than failing part way through a plate.

2. Find Fiji's "plugins" folder:

      macOS     /Applications/Fiji.app/plugins/
      Windows   C:\Program Files\Fiji.app\plugins\
      Linux     ~/Fiji.app/plugins/

   On macOS, Fiji.app is a bundle, so you cannot just double-click into it:
   right-click it and choose "Show Package Contents" first.

3. Drag the whole "Count-On-It" folder from here into "plugins", so that you
   end up with:

      Fiji.app/plugins/Count-On-It/Circus_.ijm
      Fiji.app/plugins/Count-On-It/Gridiron_.ijm

   Keep the trailing underscores. ImageJ uses them to decide a file is a
   plugin, and turns them into spaces in the menu - which is why the entries
   read "Circus" and "Gridiron" and not "Circus_".

4. Start Fiji. If it is already running, choose:  Help > Refresh Menus

5. Check it worked:  Plugins > Count-On-It  should now list Circus and
   Gridiron. Click one and the setup screen opens. That is the whole
   installation - no configuration file, nothing else to copy, and each macro
   is a single self-contained file.


WHICH ONE
---------

   Circus     colonies on a round plate      -> one number per plate
   Gridiron   colonies in a rectangular grid -> one number PER WELL

Gridiron straightens and crops the photograph itself, as steps 1 and 2. There
is no separate cropping tool.


PICTURE FORMAT - READ THIS IF THE FOLDER LOOKS EMPTY
----------------------------------------------------

ImageJ cannot read HEIC, the format iPhones use by default, so a folder of
photos straight off a phone looks EMPTY to both tools. Accepted formats are:

   .jpg  .jpeg  .tif  .tiff  .png  .gif  .bmp

Convert first. On a Mac, select the photos in Finder, right-click, and choose
Quick Actions > Convert Image (JPEG or TIFF, at Actual Size). For a whole
folder at once, in Terminal:

   cd /path/to/your/photos
   for f in *.HEIC *.heic; do [ -e "$f" ] && sips -s format tiff "$f" --out "${f%.*}.tif"; done

Better still, stop the problem at the phone: Settings > Camera > Formats >
Most Compatible makes it shoot JPEG from then on.


FIRST RUN
---------

Read the "Quick start" box and "The one setting that matters" in the manual
before your first batch. The short version: the SMALLEST COLONY size drives
everything downstream, and it is an AREA, not a diameter. If colonies you can
plainly see are not being counted, that is the first thing to check.

Type your name in the Username box on the first screen. It is remembered, and
goes on every receipt and in the results.

You get one receipt JPEG per plate and one CSV per run. Gridiron's CSV holds
eight columns to begin with - image, capture_time, well, colonies, changes,
username, login, notes. The other thirty-six, which record every setting that
produced the number, are ticked
on the "results columns" screen, reached by ticking "Change the advanced
settings" on the first one. A column you did not record cannot be recovered
afterwards, so if the numbers are going into an analysis, tick generously.


UPDATING
--------

Copy the new Count-On-It folder over the top of the old one, then
Help > Refresh Menus. Settings are remembered only while Fiji stays open and
go back to the built-in defaults when it is relaunched, so an update never
leaves you with stale values.


UNINSTALLING
------------

Delete Fiji.app/plugins/Count-On-It, then Help > Refresh Menus. Nothing is
written anywhere else.


PROBLEMS
--------

The menu entry is missing
   Check the path and the trailing underscore - it must be
   plugins/Count-On-It/Circus_.ijm, not plugins/Circus.ijm - then
   Help > Refresh Menus.

The folder looks empty, or "no images found"
   The photos are probably HEIC. See "Picture format" above.

It says the ImageJ version is too old
   Update Fiji: Help > Update..., or download it again from fiji.sc.

Colonies you can see are not counted
   Smallest colony size. It is an area, not a diameter: a colony 25 px across
   is about 490 px of area, one 15 px across is about 175. See the manual.

Anything else
   The manual ends with a troubleshooting table keyed by symptom.


Questions, or a plate it gets wrong: send the photograph and the receipt JPEG
to Ren Dodge.
