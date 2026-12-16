'use strict'
// The caller commits all staged writes only after the last read.
const vehicles=['bike','rickshaw','car','van','bus']
const defaults={cities:{},radii:[2,5,10],groups:4,ttl:120,wait:40,search:900,
  fresh:75,cooldown:60,retries:3,daily:20,routes:100,retention:30}
const live=['confirmed','arrived','travelling','destination']
const pending=['invited','active','waiting']
const check=(ok,why='invalid')=>{if(!ok) throw Error(why)}
function point(p){
  check(Array.isArray(p)&&p.length===2&&p.every(Number.isFinite)&&Math.abs(p[0])<=90&&Math.abs(p[1])<=180,'location')
  return p
}
function km([a,b],[c,d]){
  const r=Math.PI/180
  return 12742*Math.asin(Math.sqrt(Math.min(1,Math.sin((a-c)*r/2)**2+
    Math.cos(a*r)*Math.cos(c*r)*Math.sin((b-d)*r/2)**2)))
}
function clean(s,n=60){
  check(typeof s==='string'&&s.trim()&&s.length<=n&&!/[\p{Cc}]/u.test(s))
  return s.trim()
}
function key(s){check(typeof s==='string'&&/^[a-zA-Z0-9_-]{1,100}$/.test(s)&&!(s in Object.prototype));return s}
function settings(input){
  const c={...defaults,...input}
  for(const k of Object.keys(c))check(Object.hasOwn(defaults,k))
  for(const [k,max] of Object.entries({groups:6,ttl:900,wait:300,search:3600,fresh:120,cooldown:600,retries:5,daily:100,routes:10000,retention:90}))
    check(Number.isInteger(c[k])&&c[k]>=(k==='routes'?0:1)&&c[k]<=max)
  check(Array.isArray(c.radii)&&c.radii.length>0&&c.radii.length<=6&&c.radii.every(r=>Number.isFinite(r)&&r>0&&r<=100))
  check(c.cities&&typeof c.cities==='object'&&!Array.isArray(c.cities))
  check(c.radii.every((r,i)=>!i||c.radii[i-1]<r))
  for(const [id,v] of Object.entries(c.cities)){
    key(id);clean(v.name);point(v.center)
    check(/^[A-Z]{2}$/.test(v.country)&&/^[A-Z]{3}$/.test(v.currency)&&[0,1,2,3].includes(v.digits))
    check(typeof v.enabled==='boolean'&&Number.isFinite(v.radius)&&v.radius>0&&v.radius<=200)
    clean(v.zone)
    try{new Intl.DateTimeFormat('en',{timeZone:v.zone})}catch{throw Error('invalid')}
  }
  return c
}
const near=(city,p)=>city?.enabled&&km(city.center,point(p))<=city.radius
const fresh=(u,t,c)=>!!(u?.pos&&u.online&&!u.disabled&&t-u.at<c.fresh*1000)
const eligible=(d,p,r,t,c)=>!!(p&&!p.disabled&&d?.role==='driver'&&fresh(d,t,c)&&!d.ride&&
  d.service===r.city&&d.vehicle===r.vehicle&&near(c.cities[r.city],d.pos)&&
  !d.blocks.includes(p.id)&&!p.blocks.includes(d.id))
