const {initializeApp}=require('firebase-admin/app')
const {getDatabase}=require('firebase-admin/database')
const {onValueWritten}=require('firebase-functions/v2/database')
const {getAuth}=require('firebase-admin/auth')
const {getFirestore,FieldValue,FieldPath}=require('firebase-admin/firestore')
const {getMessaging}=require('firebase-admin/messaging')
const {onCall,HttpsError}=require('firebase-functions/v2/https')
const {onSchedule}=require('firebase-functions/v2/scheduler')
const {onDocumentCreated}=require('firebase-functions/v2/firestore')
const {randomUUID}=require('node:crypto')
const {run,live,settings}=require('./engine')
const {road}=require('./routes')
initializeApp()
const db=getFirestore()
const emulator=process.env.FUNCTIONS_EMULATOR==='true'
const paidRoutes=!emulator&&process.env.ROUTES_ENABLED==='true'
const ref=k=>db.doc(k)
const query=(path,filters)=>filters.reduce((q,args)=>q.where(...args),db.collection(path))
async function counts(){
  const tally=async(path,...filters)=>(await query(path,filters).count().get()).data().count
  const [drivers,passengers,ongoing,completed,reports]=await Promise.all([
    tally('users',['role','==','driver']),tally('users',['role','==','passenger']),
    tally('rides',['state','in',live]),tally('rides',['state','==','completed']),tally('reports')])
  return {drivers,passengers,ongoing,completed,reports}
}
exports.drive=onCall({secrets:paidRoutes?['ROUTES_KEY']:[],enforceAppCheck:!emulator,maxInstances:4,timeoutSeconds:25},async req=>{
  const id=req.auth?.uid,x=req.data
  if(!id)throw new HttpsError('unauthenticated','login')
  if(typeof x?.op!=='string'||JSON.stringify(x).length>16000)throw new HttpsError('invalid-argument','invalid')
  const admin=req.auth.token.admin===true
  if(!emulator&&!admin&&req.auth.token.pilot!==true)throw new HttpsError('permission-denied','pilot')
  try{
    // Count denied state changes too. Keep the limiter separate from rollbacks.
    await db.runTransaction(async tx=>{
      const meter=ref('limits/'+id),limit=(await tx.get(meter)).data(),now=Date.now()
      const n=limit?.until>now?limit.n+1:1
      if(n>60)throw Error('limit')
      tx.set(meter,{n,until:n===1?now+60000:limit.until})
    })
    if(!emulator&&x.op==='presence'&&x.online===true){
      if(!x.session||(await getDatabase().ref('connections/'+id).get()).val()!==x.session)
        throw Error('stale')
    }
    const result=await db.runTransaction(async tx=>{
      const t=Date.now(),writes=[],events=[]
      let reads=0
      const get=async k=>{reads++;return (await tx.get(ref(k))).data()}
      if(await get('erasures/'+id))throw Error('deleted')
      const adapter={get,uuid:randomUUID,counts,
        put:(k,v)=>writes.push(()=>tx.set(ref(k),v)),
        remove:k=>writes.push(()=>tx.delete(ref(k))),
        list:async(path,filters,n,order,after)=>{
          let q=query(path,filters)
          if(order)q=q.orderBy(order,'desc')
          if(after){
            const cursor=await tx.get(ref(path+'/'+after));reads++
            if(!cursor.exists)throw Error('stale')
            if(!order)q=q.orderBy(FieldPath.documentId())
            q=q.startAfter(cursor)
          }
          const docs=(await tx.get(n==null?q:q.limit(n))).docs
          reads+=Math.max(1,docs.length)
          return docs.map(d=>({...d.data(),id:d.id}))
        },
        notify:(u,event)=>{if(u.token)events.push({to:u.id,event,t})}
      }
      const value=await run(adapter,id,x,t,admin)
      for(const write of writes)write()
      for(const event of events)tx.create(db.collection('events').doc(),event)
      return {value,reads,writes:writes.length+events.length,alerts:events.length}
    })
    console.info('drive', {operation:x.op,reads:result.reads,writes:result.writes,alerts:result.alerts,
      bytes:Buffer.byteLength(JSON.stringify(result.value))})
    const value=result.value
    if(value.route){
      const distances=await road(value.route,paidRoutes?process.env.ROUTES_KEY:null)
      if(!distances)return {road:null}
      return db.runTransaction(async tx=>{
        const doc=ref('rides/'+x.id),r=(await tx.get(doc)).data()
        const o=r?.offers[id]
        if(!o||o.version!==x.version||o.until<=Date.now()||r.until<=Date.now())return {road:null}
        o.road=distances;tx.update(doc,{offers:r.offers});return {road:distances}
      })
    }
    return value
  }catch(e){
    const known=['location','area','busy','stale','expired','register','invalid','limit','missing','forbidden','suspended','deleted']
    if(known.includes(e.message))throw new HttpsError('failed-precondition',e.message)
    console.error('drive failure',e.code||'internal')
    throw new HttpsError('unavailable','retry')
  }
})
exports.alert=onDocumentCreated('events/{event}',async e=>{
  // Claim the event once. Replayed triggers cannot send a second notification.
  const item=await db.runTransaction(async tx=>{
    const snapshot=await tx.get(e.data.ref)
    if(!snapshot.exists)return null
    tx.delete(e.data.ref)
    return snapshot.data()
  })
  if(!item)return
  if(!emulator&&Date.now()-item.t<120000){
    const u=(await ref('users/'+item.to).get()).data()
    if(u?.token&&!u.disabled){
      try{
        await getMessaging().send({token:u.token,notification:{title:'Online Drive',body:'رائیڈ کی نئی اطلاع • Ride update'},
          data:{event:item.event,id:e.params.event},android:{notification:{tag:e.params.event}},
          apns:{headers:{'apns-collapse-id':e.params.event}}})
      }catch(err){console.warn('notification',err.code)}
    }
  }

})
async function erase(id){
  try{await getAuth().deleteUser(id)}catch(e){if(e.code!=='auth/user-not-found')throw e}
  for(const field of ['p','d','invited']){
    const docs=await db.collection('rides').where(field,field==='invited'?'array-contains':'==',id).get()
    for(const doc of docs.docs)await db.runTransaction(async tx=>{
      const r=(await tx.get(doc.ref)).data()
      if(!r)return
      if(field==='invited'){
        delete r.offers[id];r.invited=r.invited.filter(k=>k!==id)
      }else{
        delete r[field];delete r[field==='p'?'passenger':'driver']
      }
      tx.set(doc.ref,r)
    })
  }
  for(const field of ['from','target']){
    const docs=await db.collection('reports').where(field,'==',id).get()
    for(const doc of docs.docs)await doc.ref.delete()
  }
  for(const doc of (await db.collection('users').where('blocks','array-contains',id).get()).docs)
    await doc.ref.update({blocks:FieldValue.arrayRemove(id)})
  if(!emulator)await getDatabase().ref('connections/'+id).remove()
  await ref('limits/'+id).delete()
  await ref('erasures/'+id).delete()
}
exports.cleanup=onSchedule({schedule:'every 5 minutes',maxInstances:1},async()=>{
  const now=Date.now(),c=settings((await ref('config/main').get()).data()||{})
  for(const d of (await db.collection('erasures').limit(20).get()).docs)await erase(d.id)
  for(const doc of (await db.collection('users').where('online','==',true).where('at','<=',now-c.fresh*1000).limit(300).get()).docs)
    await doc.ref.update({online:false,pos:null,latBand:null},{lastUpdateTime:doc.updateTime}).catch(()=>{})
  for(const doc of (await db.collection('rides').where('state','==','searching').where('until','<=',now).limit(200).get()).docs){
    await db.runTransaction(async tx=>{
      const r=(await tx.get(doc.ref)).data()
      if(r?.state!=='searching'||r.until>now)return
      const user=ref('users/'+r.p),u=(await tx.get(user)).data()
      if(u?.ride===r.id)tx.update(user,{ride:null})
      tx.update(doc.ref,{state:'expired',end:now,from:null,to:null,offers:{},invited:[]})
    })
  }
  for(const [path,field,age] of [['rides','end',c.retention],['reports','t',c.retention],['audit','t',90],['limits','until',1],['events','t',1]]){
    const batch=db.batch()
    const docs=await db.collection(path).where(field,'<',now-86400000*age).limit(400).get()
    for(const d of docs.docs)batch.delete(d.ref)
    if(docs.size)await batch.commit()
  }
})
exports.disconnect=onValueWritten('/connections/{uid}',async e=>{
  const previous=e.data.before.val()
  if(!previous||previous===e.data.after.val())return
  const user=ref('users/'+e.params.uid)
  await db.runTransaction(async tx=>{
    const u=(await tx.get(user)).data()
    if(u?.session===previous)tx.update(user,{pos:null,latBand:null,online:false,session:null})
  })
})
