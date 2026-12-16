// Run with emulators:exec only. Never accept a remote host.
const assert=require('node:assert/strict')
const project='demo-online-drive'
const fsHost='127.0.0.1:8080',authHost='127.0.0.1:9099'
const authUrl='http://'+authHost+'/identitytoolkit.googleapis.com/v1/accounts:signUp?key=demo'
async function post(url,body,token){
  const res=await fetch(url,{method:'POST',headers:{'Content-Type':'application/json',
    ...(token?{Authorization:'Bearer '+token}:{})},body:JSON.stringify(body)})
  return res.json()
}
async function main(){
  assert.equal(process.env.FIRESTORE_EMULATOR_HOST,fsHost)
  assert.equal(process.env.FIREBASE_AUTH_EMULATOR_HOST,authHost)
  const admin=require('../functions/node_modules/firebase-admin')
  assert.equal(process.env.GCLOUD_PROJECT,project)
  process.env.FUNCTIONS_EMULATOR='true'
  const {drive,cleanup,disconnect,alert}=require('../functions/index')
  const express=require('../functions/node_modules/express')
  const http=require('node:http').createServer(express().use(express.json()).post('/',drive))
  await new Promise(resolve=>http.listen(0,'127.0.0.1',resolve))
  http.unref()
  const url='http://127.0.0.1:'+http.address().port
  const denied=await post(url,{data:{op:'view'}})
  assert.equal(denied.error.status,'UNAUTHENTICATED')
  const db=admin.firestore()
  await db.doc('config/main').set(require('../functions/pilot').config)
  async function account(role){
    const {idToken,localId}=await post(authUrl,{returnSecureToken:true})
    assert.ok(idToken)
    const call=async(op,args={})=>post(url,{data:{op,...args}},idToken)
    const profile={name:role,role,city:'PK_LHE',service:'PK_LHE',vehicle:'car'}
    assert.ok((await call('register',profile)).result)
    const profileUrl='http://'+fsHost+'/v1/projects/'+project+'/databases/(default)/documents/users/'+localId
    for(const method of ['GET','PATCH']){
      const res=await fetch(profileUrl,{method,headers:{Authorization:'Bearer '+idToken,'Content-Type':'application/json'},
        body:method==='PATCH'?'{"fields":{}}':undefined})
      assert.equal(res.status,403)
    }
    assert.ok((await call('admin')).error)
    return {call,localId}
  }
  const p=await account('passenger'),a=await account('driver'),b=await account('driver')
  assert.ok((await a.call('token',{token:'emulator-fixture'})).result)
  const from=[31.52,74.35]
  for(const d of [a,b])assert.ok((await d.call('presence',{online:true,pos:from})).result)
  assert.ok((await p.call('search',{from,to:[31.54,74.34],vehicle:'car'})).result)
  const {id}=(await p.call('view')).result.ride
  const queue=await db.collection('events').get()
  assert.equal(queue.size,1)
  const snapshot=queue.docs[0]
  assert.deepEqual(Object.keys(snapshot.data()).sort(),['event','t','to'])
  const event={data:snapshot,params:{event:snapshot.id}}
  await Promise.all([alert.run(event),alert.run(event)])
  assert.equal((await snapshot.ref.get()).exists,false)
  for(const d of [a,b])assert.ok((await d.call('offer',{id,version:1,price:30000})).result)
  const results=await Promise.all([a,b].map(d=>p.call('accept',{id,who:d.localId,price:30000,version:2})))
  assert.equal(results.filter(r=>r.result).length,1)
  const loser=results[0].result?b:a
  assert.ok((await loser.call('chat',{id,text:'denied'})).error)
  const args={id,text:'fixture',nonce:'chat1'}
  assert.ok((await p.call('chat',args)).result)
  assert.ok((await p.call('chat',args)).result)
  assert.equal((await p.call('view')).result.ride.messages.length,1)
  assert.ok((await p.call('cancel',{id})).result)
  assert.ok((await p.call('chat',args)).error)
  const row=(await db.doc('rides/'+id).get()).data()
  assert.deepEqual(row.messages,[]);assert.equal(row.from,null);assert.equal(row.state,'cancelled')
  const answered=results[0].result?a:b
  assert.ok((await p.call('report',{id,text:'fixture'})).result)
  assert.ok((await p.call('block',{id})).result)
  await db.doc('users/'+answered.localId).update({session:'new'})
  const disconnected=session=>disconnect.run({params:{uid:answered.localId},data:{before:{val:()=>session},after:{val:()=>null}}})
  await disconnected('old')
  assert.equal((await answered.call('view')).result.online,true)
  await disconnected('new')
  assert.equal((await answered.call('view')).result.online,false)
  assert.equal((await db.doc('users/'+answered.localId).get()).data().latBand,null)
  if(process.env.FIREBASE_DATABASE_EMULATOR_HOST){
    assert.equal(process.env.FIREBASE_DATABASE_EMULATOR_HOST,'127.0.0.1:9000')
    const url='http://127.0.0.1:9000/connections/'+p.localId+'.json?ns='+project+'-default-rtdb'
    for(const method of ['GET','PUT']){
      const r=await fetch(url,{method,body:method==='PUT'?JSON.stringify('a'.repeat(24)):undefined})
      assert.ok([401,403].includes(r.status))
    }
  }
  assert.ok((await p.call('delete')).result)
  await cleanup.run({})
  assert.equal((await db.doc('users/'+p.localId).get()).exists,false)
  assert.equal((await db.doc('rides/'+id).get()).data().p,undefined)
  assert.equal((await db.collection('reports').get()).size,0)
  await assert.rejects(admin.auth().getUser(p.localId),{code:'auth/user-not-found'})
  console.log('Disconnect, reporting, deletion and anonymous access checks passed')
  console.log('Emulator transaction, isolation and revocation checks passed')
  http.close()
  await admin.app().delete()
}
main().catch(e=>{console.error(e);process.exitCode=1})
