// Operate the original step() and read the intermediate values of write().
// Only DOM assignments, artwork, pointer capture and the async operation are
// stubbed. The drag goals, spring integration and drawn geometry are upstream.
"use strict";
const fs=require("node:fs"),path=require("node:path"),vm=require("node:vm");
const {transformSync}=require("esbuild"),ts=require("typescript");
function compare(root,dir) {
  const read=name=>ts.createSourceFile(name,fs.readFileSync(path.resolve(root,"src/components/liquid-glass",name),"utf8"),
    ts.ScriptTarget.Latest,true);
  const engine=read("engine.ts"),source=read("glass-slide-to-confirm.tsx");
  function declarations(tree,keys){
    const code={};
    for(const s of tree.statements) {
      if(ts.isFunctionDeclaration(s)&&keys.includes(s.name?.text)) code[s.name.text]=s.getText(tree).replace(/^export /,"");
      if(ts.isVariableStatement(s))for(const n of s.declarationList.declarations)
        if(keys.includes(n.name.text))code[n.name.text]="const "+n.getText(tree)+";";
    }
    for(const key of keys)if(!(key in code))throw Error("Missing declaration "+key);
    return keys.map(k=>code[k]).join("\n");
  }
  const exported=declarations(engine,["SPRINGS","clamp","lerp","smooth","stepSpring"]);
  const settings=declarations(source,[
    "STRETCH_W","STRETCH_H","TAIL","BULGE","BULGE_REACH","BULGE_SPEED","MEMBRANE","RUBBER_TRACK",
    "OVERFLOW","WALL_GIVE","SQUASH_RATE","SQUASH","SQUASH_TALL","FILL_BULGE","FILL_SHOWN","HOLD_SECONDS",
    "SPIN_AT","SPIN","DISSOLVE","MORPH","SWAP","REFORM","REOPEN","POP","POP_KICK_X","POP_KICK_Y","DRAWN","DRAW","HOME"
  ]);
  const pieces={};
  function visit(n){
    if(ts.isVariableDeclaration(n)&&["write","step"].includes(n.name.text)&&ts.isArrowFunction(n.initializer))
      pieces[n.name.text]=n.initializer;
    ts.forEachChild(n,visit);
  }
  visit(source);
  const geometry=pieces.write.body.statements.filter(s=>{
    if(ts.isVariableStatement(s))return true;
    if(!ts.isExpressionStatement(s)||!ts.isBinaryExpression(s.expression))return false;
    return ["shown","stretchX","stretchY"].includes(s.expression.left.getText(source));
  }).map(s=>s.getText(source)+";").join("\n");
  const names=["x","tail","press","swell","collapse","spin","dissolve","morph","swap","popX","popY"];
  const dimensions=["p","off","squash","at","tailAt","shift","speed","lead","stretch","stretchX","stretchY","amp","show","+fade"];
  const lines=[
    exported,settings,
    "result = runs.map(({height:h,width:W,frames,hz,still,custom})=>{",
    "const travel=W-h, d=h-8, pad=4, ink=!custom, engine=null, root={dataset:{},style:{}}, live={current:{fill:true}};",
    "let shown,stretchX,stretchY,drawn,lensOn,locked,arrived,homing,dragGoal,input,greeted=false;",
    "let hold=0,reopening=false,shimmering=false,nudged=false;",
    ...names.map(k=>"const "+k+"={x:0,v:0};"),
    "if(!still)x.v=8*d;",
    "const stopLens=()=>{lensOn=false;press.x=press.v=0},syncShimmer=()=>{};",
    "const write=()=>{",geometry,"drawn=["+dimensions.join(",")+"];};",
    "const step="+pieces.step.getText(source)+";",
    "return frames.map(f=>{",
    "input=f.drag===undefined?'none':'drag';dragGoal=f.drag;homing=f.home;live.current.state=f.status;",
    "lensOn=!f.hint&&!still;locked=arrived=f.status!=='idle';step(1/hz,still);",
    "return {springs:["+names.join(",")+"].flatMap(s=>[s.x,s.v]),geometry:drawn};",
    "})});"
  ];
  const runs=JSON.parse(fs.readFileSync(path.join(dir,"slideTrace.json"),"utf8"));
  const context={runs};
  vm.runInNewContext(transformSync(lines.join("\n"),{loader:"ts"}).code,context,{timeout:12000});
  const stats={cases:runs.length,frames:0,fields:0,max:0,opacity:0};
  for(const [run,r] of runs.entries()){
    for(const [frame,f] of r.frames.entries()){
      stats.frames++;
      for(const key of ["springs","geometry"]){
        const ref=context.result[run][frame][key];
        if(ref.length!==f[key].length)throw Error("Invalid "+key+" count");
        for(const [i,value] of f[key].entries()){
          const label=key==="geometry"?dimensions[i]:names[i>>1]+(i%2?".v":".x");
          const diff=Math.abs(value-ref[i]);
          const opacity=label==="+fade";
          stats.fields++;
          if(opacity)stats.opacity=Math.max(diff,stats.opacity);
          else stats.max=Math.max(diff,stats.max);
          if(!Number.isFinite(diff)||diff>(opacity?0.0005001:1e-7))
            throw Error("Run "+run+", frame "+frame+" "+label+" Swift "+value+" vs TS "+ref[i]);
        }
      }
    }
  }
  if(stats.cases!==16||stats.frames!==7200)throw Error("Confirmation slider coverage");
  return stats;
}
module.exports=compare;
if(require.main===module)console.log(compare(process.argv[2],path.join(__dirname,"Output")));
