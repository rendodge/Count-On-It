// COLONY COUNTER FOR BATCH IMAGES
// by Ren Dodge
// Batch function to count many round plates
// Customizable for different colors of fluorescence, mixed colonies and colony morphology. 

/*
 * Algorithm:
 * Open an image to count its colonies
 * Choose parameters for analysis (crop, channel, minimum colony size, threshold, watershed, puddling, circularity)
 * make selection for crop image
 * select threshold
 */


//A file in the directory is opened.
//Start the Macro
//Set Parameters then choose the save path
//Loop for remaining files in directory


// 1. Initialization; user opens one image from the source folder, then sets parameters for the whole batch. 

macro "COUNT ON-IT Circular" {
nextMove="Redo";

while(nextMove=="Redo") { //while loop is active during the first image, here parameters are set and it's possible to simply strt over if results are no good
setBatchMode(false);

//Chose what channels to use, other parameters
					  Dialog.create("COUNT ON-IT™ Circular 1.2");
				
					  Dialog.addMessage("<html><i>The high-throughput colony counting suite for Fiji</i>");
					  Dialog.addMessage("This application counts colonies on circular plates.\nFirst open a file, then set parameters for counting.\nAfter the first plate, choose to save the results, or \nbatch all files in the same folder");
					  Dialog.addMessage("");
					  //Dialog.addSlider("<html><b>Colony Threshold: </b>", 0.01, 1.0, 0.85);
					  Dialog.addNumber("Min Size:", 100);
					  Dialog.addString("Max Size:", "Infinity"); 
					  Dialog.addNumber("Min Circ:", 0.5);
					  Dialog.addNumber("Max Aspect:", 2.5);
					  Dialog.addChoice("Channel:", newArray("grays", "red", "green", "blue"));
					  Dialog.addChoice("Selection Type:", newArray("watershed", "puddle"));
					  Dialog.addNumber("Plate Diameter (mm)", 88);
					  //Dialog.addCheckbox("Crop", true);
					  // Dialog.addCheckbox("Min. Colony Size", false);
					  //Dialog.addCheckbox("Threshold", true);
					  //Dialog.addCheckbox("Batch Mode", false);

					  items=newArray("Batch entire folder", "Start from current image", "Process single image" ); //Batch Mode
 					  Dialog.addChoice("Source:", items);
					 
					  Dialog.addString("Suffix", "-COI-Receipt");
					 
					
					  Dialog.show();
						  
						  minMeanCircularity = 0.85;
						  mincolony = Dialog.getNumber();
						  maxcolony = Dialog.getString();
						  mincircle = Dialog.getNumber();
						  maxAspect = Dialog.getNumber();
						  channel = Dialog.getChoice();
						  selectionMethod = Dialog.getChoice();
						  plateSize = Dialog.getNumber();
						  startpoint= Dialog.getChoice();//whether to process whole folder, remaining images, or single image. 
						  suffix=Dialog.getString();
						  cropFlag = 1;
						  mincolonyFlag = 0;
						  thresholdFlag = 1;
						  batchFlag = 0;

//Get a list of files and the number of files in the current directory. Make sure they are all valid file types. 


if(nImages>0&&startpoint!="Batch entire folder"){   //is a file currently open?
fileopen=1;
setBatchMode("hide");
resize();
run("Maximize");
run("Scale to Fit");
setBatchMode("exit and display");

title=getTitle;
dir=getDirectory("image"); //get current directory
templist = getFileList(dir); //get files in the directory
fileList=validFileXList(templist); //make a new list of only valid files
		}	
else{fileopen=0;}	
// Choose a folder, or use the one with the current open image

if (startpoint=="Batch entire folder"){
		waitForUser("Choose a Source Directory");
		dir=getDirectory("Choose a Source Directory");
		
		//get a list of files to be processed
		templist = getFileList(dir); //get files in the directory
		fileList=validFileXList(templist); //make a new list of only valid files
		setBatchMode("hide");
		open(dir+fileList[0]);
		title=getTitle(); //get the current filename
		resize();
		run("Maximize");
		run("Scale to Fit");
		setBatchMode("exit and display");
		;} //choose a folder

if(nImages==0){   //if not just open a file                  
open();
setBatchMode("hide");
resize();
run("Maximize");
run("Scale to Fit");
setBatchMode("exit and display");

//get a list of files to be processed
title=getTitle(); //get the current filename
dir=getDirectory("image"); //get current directory
templist = getFileList(dir); //get files in the directory
fileList=validFileXList(templist); //make a new list of only valid files
}

			//if (startpoint=="Batch process a folder"){ }
			if (startpoint=="Start from current image"){//if starting from current image 
				I=ArrayIndex(fileList, title);
				fileList=Array.slice(fileList,I,fileList.length);//we have sliced off all files preceeeding current one from the list
				}
				
		numFiles=lengthOf(fileList);//number of files to process
		
		selectWindow(title); //make it look nice...
		run("Maximize");
		run("Scale to Fit");

//OR process the current image

selectWindow(title);

// 2. Make selection and min colony
//Make area selection

if(mincolonyFlag){
	mincolony = getMinColonyArea();
	getSelectionBounds(sx, sy, sw, sh);
	run("Select None");
}

if(cropFlag){  //this currently is always true, user must make a circgular selection
	getDimensions(ww, hh, ch, slz, frm);
	makeOval((ww/2)-0.45*hh,0.05*hh , 0.9*hh, 0.9*hh);
	waitForUser("COUNT ON-IT","Adjust Selection?");
	getSelectionBounds(cx, cy, cw, ch);
	
}
	run("Select None");
	run("Duplicate...", "title=Overlay_"+title); //makes a duplicate image with which to compose the overlay-receipt
	overlayTitle=getTitle();
	selectWindow(title); //returns to the original image
	
	
	// make the image 8-bit, either grayscale or split and chose one channel. 
	if (channel=="grays"){
		run("8-bit");
		}else{ //this is for color selction of one channel
			run("Split Channels");
			selectWindow(title+" ("+channel+")");
			title=getTitle;
				};	
	
	//Clear any old junk in the ROI manager		
	if(roiManager("count")>0){roiManager("reset");}
	run("Clear Results");
	run("Remove Overlay");	


	//Set threshold sets the threshold
	selectWindow(title); 
	run("Threshold...");
	setAutoThreshold("Default dark");
	selectWindow("Threshold");
	waitForUser("Set Threshold");
	makeOval(cx, cy, cw, ch);
	getThreshold(lowcut,highcut);
	setThreshold(lowcut,highcut);

// 3. Analyze particles select colonies using desired method - watershed and/or puddle. 
if(selectionMethod=="watershed"){watershedSelector();}
if(selectionMethod=="puddle"){puddleThreshold=erodeSelector();}

table1 = "COUNT ON-IT Results"; //make the results table
Table.create(table1);
Table.set("Label", 0, title);
Table.set("Colonies", 0, "");
Table.set("nResults", 0, nResults);

C=newArray(nResults);
file=0;
row=0;


// 4. Analyze the results with colony counter and then print in new table, and in Results
if(selectionMethod=="watershed"){ //most likeley selection method
		C=colonycounter(); //calling the colonycounter function
		SumColonies=sum(C);
		selectWindow(table1);
		Table.set("Colonies", 0, SumColonies);
		Table.update();
		}
if(selectionMethod=="puddle"){ //try this out a bit later...
	for (i = 0; i < nResults; i++) {C[i]=1;}
	SumColonies=sum(C);
	Table.set("Colonies", 0, nResults, table1);
	}

// 5. Make an image receipt
if(SumColonies<=0){notes="Colonies not detected";}
else{
notes="";
roiManager("Show All");
changeoverlay(C); //the change overlay function uses the results from the colony counter funtion
}

// 6. Select results and receipt image, or abort.
	selectWindow(title);
	run("Add Image...", "image="+overlayTitle+" x=0 y=0 opacity=100"); //here the overlay is added to the image

	makeOval(cx, cy, cw, ch);
	Overlay.addSelection;
	run("Set Scale...", "distance=cw known=plateSize unit=mm");
	dataWriteOn(SumColonies);
	
	waitForUser("Inspect Results");



		Dialog.create("COUNT ON-IT™ 1.0");
		Dialog.addMessage("You will select a folder to save receipt images \nand the Colony Counter Results table. \nAll valid images in current folder will be processed");
		items=newArray("Proceed", "Redo", "Save and Exit");
		Dialog.addChoice("\n  Do you want continue or redo the selection?", items);
		Dialog.addString("Add Notes", notes, 18);
		Dialog.show();
		nextMove=Dialog.getChoice();
		notes=Dialog.getString();
		selectWindow(table1);
		Table.set("Notes", 0, notes);
		Table.update;
		
				if(nextMove=="Redo"){
					selectWindow(overlayTitle);
					close();
					selectWindow(table1);
					run("Close");
					selectWindow(title);
					run("Revert");
					run("Remove Overlay");
				}
				if(nextMove=="Save and Exit"||startpoint=="Process single image"){
					name=File.nameWithoutExtension;
					rename(name+suffix); 
					saveAs("Jpeg");
					exit();
				
					
				}
		
					
}//End while loop *******************************




saveDir=getDirectory("Choose a Directory to Save Results");
name=File.nameWithoutExtension;
rename(name+suffix);
saveAs("Jpeg", saveDir+getTitle);
run("Close All");



				// 7. Start the batch
				
				//...............BATCH LOOP......................
				
				
				fileList=Array.deleteValue(fileList, title);//remove the first image from the list

				for (file=0; file < fileList.length; file++) {

						
						f=file; //the file number for column headers
			
						//open the first file
			
						open(dir+fileList[file]);
						resize();
						title=getTitle;
						row++;	
						
						run("Select None");
						run("Duplicate...", "title=Overlay_"+title);
						overlayTitle=getTitle();
						selectWindow(title);
						
						if(mincolonyFlag){
							makeOval(sx, sy, sw, sh);
							mincolony = getMinColonyArea();
							getSelectionBounds(sx, sy, sw, sh);
							run("Select None");
							}
										
						makeOval(cx, cy, cw, ch);
						
						if(cropFlag){waitForUser("Count On-It","Adjust Selection?");
						}
							getSelectionBounds(cx, cy, cw, ch);
							
						//select the correct channel
						if (channel=="grays"){
							run("8-bit");
							}else{
								run("Split Channels");
								selectWindow(title+" ("+channel+")");
								title=getTitle;
									};
							
						//clear the results table, make a new selection
						run("Clear Results");
						if(roiManager("count")>0){roiManager("reset");}
						run("Remove Overlay");
						selectWindow(title);
						setThreshold(lowcut,highcut);
						if (thresholdFlag){waitForUser("Count On-It","Adjust Threshold?");}
						getThreshold(lowcut,highcut);
						
						//Analyze with the selected method
						
						if(selectionMethod=="watershed"){watershedSelector();}
						if(selectionMethod=="puddle"){erodeSelectorBatch();}
						
						
						if(selectionMethod=="watershed"){C=colonycounter();}
						if(selectionMethod=="puddle"){C=newArray(nResults); for (i = 0; i < nResults; i++) {C[i]=1;}}

						if(sum(C)<=0){notes="colonies not detected";}
						else{
						notes="";
						roiManager("Show All");
						selectWindow(title);
						changeoverlay(C);
						}
						run("Add Image...", "image="+overlayTitle+" x=0 y=0 opacity=100");
						makeOval(cx, cy, cw, ch);
						run("Overlay Options...", "stroke=black width=3 fill=none");
						Overlay.addSelection;
						run("Set Scale...", "distance=cw known=plateSize unit=mm");
						//fixed?
						SumColonies=sum(C);
						dataWriteOn(SumColonies);
	
						//Update the table of results
						selectWindow(table1);
								Table.set("Label", row, title);
								Table.set("nResults", row, nResults);
								Table.set("Colonies", row, sum(C));
								Table.update;

						waitForUser("Inspect Results");
					

		Dialog.create("COUNT ON-IT™ 1.0");
		Dialog.addMessage("Save overlay and continue, redo settings for this image, or save and exit");
		items=newArray("Continue", "Redo", "Save and Exit");
		Dialog.addChoice("\n      Next Step?", items);
		Dialog.addString("Add Notes", notes, 18);
		Dialog.show();
		nextMove=Dialog.getChoice();
		notes=Dialog.getString();
		selectWindow(table1);
		Table.set("Notes", row, notes);
		Table.update;
		
				if(nextMove=="Redo"){
					run("Close All");
					file--;row--;
				}
				if(nextMove=="Save and Exit"){
					name=File.nameWithoutExtension;
					rename(name+suffix);
					run("Jpeg...");
					selectWindow(table1);
					Table.save(saveDir+table1);
					exit();
				}
				if(nextMove=="Continue"){
					//selectWindow(overlayTitle);
					//run("From ROI Manager");
					name=File.nameWithoutExtension;
					rename(name+suffix);
					saveAs("Jpeg", saveDir+getTitle);
					run("Close All");}
				
										
					
				} //end batch loop
				
				
				// 8. Save table reults
				selectWindow(table1);
				Table.save(saveDir+table1+".csv");	
				
}

