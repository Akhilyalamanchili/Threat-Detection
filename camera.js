const panel=document.createElement('dialog')
panel.id='cameraAI'
panel.innerHTML=`<header><strong>Camera AI</strong><span role="status">Loading models…</span>
<button autofocus>Back to city</button></header><section></section>
<footer>YOLO11n · Vehicles, people, fire and smoke · Processed on this device</footer>`
document.body.append(panel)
const statusText=panel.querySelector('span')
const views=new Map()
for(let i=1;i<=8;i++){
  const id='C0'+i, tile=document.createElement('figure')
  tile.innerHTML='<canvas width="640" height="360"></canvas><figcaption>'+id+' · Waiting for frames</figcaption>'
  panel.querySelector('section').append(tile)
  views.set(id,{ctx:tile.firstChild.getContext('2d'),caption:tile.lastChild})
}
panel.querySelector('button').onclick=()=>panel.close()
panel.onclose=()=>document.getElementById('canvas').focus()
const worker=new Worker('detect.js')
let failed=false
window.nagarFeed={
  local:true,monitor:true,status:'Loading camera AI',
  open:()=>panel.showModal(),
  submit(id,src){if(!failed)worker.postMessage({id,src})}
}
function status(text){statusText.textContent=window.nagarFeed.status=text}
function failure(){
  failed=true
  worker.terminate()
  status('Camera AI unavailable · Reload to retry')
}
worker.onerror=failure
worker.onmessage=({data})=>{
  if(data.error)return failure()
  if(data.ready)return status('Waiting for cameras')
  const {id,image,results}=data, view=views.get(id), {ctx,caption}=view
  ctx.drawImage(image,0,0)
  image.close()
  ctx.lineWidth=3
  ctx.font='bold 17px sans-serif'
  const names=new Set()
  for(const {label,score,x,y,w,h} of results){
    names.add(label)
    ctx.strokeStyle=ctx.fillStyle=['Fire','Smoke'].includes(label)?'#ffab55':'#62f5ce'
    ctx.strokeRect(x,y,w,h)
    const title=label+' '+Math.round(score*100)+'%',width=ctx.measureText(title).width+10
    const left=Math.max(0,Math.min(x,640-width)),top=Math.max(0,y-23)
    ctx.fillRect(left,top,width,23)
    ctx.fillStyle='#081722'
    ctx.fillText(title,left+5,top+17)
  }
  view.time=Date.now()
  caption.textContent=id+' · '+(results.length?results.length+' detected · '+[...names].join(', '):'No detections')
  status('Detection running')
}
setInterval(()=>{
  if(failed)return
  let active=0
  for(const [id,view] of views){
    if(!view.time)continue
    if(Date.now()-view.time>10000){
      if(!view.caption.textContent.endsWith("Last frame"))view.caption.textContent+=" · Last frame"
    }
    else active++
  }
  if(!active && [...views.values()].some(v=>v.time))status('No recent frames')
},1000)
