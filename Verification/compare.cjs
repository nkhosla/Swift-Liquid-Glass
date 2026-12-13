// Compare actual Metal output to unmodified upstream GLSL. Only development dependencies.
const fs = require('node:fs')
const path = require('node:path')
const {chromium} = require('playwright-core')
const {PNG} = require('pngjs')
const dir = path.join(__dirname,'Output')
const root = path.resolve(process.argv[2],'src/components/liquid-glass')
function readSource(file,key='FRAGMENT') {
  const source=fs.readFileSync(path.join(root,file),'utf8')
  const text=source.split('const '+key+' = '+String.fromCharCode(96))[1].split(String.fromCharCode(96))[0]
  return text.replaceAll('${LUMPS}','7').replaceAll('${COVER_ZONE.toFixed(1)}','60.0')
    .replaceAll('${BENT}','16').replaceAll('${GUTTER * 2}','16').replaceAll('${GUTTER}','8')
}
const shaders = {
  mirror:readSource('engine.ts','MIX'), control:readSource('controls/glass/runtime.ts'), surface:readSource('engine.ts'),
  band:readSource('glass-sweep.ts'), gather:readSource('glass-gather.ts'),
  wave:readSource('glass-wave-renderer.ts','MAIN_FRAG'), bend:readSource('glass-carousel.tsx','BEND_FRAGMENT')
}

const dotVertex=readSource('glass-wave-renderer.ts','DOT_VERT')
const dotFragment=readSource('glass-wave-renderer.ts','DOT_FRAG')

