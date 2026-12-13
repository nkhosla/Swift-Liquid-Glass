// Package the current measurements and captures as a portable file:// report.
// The movie time at each sample is the wall clock after the gesture script starts.
// Pick the nearest captured image on each side. Never stretch an animation to fit.
"use strict";
const fs = require("node:fs");
const path = require("node:path");
const { execFileSync } = require("node:child_process");
const scripts = require("./gestures.json");
const regions = require("./regions.json");
const root = path.join(__dirname, "Output");
const out = path.join(__dirname, "Evidence");
const fps = 24;
const {profiles,variant}=require("./viewports.cjs");
const hasPad=process.env.GLASS_IPAD || ["","-dark"].some(s=>fs.existsSync(path.join(root,"pairs-ipad"+s,"summary.json")));
const inputs=profiles.filter(p=>p.id!=="ipad" || hasPad).flatMap(p=>[variant(p,false),variant(p,true)]);
const mkdir = p => fs.mkdirSync(p, {recursive:true});
const read = file => JSON.parse(fs.readFileSync(path.join(root, file), "utf8"));
const sum = (items,field) => items.reduce((a,b)=>a+b[field],0);
const median = values => {
  const v = values.toSorted((a,b)=>a-b), mid = Math.floor(v.length/2);
  return (v.length%2 ? v[mid] : (v[mid-1]+v[mid])/2);
};
const copy = (src,dst) => fs.copyFileSync(path.join(root,src),path.join(out,dst));
const check = (condition, context) => { if (!condition) throw Error("Incomplete data for "+context) };
const stats = a => ({
  median: +median(a.map(r=>r.foregroundMeanRGB)).toFixed(4),
  worst: a.toSorted((a,b)=>b.foregroundMeanRGB-a.foregroundMeanRGB)[0].name,
  visible: sum(a,"foregroundPixels"),
  weighted: +(a.reduce((tot,r)=>tot+r.foregroundPixels*r.foregroundMeanRGB,0)/sum(a,"foregroundPixels")).toFixed(3)
});
function verifyPair(dir,row) {
  const file=path.join(root,dir,row.name+".png");
  const png=fs.readFileSync(file);
  check(png.readUInt32BE(16)===row.crop.width*3+16 && png.readUInt32BE(20)===row.crop.height,
    dir+"/"+row.name+" image dimensions");
  check(fs.statSync(file).mtimeMs<=fs.statSync(path.join(root,dir,"summary.json")).mtimeMs,
    dir+"/"+row.name+" measurements. Run compare-scenes.cjs again without GLASS_FIXTURES.");
}
function record(s) {
  const target = path.join(out, "motion", s.name + ".mp4");
  const files = ["reference","native"].map(platform=>path.join("motion-"+platform,s.name));
  const timing = files.map(dir=>read(path.join(dir,"frames.json")));
  const times = timing.map(seq=>seq.map(frame=>+frame.actual.toFixed(2)));
  for (const t of times) {
    check(t.length>1 && t.every((v,i)=>Number.isFinite(v) && (i===0 || t[i-1]<=v)),s.name+" timestamps");
  }
  const samples = Math.max(1,Math.round(s.duration*fps/1000));
  const box = s.box || regions[s.name] || [680,600,0,0];
  const [w,h] = box, scale = Math.min(2,840/w,720/h);
  const cw = 2*Math.round(w*scale/2), ch = 2*Math.round(h*scale/2);
  const dependencies=s.touch ? [require.resolve("./touch.json")] :
    [require.resolve("./gestures.json"),require.resolve("./regions.json")];
  const domPath=path.join(files[0],"received.json");
  const {received,uncertainty}=read(domPath);
  check(Number.isFinite(uncertainty) && (!s.events.length || received.length>0) && received.every((e,i)=>
    (e.key || Number.isFinite(e.x+e.y)) && Number.isFinite(e.received) &&
    (i===0 || e.received>=received[i-1].received)),s.name+" browser input");
  dependencies.push(path.join(root,domPath));
  const arrival=files.map((dir,side)=>{
    dependencies.push(path.join(root,dir,"events.json"));
    const log=read(path.join(dir,"events.json"));
    const events=log.events??log;
    const time=side===0?"actual":"delivered";
    check(events.length===s.events.length && events.every((event,i)=>{
      const e=s.events[i];
      return event.type===e.type && event.at===e.at && event.x===e.x && event.y===e.y &&
        event.key===e.key && event.value===e.value && Number.isFinite(event[time]);
    }),s.name+" synchronized path. Rerun "+dir);
    return events.map(e=>+e[time].toFixed(2));
  });
  const modify = [__filename,...dependencies,
    ...files.map(dir=>path.join(root,dir,"frames.json"))].map(f=>fs.statSync(f).mtimeMs);
  const stale = !fs.existsSync(target) || fs.statSync(target).mtimeMs<Math.max(...modify);
  if (stale || process.argv.includes("--force")) {
    const dir = fs.mkdtempSync(path.join(root,"film-"));
    const name = path.join(dir,"next.mp4");
    try {
      for (let side=0;side<2;side++) {
        const ts=times[side];
        let current=0;
        for (let i=0;i<samples;i++) {
          const t = 1000*i/fps;
          while (current<ts.length-1 && Math.abs(ts[current+1]-t)<Math.abs(ts[current]-t)) current++;
          const frame = timing[side][current];
          fs.symlinkSync(path.resolve(root,files[side],frame.filename),
            path.join(dir,side+"-"+String(i).padStart(4,"0")+".png"));
        }
      }
      const crop = "crop="+box.map(x=>2*x).join(":")+",scale="+cw+":"+ch+":flags=lanczos,setsar=1";
      const filters = "[0:v]"+crop+"[a];[1:v]"+crop+"[b];[a][b]hstack=inputs=2:shortest=1,format=yuv420p";
      const args=[0,1].flatMap(side=>["-threads","2","-framerate",String(fps),"-i",path.join(dir,side+"-%04d.png")]);
      execFileSync("ffmpeg",["-nostdin","-v","error",...args,"-filter_complex_threads","2","-filter_complex",filters,
        "-movflags","+faststart","-threads","3","-c:v","libx264","-preset","fast","-crf","14","-an",name]);
      const probe=JSON.parse(execFileSync("ffprobe",["-v","error","-select_streams","v:0","-of","json",
        "-show_entries","stream=width,height,nb_frames",name],{encoding:"utf8"})).streams[0];
      check(probe.width===2*cw && probe.height===ch && +probe.nb_frames===samples,s.name+" video");
      fs.renameSync(name,target);
      console.log("Encoded",s.name,probe.width+"×"+probe.height,samples+" frames");
    } finally {
      fs.rmSync(dir,{recursive:true,force:true});
    }
  }
  return {...s,box,times,arrival,received,uncertainty,samples,width:2*cw,height:ch};
}

