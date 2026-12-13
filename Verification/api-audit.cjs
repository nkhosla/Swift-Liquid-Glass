// Inventory the directly declared props in the upstream source. The upstream
// docs also ship demos outside the package barrel. Cover those modules too.
const fs=require("node:fs"),path=require("node:path"),ts=require("typescript");
const root=path.resolve(process.argv[2]||"liquid-glass","src/components/liquid-glass");
const components={},files={};
const collect=(name,file,node,fields=new Set())=>{
  if(!node)return fields;
  if(ts.isTypeLiteralNode(node)||ts.isInterfaceDeclaration(node)){
    for(let p of node.members){
      if((ts.isPropertySignature(p)||ts.isMethodSignature(p))&&p.name){
        const key=p.name.text||p.name.getText(file);
        fields.add(key);
        // Include the members of nested records (e.g. optics.dark).
        if(p.type&&ts.isTypeLiteralNode(p.type))for(const sub of collect(name,file,p.type))fields.add(key+"."+sub);
        if(p.type&&ts.isArrayTypeNode(p.type)&&ts.isTypeLiteralNode(p.type.elementType))for(const sub of collect(name,file,p.type.elementType))fields.add(key+"[]."+sub);
      }
    }
  }else if(ts.isUnionTypeNode(node)||ts.isIntersectionTypeNode(node)){
    for(let t of node.types)collect(name,file,t,fields);
  }else if(ts.isParenthesizedTypeNode(node))collect(name,file,node.type,fields);
  return fields;
};
function inventory(filename){
  const file=ts.createSourceFile(filename,fs.readFileSync(path.join(root,filename),"utf8"),ts.ScriptTarget.Latest,true);
  const add=(name,node)=>{
    let set=collect(name,file,node,new Set(components[name]||[]));
    files[name]=filename;
    components[name]=[...set];
  };
  for(const n of file.statements){
    if(!n.modifiers?.some(m=>m.kind===ts.SyntaxKind.ExportKeyword))continue;
    const name=n.name?.text;
    if((ts.isTypeAliasDeclaration(n)||ts.isInterfaceDeclaration(n))&&
      (/^(?:Glass.*Props|(?:Switch|Checkbox|RangeSlider|Icon)Props)$/.test(name)||
       /^(?:Glass(?:Optics|TabOption|SearchLayer|SearchItem|SelectOption|ActionSweep)|GatherOptions|SweepOptions|SweepWave|WaveStyle)$/.test(name))){
      add(name.replace(/Props$/,""),n.type||n);
    }else if(ts.isFunctionDeclaration(n)&&name&&/^(?:Glass|Switch|Checkbox|RangeSlider|Icon)/.test(name)){
      add(name,n.parameters[0]?.type);
    }
  }
}
for(const file of fs.readdirSync(root,{recursive:true}).sort()){
  if(/^(?:glass-[\w-]+|controls\/\w+)\.tsx?$/.test(file))inventory(file);
}
// Include public records from the lower-level control renderer and standalone
// wave driver. The control engine and surface engine each use a different
// record named GlassOptics, so keep their namespaces distinct in the index.
function records(filename,requested){
  const file=ts.createSourceFile(filename,fs.readFileSync(path.join(root,filename),"utf8"),ts.ScriptTarget.Latest,true);
  for(const [original,alias] of Object.entries(requested)){
    const node=file.statements.find(n=>n.name?.text===original&&(ts.isTypeAliasDeclaration(n)||ts.isInterfaceDeclaration(n)));
    if(!node)throw Error(filename+" missing "+original);
    const name=alias||original;
    if(Object.hasOwn(components,name))throw Error("Duplicate inventory "+name);
    components[name]=[...collect(name,file,node.type||node)];
    files[name]=filename;
  }
}
records("dom-snapshot.ts",{DomSnapshotOptions:null});
records("engine.ts",{GlassLens:"SurfaceLens",GlassView:"SurfaceView",GlassEngine:"SurfaceEngine",Spring:"SurfaceSpring"});
records("controls/glass/physics.ts",{GlassOptics:"ControlOptics",LensState:null,Spring:"ControlSpring"});
records("controls/glass/runtime.ts",{GlassViewSpec:null,GlassViewStats:null,GlassViewHandle:null});
records("controls/glass/tokens.ts",{GlassTokens:null});
records("controls/glass/refractionMap.ts",{RefractionMap:null});
records("glass-gather.ts",{PageLean:null});
records("glass-wave-model.ts",{Palette:"WavePalette",Front:"WaveFront",Particle:"WaveParticle",Spot:"WaveSpot"});
records("glass-wave-renderer.ts",{DotBuffer:null,FrameOptions:"WaveFrameOptions",RendererOptions:"WaveRendererOptions"});
records("../../site/wave/wave.ts",{WaveOptions:null,Wave:null});
if(process.argv.includes("--list")){
  for(let [name,props] of Object.entries(components))console.log(name,props.join(" "));
  process.exit(0);
}

