// Render through the unmodified TypeScript model and WebGL driver, including
// screen uploads, Gaussian filters, patch updates and particle packing.
const esbuild = require("esbuild");
async function install(page,root) {
  const output = esbuild.buildSync({
    stdin:{
      contents:`export * from './glass-wave-model'; export * from './glass-wave-renderer';`,
      resolveDir: root, loader:"ts"
    },
    bundle:true, write:false, format:"iife", globalName:"ReferenceWave"
  });
  await page.addScriptTag({content:output.outputFiles[0].text});
}
async function render(page,record,bg,second,uniforms) {
  return page.evaluate(({r,bg,second,uniforms})=>{
    const {WaveRenderer,defaultStyle,waveFront,makeParticles,particleAt,rimLumps}=ReferenceWave;
    const [pw,ph]=uniforms.screen,[width,height]=uniforms.texture;
    const canvas=document.createElement("canvas");
    canvas.width=pw;canvas.height=ph;
    const player=new WaveRenderer(canvas,{alpha:r.alpha});
    if(!player.ok)throw Error("Browser wave renderer failed");
    const gl=canvas.getContext('webgl2');
    function screen(encoded) {
      const bytes=atob(encoded),data=new Uint8ClampedArray(width*height*4);
      for(let j=0;j<data.length;j+=4) {
        data[j]=bytes.charCodeAt(j+2);
        data[j+1]=bytes.charCodeAt(j+1);
        data[j+2]=bytes.charCodeAt(j);
        data[j+3]=bytes.charCodeAt(j+3);
      }
      return new ImageData(data,width,height);
    }
    const style=defaultStyle(r.type);
    const {w,h,source,progress,blur}=r;
    style.blur=blur;
    if(r.lensOnly){style.strength=0;style.rimStrength=0;}
    player.setSize(w,h);
    if(!r.bare)player.setScreen(screen(bg),w,h,7);
    if(!r.single&&!r.bare)player.setScreen(screen(second),w,h,7,"revealed");
    player.setBlur(blur);
    if(r.patch){
      const patch=new ImageData(80,61);
      for(let j=0;j<patch.data.length;j+=4)patch.data.set([255,51,0,255],j);
      player.patchScreen("content",patch,170,132);
      player.reblur("content");
    }
    const front=waveFront(progress,source,w,h,style);
    const lumps=rimLumps(front.time,w,h,style.cornerRadius,style.rimPulse);
    const points=[];
    if(r.dots)for(const particle of makeParticles(style)){
      const spot=particleAt(particle,front,source,style);
      if(spot.a>0.002)points.push(spot.x,spot.y,Math.floor(particle.size*10)+Math.min(spot.a,0.999));
    }
    const dots={data:new Float32Array(points),count:points.length/3};
    const options={round:r.round,same:r.same,gain:r.gain,release:r.release};
    if(r.floor!=null)options.floor=r.floor;
    player.prime(front,style,lumps,dots,options);
    player.render(r.rest?null:front,style,lumps,dots,options);
    const bytes=new Uint8Array(pw*ph*4);
    gl.readPixels(0,0,pw,ph,gl.RGBA,gl.UNSIGNED_BYTE,bytes);
    if(gl.getError())throw Error("Wave renderer GL error");
    let out="";
    for(let y=ph-1;y>=0;y--)out+=String.fromCharCode(...bytes.subarray(y*pw*4,(y+1)*pw*4));
    player.dispose();
    gl.getExtension("WEBGL_lose_context")?.loseContext();
    return btoa(out);
  },{r:record,bg,second,uniforms});
}
module.exports={install,render};
