// Run the published counter with a minimal set of hooks and a cell-style
// recorder. Time and input values come from the test. The upstream module
// owns all of the turning, retargeting, digit placement and landing math.
"use strict";
const fs=require("node:fs"),path=require("node:path"),vm=require("node:vm");
const {transformSync}=require("esbuild");

function compare(root,dir){
  const source=fs.readFileSync(path.resolve(root,"src/components/liquid-glass/glass-counter.tsx"),"utf8");
  const js=transformSync(source,{loader:"tsx",jsx:"automatic",format:"cjs"}).code;
  const runs=JSON.parse(fs.readFileSync(path.join(dir,"counterTrace.json"),"utf8"));
  const cell=()=>({style:{},appendChild(){},replaceChildren(){}});
  const stats={cases:runs.length,frames:0,columns:0,cells:0,fields:0,max:{}};
  const limits={position:1e-7,total:1e-7,done:0,y:0.0050001,scale:0.00005001,blur:0.0050001,opacity:0.0005001,z:0};
  let label="";
  function check(k,a,b){
    const diff=Math.abs(a-b);
    stats.max[k]=Math.max(stats.max[k]||0,diff);
    stats.fields++;
    if(!Number.isFinite(diff)||diff>limits[k])throw Error(label+" "+k+" Swift "+a+" vs TS "+b);
  }
  for(const run of runs){
    let now=0,frame,refIndex,index=0;
    const refs=[];
    const react={
      useRef(initial){const i=refIndex++;return refs[i]??={current:i===0?cell():initial}},
      useEffect(fn){fn()}
    };
    const context={
      module:{exports:{}},performance:{now:()=>now},document:{createElement:cell},
      matchMedia:()=>({matches:false}),getComputedStyle:()=>({fontSize:run.em+"px"}),
      require(id){
        if(id==="react")return react;
        if(id==="react/jsx-runtime")return {jsx(){},jsxs(){}};
        throw Error("Unknown dependency "+id)
      },
      requestAnimationFrame(f){frame=f;return 1},
      cancelAnimationFrame(){frame=undefined}
    };
    vm.runInNewContext(js,context,{timeout:3000});
    const show=context.module.exports.GlassCounter;
    for(const sample of run.frames){
      stats.frames++;
      while(index<run.changes.length&&run.changes[index][0]<=sample.ms){
        now=run.changes[index][0];refIndex=0;
        show({value:run.changes[index][1],follow:run.follow,locales:"en-US"});
        index++;
      }
      now=sample.ms;
      const callback=frame;frame=undefined;
      if(callback)callback();
      const columns=refs[2].current.cols.slice().reverse();
      if(columns.length!==sample.columns.length)throw Error("column count");
      for(let n=0;n<columns.length;n++){
        stats.columns++;
        const col=columns[n];
        const [state,...shown]=sample.columns[n];
        label="Counter "+run.em+"pt "+run.hz+" Hz "+now.toFixed(3)+" ms column "+n;
        check("position",state[0],col.pos);
        check("total",state[1],col.total);
        check("done",state[2],Number(col.done));
        for(let i=0;i<10;i++){
          const style=col.cells[i].style;
          const c=shown.find(row=>row[0]===i);
          check("opacity",c?.[4]??0,Number(style.opacity));
          if(!c)continue;
          stats.cells++;
          const [y,scale]=style.transform==="none"?[0,1]:style.transform.match(/-?\d+(\.\d+)?/g).map(Number);
          const blur=style.filter==="none"?0:Number(style.filter.match(/\d+(\.\d+)?/)[0]);
          check("y",c[1],y);check("scale",c[2],scale);check("blur",c[3],blur);
          check("z",c[5],Number(style.zIndex));
        }
      }
    }
  }
  if(stats.cases!==16||stats.frames!==7200||stats.cells<stats.columns)throw Error("counter coverage");
  return stats;
}
module.exports=compare;
if(require.main===module)console.log(compare(process.argv[2],path.join(__dirname,"Output")));
