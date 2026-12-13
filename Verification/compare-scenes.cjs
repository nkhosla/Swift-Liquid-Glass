// Pixel comparisons of the full native fixtures with independent browser
// captures. No registration, translations, blurring, font masks or retiming.
const fs = require("node:fs");
const path = require("node:path");
const { PNG } = require("pngjs");
const root = path.join(__dirname, "Output");
const profile = require("./viewports.cjs").selected();
const {suffix,scale}=profile;
const reference = path.join(root,"reference"+suffix);
const native = path.join(root, profile.native);
const out = path.join(root,"pairs"+suffix);
const filter = (process.env.GLASS_FIXTURES || "all").split(",");
const rounded = v => Number(v.toFixed(3));
fs.mkdirSync(out,{recursive:true});
function measure(name) {
  const read = dir=>PNG.sync.read(fs.readFileSync(path.join(dir,name+".png")));
  const a=read(reference), b=read(native);
  const {width:w,height:h}=a;
  if(w!==scale*profile.width || h!==scale*profile.height || b.width!==w || b.height!==h) throw new Error("Check size / display scale for "+name);
  const p=a.data,q=b.data;
  const total=w*h;
  let count=0, err=0, max=0, insideErr=0, close=0, perceptible=0, large=0;
  let l=w,r=0,t=h,d=0;
  const heat=new Uint8Array(total);
  for(let i=0;i<total;++i) {
    const k=i*4;
    const red=Math.abs(p[k]-q[k]), green=Math.abs(p[k+1]-q[k+1]), blue=Math.abs(p[k+2]-q[k+2]);
    const e=Math.max(red,green,blue),mean=(red+green+blue)/3;
    heat[i]=e;
    err+=mean;
    max=Math.max(max,e);
    let diff=0;
    for(let j=0;j<3;j++) diff=Math.max(diff,Math.abs(p[k+j]-p[j]),Math.abs(q[k+j]-p[j]));
    if(diff>5) {
      count++;
      insideErr+=mean;
      if(e<=3) close++;
      if(e>12) perceptible++;
      if(e>60) large++;
    }
    if(diff>30) {
      const x=i%w,y=Math.floor(i/w);
      l=Math.min(l,x); r=Math.max(r,x); t=Math.min(t,y); d=Math.max(d,y);
    }
  }
  if(!count || r<l) throw new Error("Blank fixture "+name);
  const margin=35*scale;
  const x=Math.max(0,l-margin),y=Math.max(0,t-margin);
  const width=Math.min(w,r+margin+1)-x,height=Math.min(h,d+margin+1)-y;
  const pair=new PNG({width:width*3+16,height});
  for(let row=0;row<height;row++){
    let i=4*((y+row)*w+x),j=4*(row*pair.width);
    p.copy(pair.data,j,i,i+4*width);
    q.copy(pair.data,j+(width+8)*4,i,i+4*width);
    for(let col=0;col<width;col++){
      const v=heat[i/4+col],k=j+(width*2+16+col)*4;
      pair.data[k]=Math.min(255,v*4);
      pair.data[k+1]=Math.min(255,v*2);
      pair.data[k+2]=Math.min(255,v);
      pair.data[k+3]=255;
    }
  }
  fs.writeFileSync(path.join(out,name+".png"),PNG.sync.write(pair));
  return {name,crop:{x,y,width,height},pixels:total,foregroundPixels:count,meanRGB:rounded(err/total),max,foregroundMeanRGB:rounded(insideErr/count),within3Percent:rounded(100*close/count),over12Percent:rounded(100*perceptible/count),over60Percent:rounded(100*large/count)};
}
const results=fs.readdirSync(reference).filter(f=>f.endsWith(".png")).map(f=>f.slice(0,-4))
    .filter(n=>filter.includes("all")||filter.includes(n)).map(measure);
results.sort((a,b)=>b.foregroundMeanRGB-a.foregroundMeanRGB);
fs.writeFileSync(path.join(out,filter.includes("all") ? "summary.json" : "partial.json"),JSON.stringify(results,null,2)+"\n");
console.table(results.map(({name,foregroundMeanRGB,within3Percent,over60Percent})=>({name,foregroundMeanRGB,within3Percent,over60Percent})));