// Use the Swift symbol graph rather than internal implementation names. A
// row can represent an enum case, a binding, a builder or an environment
// modifier instead of a dedicated wrapper component.
const symbols=path.join(__dirname,"Output/symbols");
const graph=fs.readdirSync(symbols).filter(n=>n.startsWith("LiquidGlass")&&n.endsWith(".symbols.json"))
  .flatMap(n=>JSON.parse(fs.readFileSync(path.join(symbols,n))).symbols);
const members=new Map();
for(const s of graph) {
  if(s.pathComponents.length>=3) {
    const parent=s.pathComponents.slice(0,-1).join(".");
    if(!members.has(parent))members.set(parent,new Set());
    members.get(parent).add(s.pathComponents.at(-1).split("(")[0]);
  }
  const [raw,name]=s.pathComponents;
  const type=raw.split('(')[0];
  if(!members.has(type))members.set(type,new Set());
  const keys=members.get(type);
  if(name)keys.add(name.split("(")[0]);
  if(name?.startsWith("init("))for(const param of name.slice(5,-1).split(":"))if(param)keys.add(param);
}
const types={
  DomSnapshotOptions:"GlassSnapshotOptions",DotBuffer:"SweepWave.dots",
  SurfaceLens:"GlassSurfaceLens",SurfaceView:"GlassSurfaceSpec",SurfaceEngine:"GlassCanvasController",SurfaceSpring:"GlassSpringState",
  ControlOptics:"GlassControlOptics",ControlSpring:"GlassSpringState",LensState:"GlassLensState",
  GlassViewSpec:"GlassCanvasSpec",GlassViewStats:"GlassCanvasStats",GlassViewHandle:"GlassCanvasController",
  RefractionMap:"GlassRefractionMap",PageLean:"GlassPageLean",WavePalette:"GlassWavePalette",
  WaveFront:"GlassWaveFront",WaveParticle:"GlassWaveParticle",WaveSpot:"GlassWaveSpot",
  WaveFrameOptions:"GlassWaveRendering",WaveRendererOptions:"GlassWaveRendering",
  WaveOptions:"GlassWave",Wave:"GlassWavePlayer",
  Icon:"GlassIcon",GlassAccordionTrigger:"GlassAccordionItem.trigger",GlassAccordionContent:"GlassAccordionItem.content",
  GlassCarouselSlides:"GlassCarousel",GlassCarouselItem:"GlassCarousel.slide",GlassCarouselStep:"GlassCarouselNext",
  GlassDialogTrigger:"GlassDialog.trigger",GlassDialogContent:"GlassDialog.content",GlassDropdownMenuTrigger:"GlassDropdownMenu.trigger",
  GlassDropdownMenuContent:"GlassDropdownMenu.items",GlassDropdownMenuItem:"GlassMenuItem.action",GlassDropdownMenuSeparator:"GlassMenuItem.separator",
  GatherOptions:"GlassGatherOptions",GlassStyles:"GlassScene",
  GlassMenuTrigger:"GlassMenu.trigger",GlassMenuContent:"GlassMenu.items",GlassMenuCheckboxItem:"GlassMenuItem.checkbox",
  GlassMenuRadioItem:"GlassMenuItem.radio",GlassMenuSubTrigger:"GlassMenuItem.submenu",GlassMenuRadioGroup:"GlassMenuItem.radio",
  GlassMenuGroup:"GlassMenuItem.group",GlassMenuLabel:"GlassMenuItem.label",GlassMenuShortcut:"GlassMenuItem.action",
  GlassMenuSeparator:"GlassMenuItem.separator",GlassMenuSub:"GlassMenuItem.submenu",GlassMenuSubContent:"GlassMenuItem.submenu",
  GlassPopoverContent:"GlassPopover.content",WaveStyle:"SweepWave",
  GlassToastAction:"GlassToastActionButton"
};
const mappings=(prefix,type,keys)=>Object.fromEntries(keys.split(" ").map(key=>[prefix+key,type+"."+key]));
const prop={
  DomSnapshotOptions:{
    "origin.left":"origin","origin.top":"origin",
    ...Object.fromEntries(["region","pinnedIn"].flatMap(name=>["left","top","right","bottom"].map(edge=>[name+"."+edge,name]))),
    found:"GlassBackdropSource.found",...mappings("found.","GlassSnapshotInfo","pinned touched loose")
  },
  DotBuffer:{data:"SweepWave.dots",count:"~Use the Swift array's count or a prefix of the packed points"},
  SurfaceSpring:{v:"velocity"},
  SurfaceEngine:{add:"GlassSurfaceCanvas",remove:"dispose",wake:"invalidate"},
  SurfaceView:{
    canvas:"GlassSurfaceCanvas",ctx:"GlassSurfaceRefraction.paint",dirty:"GlassCanvasController.invalidate",
    repaint:"GlassCanvasController.repaint",around:"GlassCanvasController.surroundingsChanged",
    held:"GlassCanvasController.held",pulled:"GlassCanvasController.pulled",
    ...mappings("pulled.","GlassSurfacePull","x y sx sy"),near:"GlassCanvasController.near"
  },
  SurfaceLens:{
    ...mappings("","GlassSurfaceSpec","width height unit scale"),
    left:"GlassSurfaceSpec.origin",top:"GlassSurfaceSpec.origin",screenX:"GlassSurfaceSpec.origin",screenY:"GlassSurfaceSpec.origin",
    cx:"rect",cy:"rect",hx:"rect",hy:"rect",radius:"GlassCorners",
    ...mappings("droplets[].","GlassDrop","x y"),"droplets[].r":"GlassDrop.radius","droplets[].k":"GlassDrop.softness",
    "droplet.x":"GlassDrop.x","droplet.r":"GlassDrop.radius","droplet.k":"GlassDrop.softness",
    ...Object.fromEntries(["x","y","hx","hy"].map(k=>["blob."+k,"GlassBlob.bounds"])),
    "blob.r":"GlassBlob.radius","blob.k":"GlassBlob.softness","blob.neck":"GlassBlob.neck","blob.neck.x":"GlassBlob.neck",
    "blob.neck.w":"GlassBlob.neck","blob.fade":"GlassBlob.fade","blob.fade.amount":"GlassBlob.fade","blob.fade.reach":"GlassBlob.fadeReach",
    "blob.material":"GlassBlob.tint","blob.material.frost":"GlassBlob.tint",
    ...mappings("blob.material.","GlassBlob","color blur saturation bendCurve bendDepth borderAlpha borderShade borderWidth"),
    shadowFlush:"GlassOptics.shadowFlush",border:"GlassOptics.borderColor",borderAlpha:"GlassOptics.borderAlpha",
    borderWidth:"GlassOptics.borderWidth",outline:"GlassOptics.outlineColor","outline.color":"GlassOptics.outlineColor",
    "outline.width":"GlassOptics.outlineWidth","outline.alpha":"GlassOptics.outlineAlpha",
    ...mappings("refraction.","GlassSurfaceRefraction","paint refract magnify dispersion blurCenter blurEdge frost blur blurMix radial bezel part"),
    ...mappings("refraction.bezel.","GlassSurfaceRefraction.Bezel","depth bend zoom split shine"),
    ...mappings("reflection.","GlassSurfaceReflection","paint height live"),
    tune:"optics",...mappings("tune.","GlassOptics","rim rimWidth fresnel inner reflection caustic mirror bendCurve bendDepth saturation frostEdge"),
    cursorLight:"GlassOptics.cursorLight",
    "glow.x":"GlassHighlight.point","glow.y":"GlassHighlight.point","glow.r":"GlassHighlight.radius",
    "glow.amount":"GlassHighlight.amount","glow.blob":"GlassHighlight.spill","glow.halo":"GlassHighlight.halo",
    "glow.halo.around":"GlassHighlight.panel","glow.halo.amount":"GlassHighlight.haloAmount"
  },
  ControlSpring:{v:"velocity"},RefractionMap:{href:"pngData"},
  WaveOptions:{type:"from",palette:"SweepWave.palette",tune:"style",speed:"~Pass speed to GlassWavePlayer.play",onFinish:"~Pass onFinish to GlassWavePlayer.play"},
  Wave:{duration:"SweepWave.duration",destroy:"~Reset the player and remove the view to release its textures"},
  Icon:{name:"_"},
  RangeSlider:{min:"in",max:"in"},
  GlassAccordionTrigger:{children:"trigger"},GlassAccordionControl:{children:"label"},
  GlassActionButton:{children:"renderLabel"},GlassBadge:{children:"_"},
  GlassButtonGroup:{disabled:"~SwiftUI .disabled()"},
  GlassButtonGroupItem:{children:"label",asChild:"View.glassButtonGroupItem"},
  GlassButtonGroupText:{children:"label"},GlassButton:{children:"label",icon:"systemImage",asChild:"GlassButtonStyle"},
  GlassCarousel:{children:"slide"},GlassCarouselSlides:{children:"slide",contentClassName:"~Modifiers on slide content"},
  GlassCarouselItem:{children:"slide"},GlassCarouselStep:{children:"label"},
  GlassCarouselPlay:{labels:"~Use play and pause strings","labels.play":"play","labels.pause":"pause"},
  GlassCounter:{locales:"locale"},GlassDateReel:{disabled:"~SwiftUI .disabled()",controller:"GlassDateInputController.binding",
    "controller.getValue":"GlassDateInputController.getValue","controller.setValue":"GlassDateInputController.setValue",
    "aria-label":"label","aria-labelledby":"~SwiftUI .accessibilityLabeledPair()"},
  GlassDialogTrigger:{children:"trigger",asChild:"trigger"},GlassDropdownMenuTrigger:{children:"trigger",asChild:"trigger"},
  GlassDropdownMenuContent:{children:"items"}, GlassInput:{inputClassName:"inputStyle"},
  GlassLayer:{backdrop:"View.glassBackdrop",except:"View.glassRefractionExcluded",trigger:"View.glassEffectLayer"},
  GlassMenuTrigger:{children:"trigger",asChild:"trigger"},GlassMenuContent:{children:"items"},
  GlassMenuCheckboxItem:{children:"GlassMenuItem.checkbox"},GlassMenuRadioItem:{children:"GlassMenuItem.radio"},
  GlassMenuSubTrigger:{children:"GlassMenuItem.submenu"},GlassPopoverTrigger:{children:"label"},
  GlassPopupAnchor:{popup:"isPresented"},GlassPopupSurface:{popup:"~Place in GlassPopup.content"},
  GlassPopupText:{children:"_"},GlassReveal:{word:"_"},GlassSearchItem:{value:"_"},GlassSearchLayer:{value:"_"},
  GlassSelectOption:{value:"_"},GlassSelect:{label:"_"},
  GlassSlideToConfirm:{children:"_",fillClassName:"glassSlideFill"},
  SweepOptions:{at:"~Pass a global frame to sweepPage, or set focus","at.x":"focus","at.y":"focus",tune:"~Set fields on SweepOptions",work:"sweepPage",change:"sweepPage"},
  GlassTabOption:{value:"_",icon:"systemImage","aria-label":"accessibilityLabel"},
  GlassTabs:{"aria-label":"label",highlightClassName:"highlight",onValueChange:"value"},
  GlassToaster:{"labels.less":"GlassToastLabels.less","labels.clear":"GlassToastLabels.clear"},
  GlassToast:{children:"GlassToaster.content",icon:"GlassToastData.icon"},
  WaveStyle:{type:"SweepOptions.from",palette:"SweepWave.palette"}
};
const notes={
  DomSnapshotOptions:"Use GlassBackdropSource for a separate native view. Geometry starts at the top left of its bounds. Identify pinned views with isPinned and excluded subtrees with skip. Exclusions use rectangular masks with an optional clean replacement. For a rendered SwiftUI background, apply glassRefractionExcluded to the content instead.",
  DotBuffer:"Pass packed triples to GlassWaveRenderer.render. You can also create one dot with GlassWaveSpot.packed(size:).",
  SurfaceLens:"This is the lower-level engine.ts lens. GlassSurfaceSpec supplies canvas size, scale and origin. Express the body and joined panel as rectangles using their full widths and heights. The panel bounds are relative to the lens center. Its neck is a point containing the horizontal offset and width.",
  SurfaceEngine:"Mount a GlassSurfaceCanvas to register with the display clock. SwiftUI removes it automatically. Call dispose to retire an external handle permanently. The task returned by drive is cancellable.",
  SurfaceView:"GlassSurfaceSpec supplies the callbacks. GlassLayer and glassEffectLayer handle automatic pull, growth and press behavior on native controls. Use GlassSurfaceCanvas for explicit per-frame geometry, with joinsNeighbors and glassCohesion for adjacent surfaces.",
  ControlOptics:"This is GlassOptics from controls/glass/physics.ts. Set GlassTuning.control or supply optics to a custom lens. The surface renderer uses a separate GlassOptics type.",
  GlassViewSpec:"Pass this specification to GlassCanvas. The draw closure receives two Core Graphics contexts with top-left coordinates, palette and color scheme. Step runs on the shared display clock.",
  GlassViewHandle:"Invalidate when external inputs change, or render a frame directly with render. A mounted view cancels its own work on removal.",
  PageLean:"Set automaticOverlay to false when you want to place the canvas layer yourself. Match the size and coordinates of the sweep host.",
  WaveOptions:"Pass the before and after CGImages to GlassWave. Center, bottom and left correspond to the original center, vertical and horizontal types. Top and right mirror them.",
  WaveFrameOptions:"Customize SweepWave.rendering before using the style in GlassWave or a page sweep. The standalone GlassWaveRenderer accepts the same record in its initializer and as a per-frame override.",
  WavePalette:"The renderer reads up to nine colors with a separate pair for the fringe.",
  GlassAccordion:"Use a Set of item identifiers for value. The controller supports single or multiple expansion and collapse rules.",
  GlassAccordionControl:"Previous, next and close also have convenience functions. Use this type for a custom label or action.",
  GlassActionButton:"Use the first string for the idle label. The builder receives the current action state.",
  GlassButton:"Pass a custom label for any combination of icons, text and native views. Apply GlassButtonStyle to an existing Link or Button. Use asyncAction for the pending and retry behavior of a promise-returning onClick.",
  GlassCarousel:"Supply count and a slide builder. The optional controls builder receives a controller. Page numbers are one-based.",
  GlassCarouselStep:"GlassCarouselPrevious accepts the same label, material and tint.",
  GlassCounter:"A custom formatter handles other number representations. GlassReelStyle configures motion.",
  GlassDateReel:"Accepts optional or nonoptional dates and local ISO strings. Pass a controller binding to isoValue.",
  GlassDialog:"Bind isPresented or pass a controller. The inline presentation stays within its parent. Use GlassDialogController.open to await a named value and close reason.",
  GlassDialogClose:"Use value for a named response, validate for native form validation and asyncAction for a promise-returning action. Failure keeps the dialog open for retry.",
  GlassInput:"Bind text, supply a controller or omit both and set defaultValue. A change handler can cancel edits. GlassInputRules supplies validation and GlassInputError can follow an issue on the same controller.",
  GlassInputError:"Use controller and match for a specific issue or match and attempt for external validation. A nil hideAfter pins the message.",
  GlassLayer:"Use fixedWidth for a narrow horizontal canvas. The input texture is shared for the whole backdrop. EdgeInsets adjust the output margin.",
  GlassMenu:"Use an array of GlassMenuItem cases. A custom row accepts arbitrary SwiftUI content. Set the style on each submenu to position the child and tune the entry and exit.",
  GlassMenuShortcut:"Actions and checkboxes accept a shortcut string. GlassMenuOptions.itemShortcuts controls native key handling. Recognized hints such as Mod+R and ⌘R use the same action as the row.",
  GlassSlideToConfirm:"Set fillColor and fillInk for solid styles. glassSlideFill accepts SwiftUI artwork and its current progress.",
  GlassPopupAnchor:"Share a presentation binding with GlassPopup. GlassPopupLayout controls geometry and opening style.",
  GlassStyles:"There is no stylesheet injection step. The Swift package includes Metal source and font resources.",
  GlassToastAction:"Toast data holds a GlassToastAction. Use the view in a custom notification.",
  GlassSelect:"Omit the binding to keep local selection state. Use defaultValue for its initial value.",
  GatherOptions:"Pass to GlassSweepController.gather. Global rectangles and glassSweepExcluded replace DOM selectors.",
  SweepWave:"The original public type is a partial WaveStyle. Set values on the wave field of SweepOptions.",
  WaveStyle:"The center preset uses a radial front. Four edge origins select direction. The native version additionally exposes corner radius.",
};
const failures=[];
function check(target,where) {
  const parts=target.split(".");
  const field=parts.length>1 ? parts.pop() : null,type=parts.join(".");
  if(!members.has(type)||field&&!members.get(type).has(field)){
    failures.push(where+" → "+target);
  }
}
const source="https://github.com/bilalgursen/liquid-glass/tree/7780238992b64e7938f45a8273a42c84c7e68f1c";
const code=x=>"\x60"+x+"\x60";
let count=0;
const section=[];
for (let [name,props] of Object.entries(components)){
  const target=types[name]||name;
  const type=target.split(".")[0];
  check(target,name);
  const same=[],other=[];
  for(const key of props) {
    count++;
    if(key==="className"||key==="style"){other.push(code(key)+" → modifiers");continue}
    const mapped=prop[name]?.[key] || (key.startsWith("dark.")?"GlassDarkOptics."+key.slice(5):key==="children"?"content":key);
    if(mapped.startsWith("~")){other.push(code(key)+" → "+mapped.slice(1));continue}
    const exact=mapped.includes(".")||members.has(mapped);
    check(exact?mapped:type+"."+mapped,name+"."+key);
    if(mapped===key)same.push(code(key));
    else other.push(code(key)+" → "+(mapped==="_"?"first argument":code(mapped)));
  }
  section.push("### ["+name+"]("+new URL(files[name],source+"/src/components/liquid-glass/").href+") → "+code(target),"");
  if(same.length)section.push("Shared names include "+same.join(", ")+".","");
  if(other.length)section.push(...other.map(s=>"- "+s),"");
  if(notes[name])section.push(notes[name],"");
}

