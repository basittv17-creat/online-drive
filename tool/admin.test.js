// Browser fixtures replace provider transport. Nothing is sent to a cloud account.
const {test}=require('node:test')
const assert=require('node:assert/strict')
const {chromium}=require('playwright-core')
const {memory}=require('../functions/pilot')
const path=require('node:path')
const origin='https://drive.invalid'
const sdk=`
export const initializeApp=()=>({}),initializeAppCheck=()=>{},ReCaptchaV3Provider=class {},
  getFunctions=()=>({}),GoogleAuthProvider=class {},getAuth=()=>({}),
  inMemoryPersistence={},setPersistence=async()=>{},
  onAuthStateChanged=(a,fn)=>{a.on=fn;fn(null)},
  signInWithPopup=async a=>{a.currentUser={uid:'tester'};a.on(a.currentUser)},
  signOut=async a=>{a.currentUser=null;a.on(null)},
  httpsCallable=()=>async args=>({data:await window.invoke(args)})
`
test('admin DOM denies ordinary users, escapes names, moderates, reviews, configures and signs out',async t=>{
  const db=memory()
  const browser=await chromium.launch({executablePath:process.env.CHROMIUM||'/usr/bin/chromium',headless:true})
  t.after(()=>browser.close())
  const page=await browser.newPage({viewport:{width:390,height:844}})
  page.setDefaultTimeout(7000)
  const errors=[]
  page.on('pageerror',e=>errors.push(e.message))
  await page.route('**/*',route=>{
    const u=new URL(route.request().url())
    if(u.hostname==='www.gstatic.com')return route.fulfill({contentType:'text/javascript',body:sdk,headers:{'Access-Control-Allow-Origin':'*'}})
    if(u.origin!==origin)return route.abort()
    if(u.pathname==='/__/firebase/init.json'||u.pathname==='/appcheck.json')return route.fulfill({json:{siteKey:'fixture'}})
    const files={'/admin':'admin.html','/admin.js':'admin.js','/site.css':'site.css','/':'index.html','/delete':'delete.html'}
    if(!files[u.pathname])return route.abort()
    return route.fulfill({path:path.join(__dirname,'../public',files[u.pathname])})
  })
  await db.call('user',{op:'register',role:'passenger',name:'<img src=x>',city:'PK_LHE'})
  db.rows.set('reports/test',{id:'test',text:'Test case',from:'user',ride:'ride'})
  let authorized=false
  await page.exposeFunction('invoke',args=>db.call('owner',args,Date.now(),authorized))
  await page.goto(origin+'/admin')
  await page.click('#login')
  await page.waitForFunction(()=>document.getElementById('notice').textContent.includes('ناکام'))
  assert.equal(await page.isVisible('#panel'),false)
  await page.click('#out')
  authorized=true
  await page.click('#login')
  await page.waitForSelector('#accounts button')
  assert.equal(await page.locator('#accounts img').count(),0)
  await page.click('#accounts button')
  page.on('dialog',d=>d.accept(d.type()==='prompt'?'reviewed':undefined))
  await page.click('#moderate button')
  await page.waitForSelector('#accounts article:has-text("suspend")')
  assert.equal(db.rows.get('users/user').disabled,'suspend')
  await page.click('#reports button')
  await page.waitForSelector('#reports article:has-text("reviewed")')
  assert.equal(db.rows.get('reports/test').by,'owner')
  const config=JSON.parse(await page.inputValue('#config'))
  config.daily=4
  await page.fill('#config',JSON.stringify(config))
  await page.click('#save')
  await page.waitForFunction(()=>document.getElementById('config').value.includes('"daily": 4'))
  assert.equal(db.rows.get('config/main').daily,4)
  await page.click('#out')
  assert.equal(await page.isVisible('#panel'),false)
  assert.equal(await page.textContent('#reports'),'')
  for(const url of ['/','/delete']){
    await page.goto(origin+url)
    assert.equal(await page.locator('section').count(),2)
  }
  assert.deepEqual(errors,[])
})
