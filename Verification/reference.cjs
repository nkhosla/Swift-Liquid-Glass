// Build a disposable offline test page from an unmodified upstream source tree.
// Only used for visual regression testing. No browser code ships in LiquidGlass.
const path = require("node:path");
const fs = require("node:fs");
const { pathToFileURL } = require("node:url");
const { execFileSync } = require("node:child_process");
const { chromium } = require("playwright-core");
const esbuild = require("esbuild");

const output = path.join(__dirname, "Output");
const staticDir = path.join(output, "browser");
const root = path.resolve(process.argv[2] || "liquid-glass");
const src = path.join(staticDir, "src");
const {dark, width, height, scale, suffix} = require("./viewports.cjs").selected();
const destination = path.join(output, "reference" + suffix);
const filter = (process.env.GLASS_FIXTURES || "all").split(",");
const modules = path.dirname(path.dirname(require.resolve("react")));
function build({labs=false,waves=false,tuner=false,arrival=false,counter=false,swap=false,landing=false}={}) {
  fs.mkdirSync(staticDir, {recursive:true});
  fs.cpSync(path.join(root, "src"), src, {recursive:true});
  const names = fs.readdirSync(path.join(src, "docs/demos")).filter(n => n.endsWith(".tsx")).map(n => n.slice(0,-4));
  // For the extra lab runs, mount the same docs fixtures with the
  // repository's alternate popup implementation. Change only the imports
  // in disposable demo wrappers. Both sets of component sources stay intact.
  const variants=labs?[...new Set(require("./gestures.json").filter(s=>s.lab).map(s=>s.demo))]:[];
  for(const name of variants){
    const original=fs.readFileSync(path.join(src,"docs/demos",name+".tsx"),"utf8");
    const lab=original.replaceAll("@/components/liquid-glass/glass-", "@/lab/popup-motion/glass-")
      .replaceAll("from '@/components/liquid-glass'", "from '@/lab/popup-motion/glass-button-group'");
    if(lab===original)throw Error("No lab import found in "+name);
    fs.writeFileSync(path.join(staticDir,"lab-"+name+".tsx"),lab);
  }
  if(swap) {
    const clear=fs.readFileSync(path.join(src,"docs/demos/glass-button-clear.tsx"),"utf8");
    const view=clear.replace("import { PlayIcon }","import {useState} from 'react'; import { PlayIcon, PauseIcon }")
      .replace("function Demo() {","function Demo() { const [playing, setPlaying] = useState(false);")
      .replace("<GlassButton size=","<GlassButton onClick={()=>setPlaying(!playing)} size=")
      .replace("icon={PlayIcon}", "icon={playing ? PauseIcon : PlayIcon}")
      .replace(/>\s+Play\s+<\/GlassButton>/, ">{playing ? 'Pause' : 'Play'}</GlassButton>");
    if(!view.includes("setPlaying(!playing)"))throw Error("Missing swap control");
    fs.writeFileSync(path.join(staticDir,"swap.tsx"),view);
  }
  if(landing){
    // Keep the home route's pull, full-source sweep, delay and success timing.
    // Standalone colored panels replace routing and its network preload.
    fs.writeFileSync(path.join(staticDir,"landing.tsx"),`
      import React from "react";
      import {GlassSlideToConfirm} from "@/components/liquid-glass";
      import {SWEEP,pullPage,sweepFrom,sweepPage} from "@/components/liquid-glass/glass-sweep";
      import {LANDING_TURN as options} from "@/site/landing-turn";
      export default function Demo() {
        const [done,set] = React.useState(false);
        const host = React.useRef(null);
        React.useEffect(()=>{
          const pill = host.current.querySelector('[role="slider"]');
          if(pill) return pullPage(pill,options.from)
        },[]);
        function confirm() {
          const pill=host.current.querySelector('[role="slider"]');
          const work=new Promise(resolve=>setTimeout(resolve,SWEEP.gather));
          if(sweepPage({...sweepFrom(pill,options.from),under:null,colors:options.colors,tune:options.tune,work,change:()=>set(true)}))return work;
          setTimeout(()=>set(true),520)
        }
        return <div ref={host} style={{display:"flex",flexDirection:"column",justifyContent:"center",alignItems:"center",gap:60,width:680,height:600,background:done?"#142842":"#ececee"}}>
          <div style={{height:80,width:348,borderRadius:24,background:done?"#ffc15b":"#2997ff"}}/>
          {done ? <div style={{height:96,width:96,borderRadius:48,background:"#36ddb1"}}/> :
            <GlassSlideToConfirm className="max-w-64" size="xl" fill={false} pendingLabel="Opening" successLabel="Opened" onConfirm={confirm}>Open</GlassSlideToConfirm>}
          <div style={{height:80,width:348,borderRadius:24,background:done?"#2997ff":"#ffc15b"}}/>
        </div>
      }`);
  }
  if(counter){
    fs.writeFileSync(path.join(staticDir,"counter.tsx"),`
      import React from "react";
      import {GlassCounter} from "@/components/liquid-glass/glass-counter";
      export default function Demo(){
        const [value,change]=React.useState(421);
        React.useLayoutEffect(()=>{window.__counter=change},[]);
        return <div style={{fontFamily:"Geist",fontSize:60,fontWeight:600,lineHeight:"72px",color:"#171717"}}>
          <GlassCounter value={value} follow={location.search==="?counter-follow"} locales="en-US" />
        </div>
      }`);
  }
  if(arrival){
    const source=fs.readFileSync(path.join(src,"docs/demos/glass-search-basic.tsx"),"utf8");
    const view=source.replace("<GlassSearch label=", "<GlassSearch arrive label=");
    if(source===view)throw Error("Missing search demo");
    fs.writeFileSync(path.join(staticDir,"arrival.tsx"),view);
  }
  // Run the actual development route in isolation. Only the router and
  // locale are supplied here. The card and wave driver are the upstream code.
  if(waves) {
    const source=fs.readFileSync(path.join(src,"routes","{-$locale}","wave-lab.tsx"),"utf8");
    const view=source.replace("import { createFileRoute, notFound } from '@tanstack/react-router'",
      "const createFileRoute=()=>settings=>({useRouteContext:()=>({locale:'en'})});export default WaveLab;");
    if(source===view)throw Error("Missing wave lab router import");
    fs.writeFileSync(path.join(staticDir,"wave-lab.tsx"),view);
  }
  // The tuner belongs to a development-only route. Pull the three original
  // stage components out verbatim, excluding router imports and editor UI.
  if(tuner) {
    const source=fs.readFileSync(path.join(src,"site/glass-tuner.tsx"),"utf8");
    const part=(from,to)=>{
      const start=source.indexOf(from),end=source.indexOf(to,start+1);
      if(start<0||end<0)throw Error("Missing original tuner source: "+from);
      return source.slice(start,end);
    };
    const view=[part("import { HugeiconsIcon","import { NumberPop"),part("type Tone =","const label ="),
                part("const colours =","export function GlassTuner"),`
      export default function Playground(){
        const which=location.search.slice(1);
        const theme=document.documentElement.dataset.theme;
        const card={...DEFAULTS,...GLISSE,frostedRadius:32};
        const inverse={size:180,depth:0.8,bend:-0.7,dispersion:2.1,zoom:1.08,blur:0.5};
        return <div style={{width:600}}>
          {which==="tune-card" ? <Stage tuning={card} tone={card[theme]}/> :
           which==="tune-dialog" ? <DialogStage tuning={DIALOG_DEFAULTS} tone={DIALOG_DEFAULTS[theme]} dim={DIM} words={COPY.en}/> :
           <LensStage lens={which==="tune-reverse" ? inverse : LENS_DEFAULTS} label={COPY.en.lensLabel}/>}
        </div>
      }`].join("\n");
    fs.writeFileSync(path.join(staticDir,"tune.tsx"),view);
  }
  const entry = [
    "import React from 'react'",
    "import {createRoot} from 'react-dom/client'",
    "import {GlassStyles,setGlassTempo} from '@/components/liquid-glass'",
    "if (location.hash === '#quick') setGlassTempo('quick')",
    ...names.map((name,i) => "import Component"+i+" from '@/docs/demos/"+name+"'"),
    "const examples = {"+names.map((name,i) => JSON.stringify(name)+":Component"+i).join(",")+"}",
    ...variants.map((name,i) => "import Lab"+i+" from './lab-"+name+"'"),
    ...variants.map((name,i) => "examples['lab-"+name+"']=Lab"+i),
    ...(waves?["import WaveLab from './wave-lab'","examples['glass-wave-lab-basic']=WaveLab"]:[]),
    ...(tuner?["import Tuner from './tune'","if(location.search.startsWith('?tune-'))examples[location.search.slice(1)]=Tuner"]:[]),
    ...(counter?["import Counter from './counter'","examples['counter-follow']=Counter","examples['counter-forward']=Counter"]:[]),
    ...(landing?["import Landing from './landing'","examples['landing']=Landing","examples['landing-still']=Landing"]:[]),
    ...(swap?["import Swap from './swap'","examples['swap']=Swap"]:[]),
    ...(arrival?["import Arrival from './arrival'","examples['glass-search-arrival']=Arrival"]:[]),
    "const Demo = examples[location.search.slice(1)]",
    "const root = createRoot(document.getElementById('app'))",
    "const show = () => root.render(<><GlassStyles/><Demo/></>)",
    "if(location.hash==='#entry')window.__glassMount=show;else show()",
  ].join("\n");
  esbuild.buildSync({stdin: {contents:entry,resolveDir:staticDir,loader:"tsx"}, outfile:path.join(staticDir,"bundle.js"), bundle:true, alias:{"@":src}, jsx:"automatic", nodePaths:[modules], define:{"process.env.NODE_ENV":'"production"',"import.meta.env.DEV":"false"}});
  // Resolve Tailwind relative to the installed verification tools.
  const css = fs.readFileSync(path.join(src,"styles.css"),"utf8").replace("'tailwindcss'", JSON.stringify(path.join(modules,"tailwindcss/index.css")));
  fs.writeFileSync(path.join(staticDir,"input.css"),css);
  execFileSync(path.join(modules,".bin/tailwindcss"), ["-i","input.css","-o","styles.css","--minify"],{cwd:staticDir,stdio:"inherit"});
  // Supply the published docs' typefaces from the SwiftPM resources so
  // the reference page is reproducible with browser networking disabled.
  const fonts=path.join(__dirname,"..","Sources","LiquidGlass","Fonts");
  const faces=[["Geist","Geist"],["Geist Mono","GeistMono"],["Cal Sans","CalSans"]].map(([family,file])=>{
    fs.copyFileSync(path.join(fonts,file+".ttf"),path.join(staticDir,file+".ttf"));
    return "@font-face{font-family:'"+family+"';font-style:normal;font-weight:100 900;src:url('./"+file+".ttf') format('truetype')}";
  }).join("");
  const html = '<!doctype html><html lang="en" data-theme="'+(dark?"dark":"light")+'"><head><meta charset="utf-8"><link rel="stylesheet" href="styles.css"><style>'+faces+'</style></head><body style="background:var(--stage)"><div id="app" style="height:100vh;display:flex;align-items:center;justify-content:center;"></div><script src="bundle.js"></script></body></html>';
  fs.writeFileSync(path.join(staticDir,"index.html"), html);
  return names;
}
async function reference() {
  const names = build();
  fs.mkdirSync(destination,{recursive:true});
  const browser = await chromium.launch({channel:"chrome",headless:true,args:["--enable-webgl","--no-first-run","--force-color-profile=srgb"]});
  try {
    const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:scale,offline:true,locale:"en-US",colorScheme:dark?"dark":"light"});
    // Match the native gallery's clock, leaving animation timers and rAF live.
    await page.clock.setFixedTime(new Date(2026,11,12,9,41,0));
    const errors=[];
    page.on("pageerror",err=>errors.push(err.message));
    const url=pathToFileURL(path.join(staticDir,"index.html")).href;
    const controls={};
    for (const name of names.filter(n=>filter.includes("all")||filter.includes(n))) {
      await page.goto(url+"?"+name);
      await page.evaluate(async()=>{await document.fonts.load('500 15px Geist');await document.fonts.ready});
      await page.waitForTimeout(name.includes("date-reel")?5000:/action-button|carousel|sweep-basic/.test(name)?1750:710);
      controls[name]=await page.evaluate(()=>[...document.querySelectorAll("button,input,[role='button'],[role='slider'],[role='tab']")].map(el=>{
        const {x,y,width,height}=el.getBoundingClientRect();
        return {label:el.getAttribute("aria-label")||el.innerText,x,y,width,height};
      }));
      if(errors.length) throw new Error(name+" "+errors.join("\n"));
      await page.screenshot({path:path.join(destination,name+".png")});
      console.log("Captured "+name);
    }
    fs.writeFileSync(path.join(destination,"controls.json"),JSON.stringify(controls,null,2));
  } finally { await browser.close(); }
}
if (require.main === module) reference().catch(e=>{ console.error(e); process.exitCode=1; });
module.exports={build,staticDir,output,root};

