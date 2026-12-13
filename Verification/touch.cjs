// Read actual touch points and capture timestamps from the opt-in XCUITest
// gallery. Do not infer input from the requested hold or drag duration.
"use strict";
const fs=require("node:fs");
const path=require("node:path");
const root=path.join(__dirname,"Output","motion-native");
const scripts=require("./touch.json");
const read=(dir,file)=>JSON.parse(fs.readFileSync(path.join(dir,file),"utf8"));
function load(script,source=root) {
  if(!/^touch-[a-z0-9-]+$/.test(script.name))throw Error("Invalid touch name");
  const dir=path.join(source,script.name);
  const capture=read(dir,"events.json");
  const timing=read(dir,"frames.json");
  const {name,demo,duration,viewport,events}=capture;
  const [width,height,x,y]=script.box;
  if(name!==script.name||demo!==script.demo||viewport.join(",")!=="402,874"||
      width<=0||height<=0||x<0||y<0||x+width>402||y+height>874||
      !(duration>=script.duration&&duration<script.duration+1000)||
      events[0]?.type!=="down"||events.at(-1)?.type!=="up"||
      events.some((e,i)=>!Number.isFinite(e.at+e.x+e.y)||e.at<0||e.at>duration||
        i>0&&e.at<events[i-1].at||i>0&&i<events.length-1&&e.type!=="move")||
      timing.length<10||timing[0].actual!==0||timing.at(-1).actual!==duration||
      timing.some((f,i)=>f.filename!==String(i).padStart(4,"0")+".png"||i>0&&f.actual<=timing[i-1].actual))
    throw Error("Incomplete touch recording for "+script.name);
  for(const [point,expected] of [[events[0],script.down],[events.at(-1),script.drag||script.down]]) {
    if(Math.hypot(point.x-expected[0],point.y-expected[1])>5)throw Error(name+" unexpected touch location");
  }
  if(source!==root) {
    const dest=path.join(root,name);
    fs.mkdirSync(dest,{recursive:true});
    for(const {filename} of timing) {
      const src=path.join(dir,filename);
      const png=fs.readFileSync(src);
      if(png.readUInt32BE(16)!==804||png.readUInt32BE(20)!==1748)throw Error(name+" capture size");
      fs.copyFileSync(src,path.join(dest,filename));
    }
    for(const file of ["frames.json","events.json"])fs.copyFileSync(path.join(dir,file),path.join(dest,file));
    console.log(name,timing.length+" frames",events.length+" events",Math.round(duration)+" ms");
  }
  return {...script,...capture,touch:true,settle:script.settle||1200};
}
function select(source=root){
  const filter=(process.env.GLASS_TOUCH||"all").split(",");
  const selected=scripts.filter(s=>filter.includes("all")||filter.includes(s.name));
  if(!selected.length||!filter.includes("all")&&selected.length!==filter.length)throw Error("Unknown touch selection");
  return selected.map(s=>load(s,source));
}
if(require.main===module){
  if(!process.argv[2])throw Error("Supply the simulator TouchMotion directory");
  select(path.resolve(process.argv[2]));
}
module.exports={select,load};
