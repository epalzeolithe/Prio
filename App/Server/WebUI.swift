#if os(macOS)
import Foundation

/// Interface web embarquée (une seule page, aucune dépendance externe).
enum WebUI {
    static let page = #"""
<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="color-scheme" content="light dark">
<meta name="theme-color" content="#5b5af2">
<title>Prio</title>
<style>
:root{--bg:#f4f4f8;--card:#fff;--text:#16161d;--sub:#7a7a8a;--line:#e6e6ee;--accent:#5b5af2;--accent2:#9d4df2;--p1:#ff453a;--p2:#ff9f0a;--p3:#4a8cff;--fav:#ffcc00;--radius:16px}
@media(prefers-color-scheme:dark){:root{--bg:#0e0e13;--card:#1a1a22;--text:#f2f2f7;--sub:#8e8e9c;--line:#2a2a35}}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
body{margin:0;font:15px/1.4 -apple-system,BlinkMacSystemFont,"SF Pro Text",system-ui,sans-serif;background:var(--bg);color:var(--text)}
button{font:inherit;color:inherit;background:none;border:0;cursor:pointer;padding:0}
input,select{font:inherit;color:inherit}
#login{min-height:100vh;display:none;align-items:center;justify-content:center;padding:24px}
#login .box{background:var(--card);padding:32px;border-radius:24px;max-width:380px;width:100%;box-shadow:0 10px 40px #0002;text-align:center}
.logo{width:72px;height:72px;border-radius:17px;margin:0 auto 14px;background:linear-gradient(135deg,var(--accent),var(--accent2));display:grid;place-items:center;color:#fff;font-weight:800;font-size:30px}
#login input{width:100%;padding:12px 14px;border-radius:12px;border:1px solid var(--line);background:var(--bg);margin:14px 0 10px}
.btn{background:linear-gradient(135deg,var(--accent),var(--accent2));color:#fff;font-weight:600;padding:12px 18px;border-radius:12px;width:100%}
#err{color:var(--p1);min-height:20px;font-size:13px}
#app{display:none;min-height:100vh}
aside{position:fixed;inset:0 auto 0 0;width:250px;padding:20px 12px;overflow:auto;border-right:1px solid var(--line);background:var(--card)}
aside h1{font-size:20px;margin:4px 10px 16px;display:flex;align-items:center;gap:10px}
aside h1 i{width:28px;height:28px;border-radius:8px;background:linear-gradient(135deg,var(--accent),var(--accent2));display:inline-block}
.nav{display:flex;align-items:center;gap:10px;width:100%;padding:8px 10px;border-radius:10px;text-align:left}
.nav:hover{background:var(--bg)} .nav.on{background:color-mix(in srgb,var(--accent) 16%,transparent);color:var(--accent);font-weight:600}
.nav .dot{width:10px;height:10px;border-radius:50%} .nav .n{margin-left:auto;color:var(--sub);font-size:13px}
aside h2{font-size:12px;text-transform:uppercase;letter-spacing:.06em;color:var(--sub);margin:18px 10px 6px}
main{margin-left:250px;max-width:860px;padding:24px 24px 140px}
header{display:flex;align-items:baseline;gap:12px;margin-bottom:14px;flex-wrap:wrap}
header h2{font-size:30px;margin:0;letter-spacing:-.02em} header .sub{color:var(--sub)}
header input{margin-left:auto;padding:8px 12px;border-radius:12px;border:1px solid var(--line);background:var(--card);min-width:180px}
.chips{display:flex;gap:6px;margin-bottom:14px;flex-wrap:wrap}
.chip{padding:5px 12px;border-radius:99px;font-size:13px;font-weight:600;background:color-mix(in srgb,var(--c,var(--sub)) 14%,transparent);color:var(--c,var(--sub))}
.chip.on{background:var(--c,var(--accent));color:#fff}
.group{margin-bottom:18px} .group h3{font-size:13px;margin:0 6px 6px;color:var(--c,var(--sub));display:flex;gap:6px;align-items:center}
.card{background:var(--card);border-radius:var(--radius);overflow:hidden;box-shadow:0 1px 2px #0001}
.task{display:flex;gap:12px;align-items:flex-start;padding:11px 14px;border-bottom:1px solid var(--line)} .task:last-child{border:0}
.chk{flex:none;width:24px;height:24px;border-radius:50%;border:2px solid var(--c,var(--accent));margin-top:1px;display:grid;place-items:center;color:#fff;font-size:13px;transition:.2s}
.done .chk{background:var(--c,var(--accent))} .done .t{text-decoration:line-through;color:var(--sub)}
.body{flex:1;min-width:0} .t{outline:0;word-break:break-word} .t:focus{background:var(--bg);border-radius:6px}
.meta{display:flex;gap:10px;font-size:12px;color:var(--sub);margin-top:3px;flex-wrap:wrap;align-items:center}
.meta .late{color:var(--p1)} .meta .today{color:var(--p3)}
.pb{font-size:10px;font-weight:800;color:#fff;padding:1px 6px;border-radius:99px;margin-right:6px;vertical-align:1px;cursor:pointer}
.star{font-size:18px;color:var(--sub);opacity:.5} .star.on{color:var(--fav);opacity:1}
.x{opacity:0;color:var(--sub);font-size:16px;padding:0 4px} .task:hover .x{opacity:1}
.meta input[type=date]{border:0;background:none;color:var(--sub);font-size:12px;padding:0}
form#add{position:fixed;left:250px;right:0;bottom:0;padding:14px 24px calc(14px + env(safe-area-inset-bottom));background:linear-gradient(transparent,var(--bg) 40%)}
form#add div{max-width:812px;margin:auto;display:flex;gap:8px;background:var(--card);border-radius:20px;padding:8px 8px 8px 16px;box-shadow:0 6px 24px #0002}
form#add input{flex:1;border:0;background:none;outline:0;font-size:16px;min-width:0}
form#add button{background:linear-gradient(135deg,var(--accent),var(--accent2));color:#fff;border-radius:14px;padding:8px 16px;font-weight:600}
.empty{text-align:center;color:var(--sub);padding:60px 0}
#menu{display:none;position:fixed;top:12px;left:12px;z-index:5;background:var(--card);border-radius:12px;padding:8px 12px;box-shadow:0 2px 10px #0003}
@media(max-width:760px){aside{transform:translateX(-100%);transition:.25s;z-index:4;box-shadow:0 0 40px #0005}aside.open{transform:none}main{margin:0;padding:64px 14px 140px}form#add{left:0;padding:10px 12px calc(10px + env(safe-area-inset-bottom))}#menu{display:block}}
</style>
</head>
<body>
<div id="login"><div class="box"><div class="logo">P</div><h2 style="margin:0">Prio</h2><p style="color:var(--sub);margin:6px 0 0">Entrez la clé d'accès affichée dans Prio › Réglages › Serveur.</p>
<input id="key" type="password" placeholder="Clé d'accès" autocomplete="current-password"><button class="btn" id="go">Se connecter</button><div id="err"></div></div></div>
<div id="app">
<button id="menu" aria-label="Menu">☰</button>
<aside id="side"><h1><i></i>Prio</h1><div id="nav"></div></aside>
<main><header><h2 id="title"></h2><span class="sub" id="sub"></span><input id="q" type="search" placeholder="Rechercher"></header>
<div class="chips" id="chips"></div><div id="groups"></div></main>
<form id="add"><div><input id="text" placeholder="Nouvelle tâche…  ex : Appeler Paul demain 15h p1 !" autocomplete="off"><button>Ajouter</button></div></form>
</div>
<script>
"use strict";
const $=s=>document.querySelector(s);
const PC={1:'var(--p1)',2:'var(--p2)',3:'var(--p3)'}, PN={1:'Urgente',2:'Haute',3:'Moyenne'};
let key=localStorage.getItem('prio.key')||'', S={lists:[],tasks:[]}, sel='smart:all', flt=0, q='';
if(location.hash.startsWith('#key=')){key=decodeURIComponent(location.hash.slice(5));localStorage.setItem('prio.key',key);history.replaceState(null,'',location.pathname)}
async function api(m,p,b){
  const r=await fetch(p,{method:m,headers:{'Authorization':'Bearer '+key,'Content-Type':'application/json'},body:b?JSON.stringify(b):undefined});
  if(r.status===401){localStorage.removeItem('prio.key');showLogin('Clé invalide.');throw 0}
  const j=await r.json().catch(()=>({})); if(!r.ok) throw new Error(j.error||r.status); return j}
function showLogin(m){$('#app').style.display='none';$('#login').style.display='flex';$('#err').textContent=m||''}
async function load(){try{S=await api('GET','/api/state');$('#login').style.display='none';$('#app').style.display='block';render()}catch(e){if(e)console.error(e)}}
$('#go').onclick=()=>{key=$('#key').value.trim();localStorage.setItem('prio.key',key);load()};
$('#key').onkeydown=e=>{if(e.key==='Enter')$('#go').click()};
const day=d=>{const x=new Date();x.setHours(0,0,0,0);return x};
const iso=d=>d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0');
const today=()=>iso(new Date());
function inView(t){
  const [k,v]=sel.split(':'); const open=!t.completed;
  if(k==='list')return t.listId===v;
  switch(v){case 'today':return open&&t.due&&t.due<=today();case 'planned':return open&&t.due;case 'favorites':return open&&t.favorite;
  case 'p1':return open&&t.priority===1;case 'p2':return open&&t.priority===2;case 'p3':return open&&t.priority===3;case 'triage':return open&&!t.priority;
  case 'all':return open;case 'completed':return t.completed}}
const SMART=[['all','Toutes','#5b5af2'],['today','Aujourd\'hui','#4a8cff'],['favorites','Favoris','#ffcc00'],['planned','Planifié','#ff453a'],['p1','P1 · Urgente','#ff453a'],['p2','P2 · Haute','#ff9f0a'],['p3','P3 · Moyenne','#4a8cff'],['triage','À trier','#a2845e'],['completed','Terminées','#8e8e9c']];
function nav(){
  const cnt=id=>S.tasks.filter(t=>{const o=sel;sel=id;const r=inView(t)&&!t.completed;sel=o;return r}).length;
  const b=(id,name,c,dot)=>`<button class="nav ${sel===id?'on':''}" data-id="${id}"><span class="dot" style="background:${c}"></span><span class="nm"></span><span class="n">${dot===false?'':cnt(id)||''}</span></button>`;
  $('#nav').innerHTML=SMART.map(([i,n,c])=>b('smart:'+i,n,c,i==='completed'?false:true)).join('')+'<h2>Mes listes</h2>'+S.lists.map(l=>b('list:'+l.id,l.name,'#5b5af2')).join('');
  const names=[...SMART.map(s=>s[1]),...S.lists.map(l=>l.name)];
  document.querySelectorAll('#nav .nm').forEach((e,i)=>e.textContent=names[i]);
  document.querySelectorAll('#nav .nav').forEach(e=>e.onclick=()=>{sel=e.dataset.id;flt=0;$('#side').classList.remove('open');render()})}
function esc(s){const d=document.createElement('div');d.textContent=s;return d.innerHTML}
function render(){
  nav();
  const [k,v]=sel.split(':'); $('#title').textContent=k==='list'?(S.lists.find(l=>l.id===v)||{}).name||'':SMART.find(s=>s[0]===v)[1];
  let items=S.tasks.filter(t=>q?(t.title+t.notes).toLowerCase().includes(q):inView(t));
  if(flt===5)items=items.filter(t=>t.favorite);else if(flt===4)items=items.filter(t=>!t.priority);else if(flt)items=items.filter(t=>t.priority===flt);
  items.sort((a,b)=>(a.completed-b.completed)||((a.priority||9)-(b.priority||9))||(b.favorite-a.favorite)||((a.due||'9')<(b.due||'9')?-1:1)||a.title.localeCompare(b.title));
  const late=items.filter(t=>!t.completed&&t.due&&t.due<today()).length;
  $('#sub').textContent=items.filter(t=>!t.completed).length+' tâche(s)'+(late?' · '+late+' en retard':'');
  $('#chips').innerHTML=[[0,'Toutes','var(--accent)'],[1,'P1','var(--p1)'],[2,'P2','var(--p2)'],[3,'P3','var(--p3)'],[4,'À trier','#a2845e'],[5,'★ Favoris','#e0a800']].map(([i,n,c])=>`<button class="chip ${flt===i?'on':''}" style="--c:${c}" data-f="${i}">${n}</button>`).join('');
  document.querySelectorAll('.chip').forEach(e=>e.onclick=()=>{flt=flt===+e.dataset.f?0:+e.dataset.f;render()});
  const groups=[];const open=items.filter(t=>!t.completed),done=items.filter(t=>t.completed);
  for(const p of (sel==='smart:all'?[null,1,2,3]:[1,2,3,null])){const g=open.filter(t=>(t.priority||null)===p);if(g.length)groups.push([p?`P${p} · ${PN[p]}`:'À trier',PC[p],g])}
  if(done.length)groups.push([v==='completed'?'':'Terminées','var(--sub)',done]);
  $('#groups').innerHTML=groups.length?'':'<div class="empty">Rien à faire ici ✨</div>';
  for(const [name,c,g] of groups){const el=document.createElement('div');el.className='group';el.style.setProperty('--c',c);
    el.innerHTML=(name?`<h3></h3>`:'')+'<div class="card"></div>';if(name)el.querySelector('h3').textContent=name;
    const card=el.querySelector('.card');g.forEach(t=>card.appendChild(row(t)));$('#groups').appendChild(el)}}
function row(t){
  const e=document.createElement('div');e.className='task'+(t.completed?' done':'');e.style.setProperty('--c',t.priority?PC[t.priority]:'var(--accent)');
  const late=!t.completed&&t.due&&t.due<today(), td=t.due===today();
  e.innerHTML=`<button class="chk">${t.completed?'✓':''}</button><div class="body"><div><span class="pb" style="background:${PC[t.priority]||''};${t.priority?'':'display:none'}">P${t.priority}</span><span class="t" contenteditable="plaintext-only"></span></div><div class="meta"><input type="date" value="${t.due||''}" title="Échéance" class="${late?'late':td?'today':''}"><span class="ln"></span>${t.steps.length?`<span>☑ ${t.steps.filter(s=>s.done).length}/${t.steps.length}</span>`:''}${t.notes?'<span>📝</span>':''}</div></div><button class="star ${t.favorite?'on':''}">${t.favorite?'★':'☆'}</button><button class="x" title="Supprimer">✕</button>`;
  const tt=e.querySelector('.t');tt.textContent=t.title;
  const l=S.lists.find(l=>l.id===t.listId);e.querySelector('.ln').textContent=sel.startsWith('smart')&&l?l.name:'';
  const patch=async b=>{Object.assign(t,b);render();try{await api('PATCH','/api/tasks/'+encodeURIComponent(t.id),b)}catch(x){await load()}};
  e.querySelector('.chk').onclick=()=>patch({completed:!t.completed});
  e.querySelector('.star').onclick=()=>patch({favorite:!t.favorite});
  e.querySelector('.pb').onclick=()=>patch({priority:t.priority===3?null:t.priority+1});
  e.querySelector('.x').onclick=async()=>{S.tasks=S.tasks.filter(x=>x!==t);render();try{await api('DELETE','/api/tasks/'+encodeURIComponent(t.id))}catch(x){await load()}};
  e.querySelector('input').onchange=ev=>patch({due:ev.target.value||null});
  tt.onkeydown=ev=>{if(ev.key==='Enter'){ev.preventDefault();tt.blur()}};
  tt.onblur=()=>{const v=tt.textContent.trim();if(v&&v!==t.title)patch({title:v});else tt.textContent=t.title};
  e.querySelector('.t').oncontextmenu=ev=>{ev.preventDefault();patch({priority:t.priority===3?null:(t.priority||0)+1})};
  return e}
$('#add').onsubmit=async ev=>{ev.preventDefault();const v=$('#text').value.trim();if(!v)return;$('#text').value='';
  const b={text:v};if(sel.startsWith('list:'))b.listId=sel.slice(5);
  try{await api('POST','/api/tasks',b);await load()}catch(e){alert(e.message)}};
$('#q').oninput=e=>{q=e.target.value.toLowerCase();render()};
$('#menu').onclick=()=>$('#side').classList.toggle('open');
if(key)load();else showLogin();
setInterval(()=>{if(!document.hidden&&key&&$('#app').style.display==='block'&&!document.activeElement.isContentEditable)load()},30000);
</script>
</body>
</html>
"""#
}
#endif
