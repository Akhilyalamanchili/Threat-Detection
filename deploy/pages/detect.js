// Keep inference off the Godot render thread. Only retain the newest frame per camera.
const pending = new Map()
let models, busy = false
const canvas = new OffscreenCanvas(320,320)
const ctx = canvas.getContext('2d',{willReadFrequently:true})
const labels = {0:'Person',1:'Bicycle',2:'Car',3:'Motorcycle',5:'Bus',7:'Truck'}
function boxes({data,dims},names,threshold) {
  const [,channels,n] = dims, found = []
  for(let i=0;i<n;i++){
    let score=threshold,label
    for(let j=4;j<channels;j++){
      const value=data[j*n+i]
      if(value>score && names[j-4]) {score=value; label=names[j-4]}
    }
    if(!label)continue
    const w=data[2*n+i]*2,h=data[3*n+i]*2
    found.push({label,score,x:data[i]*2-w/2,y:data[n+i]*2-140-h/2,w,h})
  }
  const kept=[]
  for(const a of found.sort((a,b)=>b.score-a.score)){
    if(!kept.some(b=>{
      if(a.label!==b.label)return false
      const overlap=(x,y,w,h)=>Math.max(0,Math.min(x+w,y+h)-Math.max(x,y))
      const area=overlap(a.x,b.x,a.w,b.w)*overlap(a.y,b.y,a.h,b.h)
      return area>0.45*(a.w*a.h+b.w*b.h-area)
    }))kept.push(a)
  }
  return kept
}
async function processFrames(){
  if(!models || busy)return
  busy=true
  try{
    while(pending.size){
      const [id,src]=pending.entries().next().value
      pending.delete(id)
      const bytes=Uint8Array.from(atob(src),c=>c.charCodeAt(0))
      const image=await createImageBitmap(new Blob([bytes],{type:'image/jpeg'}))
      ctx.fillStyle='#727272'
      ctx.fillRect(0,0,320,320)
      ctx.drawImage(image,0,70,320,180)
      const pixels=ctx.getImageData(0,0,320,320).data
      const size=320*320, rgb=new Float32Array(size*3)
      for(let i=0;i<size;i++)for(let c=0;c<3;c++)rgb[c*size+i]=pixels[4*i+c]/255
      const input=new ort.Tensor('float32',rgb,[1,3,320,320])
      const results=[]
      for(const [session,names,threshold] of models){
        const out=await session.run({images:input})
        results.push(...boxes(out.output0,names,threshold))
      }
      postMessage({id,image,results},[image])
    }
  }catch(error){fail(error)}
  busy=false
}
function fail(error){console.error(error);postMessage({error:true})}
onmessage=({data})=>{pending.set(data.id,data.src);processFrames()}
async function init(){
  importScripts('ort.wasm.min.js')
  ort.env.wasm.numThreads=1
  ort.env.wasm.wasmPaths=new URL('.',location.href).href
  const load=name=>ort.InferenceSession.create(name+'.onnx',{executionProviders:['wasm']})
  models=[[await load('yolo11n'),labels,.22],[await load('nagar-fire'),['Fire','Smoke'],.45]]
  postMessage({ready:true})
  processFrames()
}
init().catch(fail)
