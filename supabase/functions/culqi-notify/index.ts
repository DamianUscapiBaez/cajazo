// Webhook: the body is never proof of payment. The server validates a mapped
// order against Culqi before updating the read-only merchant inbox.
import {createClient} from "https://esm.sh/@supabase/supabase-js@2";
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{"content-type":"application/json"}});
Deno.serve(async (request)=>{
 if(request.method!=="POST")return json({error:"method"},405);
 // Las credenciales se leen exclusivamente del entorno del servidor.
 const secret=Deno.env.get("CULQI_WEBHOOK_PATH_TOKEN");
 const key=Deno.env.get("CULQI_SECRET_KEY");
 const url=Deno.env.get("SUPABASE_URL");
 const service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
 if(!secret||secret.length<32||!key||!url||!service)return json({error:"configuration"},503);
 if(new URL(request.url).searchParams.get("token")!==secret)return json({error:"unauthorized"},401);
 try{
  const raw=await request.text(); if(raw.length>100000)return json({error:"size"},413);
  const event=JSON.parse(raw);
  if(event.type!=="order.status.changed")return json({ignored:true});
  const data=typeof event.data==="string"?JSON.parse(event.data):event.data;
  const id=data?.id;
  if(typeof id!=="string"||!/^ord_(test|live)_[A-Za-z0-9]+$/.test(id))return json({error:"order"},400);
  // Busca la orden previamente asociada al negocio; no confía en el importe del webhook.
  const db=createClient(url,service,{auth:{persistSession:false}});
  const {data:order,error}=await db.from("pos_payment_orders").select("provider_id,amount,currency,environment,status").eq("provider_id",id).maybeSingle();
  if(error)return json({error:"database"},503);
  if(!order)return json({ignored:true});
  if(order.status==="paid")return json({verified:true});
  const environment=key.startsWith("sk_test_")?"test":key.startsWith("sk_live_")?"live":null;
  if(!environment||environment!==order.environment)return json({error:"environment"},409);
  // Consulta al proveedor para verificar el estado real de la orden.
  const response=await fetch("https://api.culqi.com/v2/orders/"+encodeURIComponent(id),{headers:{Authorization:"Bearer "+key},signal:AbortSignal.timeout(10000)});
  if(!response.ok)return json({error:"verification_unavailable"},503);
  const verified=await response.json();
  if(verified.id!==id||verified.amount!==order.amount||verified.currency_code!==order.currency)return json({error:"mismatch"},409);
  if(verified.state!=="paid"||!verified.paid_at)return json({pending:true});
  const {error:update}=await db.from("pos_payment_orders").update({status:"paid",verified_at:new Date().toISOString()}).eq("provider_id",id).eq("status","pending");
  return update?json({error:"database"},503):json({verified:true});
 }catch{return json({error:"invalid_or_unavailable"},503);}
});
