import pg from "pg";
import fs from "node:fs";
import path from "node:path";
// load .env.local
for (const line of fs.readFileSync("app/.env.local","utf8").split("\n")){const m=line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);if(m&&!process.env[m[1]])process.env[m[1]]=m[2].replace(/^["']|["']$/g,"");}
const pool = new pg.Pool({ connectionString: process.env.DATABASE_URL, ssl: false });
const { rows } = await pool.query("select id, statement from claims order by id");
const model = process.env.VERIFIER_MODEL || "claude-sonnet-5";
const key = process.env.ANTHROPIC_API_KEY;
const out = {};
for (let i=0;i<rows.length;i+=32){
  const batch = rows.slice(i,i+32);
  const sys = "For each item, write a SHORT headline title (max 6 words, Title Case-ish, no trailing period) that captures the claim's gist. Return ONLY a JSON array of {\"id\":\"...\",\"title\":\"...\"} in the same order.";
  const user = JSON.stringify(batch.map(r=>({id:r.id, statement:r.statement})));
  const res = await fetch("https://api.anthropic.com/v1/messages",{method:"POST",headers:{"content-type":"application/json","x-api-key":key,"anthropic-version":"2023-06-01"},body:JSON.stringify({model,max_tokens:2000,system:sys,messages:[{role:"user",content:user}]})});
  const data = await res.json();
  const text = (data.content||[]).map(b=>b.type==="text"?b.text:"").join("");
  const arr = JSON.parse(text.slice(text.indexOf("["), text.lastIndexOf("]")+1));
  for (const x of arr) out[x.id] = String(x.title).replace(/[.\s]+$/,"").slice(0,60);
  process.stdout.write(`titled ${Object.keys(out).length}/${rows.length}\r`);
}
let sql = "-- 0010_claim_titles.sql — short titles for claims (generated, idempotent)\nbegin;\nalter table claims add column if not exists title text;\n";
for (const [id,t] of Object.entries(out)) sql += `update claims set title = '${t.replace(/'/g,"''")}' where id = '${id}';\n`;
sql += "commit;\n";
fs.writeFileSync("db/seed/0010_claim_titles.sql", sql);
console.log(`\nWrote db/seed/0010_claim_titles.sql with ${Object.keys(out).length} titles.`);
await pool.end();
