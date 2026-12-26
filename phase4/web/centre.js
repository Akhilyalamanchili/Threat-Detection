const $ = id => document.getElementById(id)
const names = ['Central junction','Hospital road','Lake Park','Eastern circle','Flyover approach','North market','South exchange','South west']
const label = s => s.replaceAll('_',' ').replace(/^./, c => c.toUpperCase())
const ids = names.map((_,i) => 'C0'+(i+1))
const reviewed = id => localStorage.getItem('review-'+id)==='yes'
let selected=null,filter='All',state,signature='',wall=true
function el(tag,text,cls){
  const node=document.createElement(tag)
  node.textContent=text
  if(cls) node.className=cls
  return node
}
function image(node,src){
  if(node.getAttribute('src')!==src) node.src=src
}
for(const [index,cam] of ids.entries()){
  const button=el('button','')
  button.id=cam
  button.append(el('img',''),el('span',cam+'  '+names[index]),el('b','','tag'))
  button.onclick=()=>{selected=cam;wall=false;render()}
  $('strip').append(button)
  $('cameraFilter').append(new Option(cam,cam))
}
const networkSummary=el('div','','networkSummary')
$('strip').append(networkSummary)
let snapshot=null,historySignature=''
$('pause').onclick=()=>{
  snapshot=snapshot?null:state?.detections
  $('pause').textContent=snapshot?'Resume':'Pause'
  $('pause').setAttribute('aria-pressed',!!snapshot)
  history()
}
$('cameraFilter').onchange=history
function history(){
  if(!state)return
  const camera=$('cameraFilter').value
  const rows=(snapshot||state.detections).filter(row=>!camera||row.camera===camera)
  const next=JSON.stringify(rows)
  if(next===historySignature)return
  historySignature=next
  $('total').textContent=rows.length+' / 500'
  const body=document.createDocumentFragment()
  for(const row of rows){
    const tr=el('tr')
    const time=el('td',row.seconds.toFixed(1)+'s')
    time.title='Tick '+row.tick
    tr.append(time)
    for(const value of [row.camera,label(row.label),row.track,row.global_id??'—',Math.round(row.score*100)+'%']){
      tr.append(el('td',value))
    }
    body.append(tr)
  }
  $('observations').replaceChildren(body)
}
$('wall').onclick=()=>{wall=!wall;render()}
let audioContext, soundEnabled=false, lastSignals=null, currentRun, messageSignature=''
$('sound').onclick=async()=>{
  if(!soundEnabled){
    audioContext??=new AudioContext()
    await audioContext.resume()
    chime()
  }
  soundEnabled=!soundEnabled
  $('sound').textContent=soundEnabled?'Sound on':'Sound off'
  $('sound').setAttribute('aria-pressed',soundEnabled)
}
function chime(){
  for(const [offset,hz] of [[0,660],[0.16,880]]){
    const start=audioContext.currentTime+offset
    const tone=audioContext.createOscillator()
    const gain=audioContext.createGain()
    tone.frequency.value=hz
    gain.gain.setValueAtTime(0.001,start)
    gain.gain.exponentialRampToValueAtTime(0.08,start+0.015)
    gain.gain.exponentialRampToValueAtTime(0.001,start+0.22)
    tone.connect(gain).connect(audioContext.destination)
    tone.start(start)
    tone.stop(start+0.23)
  }
}
function showMessages(){
  const next=JSON.stringify(state.messages)
  if(next===messageSignature)return
  messageSignature=next
  $('messages').replaceChildren()
  $('messageCount').textContent=state.messages.length
  if(!state.messages.length)$('messages').append(el('p','Waiting for a camera to request a second view.','blank'))
  const verbs={check:'Check requested',received:'Request received',matched:'Corroborated'}
  for(const msg of state.messages){
    const row=el('button','','message '+msg.action)
    const route=msg.sender+' → '+msg.recipients.join(', ')
    row.append(el('b',route),el('small',msg.seconds.toFixed(1)+'s'),el('span',verbs[msg.action]+' · '+label(msg.kind)))
    row.title='View '+msg.sender
    row.onclick=()=>$(msg.sender).click()
    $('messages').append(row)
  }
}
function showSignals(active){
  const latest=new Map()
  const now=Math.max(0,...Object.values(state.cameras).map(row=>row.seconds))
  for(const event of state.events){
    if(event.run_id===state.run&&!latest.has(event.id))latest.set(event.id,event)
  }
  const recent=[...latest.values()].filter(e=>now-e.seconds<=12&&!reviewed(e.id))
  recent.sort((a,b)=>Number(b.priority==='high')-Number(a.priority==='high'))
  const faultIds=Object.keys(state.faults)
  const signals=new Set([...faultIds.map(id=>id+state.faults[id].kind),...recent.map(e=>e.id+e.status+e.priority)])
  if(soundEnabled&&lastSignals&&[...signals].some(id=>!lastSignals.has(id)))chime()
  lastSignals=signals
  const top=recent[0]
  const fault=faultIds[0]
  const text=top?label(top.kind)+' · '+top.sources.join(' + ')+' · '+label(top.status)
    :fault?fault+' · '+label(state.faults[fault].kind)
    :active?active+' of 8 cameras updating':'Waiting for camera frames'
  const level=top?.priority==='high'?'High priority':top?'Review':fault?'Feed fault':active?'Monitoring':'Standby'
  $('signal').className=top||fault?'attention':''
  if($('signalState').textContent!==level)$('signalState').textContent=level
  if($('signalText').textContent!==text)$('signalText').textContent=text
  $('inspect').hidden=!top&&!fault
  $('inspect').onclick=()=>top?detail(top):$(fault).click()
  for(const id of ids){
    const event=recent.find(e=>e.sources.includes(id))
    const request=state.messages.find(m=>m.action==='check'&&now-m.seconds<=4&&m.recipients.includes(id)&&recent.some(e=>e.id===m.id))
    const button=$(id)
    const tag=button.querySelector('.tag')
    button.classList.toggle('alert',!!event)
    button.classList.toggle('checking',!event&&!!request)
    tag.textContent=state.faults[id]?.kind|| (event?label(event.kind):request?'Check from '+request.sender:button.classList.contains('live')?'Live':state.cameras[id]?'Last frame':'Waiting')
  }
  const matching=recent.filter(event=>event.status==='corroborated').length
  networkSummary.replaceChildren(
    el('b','Network status'), el('span',active+' / 8 cameras updating'),
    el('span',recent.length+' recent alerts · '+matching+' corroborated'),
    el('span',faultIds.length+' feed faults',faultIds.length?'warn':'')
  )
}
$('expand').onclick=()=>$('stage').requestFullscreen()
$('close').onclick=()=>$('detail').close()
for(const button of document.querySelectorAll('[data-filter]')){
  button.onclick=()=>{
    filter=button.dataset.filter
    for(const b of document.querySelectorAll('[data-filter]')) b.setAttribute('aria-pressed',b===button)
    signature=''
    render()
  }
}
function detail(event){
  $('title').textContent=label(event.kind)
  $('description').textContent=(event.description||"")+'  '+event.camera+(event.global_id?' · '+event.global_id:'')+' · '+event.seconds.toFixed(1)+'s · Review score '+event.confidence.toFixed(2)
  $('download').href=$('evidence').src='/evidence/'+event.evidence
  fetch('/caption/'+event.evidence).then(r=>r.text()).then(text=>{
    if(text && $('evidence').src.endsWith(event.evidence)) $('description').textContent+='  Local model · '+text
  })
  $('sources').replaceChildren()
  for(const other of state.events.filter(e=>e.id===event.id)){
    const button=el('button',other.camera+' · '+other.seconds.toFixed(1)+'s')
    button.setAttribute('aria-pressed',event.evidence===other.evidence)
    button.onclick=()=>detail(other)
    $('sources').append(button)
  }
  $('review').textContent=reviewed(event.id)?'Reopen':'Mark reviewed'
  $('review').onclick=()=>{
    localStorage.setItem('review-'+event.id,reviewed(event.id)?'no':'yes')
    $('detail').close()
    signature=''
    render()
  }
  if(!$('detail').open) $('detail').showModal()
}
function incidents(){
  const unique=[...new Map([...state.events].reverse().map(e=>[e.id,e])).values()].reverse()
  const count=unique.filter(e=>!reviewed(e.id)).length
  $('pending').textContent=count+' unreviewed'
  const rows=unique.filter(e=>filter==='All'||(filter==='High'?e.priority==='high':!reviewed(e.id)))
  rows.sort((a,b)=>Number(reviewed(a.id))-Number(reviewed(b.id))||Number(b.priority==='high')-Number(a.priority==='high'))
  const next=JSON.stringify(rows.map(e=>e.evidence))
  if(next===signature)return
  signature=next
  $('list').replaceChildren()
  if(!rows.length)$('list').append(el('p',unique.length?'No matching incidents.':'No incidents reported. New alerts will appear here.','blank'))
  for(const event of rows){
    const button=el('button','','item'),img=el('img',''),info=el('div','')
    img.src='/evidence/'+event.evidence
    img.alt=''
    img.loading='lazy'
    const high=event.priority==='high'
    info.append(el('small',(reviewed(event.id)?'Reviewed':high?'High priority':'Review')+' · '+label(event.status),high?'warn':''),
      el('b',label(event.kind)),el('span',event.sources.join(' + ')+' · '+event.seconds.toFixed(1)+'s'))
    button.append(img,info)
    button.onclick=()=>detail(event)
    $('list').append(button)
  }
}
let linkSignature=''
function showLinks(){
  const next=JSON.stringify(state.links)
  if(next===linkSignature)return
  linkSignature=next
  $('linkCount').textContent=state.links.length
  $('links').replaceChildren()
  if(!state.links.length)$('links').append(el('p','Waiting for a match between neighbouring cameras.','blank'))
  for(const link of state.links){
    const button=el('button','','link')
    button.append(el('b',link.global_id),el('span',link.source+' → '+link.camera),el('small',link.seconds.toFixed(1)+'s'))
    button.title='Open '+link.camera+' · '+link.label+' · estimated match'
    button.onclick=()=>{selected=link.camera; wall=false; render()}
    $('links').append(button)
  }
}
function render(){
  if(!state)return
  if(currentRun!==state.run){
    currentRun=state.run
    if(lastSignals)lastSignals=new Set()
  }
  if(!selected)selected=Object.keys(state.cameras).sort()[0]
  $('mode').textContent=state.mode
  if(state.web_port){
    $('simulation').href=location.pathname==='/monitor'?'/':'http://127.0.0.1:'+state.web_port+'/'
    $('simulation').target='nagar-city'
    $('mode').title=state.run?'Run '+state.run:'Waiting for browser frames'
  }
  $('clock').textContent=new Date().toLocaleTimeString()
  $('engines').textContent=state.models.join('   ·   ')
  document.querySelector('main').classList.toggle('wall',wall)
  $('wall').textContent=wall?'Single view':'All cameras'
  $('faults').replaceChildren()
  let active=0
  for(const [i,cam] of ids.entries()){
    const row=state.cameras[cam],fault=state.faults[cam],button=$(cam)
    const ok=row&&!fault&&state.now-row.updated<4
    if(fault)$('faults').append(el('div',cam+' · '+label(fault.kind)))
    if(ok)active++
    button.className=fault?'fault':ok?'live':''
    button.setAttribute('aria-pressed',!wall&&cam===selected)
    const url='/frame/'+cam+'?t='+row?.updated
    if(row)image(button.firstChild,url)
    else button.firstChild.removeAttribute('src')
    if(cam!==selected)continue
    $('name').textContent=wall?'Camera wall':cam+' / '+names[i]
    $('empty').hidden=!!row
    if(row)image($('mainFeed'),url)
    else $('mainFeed').removeAttribute('src')
    $('stamp').textContent=fault?label(fault.kind):row?(ok?state.mode:'Last frame')+'  ·  '+row.seconds.toFixed(1)+'s':''
    $('stats').replaceChildren()
    if(row){
      $('stats').append(el('b',row.count+' observations'),el('span','Tick '+row.tick))
      if(row.activity)$('stats').append(el('span',row.activity+' · '+Math.round(row.activity_score*100)+'%'),el('span','Motion '+row.anomaly_ratio.toFixed(2)+'× baseline',row.anomaly_ratio>1?'warn':''))
    }
  }
  $('online').textContent=active+' / 8 updating'
  showSignals(active)
  showMessages()
  showLinks()
  history()
  incidents()
}
async function refresh(){
  try{
    state=await (await fetch('/state')).json()
    render()
  }catch{
    $('signalState').textContent='Disconnected'
    $('signalText').textContent='Waiting for the command centre'
    $('signal').className='attention'
    $('inspect').hidden=true
    $('mode').textContent='Disconnected'
    $('stamp').textContent='Last frame'
    $('online').textContent='No updates'
  }
  setTimeout(refresh,500)
}
refresh()
