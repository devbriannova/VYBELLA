import { response,userClient,serviceClient } from "../_shared/client.ts";
Deno.serve(async req=>{if(req.method==="OPTIONS")return response({});if(req.method!=="POST")return response({},405);
 try{const {client,user}=await userClient(req);const {bucket,path}=await req.json();
 if(typeof bucket!=="string"||typeof path!=="string"||!path.startsWith(user.id+"/"))return response({error:"Invalid media ownership"},403);
 const {data:asset,error}=await client.from("asset_objects").select("id,owner_id,mime,bytes").eq("bucket",bucket).eq("path",path).single();
 if(error||asset.owner_id!==user.id)return response({error:"Owned upload not found"},403);
 const {data:file,error:downloadError}=await client.storage.from(bucket).download(path);if(downloadError)return response({error:"Upload unavailable"},400);
 if(file.size!==asset.bytes||file.size>26214400)return response({error:"File size mismatch"},400);
 const b=new Uint8Array(await file.arrayBuffer());const at=(n:number,s:string)=>s.split("").every((c,i)=>b[n+i]===c.charCodeAt(0));
 const valid=asset.mime==="image/jpeg"?b[0]===255&&b[1]===216&&b[2]===255:
 asset.mime==="image/png"?b[0]===137&&at(1,"PNG\r\n\x1a\n"):
 asset.mime==="image/webp"?at(0,"RIFF")&&at(8,"WEBP"):
 asset.mime==="video/webm"?b[0]===26&&b[1]===69&&b[2]===223&&b[3]===163:
 ["video/mp4","video/quicktime"].includes(asset.mime)?at(4,"ftyp"):false;
 if(!valid)return response({error:"File signature does not match declared media type"},400);
 const {error:updateError}=await serviceClient().from("asset_objects").update({verified:true}).eq("id",asset.id).eq("owner_id",user.id);if(updateError)throw updateError;
 return response({verified:true});}catch{return response({error:"Media validation failed"},400);}
});
