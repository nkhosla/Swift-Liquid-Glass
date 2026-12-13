const {writeFileSync}=require("node:fs");
const icons=require("@hugeicons/core-free-icons");
const mapping={
  "alarm": "AlarmClock",
  "archivebox": "Archive",
  "arrow.down": "ArrowDown02",
  "arrow.left": "ArrowLeft02",
  "arrow.right": "ArrowRight02",
  "arrow.up": "ArrowUp02",
  "bell.slash": "BellOff",
  "xmark": "Cancel01",
  "chevron.down": "ChevronDown",
  "clock": "Clock01",
  "cloud.fill": "Cloud",
  "square.on.square": "Copy",
  "crop": "Crop",
  "cursorarrow": "Cursor01",
  "trash": "Delete02",
  "arrow.down.to.line": "Download01",
  "ellipsis": "Ellipsis",
  "square.and.pencil": "FileEdit",
  "flag": "Flag02",
  "flame.fill": "Flame",
  "folder": "Folder01",
  "folder.badge.plus": "FolderInput",
  "arrow.triangle.branch": "GitBranch",
  "airpods": "Headphones",
  "heart": "Heart",
  "house": "Home01",
  "square.3.layers.3d": "Layers01",
  "square.grid.2x2": "LayoutGrid",
  "books.vertical": "Library",
  "link": "Link02",
  "list.bullet": "List",
  "scope": "LocateFixed",
  "envelope": "Mail01",
  "envelope.open": "MailOpen",
  "mic": "Mic01",
  "minus": "Minus",
  "moon.illustration": "Moon",
  "location.fill": "Navigation",
  "bell": "Notification01",
  "pencil": "Pencil",
  "play": "Play",
  "pause": "Pause",
  "plus": "Plus",
  "arrow.counterclockwise": "RotateCcw",
  "rectangle.split.1x2": "Rows3",
  "magnifyingglass": "Search01",
  "square.and.arrow.up": "Share08",
  "bag": "ShoppingBag01",
  "slider.horizontal.3": "SlidersHorizontal",
  "applewatch": "SmartWatch01",
  "iphone": "Smartphone",
  "sunrise": "Sunrise",
  "tag": "Tag01",
  "textformat": "Text",
  "person.2": "Users",
  "bolt": "Zap"
};
const glyph=names=>names.map(([type,props])=>{
 if(type==="circle") {
   const x=Number(props.cx),y=Number(props.cy),r=Number(props.r);
   const t=0.55228474983*r;
   return [x+r,y,'m',x+r,y+t,x+t,y+r,x,y+r,'c',x-t,y+r,x-r,y+t,x-r,y,'c',x-r,y-t,x-t,y-r,x,y-r,'c',x+t,y-r,x+r,y-t,x+r,y,'c','h'].map(v=>typeof v==="number"?Number(v.toFixed(5)):v).join(" ");
 }
 let result=[],x=0,y=0,c,i=0,values=props.d.match(/[a-zA-Z]|-?[0-9]*\.?[0-9]+/g);
 const n=()=>Number(values[i++]);
 while(i<values.length) {
   if(/^[A-Z]$/.test(values[i]))c=values[i++];
   switch(c) {
     case "M":result.push(x=n(),y=n(),"m");c="L";break;
     case "L":result.push(x=n(),y=n(),"l");break;
     case "H":result.push(x=n(),y,"l");break;
     case "V":result.push(x,y=n(),"l");break;
     case "C":result.push(n(),n(),n(),n(),x=n(),y=n(),"c");break;
     case "Z":result.push("h");c="";break;
     default:throw Error("Unsupported "+props.d);
   }
 }
 if(result.includes(NaN)) throw Error(props.d);
 return result.join(" ");
}).join(" ");
let out="// Hugeicons Free 4.5.0. Copyright 2025 Hugeicons. See ThirdPartyNotices.md.\n// SwiftUI path data generated from the demo artwork by Verification/icons.cjs.\nimport SwiftUI\n\n@MainActor enum DemoGlyphs {\n    static let paths: [String:Path] = [\n";
for(const [name,id] of Object.entries(mapping)) {
 const value=icons[id+"Icon"];
 if(!value)throw Error(id);
 // Both flame paths are filled separately in the original SVG. The inner
 // path is already covered by the outer fill. Joining them cuts a hole.
 out+='        "' + name+'": "'+glyph(name==="flame.fill"?value.slice(0,1):value)+'",\n';
}
out+="    ].compactMapValues {Path($0)}\n}\n";
writeFileSync(require("node:path").join(__dirname,"../Sources/GlassGallery/Glyphs.swift"),out);

