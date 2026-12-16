const test=require('node:test')
const a=require('node:assert/strict')
const {memory}=require('./pilot')
const {settings,km}=require('./engine')
const city='PK_LHE',from=[31.52,74.35],to=[31.55,74.36],vehicle='car'
async function setup(n=1){
  const db=memory()
  let time=1750000000000
  const call=(id,op,x={})=>db.call(id,{op,...x},time)
  const register=(id,role='passenger',options={})=>call(id,'register',{role,city,service:city,name:id,vehicle,...options})
  await register('p')
  for(let i=0;i<n;i++){
    await register('d'+i,'driver')
    await call('d'+i,'presence',{pos:[from[0]+i/1000,from[1]],online:true})
  }
  const search=(id='p')=>call(id,'search',{from,to,vehicle})
  await search()
  const view=async (id='p')=>(await call(id,'view')).ride
  const id=(await view()).id
  const act=(op,options={},who='d0')=>call(['offer','withdraw','advance','route'].includes(op)?who:'p',op,{id,who,price:30000,version:op==='offer'?1:2,...options})
  const waiting=async()=>{await act('offer');await act('reject');await act('reconnect',{version:3})}
  return {...db,raw:db.call,id,view,act,call,search,register,waiting,tick:s=>time+=s*1000}
}
test('10 nearest then disjoint group and rejected archive',async()=>{
  const {act,view,tick,call}=await setup(13)
  for(let i=0;i<10;i++){await act('offer',{},'d'+i);await act('reject',{},'d'+i)}
  a.equal((await view()).offers.length,10)
  a.equal((await call('d10','view')).requests.length,0)
  tick(6);await act('more')
  a.equal((await call('d10','view')).requests.length,1)
  a.equal((await call('d1','view')).requests.length,0)
})
test('competing confirmations, participant chat, cash completion and acknowledgement',async()=>{
  const {act,view,call,id,events}=await setup(2)
  await act('offer');await act('offer',{},'d1')
  const result=await Promise.allSettled([act('accept'),act('accept',{},'d1')])
  a.equal(result.filter(r=>r.status==='fulfilled').length,1)
  a.equal(events.filter(e=>e[1]==='confirmed').length,2)
  await a.rejects(call('d1','chat',{id,text:'x'}))
  await act('chat',{text:'سلام'})
  a.equal((await view('d0')).messages[0].text,'سلام')
  for(const state of ['confirmed','arrived','travelling','destination'])await act('advance',{state})
  await act('ack');a.equal((await call('p','history')).items[0].ack,true)
  a.equal(await view('d0'),undefined);await a.rejects(act('chat',{text:'late'}))
})
test('reconnect must be accepted by driver at same fare',async()=>{
  const {waiting,view,call,id}=await setup()
  await waiting();a.equal((await view()).state,'searching')
  await call('d0','accept',{id,version:4,price:30000})
  a.equal((await view()).state,'confirmed')
})
test('changed price needs fresh consent',async()=>{
  const {waiting,act,view}=await setup()
  await waiting();await act('offer',{price:40000,version:4})
  a.deepEqual((await view()).offers[0].previous,[30000])
  await a.rejects(act('accept',{version:5}))
  await act('accept',{price:40000,version:5});a.equal((await view()).price,40000)
})
test('decline, cooldown, timeout and lost heartbeat',async()=>{
  const {waiting,act,view,tick}=await setup()
  await waiting();await act('withdraw',{version:4})
  await a.rejects(act('reconnect',{version:5}))
  tick(61);await act('reconnect',{version:5});tick(41)
  const o=(await view()).offers[0];a.equal(o.state,'expired');a.equal(o.available,false)
})
test('single reservation across passengers',async()=>{
  const {act,register,search,view,call}=await setup()
  await register('q');await search('q');const id=(await view('q')).id
  await act('offer');await act('offer',{id});await act('accept')
  await a.rejects(call('q','accept',{id,who:'d0',price:30000,version:2}))
  a.equal((await view('q')).offers[0].state,'busy')
})
test('cancel, revoke, report, block and delete',async()=>{
  const {act,call,rows,id,view}=await setup()
  await act('offer');await act('accept');await act('cancel')
  a.equal(rows.get('rides/'+id).from,null)
  await act('report',{text:'test'});await act('block');await call('p','delete')
  a.equal((await call('p','view')).me,undefined)
  a.equal(await view('d0'),undefined)
})
test('invalid settings, GPS, roles and stale requests',async()=>{
  const {call,act,tick,view}=await setup()
  a.throws(()=>settings({groups:999}));a.equal(km(from,from),0)
  await a.rejects(call('p','admin'));await a.rejects(call('d0','presence',{online:true,pos:[91,0]}))
  tick(76);await a.rejects(act('offer'));tick(901);a.equal(await view(),undefined)
})
test('two real road legs summed, missing routes never guessed',async()=>{
  const {road}=require('./routes'),points=[from,from,to]
  a.deepEqual(await road(points,'test',async()=>({ok:true,json:async()=>({routes:[{legs:[{distanceMeters:2000},{distanceMeters:10000}]}]})})),[2000,10000,12000])
  a.equal(await road(points,null),null)
  a.equal(await road(points,'test',async()=>({ok:false})),null)
})
test('only matching vehicles and service cities see pins; expiry revokes access',async()=>{
  const {register,call,tick,act,view}=await setup()
  await register('bike','driver',{vehicle:'bike'})
  await register('other','driver',{service:'PK_KHI'})
  await call('bike','presence',{online:true,pos:from})
  await call('other','presence',{online:true,pos:[24.86,67.01]})
  for(const id of ['bike','other'])a.equal((await call(id,'view')).requests.length,0)
  await act('offer');await act('reject')
  a.equal((await call('d0','view')).requests.length,0)
  await act('reconnect',{version:3});tick(41)
  a.equal((await call('d0','view')).requests.length,0)
  a.equal((await view()).offers[0].state,'expired')
})
test('moderation limits, suspended cancellation and audit privacy',async()=>{
  const db=await setup(),{rows,act,call,id}=db
  await act('offer');await act('accept');await act('chat',{text:'private'})
  const payload=await db.raw('owner',{op:'admin',target:'d0',action:'suspend'},1750000000000,true)
  a.ok(!JSON.stringify(payload).includes('private'))
  a.equal((await call('d0','view')).suspended,true)
  await a.rejects(call('d0','chat',{id,text:'x'}))
  await call('d0','cancel',{id})
  a.ok([...rows.keys()].some(k=>k.startsWith('audit/')))
})
test('route daily hard cap and request cooldown',async()=>{
  const {act,rows,tick}=await setup()
  rows.get('config/main').routes=1
  a.equal((await act('route',{version:1})).route.length,3)
  tick(31)
  await a.rejects(act('route',{version:1}),/limit/)
})
test('withdrawal invalidates stale fare selection and grants no pin access',async()=>{
  const {act,call,view}=await setup()
  await act('offer');await act('withdraw')
  await a.rejects(act('accept'))
  a.equal((await view()).offers[0].state,'withdrawn')
  a.equal((await call('d0','view')).requests.length,0)
})
test('a retried chat sends one notification, and repeated text can use a new nonce',async()=>{
  const {act,view,events}=await setup()
  await act('offer');await act('accept')
  const payload={text:'hello',nonce:'n1'}
  await act('chat',payload);await act('chat',payload)
  a.equal(events.filter(e=>e[1]==='message').length,1)
  await a.rejects(act('chat',{...payload,text:'changed'}),/stale/)
  await act('chat',{...payload,nonce:'n2'})
  a.equal((await view()).messages.length,2)
})
test('search and group retries cannot duplicate an invitation batch',async()=>{
  const {act,call,view,tick,rows}=await setup()
  await act('cancel')
  const args={from,to,vehicle,nonce:'retry'}
  await call('p','search',args)
  const r=await view()
  await call('p','search',args)
  a.equal((await view()).id,r.id)
  tick(6);await call('p','more',{id:r.id,group:r.group})
  tick(6);await a.rejects(call('p','more',{id:r.id,group:r.group}),/stale/)
  a.equal(rows.get('rides/'+r.id).group,2)
})
test('owner paging reaches older reports and extra accounts without credentials or locations',async()=>{
  const {rows,raw}=await setup()
  for(let i=0;i<104;i++){
    rows.set('users/a'+i,{name:'test',role:'passenger',token:'hidden',pos:from})
    rows.set('reports/r'+i,{t:i,text:'test'})
  }
  const get=args=>raw('owner',{op:'admin',...args},1750000000000,true)
  const first=await get({})
  const second=await get({userAfter:first.userNext,reportAfter:first.reportNext})
  a.equal(first.reports[0].t,103)
  a.equal(second.reports.length,4)
  a.equal(new Set([...first.accounts,...second.accounts].map(x=>x.id)).size,106)
  a.ok(first.accounts.every(x=>!x.token&&!x.pos))
})
test('nearest driver wins even after the first 300 query records',async()=>{
  const {rows,call,act,search,view}=await setup()
  await act('cancel')
  const driver=rows.get('users/d0')
  for(let i=0;i<310;i++){
    const id='extra'+i
    rows.set('users/'+id,{...driver,id,pos:[31.55,74.35],latBand:3155})
  }
  rows.set('users/zLast',{...driver,id:'zLast',pos:[31.52001,74.35]})
  await search()
  const ride=rows.get('rides/'+(await view()).id)
  a.equal(ride.invited.length,10)
  a.ok(ride.invited.includes('zLast'))
  await call('zLast','presence',{online:false})
  a.equal(rows.get('users/zLast').latBand,null)
})
