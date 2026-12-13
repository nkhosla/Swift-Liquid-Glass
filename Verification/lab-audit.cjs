// Compare literal slider ranges with the controls compiled into the native gallery.
// No app or library code reads, compiles or executes the reference application.
"use strict";
const ts=require("typescript"), fs=require("node:fs"), path=require("node:path");
const root=path.resolve(process.argv[2]||"liquid-glass","src");
const routes=path.join(root,"routes/{-$locale}");
const ranges=require("./Output/ControlRanges.json");
const rows=[];
function readLab(file) {
  const lab=path.basename(file).split(".")[0].replace(/-lab$/,"").replace("-mirror-knobs","mirror");
  const tree=ts.createSourceFile(file,fs.readFileSync(file,"utf-8"),ts.ScriptTarget.Latest,true);
  const raw=t=>t.getText(tree);
  const number=t=>t===undefined?0:Number(raw(t).replaceAll("_",""));
  function visit(node,section) {
    const add=(key,min,max,step)=>{
      const line=tree.getLineAndCharacterOfPosition(node.getStart(tree)).line+1;
      rows.push({lab,section,key,min:number(min),max:number(max),step:number(step),line,file:path.basename(file)});
    };
    if(ts.isVariableDeclaration(node))section=raw(node.name);
    if(ts.isObjectLiteralExpression(node)){
      const f=Object.fromEntries(node.properties.filter(ts.isPropertyAssignment).map(p=>[raw(p.name),p.initializer]));
      if(f.key && ts.isStringLiteral(f.key) && f.max && f.step)add(f.key.text,f.min,f.max,f.step);
    }
    if(ts.isCallExpression(node)&&raw(node.expression)==="k"&&node.arguments.length>=4){
      const [key,min,max,step]=node.arguments;
      add(key.text,min,max,step);
    }
    if(ts.isJsxSelfClosingElement(node)&&["Knob","Slider"].includes(raw(node.tagName))){
      const arg=Object.fromEntries(node.attributes.properties.filter(ts.isJsxAttribute)
        .map(p=>[raw(p.name),p.initializer?.expression]));
      if(arg.max&&arg.step&&Number.isFinite(number(arg.max)))add(raw(arg.value),arg.min,arg.max,arg.step);
    }
    ts.forEachChild(node,t=>visit(t,section));
  }
  visit(tree);
}
for(const file of fs.readdirSync(routes).filter(x=>/-lab\.tsx$|-mirror-knobs\.ts$/.test(x)))readLab(path.join(routes,file));
readLab(path.join(root,"site/glass-tuner.tsx"));
function paths({lab,section,key}) {
  switch(lab) {
    case "mirror": case "cohesion": case "pull": case "light": case "menu":
      if(key.startsWith("scene."))return ["mirror."+key.slice(6)];
      return ["tuning."+lab+"."+key];
    case "card": return section==="LOOK"?["card.light."+key,"card.dark."+key]:["card."+key];
    case "carousel":
      return [{edge:"carousel.edge",blur:"carousel.blur",size:"slideSize"}[key]??"bend."+key];
    case "select": case "popover":
      if(section==="GLOW_KNOBS") {
        const profiles=lab==="select"?["wide","small"]:["morph","morphSmall"];
        return profiles.map(profile=>"tuning.glow."+profile+"."+key);
      }
      return ["tuning."+(lab==="select"?"stretch":"morph")+"."+key];
    case "search": {
      const [group,name]=key.split(".");
      const prefix={bud:"tuning.buds",body:"tuning.buds.body",in:"tuning.buds.merge",out:"tuning.buds.out",
        open:"search.opening",close:"search.closing",field:"search",glass:"searchGlass"}[group];
      return [prefix+"."+(name==="arriveMs"?"arriveDuration":name.replace(/Ms$/,""))];
    }
    case "sweep":return ["sweep."+key];
    case "toast":
      if(key.startsWith("values."))return [{"values.tint":"toastTint","values.blur":"toastBlur","values.arrive.haze":"toast.haze"}[key]];
      if(section==="FROST")return ["toast.header."+key];
      if(section==="GOING")return ["toast.leave"+key[0].toUpperCase()+key.slice(1)];
      if(section==="COMING")return [(["wait","from"].includes(key)?"toast.":"toast.arrival.")+key];
      return ["toast.gather."+(key==="in"?"attack":key)];
    case "wave":
      return key==="still ?? 0"?["wave.scrub"]:["labCenter."+key,"labEdge."+key,"sweep.wave."+key,"center."+key];
    case "glass-tuner":
      return [(section==="LENS"?"lens.":"panel.")+key];
    default:throw Error("Unmapped lab "+lab);
  }
}
const failures=[],mapped=[];
for(const row of rows){
  const scale=row.lab==="search"&&(/Ms$/.test(row.key)||row.key==="field.layersAfter")?0.001:1;
  const required=[row.min*scale,row.max*scale,row.step*scale];
  if(!required.every(Number.isFinite))throw Error("Check upstream slider at "+JSON.stringify(row));
  for(const id of paths(row)){
    const original=row.file+":"+row.line+" "+row.key;
    const native=ranges[id];
    const [min,max,step]=required;
    if(!native || native[0]>min+1e-8 || native[1]<max-1e-8 || native[2]>step+1e-8){
      failures.push(original+" → "+id+" needs "+required+"; found "+(native??"no control"));
    }
    mapped.push({original,id,required,native});
  }
}
if(failures.length)throw Error(failures.length+" range discrepancies\n"+failures.join("\n"));
if(rows.length<332)throw Error("Unexpected slider inventory");
fs.writeFileSync(path.join(__dirname,"Output/ControlCoverage.json"),JSON.stringify(mapped,null,2));
console.log("Checked",rows.length,"numeric controls in the reference labs and tuner against",mapped.length,"native settings.");