//..............FUNCTIONS.....................


//SELECTION ALGORITHMS 

//Erode selekction aka. Puddling makes a selction of minority regions by eroding extraneous pixels, then amplifying the remaing pixels to recover blobs.  
function erodeSelector(){
run("Convert to Mask");
run("Make Binary");
run("Erode");
run("Open");
resize();
run("Remove Overlay");
if(roiManager("count")>0){roiManager("delete");}
run("Gaussian Blur...", "sigma=5");
run("Add Image...", "image="+overlayTitle+" x=0 y=0 opacity=50");
run("Threshold...");
waitForUser("Set Threshold 2");
puddleThreshold=newArray(2);
getThreshold(puddleThreshold[0], puddleThreshold[1]);
setThreshold(puddleThreshold[0], puddleThreshold[1]);
run("Convert to Mask");
makeOval(cx, cy, cw, ch);
run("Analyze Particles...", "size=200-Infinity show=Overlay display add");


return puddleThreshold;
	}

function erodeSelectorBatch(){
run("Convert to Mask");
run("Make Binary");
run("Erode");
run("Open");
resize();
run("Remove Overlay");
if(roiManager("count")>0){roiManager("delete");}
run("Gaussian Blur...", "sigma=5");
setThreshold(puddleThreshold[0], puddleThreshold[1]);
run("Convert to Mask");
makeOval(cx, cy, cw, ch);
run("Analyze Particles...", "size=200-Infinity show=Overlay display add");
	}

