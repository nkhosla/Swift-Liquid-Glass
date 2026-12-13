// Capture interactive reference frames offline. Gesture times are relative
// to the first frame, in ms. Input and capture use the same monotonic clock.
const fs=require("node:fs");
const path=require("node:path");
const {pathToFileURL}=require("node:url");
const {setTimeout:wait}=require("node:timers/promises");
const {chromium}=require("playwright-core");
const {build,staticDir,output}=require("./reference.cjs");
const filter=(process.env.GLASS_MOTION||"all").split(",");
const interval=Number(process.env.GLASS_INTERVAL||41.6667);
if(!Number.isFinite(interval)||interval<16)throw Error("GLASS_INTERVAL must be at least 16 ms");
const scripts=process.argv.includes("--touch")?require("./touch.cjs").select():require("./gestures.json").filter(s=>filter.includes("all")||filter.includes(s.name));
const mkdir=dir=>fs.mkdirSync(dir,{recursive:true});
const round=n=>Math.round(n*1000)/1000;
async function capture() {
  if(!scripts.length)throw Error("Unknown gesture");
  build({labs:scripts.some(s=>s.lab),waves:scripts.some(s=>s.card),tuner:scripts.some(s=>s.tuner),arrival:scripts.some(s=>s.arrival),counter:scripts.some(s=>s.counter),swap:scripts.some(s=>s.swap),landing:scripts.some(s=>s.landing)});
  const browser=await chromium.launch({channel:"chrome",headless:true,args:["--force-device-scale-factor=2","--enable-webgl","--no-first-run","--force-color-profile=srgb"]});
  const html=fs.readFileSync(path.join(staticDir,"index.html"),"utf8");
  try {
    for(const script of scripts) {
      const dir=path.join(output,"motion-reference",script.name);
      mkdir(dir);
      const page=await browser.newPage({viewport:script.touch?{width:402,height:874}:{width:680,height:600},hasTouch:!!script.touch,deviceScaleFactor:2,offline:true,locale:"en-US",
        colorScheme:script.dark?"dark":"light",reducedMotion:script.reduced?"reduce":"no-preference"});
      let errors=[];
      page.on("pageerror",err=>errors.push(err.message));
      const file=path.join(staticDir,"motion.html");
      fs.writeFileSync(file,html.replace(/data-theme="[^"]*"/,'data-theme="'+(script.dark?'dark':'light')+'"'));
      // Keep native momentum scrolling on its real clock. Only one touch
      // example depends on the calendar value for the content it displays.
      if(!script.touch||script.demo==="glass-date-reel-basic")
        await page.clock.setFixedTime(new Date(2026,11,12,9,41,0));
      await page.goto(pathToFileURL(file).href+"?"+(script.lab?"lab-":"")+(script.arrival?"glass-search-arrival":script.tuner||script.counter||script.landing||script.swap?script.name:script.demo)+(script.entry?"#entry":script.quick?"#quick":""));
      await page.evaluate(async()=>{await document.fonts.load('500 15px Geist');await document.fonts.ready});
      if(script.card) {
        // Center only the 380 × 386 card. The settings sidebar is replaced
        // with native tuning controls in the app, outside this comparison.
        await page.addStyleTag({content:"main{padding:0!important}main>aside{display:none!important}main>section{margin:0!important;width:680px;height:600px}"});
        const where={center:"Center",bottom:"Vertical",left:"Horizontal"}[script.card];
        await page.locator("aside button").filter({hasText:new RegExp("^"+where+"$")}).evaluate(el=>el.click());
        const bounds=await page.locator("[data-wave-card]").boundingBox();
        if(!bounds||bounds.x!==150||bounds.y!==107||bounds.width!==380||bounds.height!==386)throw Error("Lab card "+JSON.stringify(bounds));
      }
      await wait(script.settle);
      const screen=await page.context().newCDPSession(page);
      const [width,height]=script.viewport||[680,600];
      await screen.send("Emulation.setDeviceMetricsOverride",{width,height,deviceScaleFactor:2,mobile:false});
      const touch=script.touch?screen:null;
      const delivered=[];
      // Record passive DOM input independently of the event requests. Chrome
      // can merge several points into one pointermove before the handler runs.
      await page.evaluate(()=>{
        window.__glassEvents=[];
        for(const kind of ["pointerdown","pointermove","pointerup","pointercancel","keydown","keyup"])
          document.addEventListener(kind,event=>{
            const time=performance.now();
            const sample="key" in event?{key:event.key}:{x:event.clientX,y:event.clientY};
            window.__glassEvents.push({type:event.type,received:time,...sample});
          },{capture:true,passive:true});
      });
      // Pick the shortest round trip to estimate the offset between the
      // browser and driver clocks, retaining the uncertainty for the report.
      let delay=Infinity,offset;
      for(let i=0;i<5;i++){
        const send=performance.now();
        const browserNow=await page.evaluate(()=>performance.now());
        const end=performance.now();
        if(end-send<delay){delay=end-send;offset=(end+send)/2-browserNow}
      }
      const stamps=[],start=performance.now();
      const now=()=>performance.now()-start;
      const fire=async()=>{
        const sent=[];
        for(const e of script.events) {
          if(e.at>now())await wait(e.at-now());
          delivered.push({...e,actual:round(now())});
          if(e.type==="mount"){
            await page.evaluate(()=>{
              window.__glassEvents.push({type:"mount",received:performance.now(),x:0,y:0});
              window.__glassMount();
            });
          }
          else if(touch) {
            const type={down:"touchStart",move:"touchMove",up:"touchEnd"}[e.type];
            // CDP preserves command order. Waiting for a paint acknowledgement
            // on every move would consume the pause at the end of a fast drag.
            sent.push(touch.send("Input.dispatchTouchEvent",{type,touchPoints:e.type==="up"?[]:[{x:e.x,y:e.y,id:1}]})
              .catch(error=>errors.push(error.message)));
          }
          else if(e.type==="number"){
            await page.evaluate(value=>{
              window.__glassEvents.push({type:"number",received:performance.now(),value,x:0,y:0});
              window.__counter(value);
            },e.value);
          }
          else if(e.type==="keyDown")await page.keyboard.down(e.key);
          else if(e.type==="keyUp")await page.keyboard.up(e.key);
          else if(e.type==="down"){await page.mouse.move(e.x,e.y);await page.mouse.down()}
          else if(e.type==="up")await page.mouse.up();
          else if(e.type==="key")await page.keyboard.press(e.key);
          else await page.mouse.move(e.x,e.y);
        }
        await Promise.all(sent);
      };
      const record=async()=>{
        let next=0;
        while(next<=script.duration) {
          if(next>now())await wait(next-now());
          const filename=String(stamps.length).padStart(4,"0")+".png";
          stamps.push({filename,target:round(next),actual:round(now())});
          // Match the compositor and viewport scales. Temporarily resizing
          // the surface for a screenshot can cancel a native scroll gesture.
          const {data}=await screen.send("Page.captureScreenshot",{format:"png",optimizeForSpeed:true});
          const png=Buffer.from(data,"base64");
          if(png.readUInt32BE(16)!==width*2||png.readUInt32BE(20)!==height*2)
            throw Error(script.name+" motion capture dimensions "+png.readUInt32BE(16)+"×"+png.readUInt32BE(20)+" at "+filename+" expected "+width*2+"×"+height*2);
          await fs.promises.writeFile(path.join(dir,filename),png);
          next+=interval;
          while(next<now()-interval)next+=interval;
        }
      };
      await Promise.all([fire(),record()]);
      if(errors.length)throw Error(script.name+": "+errors.join("\n"));
      fs.writeFileSync(path.join(dir,"frames.json"),JSON.stringify(stamps,null,2));
      fs.writeFileSync(path.join(dir,"events.json"),JSON.stringify(delivered,null,2));
      const input=await page.evaluate(()=>window.__glassEvents);
      const received=input.map(e=>({...e,received:round(e.received+offset-start)}));
      fs.writeFileSync(path.join(dir,"received.json"),JSON.stringify({uncertainty:round(delay/2),received},null,2));
      await page.close();
      console.log("Recorded "+script.name+" with "+stamps.length+" frames");
    }
  } finally {await browser.close()}
}
capture().catch(err=>{console.error(err);process.exitCode=1});