function status(o,t){return pending.includes(o.state)&&t>=o.until?'expired':o.state}
const publicUser=u=>({name:u.name,role:u.role,city:u.city,service:u.service,vehicle:u.vehicle})
async function run(db,id,x,t,admin=false){
  key(id)
  const {get,put,remove,list,notify}=db
  const op=x.op, day=new Date(t).toISOString().slice(0,10)
  if(op==='admin')check(admin,'forbidden')
  const c=settings(await get('config/main')||{})
  const cities=Object.fromEntries(Object.entries(c.cities).filter(([,v])=>v.enabled))
  const user=k=>get('users/'+key(k)),save=u=>put('users/'+u.id,u)
  const path='users/'+id,u=await user(id)
  if(op==='admin'){
    if(x.config)put('config/main',settings(x.config))
    if(x.target){
      const a=await user(x.target);check(a&&['suspend','block','restore'].includes(x.action))
      a.disabled=x.action==='restore'?'':x.action
      a.online=false;a.pos=null;a.latBand=null;save(a)
    }
    if(x.report){
      const path='reports/'+key(x.report),report=await get(path);check(report)
      put(path,{...report,review:clean(x.review,300),by:id,reviewed:t})
    }
    if(x.target||x.config||x.report)put('audit/'+db.uuid(),{id,t,target:x.target||null,report:x.report||null,config:!!x.config})
    if(x.target||x.report||x.config)return {saved:true}
    const reports=await list('reports',[],101,'t',x.reportAfter?key(x.reportAfter):null)
    const accounts=await list('users',[],101,null,x.userAfter?key(x.userAfter):null)
    return {config:c,reports:reports.slice(0,100),usage:await get('usage/'+day)||{},
      reportNext:reports.length>100?reports[99].id:null,userNext:accounts.length>100?accounts[99].id:null,
      counts:await db.counts(),accounts:accounts.slice(0,100).map(a=>({id:a.id,name:a.name,role:a.role,disabled:a.disabled||''}))}
  }
  if(op==='register'){
    check(!u&&['driver','passenger'].includes(x.role)&&cities[key(x.city)])
    const driver=x.role==='driver'
    if(driver)check(cities[key(x.service)]&&vehicles.includes(x.vehicle))
    save({id,name:clean(x.name),city:x.city,service:driver?x.service:x.city,role:x.role,
      vehicle:driver?x.vehicle:'',ride:null,blocks:[],online:false,pos:null,at:0})
    return {}
  }
  if(op==='view'&&!u)return {cities}
  if(op==='view'&&u.disabled)return {cities,me:publicUser(u),suspended:true,ride:u.ride?{id:u.ride}:null}
  check(u,'register')
  if(op==='delete'){
    check(!u.ride,'busy')
    remove(path);put('erasures/'+id,{id,t});return {}
  }
  check(!u.disabled||op==='cancel'||op==='report','suspended')
  const driver=u.role==='driver'
  const ride=k=>get('rides/'+key(k))
  const saveRide=r=>put('rides/'+r.id,r)
  const active=u.ride?await ride(u.ride):null
  function end(r,state){
    r.state=state;r.end=t;r.invited=[];r.from=null;r.to=null;r.offers={};r.messages=[]
    saveRide(r)
  }
  if(active?.state==='searching'&&active.until<=t){
    end(active,'expired');u.ride=null;save(u)
    if(op!=='view')return {expired:true}
  }
  if(op==='token'){u.token=clean(x.token,4096);save(u);return {}}
  if(op==='presence'){
    check(driver)
    u.online=x.online===true
    u.session=u.online&&x.session?key(x.session):null
    u.pos=u.online?point(x.pos):null
    u.latBand=u.pos?Math.floor(u.pos[0]*100):null
    if(u.online&&!u.ride)check(near(cities[u.service],u.pos),'area')
    u.at=t;save(u);return {}
  }
  const summary=r=>({id:r.id,state:r.state,t:r.t,vehicle:r.vehicle,currency:r.currency,
    digits:r.digits,price:r.price??null,ack:r.ack||false,city:r.city})
  const detail=r=>({...summary(r),from:r.from,to:r.to,passenger:r.passenger,until:r.until})
  if(op==='view'){
    const v={cities,me:publicUser(u),online:fresh(u,t,c),requests:[],now:t}
    if(u.ride){
      const r=active
      v.ride=detail(r)
      if(r.state==='searching'){
        v.ride.more=r.group<c.groups;v.ride.group=r.group
        v.ride.offers=await Promise.all(Object.entries(r.offers).filter(([,o])=>o.price).map(async ([who,o])=>{
          let state=status(o,t)
          const available=eligible(await user(who),u,r,t,c)
          if(!available&&['active','waiting'].includes(state))state='busy'
          return {...o,who,state,available,
            reconnectable:available&&o.tries<c.retries&&
              (['rejected','declined'].includes(state)||state==='expired'&&o.state==='waiting')&&
              (!o.last||t-o.last>=c.cooldown*1000)}
        }))
      }else{
        const d=await user(r.d)
        Object.assign(v.ride,{driver:r.driver,messages:r.messages.map(m=>({text:m.text,t:m.t,mine:m.driver===driver})),
          position:fresh(d,t,c)?d.pos:null})
      }
    }else if(driver&&fresh(u,t,c)){
      for(const r of await list('rides',[['invited','array-contains',id],['state','==','searching']],60)){
        const o=r.offers[id]
        if(r.until>t&&o&&pending.includes(status(o,t))&&eligible(u,await user(r.p),r,t,c))
          v.requests.push({...detail(r),offer:o})
      }
    }
    return v
  }
  if(op==='history')return {items:(await list('rides',[[driver?'d':'p','==',id]],50,'t')).map(summary)}
  if(op==='search'||op==='more'){
    check(!driver&&cities[u.city],'area')
    const city=cities[u.city]
    let r=active
    if(op==='search'){
      if(x.nonce&&u.searchNonce===key(x.nonce))return {}
      u.searchNonce=x.nonce||null
      check(!u.ride&&vehicles.includes(x.vehicle),'busy')
      check(near(city,x.from)&&near(city,x.to)&&km(x.from,x.to)>0,'area')
      u.daily=u.day===day?u.daily+1:1;u.day=day;check(u.daily<=c.daily,'limit')
      r={id:db.uuid(),p:id,passenger:u.name,city:u.city,vehicle:x.vehicle,currency:city.currency,
        digits:city.digits,from:x.from,to:x.to,state:'searching',t,until:t+c.search*1000,
        group:0,offers:{},invited:[],messages:[]}
      u.ride=r.id;save(u)
    }
    check(r&&r.state==='searching'&&r.group<c.groups&&(!r.group||x.id===r.id&&t-r.last>=5000),'limit')
    if(op==='more'&&x.group!=null)check(x.group===r.group,'stale')
    // A latitude band conservatively bounds the search even across the date line.
    // Apply the ten-driver limit only after measuring every eligible candidate.
    const delta=c.radii.at(-1)/110
    const pool=(await list('users',[
      ['service','==',r.city],['vehicle','==',r.vehicle],['online','==',true],['ride','==',null],
      ['latBand','>=',Math.floor((r.from[0]-delta)*100)],
      ['latBand','<=',Math.floor((r.from[0]+delta)*100)]
    ],null))
      .filter(d=>!r.invited.includes(d.id)&&eligible(d,u,r,t,c))
      .map(d=>({d,distance:km(d.pos,r.from)})).sort((a,b)=>a.distance-b.distance)
    let radius=0
    for(const n of c.radii.slice(Math.min(r.group,c.radii.length-1))){
      radius=n
      if(pool.filter(a=>a.distance<=n).length>=10)break
    }
    for(const {d,distance} of pool.filter(a=>a.distance<=radius).slice(0,10)){
      r.invited.push(d.id)
      r.offers[d.id]={name:d.name,state:'invited',until:t+c.ttl*1000,distance,tries:0,version:1}
      notify(d,'request')
    }
    r.group++;r.last=t;saveRide(r);return {}
  }
  const r=await ride(x.id)
  check(r,'missing')
  const participant=r.p===id||r.d===id
  if(op==='report'||op==='block'||op==='ack'){
    check(participant,'forbidden')
    if(op==='ack'){check(!driver&&r.state==='completed');r.ack=true;saveRide(r);return {}}
    const target=driver?r.p:r.d
    if(op==='block'){
      check(target&&!live.includes(r.state));if(!u.blocks.includes(target))u.blocks.push(target)
      save(u)
    }else put('reports/'+db.uuid(),{from:id,target:target||null,ride:r.id,text:clean(x.text,500),t})
    return {}
  }
  if(op==='cancel'||op==='advance'||op==='chat'){
    check(participant&&u.ride===r.id,'forbidden')
    if(r.state==='searching'){check(op==='cancel');end(r,'cancelled');u.ride=null;save(u);return {}}
    check(live.includes(r.state))
    const other=await user(driver?r.p:r.d)
    check(other?.ride===r.id)
    if(op==='chat'){
      const nonce=x.nonce==null?null:key(x.nonce)
      const text=clean(x.text,400)
      const previous=nonce&&r.messages.find(m=>m.nonce===nonce&&m.driver===driver)
      if(previous){check(previous.text===text,'stale');return {}}
      check(!other.disabled&&r.messages.length<150,'limit')
      r.messages.push({text,driver,t,nonce})
    }else{
      if(op==='advance')check(driver&&x.state===r.state&&!other.disabled,'stale')
      r.state=op==='cancel'?'cancelled':[...live,'completed'][live.indexOf(r.state)+1]
      if(!live.includes(r.state)){
        u.ride=other.ride=null;save(u);save(other);end(r,r.state)
      }
    }
    notify(other,op==='chat'?'message':r.state);saveRide(r);return {}
  }
  check(r.state==='searching'&&r.until>t,'expired')
  const p=await user(r.p),d=driver?u:await user(x.who)
  check(p?.ride===r.id&&d&&(driver||r.p===id),'forbidden')
  const o=r.offers[d.id]
  check(o&&o.version===x.version,'stale')
  const state=status(o,t)
  if(op==='reject'||op==='withdraw'){
    check(op==='reject'?!driver&&state==='active':driver&&pending.includes(state))
    o.state=driver?(state==='waiting'?'declined':'withdrawn'):'rejected'
  }else{
    check(eligible(d,p,r,t,c),'busy')
    if(op==='route'){
      check(driver&&pending.includes(state))
      if(o.road)return {road:o.road}
      const path='usage/'+day,usage=await get(path)||{routes:0}
      check(usage.routes<c.routes&&(!o.attempt||t-o.attempt>=30000),'limit')
      usage.routes++;put(path,usage);o.attempt=t;saveRide(r)
      return {route:[d.pos,r.from,r.to]}
    }
    if(op==='offer'){
      check(driver&&['invited','waiting'].includes(state)&&Number.isSafeInteger(x.price)&&x.price>0&&x.price!==o.price)
      if(state==='waiting')o.previous=[...(o.previous||[]),o.price]
      o.price=x.price;o.state='active';o.until=t+c.ttl*1000
    }else if(op==='reconnect'){
      check(!driver&&['rejected','declined'].includes(state==='expired'&&o.state==='waiting'?'declined':state))
      check(o.tries<c.retries&&(!o.last||t-o.last>=c.cooldown*1000),'limit')
      o.tries++;o.last=t;o.until=t+c.wait*1000;o.state='waiting'
    }else{
      check(op==='accept'&&(driver?state==='waiting':state==='active')&&x.price===o.price,'stale')
      r.d=d.id;r.driver=d.name;r.price=o.price;r.offers={};r.invited=[];r.state='confirmed'
      d.ride=r.id;save(d);saveRide(r);notify(d,'confirmed');notify(p,'confirmed');return {}
    }
  }
  o.version++;saveRide(r);notify(driver?p:d,o.state);return {}
}
module.exports={run,settings,defaults,km,live}
