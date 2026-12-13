import { response,userClient } from "../_shared/client.ts";
Deno.serve(async req=>{
 if(req.method==="OPTIONS")return response({});if(req.method!=="POST")return response({error:"Method not allowed"},405);
 try{const {client}=await userClient(req);const body=await req.text();if(body.length>50000)return response({error:"Request too large"},413);
 const {op,data={}}=JSON.parse(body);if(typeof op!=="string"||typeof data!=="object"||data===null)return response({error:"Invalid request"},400);
 const {data:result,error}=await client.rpc("social_command",{op,data});if(error)return response({error:error.message},400);return response(result);
 }catch{return response({error:"Request or authentication invalid"},401);}
});
