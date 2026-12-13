// Check the portable report directly from disk, with network access disabled.
"use strict";
const path = require("node:path");
const {pathToFileURL}=require("node:url");
const {chromium}=require("playwright-core");
const assert=require("node:assert/strict");
const root=path.join(__dirname,"Evidence","index.html"), url=pathToFileURL(root).href;
async function main(){
  const browser=await chromium.launch({channel:"chrome",headless:true});
  try {
    const page=await browser.newPage({offline:true,viewport:{width:1430,height:892},reducedMotion:"reduce"});
    page.setDefaultTimeout(6000);
    const errors=[];
    page.on("pageerror",err=>{errors.push(err.toString());console.error(err)});
    page.on("request",r=>{if(!r.url().startsWith("file:"))errors.push(r.url())});
    const shot=async name=>page.screenshot({path:path.join(__dirname,"Output","report-"+name+".png")});
    await page.goto(url+"#scenes/glass-card-widgets/mac/light/pair");
    await page.waitForSelector(".art img");
    assert.equal(await page.locator("#entries button").count(),56);
    await shot("desktop");
    await page.click('[data-target="ios"]');
    await page.click('[data-target="dark"]');
    await page.click('[data-target="map"]');
    assert.equal(await page.locator(".art img").count(),3);
    await shot("heat");
    await page.click('[data-target="ios3"]');
    assert.match(await page.locator("#eyebrow").textContent(),/3×/);
    assert.ok((await page.locator(".art img").first().getAttribute("src")).includes("ios3-dark/"));
    assert.equal(await page.locator("#entries button").count(),56);
    if (await page.locator('[data-target="ipad"]').count()) {
      await page.click('[data-target="ipad"]');
      assert.match(await page.locator("#eyebrow").textContent(),/iPadOS 2×/);
      assert.ok((await page.locator(".art img").first().getAttribute("src")).includes("ipad-dark/"));
      await shot("tablet");
    }
    await page.click('[data-target="wipe"]');
    await page.locator(".wipe input").focus();
    await page.keyboard.press("ArrowRight");
    assert.equal(await page.locator(".wipe input").inputValue(),"51");
    await page.click("#next");
    await page.fill("#filter","date reel");
    assert.equal(await page.locator("#entries button").count(),1);
    await page.click('[data-target="shaders"]');
    assert.equal(await page.locator("#entries button").count(),84);
    await page.click('[data-target="driver"]');
    assert.equal(await page.locator("#entries button").count(),12);
    assert.match(await page.locator("#summary").textContent(),/12 wave driver/);
    await shot("wave");
    await page.click('[data-target="isolated"]');
    assert.equal(await page.locator("#entries button").count(),72);
    assert.match(await page.locator("#summary").textContent(),/72 isolated shader/);
    await page.click('[data-target="motion"]');
    assert.equal(await page.locator("#entries button").count(),require("./gestures.json").length+require("./touch.json").length);
    await page.waitForFunction(()=>document.querySelector("video").readyState>=2);
    await page.click("#plus");await page.click("#plus");
    await page.waitForFunction(()=>document.querySelector("video").currentTime>0.06);
    await page.selectOption("#speed","0.5");
    assert.equal(await page.locator("video").evaluate(v=>v.playbackRate),0.5);
    await page.click('#entries [data-id="pay"]');
    await page.locator("video").evaluate(async v=>{
      v.pause();v.currentTime=0.75;
      await new Promise(resolve=>v.addEventListener("seeked",resolve,{once:true}));
    });
    await shot("motion");
    await page.click('[data-layout="wipe"]');
    const video=page.locator("video");
    assert.equal(await video.evaluate(v=>v.currentTime),0.75);
    assert.equal(await video.evaluate(v=>v.paused),true);
    assert.ok(await page.locator(".film.overlay canvas").isVisible());
    await page.locator("#filmDivider").fill("36");
    assert.equal(await page.locator(".film .wipe").evaluate(e=>e.style.getPropertyValue("--percent")),"36%");
    await shot("film-wipe");
    await page.click('[data-layout="delta"]');
    assert.ok(await page.locator(".film.delta canvas").isVisible());
    assert.ok(await page.locator("#filmDivider").isHidden());
    await page.locator("#movieFrame").fill("9");
    await page.waitForFunction(()=>Math.abs(document.querySelector("video").currentTime-.375)<.003);
    await page.waitForFunction(()=>!document.querySelector("video").seeking);
    await shot("film-difference");
    await page.click("#filmPlay");
    await page.waitForFunction(()=>!document.querySelector("video").paused);
    await page.click("#filmPlay");
    assert.equal(await video.evaluate(v=>v.paused),true);
    await page.click('[data-layout="pair"]');
    assert.equal(await video.evaluate(v=>v.controls),true);
    const inspectTime=async(expected,platform)=>{
      await page.click(".timing summary");
      assert.equal(await page.locator(".timing table").first().locator("tbody tr").count(),expected);
      assert.equal(await page.locator(".timing table").first().locator("th").last().textContent(),platform);
      const times=await page.locator(".timing table").first().locator("tbody td:not(:first-child)").allTextContents();
      assert.ok(await page.locator(".timing table").last().locator("tbody tr").count()>0);
      assert.ok(times.every(s=>/^\d+$/.test(s)));
      await page.click(".timing summary");
    };
    await inspectTime(require("./gestures.json").find(s=>s.name==="pay").events.length,"macOS");
    await page.click('[data-target="ios"]');
    assert.equal(await page.locator("#entries button").count(),require("./touch.json").length);
    await page.click('#entries [data-id="touch-slider"]');
    await page.waitForFunction(()=>document.querySelector("video").readyState>=2);
    assert.equal(await page.locator(".legend span").last().textContent(),"iOS");
    await page.locator("video").evaluate(async v=>{
      v.currentTime=.63;
      await new Promise(resolve=>v.addEventListener("seeked",resolve,{once:true}));
    });
    assert.match(await page.locator("#event").textContent(),/Touch.*iOS/);
    await shot("touch");
    await inspectTime(await page.evaluate(()=>EVIDENCE.run.find(s=>s.name==="touch-slider").events.length),"iOS");
    await page.getByRole("button",{name:/View scene/}).click();
    assert.equal(await page.locator('[data-target="ios"]').getAttribute("aria-pressed"),"true");
    await page.getByRole("button",{name:/▷ Motion/}).click();
    assert.equal(await page.locator(".legend span").last().textContent(),"iOS");
    await page.click("#method");await page.click("#close");
    await page.setViewportSize({width:390,height:844});
    await page.emulateMedia({colorScheme:"dark"});
    await page.click('[data-target="scenes"]');
    await page.click('[data-target="pair"]');
    await page.selectOption("#mobile","glass-button-link");
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth));
    await shot("mobile");
    if(!process.argv.includes("--quick")) {
      const count=await page.evaluate(async()=>{
        const files=[];
        for(const [key,batch] of Object.entries(EVIDENCE.scenes)){
          for(const r of batch.rows)files.push(["scenes/"+key+"/"+r.name+".png",r.crop.width*3+16,r.crop.height]);
        }
        for(const r of EVIDENCE.shaders){
          for(const ext of ["-web","","-delta"])files.push(["shaders/"+r.name+ext+".png",r.width,r.height]);
        }
        for (const [src,w,h] of files) {
          const img=new Image();img.src=src;
          await img.decode();
          if(img.naturalWidth!==w||img.naturalHeight!==h)throw Error(src+" dimensions");
        }
        for(const r of EVIDENCE.run){
          const v=document.createElement("video");
          v.muted=true;
          await new Promise((resolve,reject)=>{
            const timer=setTimeout(()=>reject(Error(r.name+" video timeout")),5000);
            v.onerror=()=>reject(Error(r.name+" video error"));
            v.onloadedmetadata=()=>{v.currentTime=v.duration*.63};
            v.onseeked=()=>{clearTimeout(timer);resolve()};
            v.src="motion/"+r.name+".mp4";v.load();
          });
          if(v.videoWidth!==r.width||v.videoHeight!==r.height||Math.abs(v.duration-r.samples/EVIDENCE.fps)>.01)throw Error("Wrong movie "+r.name);
          v.onerror=null;v.onloadedmetadata=null;v.removeAttribute("src");v.load();
        }
        return {images:files.length,videos:EVIDENCE.run.length};
      });
      console.log(count);
    }
    assert.deepEqual(errors,[]);
    console.log("Offline comparison viewer passed");
  } finally {await browser.close()}
}
main().catch(err=>{console.error(err);process.exitCode=1});