function main() {
  for (const dir of ["scenes","motion","shaders"]) mkdir(path.join(out,dir));
  if (process.argv.includes("--mac-movies")) {
    const filter=(process.env.GLASS_MOTION||"all").split(",");
    const jobs=scripts.filter(s=>filter.includes("all")||filter.includes(s.name));
    check(jobs.length>0 && (filter.includes("all")||jobs.length===filter.length),"Mac movie selection");
    for(const s of jobs) record(s);
    return;
  }
  const scenes = {};
  const demos=[...new Set(scripts.filter(s=>!s.card&&!s.tuner&&!s.counter).map(s=>s.demo))].sort();
  check(demos.length===56 && scripts.length===112 && scripts.filter(s=>s.landing).length===2 && scripts.filter(s=>s.swap).length===1 && scripts.filter(s=>s.entry).length===9 && scripts.filter(s=>s.counter).length===2 && scripts.filter(s=>s.tuner).length===5 && scripts.filter(s=>s.card).length===4 && scripts.filter(s=>s.lab).length===5,"gesture coverage");
  for (const {key,platform,theme,suffix,width,height,scale} of inputs) {
    const dir="pairs"+suffix;
    const rows=read(dir+"/summary.json");
    check(rows.length===demos.length && demos.every(id=>rows.some(r=>r.name===id)),key);
    for (const row of rows) {
      check(row.pixels===width*height*scale*scale,key+" "+row.name+" scale");
      verifyPair(dir,row);
    }
    mkdir(path.join(out,"scenes",key));
    for (const {name} of rows) copy(dir+"/"+name+".png","scenes/"+key+"/"+name+".png");
    scenes[key]={platform,theme,width,height,scale,rows:rows.toSorted((a,b)=>a.name.localeCompare(b.name)),stats:stats(rows)};
  }
  const shaders=read("measurements.json");
  const driver=shaders.filter(s=>s.driver), isolated=shaders.filter(s=>!s.driver);
  check(isolated.length===72 && driver.length===12 && shaders.every(s=>Number.isInteger(s.identical)),"shader frames");
  const metal=rows=>({
    count:rows.length,pixels:sum(rows,"pixels"),exact:sum(rows,"identical"),over3:sum(rows,"over3"),
    max:Math.max(...rows.map(s=>s.max))
  });
  for (const {name} of shaders) {
    for(const ext of [".png","-web.png","-delta.png"]) copy(name+ext,"shaders/"+name+ext);
  }
  const model=read('model-comparison.json');
  check(model.frames===2169 && model.spots===15183 && model.max<=0.00001,'wave motion traces');
  check(model.tuner.frames===120&&model.tuner.presets===5&&model.tuner.max<=1e-10,'optics tuner traces');
  check(model.slide.frames===7200 && model.slide.fields===259200 && model.slide.max<=1e-7 && model.slide.opacity<0.000501,'slide motion traces');
  check(model.counter.frames===7200&&model.counter.cases===16&&model.counter.max.position<=1e-7,'counter motion traces');
  check(model.reel.frames===15040&&model.reel.cases===40&&model.reel.max<=1e-7,'date reel traces');
  check(model.badge.frames===3600 && model.badge.max<=1e-10,'badge motion traces');
  const touches=require("./touch.cjs").select();
  check(touches.length===require("./touch.json").length && touches.every(s=>demos.includes(s.demo)) &&
    new Set([...scripts,...touches].map(s=>s.name)).size===scripts.length+touches.length,"touch gesture coverage");
  const run = [...scripts,...touches].map(record);
  const data={
    revision:"7780238992b64e7938f45a8273a42c84c7e68f1c",scenes,shaders,run,fps,model,
    totals:{
      frames:run.reduce((n,s)=>n+s.times[0].length+s.times[1].length,0),
      web:run.reduce((n,s)=>n+s.times[0].length,0),native:run.reduce((n,s)=>n+s.times[1].length,0),
      isolated:metal(isolated),driver:metal(driver)
    }
  };
  fs.writeFileSync(path.join(out,"metrics.js"),"const EVIDENCE = "+JSON.stringify(data)+";\n");
  for (const file of ["LICENSE","ThirdPartyNotices.md"])fs.copyFileSync(path.join(__dirname,"..",file),path.join(out,file));
  const fontDir = "Sources/LiquidGlass/Fonts";
  mkdir(path.join(out,fontDir));
  for (const file of ["calsans-OFL.txt","geist-OFL.txt","geistmono-OFL.txt"]) {
    fs.copyFileSync(path.join(__dirname,"..",fontDir,file),path.join(out,fontDir,file));
  }
  fs.copyFileSync(path.join(__dirname,"viewer.html"),path.join(out,"index.html"));
  console.log("Source images",data.totals);
  for (const [key,scene] of Object.entries(scenes)) console.log(key,scene.stats);
}
main();
