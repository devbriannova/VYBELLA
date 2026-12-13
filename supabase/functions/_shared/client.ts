import { createClient } from "npm:@supabase/supabase-js@2.89.0";
export function response(value: unknown,status=200){return new Response(JSON.stringify(value),{status,headers:{"Content-Type":"application/json","Access-Control-Allow-Origin":Deno.env.get("APP_ORIGIN")??"https://invalid.local","Access-Control-Allow-Headers":"authorization,apikey,content-type,x-client-info"}});}
export async function userClient(req:Request){
 const authorization=req.headers.get("Authorization");if(!authorization?.startsWith("Bearer "))throw new Error("Authentication required");
 const client=createClient(Deno.env.get("SUPABASE_URL")!,Deno.env.get("SUPABASE_ANON_KEY")!,{global:{headers:{Authorization:authorization}},auth:{persistSession:false}});
 const {data,error}=await client.auth.getUser();if(error||!data.user||!(data.user.email_confirmed_at || data.user.phone_confirmed_at))throw new Error("Verified authentication required");
 const {data:active,error:activeError}=await client.rpc("is_active");if(activeError||active!==true)throw new Error("Active account required");
 return {client,user:data.user};
}
export function serviceClient(){return createClient(Deno.env.get("SUPABASE_URL")!,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,{auth:{persistSession:false}});}
