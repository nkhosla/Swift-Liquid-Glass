const {chromium}=require("playwright-core")
const dir=require("./reference.cjs").staticDir;
const url=require('node:url').pathToFileURL(dir+'/index.html').href
;(async()=>{
let browser=await chromium.launch({channel:'chrome',headless:true,args:['--enable-webgl','--force-color-profile=srgb']})
try{
for(let [demo,x,y] of [['glass-tabs-basic',446,366],['glass-tabs-icons',248,376],['glass-tabs-vertical',235,366]]) {
const page=await browser.newPage({viewport:{width:680,height:600},deviceScaleFactor:2,offline:true})
await page.goto(url+'?'+demo)
await page.waitForSelector('[role=radio]')
await page.waitForTimeout(700)
console.log(demo)
await page.mouse.move(x,y)
await page.evaluate(()=>{window.observed=[];window.now=performance.now();window.states=()=>{let opt=document.querySelector('[role=radio][aria-checked=true]');return opt.getAttribute('aria-label')||opt.innerText};let sampled='';window.timer=setInterval(()=>{let state=window.states();if(sampled!==state){sampled=state;window.observed.push([Math.round(performance.now()-window.now),'selected',state])}},8);for(let name of ['pointerdown','mousedown','pointerup','mouseup','click'])window.addEventListener(name,e=>window.observed.push([Math.round(performance.now()-window.now),name,window.states()]),true)})
for(let hold of [43,125,530]) {await page.mouse.down();await page.waitForTimeout(hold);await page.mouse.up();await page.waitForTimeout(550);await page.mouse.move(x==446?378:x==248?334:x,y==366 && x==235?276:y)}
console.log(await page.evaluate(()=>window.observed))
await page.close()
}
}finally{await browser.close()}
})()
