// For a trusted operator only. No automatic deployment or credential discovery.
const admin=require('../functions/node_modules/firebase-admin')
async function main(){
  const [projectId,uid,claim,mode]=process.argv.slice(2)
  if(!projectId||projectId!==process.env.APPROVED_PROJECT||!uid||
     !['pilot','admin'].includes(claim)||!['grant','revoke'].includes(mode)||
     !process.env.GOOGLE_APPLICATION_CREDENTIALS)throw Error('Check approved project, explicit credentials, uid, claim and grant/revoke')
  const app=admin.initializeApp({projectId,credential:admin.credential.applicationDefault()})
  try{
    const user=await app.auth().getUser(uid)
    if(claim==='admin'&&mode==='grant'&&(!user.emailVerified||!user.providerData.some(p=>p.providerId==='google.com')))
      throw Error('Verified Google owner required')
    await app.auth().setCustomUserClaims(uid,{...user.customClaims,[claim]:mode==='grant'})
    if(mode==='revoke')await app.auth().revokeRefreshTokens(uid)
  }finally{await app.delete()}
}
main().catch(()=>{console.error('No access change confirmed. Verify the owner, credential and arguments.');process.exitCode=1})
