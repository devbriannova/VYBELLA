import { response,serviceClient } from "../_shared/client.ts";
// Schedule from a trusted scheduler with X-Worker-Key. Not a client-callable administrative shortcut.
Deno.serve(async req=>{
 const secret=Deno.env.get("WORKER_SECRET"),supplied=req.headers.get("X-Worker-Key");
 if(req.method!=="POST"||!secret||secret.length<32||supplied!==secret)return response({error:"Worker authorization required"},403);
 const db=serviceClient();let completed=0;const failures:string[]=[];
 try{const {error:expireError}=await db.rpc("worker_expire_content");if(expireError)throw expireError;
 for(const kind of ["deletions","cleanup","push"]){const {data:jobs,error}=await db.rpc("worker_jobs",{kind});if(error)throw error;
 for(const job of jobs){let failure:string|null=null;
 try{if(kind==="deletions"){
 // References and authored content disappear with the profile; shared conversations retain other members.
 const {error:deleteError}=await db.auth.admin.deleteUser(job.user_id);if(deleteError)throw deleteError;
 }else if(kind==="cleanup"){const {error:removeError}=await db.storage.from(job.bucket).remove([job.path]);if(removeError)throw removeError;
 }else{const app=Deno.env.get("ONESIGNAL_APP_ID"),key=Deno.env.get("ONESIGNAL_APP_API_KEY");if(!app||!key)throw new Error("Push provider not configured");
 const n=job.notification;const {data:status}=await db.from("account_status").select("status").eq("user_id",n.user_id).single();
 const {data:pref}=await db.from("notification_preferences").select("preferences").eq("user_id",n.user_id).single();
 if(status?.status!=="active"||pref?.preferences?.[n.type]===false){await db.rpc("worker_ack",{kind,job_id:job.jobId});continue;}
 const result=await fetch("https://api.onesignal.com/notifications",{method:"POST",headers:{Authorization:"Key "+key,"Content-Type":"application/json"},body:JSON.stringify({app_id:app,target_channel:"push",include_aliases:{external_id:[n.user_id]},headings:{en:"VYBELLA"},contents:{en:n.type==="message"?"You have a new message":n.text},data:{notificationId:n.id,conversationId:n.conversation_id,postId:n.post_id},idempotency_key:job.jobId})});
 if(!result.ok)throw new Error("Push provider returned "+result.status);}
 completed++;
 }catch(e){failure=e instanceof Error?e.message:"Worker job failed";failures.push(failure);}
 const {error:ackError}=await db.rpc("worker_ack",{kind,job_id:kind==="deletions"?job.user_id:kind==="push"?job.jobId:job.id,error_text:failure});if(ackError)failures.push("Queue acknowledgement failed");
 }}return response({completed,failures});}catch{return response({error:"Worker processing failed"},500);}
});
