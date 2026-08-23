import { NextResponse } from "next/server";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// Served as /api/embed/widget.js — a self-contained script that drops a floating
// "Ask" box onto any site. It reads its own data-key and origin from the script
// tag, then calls this deployment's /api/v1/ask. No dependencies, no build step.
const SCRIPT = `(function(){
  var s = document.currentScript;
  if(!s){ var all=document.getElementsByTagName('script'); s=all[all.length-1]; }
  var KEY = s.getAttribute('data-key') || '';
  var ORIGIN = new URL(s.src, location.href).origin;
  var PLUM = '#7C3F62';
  var open=false, busy=false;

  var btn=document.createElement('button');
  btn.setAttribute('aria-label','Ask the verified knowledge base');
  btn.style.cssText='position:fixed;bottom:20px;right:20px;z-index:2147483000;border:0;border-radius:999px;background:'+PLUM+';color:#fff;padding:12px 18px;font:600 14px system-ui,sans-serif;box-shadow:0 6px 20px rgba(0,0,0,.2);cursor:pointer';
  btn.textContent='💬 Ask';
  document.body.appendChild(btn);

  var panel=document.createElement('div');
  panel.style.cssText='position:fixed;bottom:76px;right:20px;z-index:2147483000;width:360px;max-width:92vw;max-height:70vh;display:none;flex-direction:column;background:#fff;border:1px solid #e7dee2;border-radius:16px;overflow:hidden;box-shadow:0 12px 40px rgba(0,0,0,.18);font-family:system-ui,sans-serif';
  panel.innerHTML='<div style="background:'+PLUM+';color:#fff;padding:12px 14px;font:600 14px system-ui">Ask the verified knowledge base<div style="font:400 11px system-ui;opacity:.85">Answers only from verified sources · not medical advice</div></div>'
    +'<div id="vkb-log" style="flex:1;overflow:auto;padding:12px;background:#fbf9f7;font-size:13px;color:#241c22"></div>'
    +'<form id="vkb-form" style="display:flex;gap:8px;padding:10px;border-top:1px solid #e7dee2;background:#fff"><input id="vkb-in" placeholder="Ask a question…" style="flex:1;border:1px solid #e7dee2;border-radius:10px;padding:8px 10px;font:400 13px system-ui;outline:none"/><button style="border:0;border-radius:10px;background:'+PLUM+';color:#fff;padding:0 14px;font:600 13px system-ui;cursor:pointer">↑</button></form>';
  document.body.appendChild(panel);

  var log=panel.querySelector('#vkb-log');
  function add(html,who){var d=document.createElement('div');d.style.cssText='margin:0 0 10px';d.innerHTML=(who==='u'?'<div style="text-align:right"><span style="display:inline-block;background:'+PLUM+';color:#fff;padding:6px 10px;border-radius:12px;max-width:85%">'+html+'</span></div>':'<div style="background:#fff;border:1px solid #e7dee2;padding:8px 10px;border-radius:12px;white-space:pre-wrap">'+html+'</div>');log.appendChild(d);log.scrollTop=log.scrollHeight;}
  function esc(t){return (t||'').replace(/[&<>]/g,function(c){return{'&':'&amp;','<':'&lt;','>':'&gt;'}[c];});}

  btn.onclick=function(){open=!open;panel.style.display=open?'flex':'none';if(open){if(!log.childNodes.length)add('Ask about any stage, market or claim.','a');panel.querySelector('#vkb-in').focus();}};
  panel.querySelector('#vkb-form').onsubmit=function(e){
    e.preventDefault(); if(busy)return;
    var inp=panel.querySelector('#vkb-in'); var t=(inp.value||'').trim(); if(!t)return;
    add(esc(t),'u'); inp.value=''; busy=true; add('…','a'); var loading=log.lastChild;
    fetch(ORIGIN+'/api/v1/ask',{method:'POST',headers:{'Content-Type':'application/json','Authorization':'Bearer '+KEY},body:JSON.stringify({query:t})})
      .then(function(r){return r.json();})
      .then(function(d){ loading.remove(); add(esc(d.answer||d.error||'No answer.'),'a'); })
      .catch(function(){ loading.remove(); add('Something went wrong.','a'); })
      .then(function(){ busy=false; });
  };
})();`;

export async function GET() {
  return new NextResponse(SCRIPT, {
    status: 200,
    headers: {
      "Content-Type": "application/javascript; charset=utf-8",
      "Cache-Control": "public, max-age=300",
      "Access-Control-Allow-Origin": "*",
    },
  });
}
