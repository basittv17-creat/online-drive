import {initializeApp} from 'https://www.gstatic.com/firebasejs/11.6.1/firebase-app.js'
import {initializeAppCheck,ReCaptchaV3Provider} from 'https://www.gstatic.com/firebasejs/11.6.1/firebase-app-check.js'
import {getAuth,GoogleAuthProvider,signInWithPopup,signOut,onAuthStateChanged,inMemoryPersistence,setPersistence} from 'https://www.gstatic.com/firebasejs/11.6.1/firebase-auth.js'
import {getFunctions,httpsCallable} from 'https://www.gstatic.com/firebasejs/11.6.1/firebase-functions.js'
const $=id=>document.getElementById(id)
const node=(tag,text)=>{const n=document.createElement(tag);n.textContent=text;return n}
const alertError=()=>{$('notice').textContent='رسائی یا درخواست ناکام۔ اجازت، ترتیبات اور رابطہ دیکھیں۔'}
function clear(){
  $('panel').hidden=true
  for(const k of ['accounts','reports','stats'])$(k).replaceChildren()
  $('config').value='';$('target').value=''
}
async function init(){
  const cfg=await (await fetch('/__/firebase/init.json')).json()
  const {siteKey}=await (await fetch('/appcheck.json')).json()
  if(!siteKey)throw Error('setup')
  const app=initializeApp(cfg)
  initializeAppCheck(app,{provider:new ReCaptchaV3Provider(siteKey),isTokenAutoRefreshEnabled:true})
  const auth=getAuth(app),drive=httpsCallable(getFunctions(app),'drive')
  await setPersistence(auth,inMemoryPersistence)
  let userAfter=null,reportAfter=null
  async function load(args={}){
    const user=auth.currentUser
    if(!user)return
    $('notice').textContent='…'
    try{
      if(Object.keys(args).length)await drive({op:'admin',...args})
      const {data}=await drive({op:'admin',userAfter,reportAfter})
      if(auth.currentUser!==user)return
      clear()
      const labels={drivers:'ڈرائیور',passengers:'مسافر',ongoing:'جاری',completed:'مکمل',reports:'شکایات',cities:'فعال شہر',routes:'آج کی روٹ درخواستیں'}
      for(const [k,v] of Object.entries({...data.counts,cities:Object.values(data.config.cities).filter(c=>c.enabled).length,routes:data.usage.routes||0})){
        const p=node('p',labels[k]);p.append(node('strong',v));$('stats').append(p)
      }
      for(const a of data.accounts){
        const row=node('article',[a.name,a.role,a.id,a.disabled].join(' · '))
        const pick=node('button','منتخب کریں');pick.onclick=()=>{$('target').value=a.id}
        row.append(pick);$('accounts').append(row)
      }
      for(const r of data.reports){
        const row=node('article',[r.ride,r.from,r.target,r.text,r.review].filter(Boolean).join(' · '))
        const review=node('button','کارروائی درج کریں')
        review.onclick=()=>{const text=prompt('جائزہ');if(text)load({report:r.id,review:text})}
        row.append(review);$('reports').append(row)
      }
      const page=(container,next,current,select)=>{
        for(const [label,id] of [['اگلا صفحہ',next],['پہلا صفحہ',current?null:undefined]]){
          if(!id&&!(id===null&&label==='پہلا صفحہ'))continue
          const button=node('button',label)
          button.onclick=()=>{select(id);load()}
          $(container).append(button)
        }
      }
      page('accounts',data.userNext,userAfter,id=>userAfter=id)
      page('reports',data.reportNext,reportAfter,id=>reportAfter=id)
      $('config').value=JSON.stringify(data.config,null,2)
      $('panel').hidden=false;$('notice').textContent=''
    }catch{clear();alertError()}
  }
  $('login').onclick=()=>signInWithPopup(auth,new GoogleAuthProvider()).catch(alertError)
  $('out').onclick=()=>signOut(auth)
  $('reload').onclick=()=>{userAfter=reportAfter=null;load()}
  $('moderate').onsubmit=e=>{
    e.preventDefault()
    if(confirm('اکاؤنٹ کی حالت تبدیل کریں؟'))load({target:$('target').value,action:$('action').value})
  }
  $('save').onclick=()=>{
    try{const config=JSON.parse($('config').value);if(confirm('ترتیبات تبدیل کریں؟'))load({config})}
    catch{alertError()}
  }
  onAuthStateChanged(auth,user=>{
    userAfter=reportAfter=null;clear();$('login').hidden=!!user;$('out').hidden=!user
    if(user)load()
  })
}
init().catch(alertError)
