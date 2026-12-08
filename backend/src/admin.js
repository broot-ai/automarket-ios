// Веб-панель администратора платформы. Открывается по адресу /admin.
// Вход — тот же, что в приложении: подтверждение в Telegram-боте. Доступ есть только у ролей moderator/admin/owner.
export const ADMIN_HTML = `<!doctype html>
<html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Автомаркет — администрирование</title>
<style>
:root{--bg:#0b0c0f;--card:rgba(255,255,255,.06);--line:rgba(255,255,255,.1);--text:#f2f2f5;--dim:#9a9ca6;--acc:#ff6a1a;--ok:#30d158;--bad:#ff453a}
*{box-sizing:border-box}body{margin:0;font:15px -apple-system,BlinkMacSystemFont,system-ui,sans-serif;background:radial-gradient(1200px 600px at 10% -10%,#2a1a10,transparent),var(--bg);color:var(--text);min-height:100vh}
header{position:sticky;top:0;backdrop-filter:blur(20px);-webkit-backdrop-filter:blur(20px);background:rgba(11,12,15,.7);border-bottom:1px solid var(--line);padding:14px 20px;display:flex;gap:16px;align-items:center;z-index:5}
header b{font-size:18px}header .sp{flex:1}nav{display:flex;gap:6px;flex-wrap:wrap}
nav button,.btn{border:1px solid var(--line);background:var(--card);color:var(--text);padding:8px 14px;border-radius:999px;cursor:pointer;font:inherit}
nav button.on{background:var(--acc);border-color:var(--acc)}.btn.ok{background:var(--ok);border-color:var(--ok);color:#000}.btn.bad{background:var(--bad);border-color:var(--bad)}
main{padding:20px;max-width:1200px;margin:auto}.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(200px,1fr));gap:12px}
.card{background:var(--card);border:1px solid var(--line);border-radius:18px;padding:16px;backdrop-filter:blur(30px)}
.card h3{margin:0 0 4px;font-size:13px;color:var(--dim);font-weight:500}.card .v{font-size:28px;font-weight:700}
table{width:100%;border-collapse:collapse}td,th{padding:10px 8px;border-bottom:1px solid var(--line);text-align:left;vertical-align:top}th{color:var(--dim);font-weight:500;font-size:13px}
.pill{display:inline-block;padding:2px 8px;border-radius:999px;background:var(--card);border:1px solid var(--line);font-size:12px}
input{background:var(--card);border:1px solid var(--line);color:var(--text);padding:10px 14px;border-radius:12px;font:inherit;width:100%}
#login{max-width:420px;margin:12vh auto;text-align:center}.muted{color:var(--dim)}a{color:var(--acc)}
</style></head><body>
<div id="login" class="card" hidden>
  <h2>Автомаркет · админка</h2><p class="muted">Вход через Telegram-бота. Доступ только для модераторов и администраторов.</p>
  <button class="btn ok" onclick="startLogin()">Войти через Telegram</button><p id="lmsg" class="muted"></p>
</div>
<div id="app" hidden>
<header><b>Автомаркет</b><nav id="nav"></nav><span class="sp"></span><button class="btn" onclick="logout()">Выйти</button></header>
<main id="main"></main></div>
<script>
const T=()=>localStorage.getItem('am_admin_token');
async function api(p,o={}){const r=await fetch(p,{...o,headers:{'Content-Type':'application/json',Authorization:'Bearer '+T(),...(o.headers||{})}});const j=await r.json().catch(()=>({}));if(r.status===401){localStorage.removeItem('am_admin_token');boot();throw new Error('auth')}if(!r.ok){alert(j.error||'Ошибка');throw new Error(j.error)}return j}
const esc=s=>String(s??'').replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const dt=t=>t?new Date(t*1000).toLocaleString('ru-RU'):'—';const rub=n=>n?Number(n).toLocaleString('ru-RU')+' ₽':'—';
async function startLogin(){const s=await fetch('/v1/auth/start',{method:'POST',headers:{'X-Device':'admin-web'}}).then(r=>r.json());if(!s.code){document.getElementById('lmsg').textContent=s.error||'Ошибка';return}
document.getElementById('lmsg').innerHTML='Откройте <a target=_blank href="'+s.bot_url+'">бота</a> и нажмите «Подтвердить вход». Ждём…';window.open(s.bot_url,'_blank');
for(let i=0;i<120;i++){await new Promise(r=>setTimeout(r,2500));const p=await fetch('/v1/auth/poll?code='+s.code).then(r=>r.json());if(p.status==='ok'){localStorage.setItem('am_admin_token',p.token);return boot()}if(p.status==='expired')break}
document.getElementById('lmsg').textContent='Время вышло, попробуйте снова'}
function logout(){fetch('/v1/auth/logout',{method:'POST',headers:{Authorization:'Bearer '+T()}});localStorage.removeItem('am_admin_token');boot()}
const TABS={stats:'Обзор',moderation:'Модерация',reports:'Жалобы',verification:'Верификация',users:'Пользователи',stores:'Магазины',payments:'Платежи',brands:'Справочник',audit:'Аудит'};let cur='stats';
async function boot(){if(!T()){login.hidden=false;app.hidden=true;return}
const me=await api('/v1/me').catch(()=>null);if(!me)return;if(!['moderator','admin','owner'].includes(me.platform_role)){login.hidden=false;app.hidden=true;lmsg.textContent='У аккаунта «'+me.name+'» нет прав администратора';localStorage.removeItem('am_admin_token');return}
login.hidden=true;app.hidden=false;nav.innerHTML=Object.entries(TABS).map(([k,v])=>'<button data-k="'+k+'" class="'+(k===cur?'on':'')+'">'+v+'</button>').join('');nav.onclick=e=>{const k=e.target.dataset.k;if(k){cur=k;boot()}};render()}
async function render(){const m=document.getElementById('main');m.innerHTML='<p class=muted>Загрузка…</p>';
if(cur==='stats'){const s=await api('/v1/admin/stats');m.innerHTML='<div class=grid>'+[['Пользователи',s.users],['Магазины',s.stores],['Объявления',s.listings],['Активные',s.active],['На модерации',s.moderation_queue],['Открытые жалобы',s.open_reports],['Заявки на проверку',s.pending_verification],['Оплачено',rub(Math.round(s.revenue_kop/100))]].map(([k,v])=>'<div class=card><h3>'+k+'</h3><div class=v>'+v+'</div></div>').join('')+'</div>'}
if(cur==='moderation'){const s=await api('/v1/admin/listings?status=moderation');m.innerHTML=s.items.length?'<table><tr><th>Автомобиль</th><th>Цена</th><th>Продавец</th><th>VIN</th><th>Дубль</th><th></th></tr>'+s.items.map(l=>'<tr><td>'+esc(l.title)+', '+l.year+'<br><span class=muted>'+esc(l.city)+'</span></td><td>'+rub(l.price)+'</td><td>'+esc(l.seller.name)+'</td><td>'+esc(l.vin||'—')+'</td><td>'+esc(l.duplicate_of||'—')+'</td><td><button class="btn ok" onclick="mod(\\''+l.id+'\\',\\'approve\\')">Одобрить</button> <button class="btn bad" onclick="mod(\\''+l.id+'\\',\\'reject\\')">Отклонить</button></td></tr>').join('')+'</table>':'<p class=muted>Очередь пуста</p>'}
if(cur==='reports'){const s=await api('/v1/admin/reports');m.innerHTML=s.items.length?'<table><tr><th>Объект</th><th>Причина</th><th>Комментарий</th><th>От</th><th></th></tr>'+s.items.map(r=>'<tr><td><span class=pill>'+r.target_type+'</span> '+esc(r.target_id)+'</td><td>'+esc(r.reason)+'</td><td>'+esc(r.comment)+'</td><td>'+esc(r.reporter)+'<br><span class=muted>'+dt(r.created_at)+'</span></td><td><button class="btn ok" onclick="rep(\\''+r.id+'\\',\\'resolved\\')">Решено</button> <button class=btn onclick="rep(\\''+r.id+'\\',\\'rejected\\')">Отклонить</button>'+(r.target_type==='listing'?' <button class="btn bad" onclick="mod(\\''+r.target_id+'\\',\\'block\\')">Заблокировать объявление</button>':'')+'</td></tr>').join('')+'</table>':'<p class=muted>Жалоб нет</p>'}
if(cur==='verification'){const s=await api('/v1/admin/verification');m.innerHTML=s.items.length?'<table><tr><th>Заявитель</th><th>Тип</th><th>Магазин</th><th>Документы</th><th></th></tr>'+s.items.map(v=>'<tr><td>'+esc(v.user_name)+'</td><td>'+esc(v.kind)+'</td><td>'+esc(v.store_name||'—')+'</td><td>'+JSON.parse(v.documents_json||'[]').map(d=>'<a target=_blank href="'+esc(d)+'">файл</a>').join(' ')+'</td><td><button class="btn ok" onclick="ver(\\''+v.id+'\\',\\'approved\\')">Подтвердить</button> <button class="btn bad" onclick="ver(\\''+v.id+'\\',\\'rejected\\')">Отказать</button></td></tr>').join('')+'</table>':'<p class=muted>Заявок нет</p>'}
if(cur==='users'){m.innerHTML='<input id=uq placeholder="Имя, ID или Telegram ID" onkeydown="if(event.key===\\'Enter\\')users()"><div id=ul></div>';users()}
if(cur==='stores'){const s=await api('/v1/admin/stores');m.innerHTML='<table><tr><th>Магазин</th><th>Тип</th><th>Тариф</th><th>Проверка</th><th>Активных</th><th></th></tr>'+s.items.map(x=>'<tr><td>'+esc(x.name)+'<br><span class=muted>'+esc(x.city)+' · /s/'+esc(x.slug)+'</span></td><td>'+x.kind+'</td><td>'+x.plan+'</td><td>'+x.verification+'</td><td>'+x.active+'</td><td>'+(x.moderation==='blocked'?'<button class=btn onclick="st(\\''+x.id+'\\',\\'active\\')">Разблокировать</button>':'<button class="btn bad" onclick="st(\\''+x.id+'\\',\\'blocked\\')">Заблокировать</button>')+'</td></tr>').join('')+'</table>'}
if(cur==='payments'){const s=await api('/v1/admin/payments');m.innerHTML='<table><tr><th>Дата</th><th>Пользователь</th><th>Услуга</th><th>Сумма</th><th>Провайдер</th><th>Статус</th><th></th></tr>'+s.items.map(p=>'<tr><td>'+dt(p.created_at)+'</td><td>'+esc(p.user_name)+'</td><td>'+esc(JSON.parse(p.purpose).product)+'</td><td>'+rub(p.amount/100)+'</td><td>'+p.provider+'</td><td>'+p.status+'</td><td>'+(p.status==='pending'?'<button class="btn ok" onclick="pay(\\''+p.id+'\\')">Подтвердить оплату</button>':'')+'</td></tr>').join('')+'</table>'}
if(cur==='brands'){m.innerHTML='<div class=card><h3>Добавить марку и модели</h3><input id=bn placeholder="Марка"><br><br><input id=bm placeholder="Модели через запятую"><br><br><button class="btn ok" onclick="addBrand()">Сохранить</button></div>'}
if(cur==='audit'){const s=await api('/v1/admin/audit');m.innerHTML='<table><tr><th>Время</th><th>Кто</th><th>Роль</th><th>Действие</th><th>Объект</th></tr>'+s.items.map(a=>'<tr><td>'+dt(a.created_at)+'</td><td>'+esc(a.actor_name||a.actor_id)+'</td><td>'+esc(a.actor_role)+'</td><td>'+esc(a.action)+'</td><td>'+esc(a.target_type)+' '+esc(a.target_id)+'</td></tr>').join('')+'</table>'}}
async function users(){const q=(document.getElementById('uq')||{}).value||'';const s=await api('/v1/admin/users?q='+encodeURIComponent(q));ul.innerHTML='<table><tr><th>Имя</th><th>Telegram</th><th>Роль</th><th>Статус</th><th>Создан</th><th></th></tr>'+s.items.map(u=>'<tr><td>'+esc(u.name)+'<br><span class=muted>'+u.id+'</span></td><td>'+(u.tg_id||'—')+'</td><td>'+u.platform_role+'</td><td>'+u.status+'</td><td>'+dt(u.created_at)+'</td><td>'+(u.platform_role==='owner'?'':(u.status==='blocked'?'<button class=btn onclick="ub(\\''+u.id+'\\',\\'active\\')">Разблокировать</button>':'<button class="btn bad" onclick="ub(\\''+u.id+'\\',\\'blocked\\')">Заблокировать</button>'))+'</td></tr>').join('')+'</table>'}
async function mod(id,a){const c=a==='approve'?'':prompt('Комментарий для продавца')||'';await api('/v1/admin/listings/'+id+'/moderate',{method:'POST',body:JSON.stringify({action:a,comment:c})});render()}
async function rep(id,s){await api('/v1/admin/reports/'+id,{method:'POST',body:JSON.stringify({status:s})});render()}
async function ver(id,s){await api('/v1/admin/verification/'+id,{method:'POST',body:JSON.stringify({status:s,comment:s==='rejected'?prompt('Причина отказа')||'':''})});render()}
async function st(id,s){if(!confirm('Точно?'))return;await api('/v1/admin/stores/'+id,{method:'POST',body:JSON.stringify({moderation:s})});render()}
async function ub(id,s){if(!confirm('Точно?'))return;await api('/v1/admin/users/'+id,{method:'POST',body:JSON.stringify({status:s})});users()}
async function pay(id){if(!confirm('Подтвердить, что деньги получены?'))return;await api('/v1/admin/payments/'+id+'/confirm',{method:'POST'});render()}
async function addBrand(){await api('/v1/admin/brands',{method:'POST',body:JSON.stringify({name:bn.value,models:bm.value.split(',').map(s=>s.trim()).filter(Boolean)})});alert('Сохранено');bn.value=bm.value=''}
boot();
</script></body></html>`;