// Check every named runtime and type re-export, including aliases and
// constants which do not themselves have a TypeScript props declaration.
const entry=ts.createSourceFile("index.ts",fs.readFileSync(path.join(root,"index.ts"),"utf8"),ts.ScriptTarget.Latest,true);
const remap={
  GlassButtonSize:"GlassSize",GlassButtonGroupSize:"GlassSize",GlassSlideSize:"GlassSize",
  GlassButtonGroupOrientation:"GlassButtonGroup.orientation",
  useGlassPopup:"GlassPopup",QUICK:"GlassTuning.quick",useGlassTempo:"EnvironmentValues.glassTempo",
  GLASS_REVEAL:"GlassRevealStyle",followGlass:"GlassLayer",GLASS_CSS:"GlassScene"
};
const barrel=[];
for(const stmt of entry.statements) {
  if(!ts.isExportDeclaration(stmt))continue;
  if(!stmt.exportClause||!ts.isNamedExports(stmt.exportClause))throw Error("Unknown export in index.ts");
  for(const item of stmt.exportClause.elements) {
    const ref=item.name.text;
    const core=ref.replace(/Props$/,"");
    const dest=remap[ref]||types[core]||core;
    check(dest,"index.ts "+ref);
    barrel.push("| "+code(ref)+" | "+code(dest)+" |");
  }
}
// Additional module-level presets and helpers, including items that the
// pinned source imports directly from files outside the package barrel.
const extras=[
  ["SHIMMER, HOLD_SECONDS, HINT_EVERY","GlassTuning.slide"],
  ["Card lab","GlassCardAppearance"],["Search lab","GlassSearchAppearance"],["Glow lab","GlassGlowProfile"],
  ["SPRINGS","GlassTuning.springs"],["GLOW","GlassTuning.Glow.wide"],["GLOW_SMALL","GlassTuning.Glow.small"],
  ["GLOW_BRIEF","GlassTuning.Glow.briefHold"],["MORPH_GLOW","GlassTuning.Glow.morph"],
  ["MORPH_GLOW_SMALL","GlassTuning.Glow.morphSmall"],
  ["MIRROR","GlassTuning.mirror"],["LIGHT","GlassTuning.light"],["PULL","GlassTuning.pull"],
  ["COHESION","GlassTuning.cohesion"],["BUD","GlassTuning.buds"],["GOOEY","GlassTuning.stretch"],
  ["MORPH","GlassTuning.morph"],["MENU","GlassTuning.menu"],["stepSpring","GlassSpringState.step"],
  ["rubberBand","glassRubberBand"],["lightGlass","GlassLayer.glassFlash"],
  ["SURFACE_CARD","GlassOptics.pane"],["OVER_CENTER, OVER_EDGE","GlassPopupOver"],
  ["GlassInputSize","GlassSize"],["INPUT_SHAKE, INPUT_ERROR","GlassTuning.input"],
  ["SEARCH, SEARCH_QUICK","GlassSearchOptions"],["ARRIVE, LEAVE","GlassToastMotion"],["HAZE","GlassToastHaze"],
  ["GlassDateReelMode","GlassDateReelMode"],["GlassAccordionVariant","GlassAccordionVariant"],
  ["CAROUSEL","CAROUSEL"],["DATE_REEL","DATE_REEL"],["SWEEP","SWEEP"],["GATHER","GATHER"],
  ["WaveType, SweepFrom","SweepFrom"],["SweepLook","SweepLook"],["PALETTES","GlassWavePalette"],
  ["defaultStyle","SweepWave.lab"],["singlePalette","GlassWavePalette.single"],["duration","SweepWave.duration"],
  ["bezierEase","GlassEase"],["waveFront","GlassWaveFront"],["makeParticles","SweepWave.makeParticles"],
  ["drawDom","GlassBackdropSource.draw"],["drawAround","GlassBackdropSource.drawAround"],
  ["whenSettled","GlassBackdropSource.invalidateAfterSettling"],
  ["newFront","GlassWaveFront"],["rimLumps","SweepWave.rimLumps"],["DotBuffer","SweepWave.dots"],
  ["WaveRenderer","GlassWaveRenderer"],["ScreenSlot","GlassWaveRenderer.Screen"],
  ["WaveRenderer.has","GlassWaveRenderer.has"],["WaveRenderer.setSize","GlassWaveRenderer.setSize"],
  ["WaveRenderer.setScreen","GlassWaveRenderer.setScreen"],["WaveRenderer.patchScreen","GlassWaveRenderer.patchScreen"],
  ["WaveRenderer.reblur","GlassWaveRenderer.reblur"],["WaveRenderer.setBlur","GlassWaveRenderer.setBlur"],
  ["WaveRenderer.clearScreen","GlassWaveRenderer.clearScreen"],["WaveRenderer.clear","GlassWaveRenderer.clear"],
  ["WaveRenderer.render","GlassWaveRenderer.render"],["WaveRenderer.prime","GlassWaveRenderer.prime"],
  ["WaveRenderer.dispose","GlassWaveRenderer.dispose"],["WaveRenderer.maxTextureSize","GlassWaveRenderer.maxTextureSize"],
  ["particleAt","GlassWaveParticle.spot"],["createWave","GlassWave"],["popup-motion/tune","GlassTuning.popupLab"],
  ["sliderOptics","GlassControlOptics"],["GlassShape, glassShapes","GlassShape"],["createRefractionMap","createRefractionMap"],
  ["RefractionMap","GlassRefractionMap"],["pressedLens","GlassLensState.pressed"],["scaleOptics","GlassControlOptics.scaled"],
  ["PRESS","GlassSpring.press"],["HOVER_X","GlassSpring.hoverX"],["HOVER_Y","GlassSpring.hoverY"],
  ["useGlassCanvas","GlassCanvas"],["getGlassRuntime","GlassCanvasController"],["sweepPage","sweepPage"],["sweepFrom","sweepFrom"],
  ["pullPage","GlassSweepController.pullPage"],["warmSweep","GlassSweepController.warmSweep"],
  ["gatherPage","GlassSweepController.gatherPage"],["canGather","GlassSweepController.canGather"],
  ["warmLean","GlassSweepController.warmLean"],["leanPage","GlassSweepController.leanPage"],
  ["PageLean","GlassPageLean"],["glassTokens","GlassTokens"],
  ["Lens","GlassMagnifier"],["LensTuning, LENS_DEFAULTS","GlassMagnifierOptions"],
  ["DEFAULTS","GlassPanelStyle.card"],["DIALOG_DEFAULTS","GlassPanelStyle.dialog"],
  ["PREVIOUS","GlassPanelStyle.cardBefore221"],["PRESETS (control)","GlassPanelStyle.glisseDefault"],
  ["PRESETS (regular)","GlassPanelStyle.glisseRegular"]
];
for(const [name,dest] of extras)check(dest,name);
const inherited=[
  ["AppKit and UIKit targets","GlassHostingView","GlassNativeControl","GlassNativeControl.value","GlassNativeControl.tuning","GlassNativeControl.tempo"],
  ["Button actions","View.glassDisabled","GlassButton.asyncAction","GlassButtonActivity","GlassButtonActivity.cancel","EnvironmentValues.isGlassButtonPending"],
  ["Dialog results","GlassDialogController.open","GlassDialogResult","GlassDialogClose.value","GlassDialogClose.validate","GlassDialogClose.asyncAction","GlassDialogOptions","EnvironmentValues.isGlassDialogPending","EnvironmentValues.finishGlassDialog"],
  ["Menu placement","GlassSubmenuStyle","GlassPopupLayout","GlassPresentationOptions.keepMounted"],
  ["Text fields","GlassInputController","GlassInputRules","GlassInputChange","GlassInputIssue","GlassInput.text","GlassInput.defaultValue","GlassInput.onValueChange"],
  ["Menu behavior","GlassMenuOptions","GlassMenuItem.asyncAction","GlassMenuOptions.itemShortcuts","GlassMenuOptions.onActionError","GlassMenuOptions.pressDrag","GlassSelect.glassSelectLabel","GlassMenuOptions.highlightOnTouch","View.glassMenuTrigger"],
  ["Focus, dismissal and sheets","GlassPresentationOptions","GlassPresentationOptions.focusAfterReveal","GlassPresentationStyle","GlassPopupController","GlassDialogController"],
  ["Form submission","GlassFormValues","View.glassForm","View.glassFormValues"],
  ["Controlled and local values","Switch.defaultChecked","Checkbox.defaultChecked","RangeSlider.defaultValue","GlassSelect.defaultValue"],
  ["Motion","GlassSwapStyle","GlassRevealStyle","GlassInputMotion","GlassEase","View.glassReduceMotion"]
];
for(const [key,...names] of inherited)for(const name of names)check(name,key);
const helpers=["## Public exports","",
  "The [package entry point]("+source+"/src/components/liquid-glass/index.ts) exports "+barrel.length+" names. The table includes type-only exports. Each props type maps to the Swift initializer or builder on the corresponding view.","",
  "| Web | Swift |","| --- | --- |",...barrel,"",
  "Group orientation uses SwiftUI’s "+code("Axis")+". "+code("GlassPopup")+" manages the presentation and anchor. To read the local tempo use "+code("@Environment(\\.glassTempo)")+" and fall back to "+code("glassTempo()")+". "+code("setGlassTempo(_:)")+" changes the app-wide default. The local view modifier and explicit component parameters take precedence.","",
  "SwiftUI layout and anchor preferences track moving views automatically. The package loads its resources with SwiftPM. The CSS, stylesheet injection and browser resize observers have no setup step on Apple platforms.","",
  "## Presets and helpers","",
  "| Web | Swift |","| --- | --- |",...extras.map(([n,d])=>"| "+n.split(", ").map(code).join(", ")+" | "+code(d)+" |"),"",
  "## Native behavior and inherited control options","",
  "| Behavior | Public Swift APIs |","| --- | --- |",
  ...inherited.map(([k,...xs])=>"| "+k+" | "+xs.map(code).join(", ")+" |"),"",
  "## Component details",""];