async function main() {
  const browser = await chromium.launch({channel:'chrome',headless:true,args:['--enable-webgl']})
  try {
    const page = await browser.newPage({offline:true})
    const waveDriver=require('./compare-wave.cjs')
    const drivers=JSON.parse(fs.readFileSync(path.join(dir,'waveDriver.json')))
    if(Object.keys(drivers).length!==12)throw Error('Missing wave driver tests')
    await waveDriver.install(page,root)
    const rows=[]
    for (const file of fs.readdirSync(dir).filter(f=>/^(control|surface|wave|band|gather|bend|mirror)-.*\.json$/.test(f))) {
      const name = path.basename(file,'.json'), type=name.split('-')[0]
      const source=shaders[type]
      const uniforms=JSON.parse(fs.readFileSync(path.join(dir,file)))
      const bg=fs.readFileSync(path.join(dir,name+'.bgra')).toString('base64')
      const second=(type==='wave'||type==='mirror'||uniforms.foreground)?fs.readFileSync(path.join(dir,'revealed.bgra')).toString('base64'):undefined
      const driver = Object.hasOwn(drivers,name)
      if(name.startsWith("wave-driver-") && !driver)throw Error('Stale wave test '+name)
      const pixels=driver ? await waveDriver.render(page,drivers[name],bg,second,uniforms) : await page.evaluate(({source,uniforms,bg,second,type,dotVertex,dotFragment})=>{
        const canvas=document.createElement('canvas')
        const [w,h]=uniforms.screen, [tw,th]=uniforms.texture
        if(type==='mirror') uniforms.uMix[1]*=-1 // Metal addresses rows from the top
        if(type==='bend'){
          const {count,window:axis,atlas,optics,lens,box,look}=uniforms
          Object.assign(uniforms,{
            uOrigin:count.slice(2), uWindow:axis, uRatio:[axis[2]], uTurn:[axis[3]],
            uAtlas:atlas,uCell:atlas.slice(2),uCanvas:[h],
            uDepth:optics,uMeet:[optics[1]],uPush:[optics[2]],uReach:[optics[3]],
            uSwell:lens,uSwellReach:[lens[1]],uBow:[lens[2]],uSplit:[lens[3]],
            uCols:count,uCount:[count[1]],uBox:box,uLook:look
          })
        }
        canvas.width=w; canvas.height=h
        const gl=canvas.getContext('webgl2',{preserveDrawingBuffer:true,premultipliedAlpha:true,antialias:false})
        if(!gl) throw new Error('WebGL2 unavailable')
        let program=gl.createProgram()
        function compile(kind,source) {
          const shader=gl.createShader(kind)
          gl.shaderSource(shader,source)
          gl.compileShader(shader)
          if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(shader))
          gl.attachShader(program,shader)
        }
        compile(gl.VERTEX_SHADER,type==='band' ? 'attribute vec2 a;void main(){gl_Position=vec4(a,0.,1.);}' : `#version 300 es
          out vec2 vUv; out vec2 vUV;
          void main(){
            vec2 pos=vec2(gl_VertexID==2 ? 3. : -1.,gl_VertexID==1 ? 3. : -1.);
            vUv=pos*.5+.5; vUV=vec2(vUv.x,1.-vUv.y);
            gl_Position=vec4(pos,0.,1.);
          }`)
        compile(gl.FRAGMENT_SHADER,source)
        gl.linkProgram(program)
        if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program))
        gl.useProgram(program)
        const stride=t=>({[gl.FLOAT]:1,[gl.FLOAT_VEC2]:2,[gl.FLOAT_VEC3]:3,[gl.FLOAT_VEC4]:4})[t]
        if(type==='band') {
          const a=gl.getAttribLocation(program,'a')
          gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer())
          gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,-1,3,3,-1]),gl.STATIC_DRAW)
          gl.enableVertexAttribArray(a)
          gl.vertexAttribPointer(a,2,gl.FLOAT,false,0,0)
        }
        const [flipX,flipY]=uniforms.uFlip||[0,0]
        function decode(input) {
          const raw=atob(input), data=new Uint8Array(tw*th*4)
          const invert=type==='surface'||type==='control'||type==='mirror'||flipY
          for(let y=0;y<th;y++)for(let x=0;x<tw;x++){
            const k=4*(y*tw+x),src=4*((invert?th-y-1:y)*tw+(flipX?tw-x-1:x))
            for(let c=0;c<4;c++)data[k+c]=raw.charCodeAt(src+[2,1,0,3][c])
          }
          return data
        }
        const first=decode(bg),revealed=second&&decode(second),data=new Uint8Array(w*h*4)
        if(type==='control'){
          const idx=gl.getUniformBlockIndex(program,'Lens')
          const block=new Float32Array(gl.getActiveUniformBlockParameter(program,idx,gl.UNIFORM_BLOCK_DATA_SIZE)/4)
          const ids=gl.getActiveUniformBlockParameter(program,idx,gl.UNIFORM_BLOCK_ACTIVE_UNIFORM_INDICES)
          const offsets=gl.getActiveUniforms(program,ids,gl.UNIFORM_OFFSET)
          for(let i=0;i<ids.length;i++){
            const u=gl.getActiveUniform(program,ids[i])
            block.set(uniforms[u.name].slice(0,stride(u.type)),offsets[i]/4)
          }
          gl.uniformBlockBinding(program,idx,0)
          const buffer=gl.createBuffer()
          gl.bindBuffer(gl.UNIFORM_BUFFER,buffer); gl.bufferData(gl.UNIFORM_BUFFER,block,gl.STATIC_DRAW)
          gl.bindBufferBase(gl.UNIFORM_BUFFER,0,buffer)
        }
        let tex=0
        for(let i=0;i<gl.getProgramParameter(program,gl.ACTIVE_UNIFORMS);i++){
          const u=gl.getActiveUniform(program,i),name=u.name.split('[')[0]
          const loc=gl.getUniformLocation(program,u.name)
          if(u.type===gl.SAMPLER_2D){
            gl.uniform1i(loc,tex);gl.activeTexture(gl.TEXTURE0+tex++)
            gl.bindTexture(gl.TEXTURE_2D,gl.createTexture())
            gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE)
            gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE)
            gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR)
            gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR)
            const pixels=type==='mirror'?(name==='uNext'?revealed:first):type==='wave'?name.startsWith("uR")?revealed:first:
                name==='uFront' && uniforms.foreground ? revealed : ['uBack','uAround','uPage','uPictures'].includes(name)?first:null
            gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,tw,th,0,gl.RGBA,gl.UNSIGNED_BYTE,pixels)
            gl.generateMipmap(gl.TEXTURE_2D)
          }else if(loc && u.type===gl.INT){
            gl.uniform1i(loc,uniforms[name][0])
          }else if(loc){
            const n=stride(u.type),v=[]
            for(let k=0;k<u.size;k++) v.push(...uniforms[name].slice(k*4,k*4+n))
            gl['uniform'+n+'fv'](loc,v)
          }
        }
        gl.viewport(0,0,w,h);gl.drawArrays(gl.TRIANGLES,0,3)
        if(uniforms.dotData){
          program=gl.createProgram()
          compile(gl.VERTEX_SHADER,dotVertex)
          compile(gl.FRAGMENT_SHADER,dotFragment)
          gl.linkProgram(program)
          if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program))
          gl.enable(gl.BLEND)
          gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA)
          gl.useProgram(program)
          const [vw,vh,dpr,point]=uniforms.dotGeometry
          gl.uniform2f(gl.getUniformLocation(program,'uSize'),vw,vh)
          gl.uniform1f(gl.getUniformLocation(program,'uScale'),dpr)
          gl.uniform1f(gl.getUniformLocation(program,'uPoint'),point)
          gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer())
          gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(uniforms.dotData),gl.DYNAMIC_DRAW)
          const loc=gl.getAttribLocation(program,'aDot')
          gl.enableVertexAttribArray(loc)
          gl.vertexAttribPointer(loc,3,gl.FLOAT,false,0,0)
          gl.drawArrays(gl.POINTS,0,uniforms.dotData.length/3)
          gl.disable(gl.BLEND)
        }
        gl.readPixels(0,0,w,h,gl.RGBA,gl.UNSIGNED_BYTE,data)
        if(gl.getError())throw Error('GL render error')
        let result=''
        for(let row=0;row<h;row++) {
          const y=flipY?row:h-1-row
          const line=data.subarray(y*w*4,(y+1)*w*4)
          if(flipX)new Uint32Array(line.buffer,line.byteOffset,w).reverse()
          result+=String.fromCharCode(...line)
        }
        gl.getExtension('WEBGL_lose_context')?.loseContext()
        return btoa(result)
      },{source,uniforms,bg,second,type,dotVertex,dotFragment})
      const actual=PNG.sync.read(fs.readFileSync(path.join(dir,name+'.png')))
      const ref=new PNG({width:actual.width,height:actual.height})
      const deltaMap=new PNG({width:actual.width,height:actual.height})
      const raw=Buffer.from(pixels,'base64')
      const native=fs.readFileSync(path.join(dir,name+'.metal-bgra'))
      const [w,h,stride]=uniforms.screen
      if(actual.width!==w||actual.height!==h||native.length<stride*h)throw new Error('Invalid image dimensions')
      let total=0,max=0,bad=0,count=0,identical=0
      for(let i=0;i<raw.length;i+=4){
        const offset=Math.floor(i/(4*w))*stride+i%(4*w)
        let peak=0
        for(let j=0;j<4;j++){
          const a=native[offset+[2,1,0,3][j]],r=raw[i+j]
          const delta=Math.abs(Math.round(a)-r)
          total+=delta
          peak=Math.max(peak,delta)
          ref.data[i+j]=j===3?r:Math.min(255,Math.round(r*255/Math.max(1,raw[i+3])))
        }
        deltaMap.data[i]=Math.min(255,peak*64)
        deltaMap.data[i+1]=Math.min(255,peak*32)
        deltaMap.data[i+2]=Math.min(255,peak*16)
        deltaMap.data[i+3]=255
        max=Math.max(peak,max)
        if(raw[i+3]||actual.data[i+3]){count++;if(peak>3)bad++;if(peak===0)identical++}
      }
      fs.writeFileSync(path.join(dir,name+'-web.png'),PNG.sync.write(ref))
      fs.writeFileSync(path.join(dir,name+'-delta.png'),PNG.sync.write(deltaMap))
      if(count===0)throw Error("Empty test "+name)
      rows.push({name,driver,width:w,height:h,pixels:count,identical,over3:bad,mae:+(total/(4*count)).toFixed(7),max,exactPercent:+(100*identical/count).toFixed(6),over3Percent:+(100*bad/count).toFixed(3)})
    }
    console.table(rows)
    if(!Object.keys(shaders).every(k=>rows.some(r=>r.name.startsWith(k+'-')))) throw Error('Missing shader fixtures')
    fs.writeFileSync(path.join(dir,'measurements.json'),JSON.stringify(rows,null,2))
    if(rows.some(r=>r.mae>1||r.over3Percent>5))process.exitCode=1
  }finally{await browser.close()}
}
main().catch(e=>{console.error(e); process.exitCode=1})
