import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2.95.0";
const cors={"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"authorization, x-client-info, apikey, content-type","Access-Control-Allow-Methods":"GET, POST, OPTIONS"};
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,"content-type":"application/json; charset=utf-8","cache-control":"no-store"}});
const buckets=new Map<string,{start:number,count:number}>();
const hash=async(value:string)=>Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(value)))).map(x=>x.toString(16).padStart(2,"0")).join("");
Deno.serve(async req=>{
 if(req.method==="OPTIONS")return new Response("ok",{headers:cors});
 if(!["POST","GET"].includes(req.method))return json({ok:false,error:"Method not allowed"},405);
 try{
  const url=Deno.env.get("SUPABASE_URL")!,service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,db=createClient(url,service),auth=req.headers.get("authorization")||"",token=auth.replace(/^Bearer\s+/i,"");
  let userId:string|null=null;
  if(token){const anon=createClient(url,Deno.env.get("SUPABASE_ANON_KEY")!,{global:{headers:{Authorization:auth}}});const {data}=await anon.auth.getUser(token);userId=data.user?.id||null}
  const body=req.method==="POST"?await req.json():{},action=String(body?.action||new URL(req.url).searchParams.get("action")||"");
  if(action==="list"){
   if(userId){const {data,error}=await db.from("one_to_one_inquiries").select("id,category,email,message,status,admin_reply,replied_at,created_at").eq("user_id",userId).order("created_at",{ascending:false});if(error)throw error;const ids=(data||[]).map(x=>x.id);const {data:messages,error:me}=ids.length?await db.from("one_to_one_inquiry_messages").select("id,inquiry_id,sender,message,created_at").in("inquiry_id",ids).order("created_at"): {data:[],error:null};if(me)throw me;return json({ok:true,inquiries:(data||[]).map(x=>({...x,messages:(messages||[]).filter(m=>m.inquiry_id===x.id)}))})}
   const id=Number(body?.id),secret=String(body?.secret||"");if(!Number.isSafeInteger(id)||id<1||secret.length<32)return json({ok:false,error:"문의 확인번호를 확인해주세요."},400);const {data:item,error}=await db.from("one_to_one_inquiries").select("id,category,email,message,status,admin_reply,replied_at,created_at,access_token_hash").eq("id",id).maybeSingle();if(error)throw error;if(!item||item.access_token_hash!==await hash(secret))return json({ok:false,error:"문의 확인번호가 맞지 않습니다."},403);const {data:messages,error:me}=await db.from("one_to_one_inquiry_messages").select("id,inquiry_id,sender,message,created_at").eq("inquiry_id",id).order("created_at");if(me)throw me;const {access_token_hash,...safe}=item;return json({ok:true,inquiries:[{...safe,messages:messages||[]}]})
  }
  if(action==="reply"){
   const id=Number(body?.id),message=String(body?.message||"").trim();if(!Number.isSafeInteger(id)||id<1||message.length<1||message.length>5000)return json({ok:false,error:"답장 내용을 확인해주세요."},400);const {data:item,error}=await db.from("one_to_one_inquiries").select("id,user_id,access_token_hash").eq("id",id).maybeSingle();if(error)throw error;if(!item)return json({ok:false,error:"문의를 찾을 수 없습니다."},404);let authorized=!!userId&&item.user_id===userId;if(!authorized&&body?.secret&&item.access_token_hash)authorized=item.access_token_hash===await hash(String(body.secret));if(!authorized)return json({ok:false,error:"이 문의에 답장할 권한이 없습니다."},403);const {error:insertError}=await db.from("one_to_one_inquiry_messages").insert({inquiry_id:id,sender:"user",message});if(insertError)throw insertError;const {error:updateError}=await db.from("one_to_one_inquiries").update({status:"pending"}).eq("id",id);if(updateError)throw updateError;return json({ok:true})
  }
  if(action!=="submit")return json({ok:false,error:"요청을 확인해주세요."},400);
  if(String(body?.website||"").trim())return json({ok:true});const category=String(body?.category||""),email=String(body?.email||"").trim().toLowerCase(),message=String(body?.message||"").trim();if(!["system","copyright","account","other"].includes(category)||email.length>254||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)||message.length<5||message.length>5000)return json({ok:false,error:"문의 내용은 5글자 이상 입력해주세요."},400);
  const ip=req.headers.get("cf-connecting-ip")||"unknown",now=Date.now(),entry=buckets.get(ip);if(entry&&now-entry.start<3600000&&entry.count>=5)return json({ok:false,error:"문의 접수가 많아요. 잠시 후 다시 시도해주세요."},429);if(!entry||now-entry.start>=3600000)buckets.set(ip,{start:now,count:1});else entry.count++;
  const secret=crypto.randomUUID()+crypto.randomUUID(),{data:item,error}=await db.from("one_to_one_inquiries").insert({category,email,message,user_id:userId,access_token_hash:await hash(secret)}).select("id,created_at").single();if(error)throw error;return json({ok:true,id:item.id,secret:userId?null:secret,created_at:item.created_at});
 }catch(error){console.error("inquiries error",error);return json({ok:false,error:"문의 처리에 실패했어요. 잠시 후 다시 시도해주세요."},500)}
});
