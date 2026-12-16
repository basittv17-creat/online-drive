async function road(points,key,request=fetch){
  if(!key)return null
  const place=([latitude,longitude])=>({location:{latLng:{latitude,longitude}}})
  const [origin,pickup,destination]=points.map(place)
  try{
    const response=await request('https://routes.googleapis.com/directions/v2:computeRoutes',{
      method:'POST',signal:AbortSignal.timeout(6000),
      headers:{'Content-Type':'application/json','X-Goog-Api-Key':key,'X-Goog-FieldMask':'routes.legs.distanceMeters'},
      body:JSON.stringify({origin,destination,intermediates:[pickup],travelMode:'DRIVE'})
    })
    if(!response.ok)return null
    const legs=(await response.json()).routes?.[0]?.legs?.map(l=>l.distanceMeters)
    if(legs?.length!==2||!legs.every(m=>Number.isSafeInteger(m)&&m>=0))return null
    return [...legs,legs[0]+legs[1]]
  }catch{return null}
}
module.exports={road}
