const {run,defaults,live}=require('./engine')
const {randomUUID:uuid}=require('node:crypto')
const city={name:'لاہور · Lahore',country:'PK',center:[31.52,74.35],currency:'PKR',digits:2,zone:'Asia/Karachi',radius:40,enabled:true}
const config={...defaults,cities:{PK_LHE:city,PK_KHI:{...city,name:'کراچی · Karachi',center:[24.86,67.01]}}}
function memory(){
  const rows=new Map([['config/main',structuredClone(config)]]),events=[]
  let queue=Promise.resolve()
  function call(uid,x,t=Date.now(),admin=false){
    const work=queue.then(async()=>{
      const copy=structuredClone(rows),out=[]
      const data=await run({uuid,get:k=>structuredClone(copy.get(k)),put:(k,v)=>copy.set(k,v),remove:k=>copy.delete(k),
        notify:(u,event)=>out.push([u.id,event]),counts:()=>{
          const all=[...copy.values()]
          return {drivers:all.filter(r=>r.role==='driver').length,passengers:all.filter(r=>r.role==='passenger').length,
            ongoing:all.filter(r=>live.includes(r.state)).length,completed:all.filter(r=>r.state==='completed').length,
            reports:[...copy.keys()].filter(k=>k.startsWith('reports/')).length}
        },
        list:(path,where,n,order,after)=>{const items=[...copy].filter(([k])=>k.startsWith(path+'/')).map(([k,v])=>({...v,id:k.split('/')[1]}))
          .filter(v=>where.every(([k,op,a])=>op==='=='?v[k]===a:op==='>='?v[k]>=a:op==='<='?v[k]<=a:v[k]?.includes(a)))
          .sort((a,b)=>(order?b[order]-a[order]:0)||a.id.localeCompare(b.id))
          const start=after?items.findIndex(a=>a.id===after)+1:0
          return n==null?items.slice(start):items.slice(start,start+n)
        }
      },uid,x,t,admin)
      rows.clear();for(const [k,v] of copy)rows.set(k,v)
      events.push(...out);return structuredClone(data)
    })
    queue=work.catch(()=>{});return work
  }
  return {rows,events,call}
}
module.exports={memory,config}
if(require.main===module){
  const {call}=memory()
  require('node:http').createServer(async(req,res)=>{
    try{
      if(req.method!=='POST'||req.headers.origin||req.headers['content-type']!=='application/json')throw Error('invalid')
      let s=''
      for await(const b of req){s+=b;if(s.length>8192)throw Error('limit')}
      const {uid,...x}=JSON.parse(s)
      const result=await call(uid,x)
      res.end(JSON.stringify(result.route?{road:null}:result))
    }catch(e){res.writeHead(400);res.end(JSON.stringify({error:e.message}))}
  }).listen(8787,'127.0.0.1')
}