function watershedSelector(){
run("Remove Overlay");	
setOption("BlackBackground", false);	
run("Convert to Mask");
run("Gaussian Blur...", "sigma=2");
run("Make Binary");
makeOval(cx, cy, cw, ch);
run("Watershed");
run("Set Measurements...", "area center perimeter shape display redirect=None decimal=2");
run("Analyze Particles...", "size=mincolony-maxcolony circularity=mincircle-1.00 show=Overlay display add");
}

//Prompts user to make an ellipse selction (actually could use any selection) Returns the area of that selection in pixels. Adds to reults table, then deletes. 
function getMinColonyArea(){
	setTool("oval");
	waitForUser("COUNT ON-IT", "Select the minimum colony size with ellipse tool");
	getSelectionBounds(xx, yy, ww, hh);
	mincol=PI*(ww*hh*0.25);
	
	return mincol; 
}

//MISC. FUCTIONS

//resizes the image to a larger 
function resize() {
getDimensions(ww, hh, ch, slz, frm);
img_ar=ww/hh;

if(img_ar>=1){
hh=3000/img_ar;
run("Size...", "width=3000 height=hh depth=1 average interpolation=Bilinear");
}
if(img_ar<1){
	ww=3000*img_ar;
	run("Size...", "width=ww height=3000 depth=1 average interpolation=Bilinear");
	run("Rotate 90 Degrees Right");
}
}



