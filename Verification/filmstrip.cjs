// Sheet convention: each reference frame directly above its native
// counterpart. Matching uses elapsed time only, never motion or image data.
const {PNG}=require("pngjs");
const fs=require("node:fs"),path=require("node:path");
const {execFileSync}=require("node:child_process");
const root=path.join(__dirname,"Output");
const dest=path.join(root,"motion-pairs");
fs.mkdirSync(dest,{recursive:true});
const scripts=[...require("./gestures.json"),...require("./touch.json")];
const filter=(process.env.GLASS_MOTION||"all").split(",");
const boxes=require("./regions.json");
const thumbs=Number(process.env.GLASS_THUMBS||10);
function series(name,which,box,width,height){
  const dir=path.join(root,"motion-"+which,name);
  const timeline=JSON.parse(fs.readFileSync(path.join(dir,"frames.json")));
  const raw=execFileSync("ffmpeg",["-v","error","-threads","2","-filter_threads","1","-i",path.join(dir,"%04d.png"),"-vf",
    "crop="+box.map(n=>n*2).join(":")+",scale="+width+":"+height+":flags=lanczos",
    "-frames:v",String(timeline.length),"-pix_fmt","rgba","-threads","1","-f","rawvideo","-"],{maxBuffer:200*1024*1024});
  const frame=width*height*4;
  if(raw.length!==frame*timeline.length)throw Error("Frame count mismatch in "+name);
  let changed=0,first=null,peak=0;
  for (let t=0;t<timeline.length;t++){
    let count=0;
    for(let i=0;i<frame;i+=4) {
      const p=t*frame+i;
      if(Math.max(Math.abs(raw[p]-raw[i]),Math.abs(raw[p+1]-raw[i+1]),Math.abs(raw[p+2]-raw[i+2]))>2)count++;
    }
    if(count>Math.max(2,width*height/10000)){changed++;first??=Math.round(timeline[t].actual)}
    peak=Math.max(peak,count);
  }
  return {timeline,raw,changed,first,peak};
}
// A review aid for finding missed inputs, not a pass/fail threshold. Compare
// deltas from each side's own starting frame. Detect changes in either view,
// so a missed button press or a stuck menu on just one side is included.
function motionSamples(a,b,nearest) {
  const stride=a.raw.length/a.timeline.length;
  const samples=[];
  let total=0,distance=0,web=0,mac=0,offset=0;
  for(let ai=0;ai<a.timeline.length;ai++){
    const t=a.timeline[ai].actual,bi=nearest(t,b);
    let count=0,diff=0,energyA=0,energyB=0;
    for(let i=0;i<stride;i+=4) {
      const l=ai*stride+i,r=bi*stride+i;
      const a0=a.raw[l]-a.raw[i],a1=a.raw[l+1]-a.raw[i+1],a2=a.raw[l+2]-a.raw[i+2];
      const b0=b.raw[r]-b.raw[i],b1=b.raw[r+1]-b.raw[i+1],b2=b.raw[r+2]-b.raw[i+2];
      if(Math.max(Math.abs(a0),Math.abs(a1),Math.abs(a2),Math.abs(b0),Math.abs(b1),Math.abs(b2))<=8)continue;
      count++;
      diff+=Math.abs(a0-b0)+Math.abs(a1-b1)+Math.abs(a2-b2);
      energyA+=Math.abs(a0)+Math.abs(a1)+Math.abs(a2);
      energyB+=Math.abs(b0)+Math.abs(b1)+Math.abs(b2);
    }
    const nativeTime=b.timeline[bi].actual;
    offset=Math.max(offset,Math.abs(nativeTime-t));
    distance+=diff; total+=count; web+=energyA;mac+=energyB;
    samples.push([Math.round(t),Math.round(nativeTime),count,Math.round(diff/3),Math.round(energyA/3),Math.round(energyB/3)]);
  }
  return {movingPixels:total,deltaMean:+(distance/Math.max(1,3*total)).toFixed(2),
          deltaRatio:+(distance/Math.max(1,web+mac)).toFixed(3),
          webMotion:Math.round(web/3),nativeMotion:Math.round(mac/3),maxOffset:Math.round(offset),samples};
}
function compare(s) {
  const box=s.box||boxes[s.name]||[680,600,0,0];
  const zoom=Math.min(1,216/box[0],166/box[1]);
  const w=Math.round(box[0]*zoom),h=Math.round(box[1]*zoom);
  const a=series(s.name,"reference",box,w,h),b=series(s.name,"native",box,w,h);
  const nearest=(t,seq)=>seq.timeline.reduce((k,v,i)=>Math.abs(v.actual-t)<Math.abs(seq.timeline[k].actual-t)?i:k,0);
  const count=thumbs||a.timeline.length;
  const cols=Math.min(count,Math.floor(1150/(w+2)));
  const out=new PNG({width:(w+2)*cols,height:(2*h+6)*Math.ceil(count/cols),colorType:6});
  out.data.fill(30);
  for(let i=3;i<out.data.length;i+=4)out.data[i]=255;
  const moments=[];
  for(let i=0;i<count;++i){
    const ai=thumbs ? nearest(i*s.duration/Math.max(1,count-1),a) : i;
    const bi=nearest(a.timeline[ai].actual,b);
    const row=Math.floor(i/cols),col=i%cols;
    for(const [j,seq,index] of [[0,a,ai],[1,b,bi]]) {
      for(let y=0;y<h;++y) {
        const pos=4*w*(h*index+y);
        seq.raw.copy(out.data,4*((row*(2*h+6)+j*(h+1)+y)*out.width+col*(w+2)),pos,pos+w*4);
      }
    }
    moments.push([Math.round(a.timeline[ai].actual),Math.round(b.timeline[bi].actual)]);
  }
  const suffix=thumbs?"":"-all";
  fs.writeFileSync(path.join(dest,s.name+suffix+".png"),PNG.sync.write(out));
  return {name:s.name,web:a.timeline.length,mac:b.timeline.length,webChanged:a.changed,macChanged:b.changed,webStart:a.first,macStart:b.first,webPeak:a.peak,macPeak:b.peak,times:moments, ...motionSamples(a,b,nearest)};
}
const results=scripts.filter(s=>filter.includes("all")||filter.includes(s.name)).map(compare);
fs.writeFileSync(path.join(dest,filter.includes("all")?"timeline.json":"partial.json"),JSON.stringify(results,null,2));
for(const r of results)console.log(r.name,r.webChanged,r.macChanged,r.webStart,r.macStart,r.webPeak,r.macPeak);