if(failures.length)throw Error("Unmapped API\n"+failures.join("\n"));
const report=["# Swift API crosswalk","",
  "The audit found "+Object.keys(components).length+" component and option records with "+count+" directly declared property paths in the [pinned source]("+source+"). It checks mapped Swift types, cases, properties and initializer labels against the compiled module. It does not prove visual equivalence or enumerate inherited HTML attributes.","",
  "Bindings replace controlled values and change routes. Use SwiftUI's "+code("onChange")+" where the callback is represented by a binding. Closures replace child elements. View modifiers replace CSS, including layout, text, tint, custom transitions and accessibility. Fields with a "+code("name")+" can participate in "+code("glassFormValues")+" without an HTML form.","",
  "See the [component guide](Components.md) for runnable patterns. The gallery Inspector provides the complete tuning export. This file is generated by "+code("Verification/api-audit.cjs")+".","","## Index","",
  ...Object.keys(components).map(name=>"- ["+name+"](#"+name.toLowerCase()+"--"+(types[name]||name).replace(/[.]/g,"").toLowerCase()+")"),"",
  ...helpers,...section];
if(!process.argv.includes("--check")){
  fs.mkdirSync(path.join(__dirname,"../Docs"),{recursive:true});
  fs.writeFileSync(path.join(__dirname,"../Docs/API.md"),report.join("\n"));
}else if(report.join("\n")!==fs.readFileSync(path.join(__dirname,"../Docs/API.md"),"utf8")) throw Error("Stale API reference");
console.log(barrel.length+" package exports, "+Object.keys(components).length+" component and option records, "+count+" property paths. Compiled API targets found.");