//accepts a File List as input, returns a list of files 
function validFileXList(templist){
		listlength=0;
	for(i=0; i<templist.length; i++){
		if (endsWith(templist[i], ".JPG")||endsWith(templist[i], ".jpg")||endsWith(templist[i], ".tif")||endsWith(templist[i], ".tiff")||endsWith(templist[i], ".png")||endsWith(templist[i], ".jpeg")) {listlength++;}}

	//put those files in the new array, only these will be processed
			list=newArray(listlength);
			l=0;
			
	for(i=0; i<templist.length; i++){
		if  (endsWith(templist[i], ".JPG")||endsWith(templist[i], ".jpg")||endsWith(templist[i], ".tif")||endsWith(templist[i], ".tiff")||endsWith(templist[i], ".png")||endsWith(templist[i], ".jpeg")) {
			list[l]=templist[i];
			l++;}}
	return list;
	}

}


//ARRAY FUNCTIONS


//ARRAY FUNCTIONS

//given a term, this function will return the first index which contains that term
function ArrayIndex(AR, term){
	for (i = 0; i < AR.length; i++) {
		if(AR[i]==term){return i;}
	}
	return 0;
	
//puts a result column into an array - argument a column name, it returns the array
function result2array(ColumnTitle)
{
A = newArray(nResults);
for(i=0; i<nResults; i++){
	A[i] = getResult(ColumnTitle, i);	
}
return A;
}

//puts an array in the Results table - arguments are the column name, the row to start with (usually 0) and the array. Returns nothing but Results.

function array2results (column, firstrow, anArray){
	selectWindow("Results");
	for (i=0;i<lengthOf(anArray);i++){ 
		setResult(column, firstrow+i ,anArray[i]);
		
		
	}
	updateResults();
}

//returns the SUM of an array
function sum(anArray){
total=0;
for (i=0;i<lengthOf(anArray);i++){ 
total=total+anArray[i];
}
return total; 
}

//find the MEAN of an array
function mean (anArray){
	average=sum(anArray)/lengthOf(anArray);
	return average;
}


//COLONY COMPUTER
//counts colonies pepresented in a Results Array based on the algorithm: if the area is less than 1/3 the mean, it's not a colony, 
//if it is greater than 3x the mean then it must be a blob of colonies, area is divided by the mean and rounded to 
//the nearest whole number for colonies. input is an array, returns a single number of colonies.

function colonycounter(){

circAreas=result2array("Area");
areas=circAreas; 
aspect=result2array("AR");
circs=result2array("Circ.");
coloniesArray=newArray(areas.length);

//find the mean area of circular region, using two arrays: Area and Circularity.
//n is number of circles
n=0;

for (i=0;i<lengthOf(circAreas);i++){ 

	if(circs[i] > minMeanCircularity) {
		circAreas[n]=areas[i];
		n++;}
}

if(n!=0){

//trim the array to be just circles.
circAreas=Array.trim(circAreas, n);
Array.getStatistics(circAreas, min, max, M, std);

MSM=(min+M)/2;
MLG=(max+M)/2;

for (i=0;i<lengthOf(areas);i++){ 
	
	//maybe it is 1
	coloniesArray[i]=1;
	//if it is a nice circle, then it is one colony
	if(circs[i] >= minMeanCircularity){coloniesArray[i]=1;}
		else{
			if(areas[i]<MLG*0.5){coloniesArray[i]=round(areas[i]/MSM);}else{
					coloniesArray[i]=round((areas[i]-std)/MLG);}
			}
			
	if((coloniesArray[i]<=0)&&(areas[i]>=min)){coloniesArray[i]=1;}
	if((coloniesArray[i]<=0)&&(areas[i]<min)){coloniesArray[i]=0;}
	if (aspect[i]>maxAspect) {coloniesArray[i]=0;} 
	
	}
	}

return coloniesArray;
}


//change overlay changes the overlay of an image, input is an array, assumes all the results are present in the ROI manager. 
//Renames the labels and changes overlay colors based on the results. Function is applied to last regions number equal to size of array

function changeoverlay(anArray){

roiManager("UseNames", "true");
roiManager("Set Line Width", 2);

for (i=0;i<roiManager("count");i++){
	roiManager("Select", i);
	roiManager("Rename", "");
	roiManager("Set Color", "white");
	}

for (i=0;i<roiManager("count");i++){
	roiManager("Select", i);

if(anArray[i]==0){roiManager("Rename", "-");
	roiManager("Set Color", "cyan");
	;}

if(anArray[i]==1){roiManager("Rename", "+");
	roiManager("Set Color", "yellow");
	}

if(anArray[i]>1){roiManager("Rename", "(+"+anArray[i]+")");
	roiManager("Set Color", "red");
	}
	
}

}

function dataWriteOn(cc){
	setBackgroundColor(0, 0, 0);
	w=getWidth();
	h=getHeight();
	hN=h+200;
	run("Canvas Size...", "width=w height=hN position=Top-Center");
	
	
	getDateAndTime(year, month, dayOfWeek, dayOfMonth, hour, minute, second, msec);
	
	setColor("white");
	setFont("SansSerif", 60, "bold");
	Overlay.drawString(title+"     "+year+"."+month+"."+dayOfMonth+"  "+hour+":"+minute+":"+second, 20, hN-20);
	Overlay.drawString("Colonies Counted = "+cc, 20, hN-120);
	PX=newArray(1);
	PX[0]=w*0.88;
	PY=newArray(1);
	PY[0]=hN-80;
	makeSelection("point", PX, PY);
	run("Scale Bar...", "width=10 height=10 font=50 color=White background=None location=[At Selection] bold");
	Overlay.show();
	}

}


