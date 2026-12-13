// Compare independent calculations from the original TypeScript and Swift.
const fs=require("node:fs"),path=require("node:path"),vm=require("node:vm");
const {transformSync}=require("esbuild");
const file=path.resolve(process.argv[2],"src/components/liquid-glass/glass-wave-model.ts");
const output=path.join(__dirname,"Output");
const scope={module:{exports:{}}};
const script=transformSync(fs.readFileSync(file,"utf8"),{loader:"ts",format:"cjs"}).code;
vm.runInNewContext(script,scope,{timeout:2000});
const model=scope.module.exports;
const traces=JSON.parse(fs.readFileSync(path.join(output,"waveTrace.json"),"utf8"));
let fields=0,frames=0,spots=0,max=0,worst="",stage="";
function check(key,actual,expected) {
  if(typeof actual!==typeof expected)throw Error("Type mismatch at "+stage+" "+key);
  if(typeof expected==="object" && expected!==null) {
    for(const field of Object.keys(expected))check(key+"."+field,actual[field],expected[field]);
    return;
  }
  fields++;
  const delta=typeof expected==="number"?Math.abs(actual-expected):actual===expected?0:Infinity;
  if(delta>max){max=delta;worst=stage+" "+key}
  if(!Number.isFinite(delta)||delta>0.00001)throw Error(stage+" "+key+" "+actual+" vs "+expected);
}
for(const t of traces) {
  const style=Object.assign(model.defaultStyle(t.axis),t.overrides);
  const {x,y,w,h,width,height}=t,source={x,y,w,h};
  const aim=t.focusX===undefined?null:{x:t.focusX,y:t.focusY};
  const particles=model.makeParticles(style);
  stage=t.axis+" "+width+"×"+height;
  check("duration",t.duration,model.duration(style));
  for(const p of t.particles)check("particle"+p.index,p,particles[p.index-1]);
  for(const {progress,front,spots:native} of t.steps) {
    const original=model.waveFront(progress,source,width,height,style,aim);
    stage=t.axis+" "+width+"×"+height+" at "+progress;
    check("front",front,original);frames++;
    for(const [i,p] of t.particles.entries()) {
      check("dot"+p.index,native[i],model.particleAt(particles[p.index-1],original,source,style));
      spots++;
    }
  }
}
if(traces.length!==9||frames!==2169||spots!==15183)throw Error("Incomplete wave traces");
const stats={cases:traces.length,frames,spots,fields,max,worst};
// Extract the real animation step and defaults without mounting React or
// copying the formula. Feed it the inputs seen by GlassBadgeFlow at each tick.
function badgeModel() {
  const ts=require("typescript");
  const name=path.join(path.dirname(file),"glass-badge.tsx");
  const source=ts.createSourceFile(name,fs.readFileSync(name,"utf8"),ts.ScriptTarget.Latest,true,ts.ScriptKind.TSX);
  const expressions={};
  function visit(node) {
    if ((ts.isVariableDeclaration(node)||ts.isBindingElement(node))&&node.initializer) {
      const id=node.name.getText(source);
      if (["HOVER_SPEED","HOVER_ACCEL","rate","offset","speed"].includes(id))expressions[id]=node.initializer.getText(source);
    }
    if (ts.isPropertyAssignment(node)&&node.name.getText(source)==="step")expressions.step=node.initializer.getText(source);
    ts.forEachChild(node,visit);
  }
  visit(source);
  for(const key of ["HOVER_SPEED","HOVER_ACCEL","rate","offset","speed","step"])if(!expressions[key])throw Error("Missing badge "+key);
  const {step,speed,...vars}=expressions;
  const program=[
    "let "+Object.entries(vars).map(([k,v])=>k+"="+v).join(",")+";",
    "let hovered=false,still=false,view={visible:true};",
    "const speed=trace.speed ?? "+speed+",step="+step+";",
    "trace.steps.map(s=>{hovered=s.hovered;view.visible=s.visible;",
    "const active=step(s.dt,s.reduced);return {active,rate,offset,phase:offset%1}});",
  ].join("\n");
  const runs=JSON.parse(fs.readFileSync(path.join(output,"badgeTrace.json"),"utf8"));
  let frames=0,max=0;
  for(const trace of runs) {
    const expected=vm.runInNewContext(program,{trace},{timeout:2000});
    for(const [i,s] of trace.steps.entries()) {
      const value=expected[i];
      if(value.active!==s.active)throw Error("Badge visibility or reduced motion mismatch");
      for(const k of ["rate","offset","phase"])max=Math.max(max,Math.abs(s[k]-value[k]));
      frames++;
    }
  }
  if(runs.length!==12||frames!==3600||!Number.isFinite(max)||max>1e-10)throw Error("Badge motion mismatch "+max+" in "+frames+" frames");
  return {cases:runs.length,frames,max};
}
stats.badge=badgeModel();
// Check all presets against the source literals. Re-evaluate the original
// frame callback through several presses, releases and mid-lift reversals.
function tunerModel() {
  const upstream=fs.readFileSync(path.resolve(process.argv[2],"src/site/glass-tuner.tsx"),"utf8");
  const trace=JSON.parse(fs.readFileSync(path.join(output,"tunerTrace.json"),"utf8"));
  const values=upstream.slice(upstream.indexOf("type Tone ="),upstream.indexOf("const COPY ="));
  const step=upstream.match(/now\.current = Math\.abs\(to - now\.current\)[^\n]+/)?.[0];
  const size=upstream.match(/const size = lens\.size[^\n]+/)?.[0];
  const zoom=upstream.match(/const zoom = lens\.zoom[^\n]+/)?.[0];
  const shine=upstream.match(/rimShine: (held \? [^\n,]+)/)?.[1];
  if(!step||!size||!zoom||!shine)throw Error("Tuner source changed");
  const program=values+"\nconst lens=LENS_DEFAULTS,now={current:0};"+
    "const steps=inputs.map(held=>{const to=held?1:0;"+step+";const lift=now.current;"+size+";"+zoom+";"+
    "return {amount:lift,diameter:size,zoom,shine:"+shine+",held}});"+
    "result={lens,presets:[...PRESETS.map(p=>p.tuning),DIALOG_DEFAULTS],steps};";
  const context={inputs:trace.steps.map(s=>s.held)};
  vm.runInNewContext(transformSync(program,{loader:"ts"}).code,context,{timeout:2000});
  stage="optics tuner";max=0;fields=0;
  check("tuner",trace,context.result);
  if(trace.steps.length!==120||trace.presets.length!==5||max>1e-10)throw Error("Magnifier mismatch "+max);
  return {presets:trace.presets.length,frames:trace.steps.length,fields,max};
}
stats.tuner=tunerModel();
// Exercise the reference's own handlers with hardware sample times. No DOM
// rendering, debounce or frame delivery is involved in this comparison.
function reelModel(){
  const ts=require("typescript");
  function extract(name,keys) {
    const src=fs.readFileSync(path.join(path.dirname(file),name),"utf8");
    const tree=ts.createSourceFile(name,src,ts.ScriptTarget.Latest,true);
    const code={};
    function visit(n){
      if(n.name && ts.isIdentifier(n.name) && keys.includes(n.name.text)) {
        const k=n.name.text;
        if(ts.isVariableDeclaration(n))code[k]="const "+n.getText(tree);
        if(ts.isClassDeclaration(n)||ts.isFunctionDeclaration(n))code[k]=n.getText(tree);
      }
      ts.forEachChild(n,visit);
    }
    visit(tree);
    for(const k of keys)if(!code[k])throw Error("Missing "+name+" "+k);
    return keys.map(k=>code[k]+";").join("\n");
  }
  const lines=[
    extract("engine.ts",["stepSpring","rubberBand"]).replace(/^export /gm,""),
    extract("glass-date-reel.tsx",["DATE_REEL","mod","valueAt","Reels","rowPx","onPointerDown","onPointerMove","onPointerUp"]),
    "const segment={type:'hour'},readOnly=false,disabled=false;",
    "let now=0; const performance={now:()=>now}; const reels=new Reels();reels.draw=()=>{};",
    "const currentTarget={querySelector:()=>null,setPointerCapture:()=>{},closest:()=>null};",
    "const e={currentTarget,clientY:0,button:0,pointerId:1,preventDefault(){}};",
    "result=runs.map(({input,hz})=>{",
    "const {cyclic,start,moves,up}=input;",
    "const spec={type:'hour',count:12,step:1,min:0,cyclic};",
    "const reel={spec,value:start,pos:start,target:start,spring:{x:start,v:0},motion:'rest',wait:0};",
    "reels.reels.set('hour',reel);now=0;e.clientY=0;e.type='pointerdown';onPointerDown(e);",
    "const positions=moves.map(([ms,y])=>{now=ms;e.clientY=y;e.type='pointermove';onPointerMove(e);return reel.pos});",
    "now=up;e.type='pointerup';onPointerUp(e);",
    "const read=()=>({position:reel.pos,velocity:reel.spring.v,target:reel.target,motion:reel.motion});",
    "const samples=[read()];for(let i=0;i<hz*5;i++){reels.step(reel,1/hz);samples.push(read())}",
    "return {positions,samples}})"
  ];
  const runs=JSON.parse(fs.readFileSync(path.join(output,"reelTrace.json"),"utf8"));
  const context={runs};
  vm.runInNewContext(transformSync(lines.join("\n"),{loader:"ts"}).code,context,{timeout:2500});
  max=0;fields=0;let samples=0;
  for (const [i,run] of runs.entries()) {
    stage="Date reel "+i+" at "+run.hz+" Hz";
    check("reel",run,context.result[i]);
    samples+=run.samples.length;
  }
  if(runs.length!==40||samples!==15040||max>1e-7)throw Error("Date reel mismatch "+max);
  return {cases:runs.length,frames:samples,fields,max}
}
stats.reel=reelModel();
stats.slide=require("./compare-slide.cjs")(process.argv[2],output);
stats.counter=require("./compare-counter.cjs")(process.argv[2],output);
console.log(stats);
fs.writeFileSync(path.join(output,"model-comparison.json"),JSON.stringify(stats,null,2)+"\n");
