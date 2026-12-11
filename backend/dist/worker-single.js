// Автомаркет — весь сервер одним файлом. Вставить в редактор Cloudflare Worker. База создаётся сама при первом запросе.
// Веб-панель администратора платформы. Открывается по адресу /admin.
// Вход — тот же, что в приложении: подтверждение в Telegram-боте. Доступ есть только у ролей moderator/admin/owner.
const ADMIN_HTML = `<!doctype html>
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

// Создано scripts/build.mjs из schema.sql и seed.sql — не править вручную
const SCHEMA_VERSION = 'e20ca06bc3a8';
const SCHEMA = ["CREATE TABLE IF NOT EXISTS users (\n  id            TEXT PRIMARY KEY,               -- u_xxx\n  tg_id         INTEGER UNIQUE,                 -- вход через Telegram-бота\n  apple_sub     TEXT UNIQUE,                    -- Sign in with Apple\n  phone         TEXT UNIQUE,\n  email         TEXT UNIQUE,\n  phone_verified INTEGER NOT NULL DEFAULT 0,\n  email_verified INTEGER NOT NULL DEFAULT 0,\n  identity_verified INTEGER NOT NULL DEFAULT 0,\n  platform_role TEXT NOT NULL DEFAULT 'user' CHECK (platform_role IN ('user','moderator','admin','owner')),\n  status        TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','blocked','deleted')),\n  plan          TEXT NOT NULL DEFAULT 'free' CHECK (plan IN ('free','private','pro')),\n  created_at    INTEGER NOT NULL,\n  updated_at    INTEGER NOT NULL\n)","CREATE TABLE IF NOT EXISTS user_profiles (\n  user_id     TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,\n  name        TEXT NOT NULL DEFAULT '',\n  avatar_url  TEXT,\n  city        TEXT,\n  about       TEXT,\n  show_phone  INTEGER NOT NULL DEFAULT 1,\n  mode        TEXT NOT NULL DEFAULT 'buyer' CHECK (mode IN ('buyer','seller'))\n)","CREATE TABLE IF NOT EXISTS sessions (\n  token_hash  TEXT PRIMARY KEY,                 -- SHA-256 токена, сам токен не храним\n  user_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,\n  device      TEXT,\n  created_at  INTEGER NOT NULL,\n  last_seen   INTEGER NOT NULL,\n  expires_at  INTEGER NOT NULL\n)","CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions(user_id)","CREATE TABLE IF NOT EXISTS auth_requests (       -- вход через бота: приложение ждёт подтверждения\n  code        TEXT PRIMARY KEY,\n  status      TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','confirmed','used','expired')),\n  user_id     TEXT REFERENCES users(id),\n  device      TEXT,\n  created_at  INTEGER NOT NULL,\n  expires_at  INTEGER NOT NULL\n)","CREATE TABLE IF NOT EXISTS vehicle_brands (\n  id        INTEGER PRIMARY KEY AUTOINCREMENT,\n  name      TEXT NOT NULL UNIQUE,\n  country   TEXT,\n  popular   INTEGER NOT NULL DEFAULT 0,\n  is_moto   INTEGER NOT NULL DEFAULT 0\n)","CREATE TABLE IF NOT EXISTS vehicle_models (\n  id        INTEGER PRIMARY KEY AUTOINCREMENT,\n  brand_id  INTEGER NOT NULL REFERENCES vehicle_brands(id) ON DELETE CASCADE,\n  name      TEXT NOT NULL,\n  UNIQUE (brand_id, name)\n)","CREATE TABLE IF NOT EXISTS vehicle_generations (\n  id         INTEGER PRIMARY KEY AUTOINCREMENT,\n  model_id   INTEGER NOT NULL REFERENCES vehicle_models(id) ON DELETE CASCADE,\n  name       TEXT NOT NULL,\n  year_from  INTEGER NOT NULL,\n  year_to    INTEGER,\n  UNIQUE (model_id, name)\n)","CREATE TABLE IF NOT EXISTS vehicles (\n  id            TEXT PRIMARY KEY,               -- v_xxx\n  vin           TEXT UNIQUE,                    -- может быть NULL (мото/ретро без VIN)\n  brand_id      INTEGER NOT NULL REFERENCES vehicle_brands(id),\n  model_id      INTEGER NOT NULL REFERENCES vehicle_models(id),\n  generation_id INTEGER REFERENCES vehicle_generations(id),\n  year          INTEGER NOT NULL CHECK (year BETWEEN 1900 AND 2100),\n  body_type     TEXT NOT NULL,                  -- sedan, hatchback, wagon, coupe, cabrio, suv, crossover, minivan, pickup, sport, commercial, moto\n  engine_type   TEXT NOT NULL,                  -- petrol, diesel, hybrid, electric, gas\n  engine_volume REAL,                           -- литры\n  power_hp      INTEGER,\n  transmission  TEXT NOT NULL,                  -- manual, automatic, robot, cvt\n  drive         TEXT NOT NULL,                  -- fwd, rwd, awd\n  color         TEXT,\n  doors         INTEGER,\n  seats         INTEGER,\n  fuel_consumption REAL,\n  acceleration  REAL,\n  trim          TEXT,\n  created_at    INTEGER NOT NULL\n)","CREATE INDEX IF NOT EXISTS idx_vehicles_brand_model ON vehicles(brand_id, model_id)","CREATE TABLE IF NOT EXISTS stores (\n  id            TEXT PRIMARY KEY,               -- s_xxx\n  slug          TEXT NOT NULL UNIQUE,           -- для ссылки и QR: automarket.app/s/<slug>\n  owner_user_id TEXT NOT NULL REFERENCES users(id),\n  name          TEXT NOT NULL,\n  kind          TEXT NOT NULL CHECK (kind IN ('private','reseller','lot','showroom','dealer','company')),\n  logo_url      TEXT,\n  cover_url     TEXT,\n  description   TEXT,\n  city          TEXT NOT NULL,\n  address       TEXT,\n  lat           REAL,\n  lng           REAL,\n  phone         TEXT,\n  email         TEXT,\n  website       TEXT,\n  socials_json  TEXT NOT NULL DEFAULT '{}',\n  schedule_json TEXT NOT NULL DEFAULT '{}',\n  extra_info    TEXT,\n  plan          TEXT NOT NULL DEFAULT 'free' CHECK (plan IN ('free','store','showroom')),\n  verification  TEXT NOT NULL DEFAULT 'none' CHECK (verification IN ('none','pending','verified','rejected')),\n  moderation    TEXT NOT NULL DEFAULT 'active' CHECK (moderation IN ('active','pending','blocked')),\n  rating        REAL NOT NULL DEFAULT 0,\n  reviews_count INTEGER NOT NULL DEFAULT 0,\n  sold_count    INTEGER NOT NULL DEFAULT 0,\n  followers_count INTEGER NOT NULL DEFAULT 0,\n  created_at    INTEGER NOT NULL,\n  updated_at    INTEGER NOT NULL\n)","CREATE INDEX IF NOT EXISTS idx_stores_owner ON stores(owner_user_id)","CREATE INDEX IF NOT EXISTS idx_stores_city ON stores(city)","CREATE TABLE IF NOT EXISTS store_roles (\n  role              TEXT PRIMARY KEY CHECK (role IN ('owner','admin','manager','seller')),\n  title             TEXT NOT NULL,\n  can_view          INTEGER NOT NULL,\n  can_create        INTEGER NOT NULL,\n  can_edit          INTEGER NOT NULL,\n  can_chat          INTEGER NOT NULL,\n  can_price         INTEGER NOT NULL,\n  can_stats         INTEGER NOT NULL,\n  can_manage_store  INTEGER NOT NULL,\n  can_manage_members INTEGER NOT NULL\n)","INSERT OR IGNORE INTO store_roles VALUES\n ('owner',  'Владелец',      1,1,1,1,1,1,1,1),\n ('admin',  'Администратор', 1,1,1,1,1,1,1,1),\n ('manager','Менеджер',      1,1,1,1,1,1,0,0),\n ('seller', 'Продавец',      1,1,0,1,0,0,0,0)","CREATE TABLE IF NOT EXISTS store_members (\n  store_id   TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,\n  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,\n  role       TEXT NOT NULL REFERENCES store_roles(role),\n  status     TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('invited','active','removed')),\n  invited_by TEXT REFERENCES users(id),\n  created_at INTEGER NOT NULL,\n  removed_at INTEGER,\n  PRIMARY KEY (store_id, user_id)\n)","CREATE INDEX IF NOT EXISTS idx_members_user ON store_members(user_id, status)","CREATE TABLE IF NOT EXISTS store_invites (\n  code       TEXT PRIMARY KEY,\n  store_id   TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,\n  role       TEXT NOT NULL REFERENCES store_roles(role),\n  created_by TEXT NOT NULL REFERENCES users(id),\n  expires_at INTEGER NOT NULL,\n  used_by    TEXT REFERENCES users(id)\n)","CREATE TABLE IF NOT EXISTS store_subscriptions (\n  id         TEXT PRIMARY KEY,\n  store_id   TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,\n  plan       TEXT NOT NULL,\n  status     TEXT NOT NULL CHECK (status IN ('active','past_due','canceled')),\n  provider   TEXT NOT NULL,                     -- appstore, yookassa, manual — не привязываемся к одному\n  started_at INTEGER NOT NULL,\n  ends_at    INTEGER\n)","CREATE TABLE IF NOT EXISTS store_follows (\n  store_id   TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,\n  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,\n  created_at INTEGER NOT NULL,\n  PRIMARY KEY (store_id, user_id)\n)","CREATE TABLE IF NOT EXISTS listings (\n  id             TEXT PRIMARY KEY,              -- l_xxx\n  vehicle_id     TEXT NOT NULL REFERENCES vehicles(id),\n  author_user_id TEXT NOT NULL REFERENCES users(id),   -- кто создал (аудит)\n  manager_user_id TEXT REFERENCES users(id),           -- кто ведёт сейчас (передача управления)\n  store_id       TEXT REFERENCES stores(id),            -- NULL = личное объявление\n  seller_type    TEXT NOT NULL CHECK (seller_type IN ('private','store')),\n  price          INTEGER NOT NULL CHECK (price > 0),    -- рубли\n  mileage        INTEGER NOT NULL CHECK (mileage >= 0), -- км\n  condition      TEXT NOT NULL DEFAULT 'used' CHECK (condition IN ('new','used','damaged')),\n  owners_count   INTEGER,\n  description    TEXT NOT NULL DEFAULT '',\n  options_json   TEXT NOT NULL DEFAULT '[]',\n  service_history_json TEXT NOT NULL DEFAULT '[]',\n  city           TEXT NOT NULL,\n  region         TEXT,\n  lat            REAL,\n  lng            REAL,\n  contact_phone  TEXT,\n  status         TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','moderation','active','unpublished','sold','archived','rejected','blocked')),\n  purchase_price INTEGER,                                -- закупочная цена (видна только продавцу/магазину)\n  promoted_until INTEGER,\n  vip_until      INTEGER,\n  bumped_at      INTEGER,\n  views          INTEGER NOT NULL DEFAULT 0,\n  contacts       INTEGER NOT NULL DEFAULT 0,\n  favorites      INTEGER NOT NULL DEFAULT 0,\n  duplicate_of   TEXT REFERENCES listings(id),          -- подозрение на дубль (не блокирует)\n  created_at     INTEGER NOT NULL,\n  updated_at     INTEGER NOT NULL,\n  published_at   INTEGER,\n  sold_at        INTEGER\n  , CHECK ((seller_type = 'store') = (store_id IS NOT NULL))\n)","CREATE UNIQUE INDEX IF NOT EXISTS uq_listing_active_vehicle ON listings(vehicle_id) WHERE status = 'active'","CREATE INDEX IF NOT EXISTS idx_listings_feed ON listings(status, bumped_at DESC)","CREATE INDEX IF NOT EXISTS idx_listings_price ON listings(status, price)","CREATE INDEX IF NOT EXISTS idx_listings_city ON listings(status, city)","CREATE INDEX IF NOT EXISTS idx_listings_store ON listings(store_id, status)","CREATE INDEX IF NOT EXISTS idx_listings_author ON listings(author_user_id, status)","CREATE INDEX IF NOT EXISTS idx_listings_geo ON listings(status, lat, lng)","CREATE TABLE IF NOT EXISTS listing_photos (\n  id         TEXT PRIMARY KEY,\n  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,\n  url        TEXT NOT NULL,\n  position   INTEGER NOT NULL DEFAULT 0,\n  is_main    INTEGER NOT NULL DEFAULT 0,\n  width      INTEGER,\n  height     INTEGER\n)","CREATE INDEX IF NOT EXISTS idx_photos_listing ON listing_photos(listing_id, position)","CREATE TABLE IF NOT EXISTS listing_videos (\n  id         TEXT PRIMARY KEY,\n  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,\n  url        TEXT NOT NULL,\n  duration   INTEGER\n)","CREATE TABLE IF NOT EXISTS price_history (\n  id         INTEGER PRIMARY KEY AUTOINCREMENT,\n  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,\n  price      INTEGER NOT NULL,\n  changed_by TEXT REFERENCES users(id),\n  created_at INTEGER NOT NULL\n)","CREATE INDEX IF NOT EXISTS idx_price_history ON price_history(listing_id, created_at)","CREATE TABLE IF NOT EXISTS listing_events (      -- история всех изменений объявления\n  id         INTEGER PRIMARY KEY AUTOINCREMENT,\n  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,\n  actor_id   TEXT REFERENCES users(id),\n  action     TEXT NOT NULL,                     -- created, published, edited, price, unpublished, sold, archived, transferred, reassigned, republished\n  data_json  TEXT NOT NULL DEFAULT '{}',\n  created_at INTEGER NOT NULL\n)","CREATE INDEX IF NOT EXISTS idx_listing_events ON listing_events(listing_id, created_at)","CREATE TABLE IF NOT EXISTS listing_stats_daily (\n  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,\n  day        TEXT NOT NULL,                     -- YYYY-MM-DD\n  views      INTEGER NOT NULL DEFAULT 0,\n  contacts   INTEGER NOT NULL DEFAULT 0,\n  favorites  INTEGER NOT NULL DEFAULT 0,\n  PRIMARY KEY (listing_id, day)\n)","CREATE TABLE IF NOT EXISTS favorites (\n  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,\n  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,\n  price_at_add INTEGER,\n  created_at INTEGER NOT NULL,\n  PRIMARY KEY (user_id, listing_id)\n)","CREATE TABLE IF NOT EXISTS saved_searches (\n  id         TEXT PRIMARY KEY,\n  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,\n  title      TEXT NOT NULL,\n  filter_json TEXT NOT NULL,\n  notify     INTEGER NOT NULL DEFAULT 1,\n  last_checked_at INTEGER,\n  created_at INTEGER NOT NULL\n)","CREATE INDEX IF NOT EXISTS idx_saved_searches_user ON saved_searches(user_id)","CREATE TABLE IF NOT EXISTS view_history (\n  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,\n  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,\n  viewed_at  INTEGER NOT NULL,\n  PRIMARY KEY (user_id, listing_id)\n)","CREATE TABLE IF NOT EXISTS chats (\n  id            TEXT PRIMARY KEY,\n  listing_id    TEXT REFERENCES listings(id) ON DELETE SET NULL,\n  buyer_id      TEXT NOT NULL REFERENCES users(id),\n  seller_user_id TEXT REFERENCES users(id),     -- если продаёт частник\n  store_id      TEXT REFERENCES stores(id),     -- если продаёт магазин: чат видят сотрудники с can_chat\n  last_message_at INTEGER,\n  created_at    INTEGER NOT NULL,\n  UNIQUE (listing_id, buyer_id)\n)","CREATE INDEX IF NOT EXISTS idx_chats_buyer ON chats(buyer_id, last_message_at DESC)","CREATE INDEX IF NOT EXISTS idx_chats_seller ON chats(seller_user_id, last_message_at DESC)","CREATE INDEX IF NOT EXISTS idx_chats_store ON chats(store_id, last_message_at DESC)","CREATE TABLE IF NOT EXISTS messages (\n  id         TEXT PRIMARY KEY,\n  chat_id    TEXT NOT NULL REFERENCES chats(id) ON DELETE CASCADE,\n  sender_id  TEXT NOT NULL REFERENCES users(id),\n  kind       TEXT NOT NULL DEFAULT 'text' CHECK (kind IN ('text','image','voice','listing','offer','system','viewing','video')),\n  body       TEXT,\n  media_url  TEXT,\n  ref_id     TEXT,                              -- listing_id или offer_id\n  created_at INTEGER NOT NULL,\n  delivered_at INTEGER,\n  read_at    INTEGER\n)","CREATE INDEX IF NOT EXISTS idx_messages_chat ON messages(chat_id, created_at)","CREATE TABLE IF NOT EXISTS chat_blocks (\n  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,\n  blocked_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,\n  created_at INTEGER NOT NULL,\n  PRIMARY KEY (user_id, blocked_id)\n)","CREATE TABLE IF NOT EXISTS price_offers (\n  id         TEXT PRIMARY KEY,\n  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,\n  chat_id    TEXT REFERENCES chats(id) ON DELETE SET NULL,\n  buyer_id   TEXT NOT NULL REFERENCES users(id),\n  amount     INTEGER NOT NULL CHECK (amount > 0),\n  status     TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','accepted','declined','withdrawn','expired')),\n  answered_by TEXT REFERENCES users(id),\n  created_at INTEGER NOT NULL,\n  answered_at INTEGER\n)","CREATE INDEX IF NOT EXISTS idx_offers_listing ON price_offers(listing_id, status)","CREATE TABLE IF NOT EXISTS reviews (\n  id         TEXT PRIMARY KEY,\n  author_id  TEXT NOT NULL REFERENCES users(id),\n  store_id   TEXT REFERENCES stores(id) ON DELETE CASCADE,\n  seller_user_id TEXT REFERENCES users(id),\n  listing_id TEXT REFERENCES listings(id) ON DELETE SET NULL,\n  rating     INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),\n  text       TEXT NOT NULL DEFAULT '',\n  status     TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('published','hidden')),\n  created_at INTEGER NOT NULL,\n  CHECK (store_id IS NOT NULL OR seller_user_id IS NOT NULL)\n)","CREATE UNIQUE INDEX IF NOT EXISTS uq_review_once ON reviews(author_id, COALESCE(store_id, seller_user_id))","CREATE TABLE IF NOT EXISTS verification_requests (\n  id         TEXT PRIMARY KEY,\n  user_id    TEXT NOT NULL REFERENCES users(id),\n  store_id   TEXT REFERENCES stores(id) ON DELETE CASCADE,\n  kind       TEXT NOT NULL CHECK (kind IN ('identity','company','showroom')),\n  documents_json TEXT NOT NULL DEFAULT '[]',\n  status     TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),\n  reviewer_id TEXT REFERENCES users(id),\n  comment    TEXT,\n  created_at INTEGER NOT NULL,\n  reviewed_at INTEGER\n)","CREATE TABLE IF NOT EXISTS reports (\n  id          TEXT PRIMARY KEY,\n  reporter_id TEXT NOT NULL REFERENCES users(id),\n  target_type TEXT NOT NULL CHECK (target_type IN ('listing','store','user','message')),\n  target_id   TEXT NOT NULL,\n  reason      TEXT NOT NULL,\n  comment     TEXT,\n  status      TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','resolved','rejected')),\n  resolved_by TEXT REFERENCES users(id),\n  created_at  INTEGER NOT NULL\n)","CREATE INDEX IF NOT EXISTS idx_reports_status ON reports(status, created_at)","CREATE TABLE IF NOT EXISTS notifications (\n  id         TEXT PRIMARY KEY,\n  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,\n  kind       TEXT NOT NULL,                     -- message, offer, price_drop, saved_search, moderation, member\n  title      TEXT NOT NULL,\n  body       TEXT NOT NULL,\n  ref_type   TEXT,\n  ref_id     TEXT,\n  read_at    INTEGER,\n  created_at INTEGER NOT NULL\n)","CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id, created_at DESC)","CREATE TABLE IF NOT EXISTS listing_costs (\n  id         TEXT PRIMARY KEY,\n  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,\n  kind       TEXT NOT NULL CHECK (kind IN ('repair','parts','detailing','docs','transport','other')),\n  amount     INTEGER NOT NULL CHECK (amount > 0),\n  note       TEXT,\n  created_by TEXT REFERENCES users(id),\n  created_at INTEGER NOT NULL\n)","CREATE INDEX IF NOT EXISTS idx_costs_listing ON listing_costs(listing_id)","CREATE TABLE IF NOT EXISTS store_chat_settings (\n  store_id       TEXT PRIMARY KEY REFERENCES stores(id) ON DELETE CASCADE,\n  auto_reply     TEXT,\n  templates_json TEXT NOT NULL DEFAULT '[]',\n  updated_at     INTEGER NOT NULL\n)","CREATE TABLE IF NOT EXISTS notification_prefs (\n  user_id    TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,\n  prefs_json TEXT NOT NULL DEFAULT '{}',\n  updated_at INTEGER NOT NULL\n)","CREATE TABLE IF NOT EXISTS push_tokens (\n  token      TEXT PRIMARY KEY,\n  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,\n  platform   TEXT NOT NULL DEFAULT 'ios',\n  created_at INTEGER NOT NULL\n)","CREATE TABLE IF NOT EXISTS payments (\n  id          TEXT PRIMARY KEY,\n  user_id     TEXT NOT NULL REFERENCES users(id),\n  store_id    TEXT REFERENCES stores(id),\n  amount      INTEGER NOT NULL,                 -- копейки\n  currency    TEXT NOT NULL DEFAULT 'RUB',\n  provider    TEXT NOT NULL,                    -- appstore, yookassa, cloudpayments, manual\n  provider_ref TEXT,\n  purpose     TEXT NOT NULL,                    -- promotion, bump, vip, subscription, placement\n  status      TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','paid','failed','refunded')),\n  created_at  INTEGER NOT NULL,\n  UNIQUE (provider, provider_ref)\n)","CREATE TABLE IF NOT EXISTS promotions (\n  id          TEXT PRIMARY KEY,\n  listing_id  TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,\n  kind        TEXT NOT NULL CHECK (kind IN ('bump','top','vip','highlight')),\n  payment_id  TEXT REFERENCES payments(id),\n  starts_at   INTEGER NOT NULL,\n  ends_at     INTEGER NOT NULL\n)","CREATE TABLE IF NOT EXISTS transactions (        -- журнал движения денег (неизменяемый)\n  id          INTEGER PRIMARY KEY AUTOINCREMENT,\n  payment_id  TEXT REFERENCES payments(id),\n  user_id     TEXT REFERENCES users(id),\n  store_id    TEXT REFERENCES stores(id),\n  amount      INTEGER NOT NULL,\n  kind        TEXT NOT NULL,                    -- charge, refund, bonus\n  note        TEXT,\n  created_at  INTEGER NOT NULL\n)","CREATE TABLE IF NOT EXISTS promo_codes (\n  code        TEXT PRIMARY KEY,\n  discount_pct INTEGER NOT NULL CHECK (discount_pct BETWEEN 1 AND 100),\n  uses_left   INTEGER NOT NULL DEFAULT 1,\n  expires_at  INTEGER\n)","CREATE TABLE IF NOT EXISTS audit_logs (\n  id          INTEGER PRIMARY KEY AUTOINCREMENT,\n  actor_id    TEXT,\n  actor_role  TEXT,                             -- роль в момент действия\n  store_id    TEXT,\n  action      TEXT NOT NULL,\n  target_type TEXT,\n  target_id   TEXT,\n  data_json   TEXT NOT NULL DEFAULT '{}',\n  ip          TEXT,\n  created_at  INTEGER NOT NULL\n)","CREATE INDEX IF NOT EXISTS idx_audit_store ON audit_logs(store_id, created_at DESC)","CREATE INDEX IF NOT EXISTS idx_audit_actor ON audit_logs(actor_id, created_at DESC)","CREATE TABLE IF NOT EXISTS idempotency (         -- защита от повторных запросов (X-Idem)\n  key         TEXT PRIMARY KEY,\n  user_id     TEXT,\n  response    TEXT NOT NULL,\n  created_at  INTEGER NOT NULL\n)","CREATE TABLE IF NOT EXISTS settings (\n  key   TEXT PRIMARY KEY,\n  value TEXT NOT NULL\n)","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Lada','Россия',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Granta' FROM vehicle_brands WHERE name='Lada'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Vesta' FROM vehicle_brands WHERE name='Lada'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Niva Legend' FROM vehicle_brands WHERE name='Lada'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Niva Travel' FROM vehicle_brands WHERE name='Lada'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Largus' FROM vehicle_brands WHERE name='Lada'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XRAY' FROM vehicle_brands WHERE name='Lada'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Priora' FROM vehicle_brands WHERE name='Lada'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Kalina' FROM vehicle_brands WHERE name='Lada'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'2107' FROM vehicle_brands WHERE name='Lada'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Toyota','Япония',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Camry' FROM vehicle_brands WHERE name='Toyota'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Corolla' FROM vehicle_brands WHERE name='Toyota'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'RAV4' FROM vehicle_brands WHERE name='Toyota'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Land Cruiser' FROM vehicle_brands WHERE name='Toyota'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Land Cruiser Prado' FROM vehicle_brands WHERE name='Toyota'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Highlander' FROM vehicle_brands WHERE name='Toyota'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'C-HR' FROM vehicle_brands WHERE name='Toyota'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Hilux' FROM vehicle_brands WHERE name='Toyota'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Alphard' FROM vehicle_brands WHERE name='Toyota'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Prius' FROM vehicle_brands WHERE name='Toyota'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Kia','Корея',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Rio' FROM vehicle_brands WHERE name='Kia'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Ceed' FROM vehicle_brands WHERE name='Kia'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Sportage' FROM vehicle_brands WHERE name='Kia'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Sorento' FROM vehicle_brands WHERE name='Kia'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'K5' FROM vehicle_brands WHERE name='Kia'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Seltos' FROM vehicle_brands WHERE name='Kia'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Carnival' FROM vehicle_brands WHERE name='Kia'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Mohave' FROM vehicle_brands WHERE name='Kia'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Soul' FROM vehicle_brands WHERE name='Kia'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Optima' FROM vehicle_brands WHERE name='Kia'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Hyundai','Корея',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Solaris' FROM vehicle_brands WHERE name='Hyundai'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Creta' FROM vehicle_brands WHERE name='Hyundai'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tucson' FROM vehicle_brands WHERE name='Hyundai'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Santa Fe' FROM vehicle_brands WHERE name='Hyundai'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Elantra' FROM vehicle_brands WHERE name='Hyundai'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Sonata' FROM vehicle_brands WHERE name='Hyundai'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Palisade' FROM vehicle_brands WHERE name='Hyundai'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'i30' FROM vehicle_brands WHERE name='Hyundai'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Staria' FROM vehicle_brands WHERE name='Hyundai'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Volkswagen','Германия',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Polo' FROM vehicle_brands WHERE name='Volkswagen'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Golf' FROM vehicle_brands WHERE name='Volkswagen'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Passat' FROM vehicle_brands WHERE name='Volkswagen'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tiguan' FROM vehicle_brands WHERE name='Volkswagen'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Touareg' FROM vehicle_brands WHERE name='Volkswagen'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Jetta' FROM vehicle_brands WHERE name='Volkswagen'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Teramo' FROM vehicle_brands WHERE name='Volkswagen'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Multivan' FROM vehicle_brands WHERE name='Volkswagen'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Amarok' FROM vehicle_brands WHERE name='Volkswagen'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('BMW','Германия',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'1 серии' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'3 серии' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'5 серии' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'7 серии' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X1' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X3' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X5' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X6' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X7' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'M3' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'M5' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'i4' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'iX' FROM vehicle_brands WHERE name='BMW'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Mercedes-Benz','Германия',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'A-класс' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'C-класс' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'E-класс' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'S-класс' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GLA' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GLC' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GLE' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GLS' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'G-класс' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'V-класс' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'EQS' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'AMG GT' FROM vehicle_brands WHERE name='Mercedes-Benz'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Audi','Германия',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'A3' FROM vehicle_brands WHERE name='Audi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'A4' FROM vehicle_brands WHERE name='Audi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'A6' FROM vehicle_brands WHERE name='Audi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'A8' FROM vehicle_brands WHERE name='Audi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Q3' FROM vehicle_brands WHERE name='Audi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Q5' FROM vehicle_brands WHERE name='Audi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Q7' FROM vehicle_brands WHERE name='Audi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Q8' FROM vehicle_brands WHERE name='Audi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'e-tron GT' FROM vehicle_brands WHERE name='Audi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'RS6' FROM vehicle_brands WHERE name='Audi'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Skoda','Чехия',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Octavia' FROM vehicle_brands WHERE name='Skoda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Rapid' FROM vehicle_brands WHERE name='Skoda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Kodiaq' FROM vehicle_brands WHERE name='Skoda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Karoq' FROM vehicle_brands WHERE name='Skoda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Superb' FROM vehicle_brands WHERE name='Skoda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Fabia' FROM vehicle_brands WHERE name='Skoda'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Renault','Франция',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Logan' FROM vehicle_brands WHERE name='Renault'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Sandero' FROM vehicle_brands WHERE name='Renault'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Duster' FROM vehicle_brands WHERE name='Renault'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Arkana' FROM vehicle_brands WHERE name='Renault'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Kaptur' FROM vehicle_brands WHERE name='Renault'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Megane' FROM vehicle_brands WHERE name='Renault'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Nissan','Япония',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Qashqai' FROM vehicle_brands WHERE name='Nissan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X-Trail' FROM vehicle_brands WHERE name='Nissan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Almera' FROM vehicle_brands WHERE name='Nissan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Teana' FROM vehicle_brands WHERE name='Nissan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Murano' FROM vehicle_brands WHERE name='Nissan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Patrol' FROM vehicle_brands WHERE name='Nissan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Terrano' FROM vehicle_brands WHERE name='Nissan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Juke' FROM vehicle_brands WHERE name='Nissan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GT-R' FROM vehicle_brands WHERE name='Nissan'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Mitsubishi','Япония',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Outlander' FROM vehicle_brands WHERE name='Mitsubishi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Pajero' FROM vehicle_brands WHERE name='Mitsubishi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Pajero Sport' FROM vehicle_brands WHERE name='Mitsubishi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'ASX' FROM vehicle_brands WHERE name='Mitsubishi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'L200' FROM vehicle_brands WHERE name='Mitsubishi'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Lancer' FROM vehicle_brands WHERE name='Mitsubishi'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Mazda','Япония',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'3' FROM vehicle_brands WHERE name='Mazda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'6' FROM vehicle_brands WHERE name='Mazda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CX-5' FROM vehicle_brands WHERE name='Mazda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CX-30' FROM vehicle_brands WHERE name='Mazda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CX-9' FROM vehicle_brands WHERE name='Mazda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'MX-5' FROM vehicle_brands WHERE name='Mazda'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Honda','Япония',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Civic' FROM vehicle_brands WHERE name='Honda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Accord' FROM vehicle_brands WHERE name='Honda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CR-V' FROM vehicle_brands WHERE name='Honda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Pilot' FROM vehicle_brands WHERE name='Honda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Fit' FROM vehicle_brands WHERE name='Honda'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Lexus','Япония',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'ES' FROM vehicle_brands WHERE name='Lexus'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'IS' FROM vehicle_brands WHERE name='Lexus'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'LS' FROM vehicle_brands WHERE name='Lexus'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'NX' FROM vehicle_brands WHERE name='Lexus'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'RX' FROM vehicle_brands WHERE name='Lexus'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'LX' FROM vehicle_brands WHERE name='Lexus'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GX' FROM vehicle_brands WHERE name='Lexus'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'UX' FROM vehicle_brands WHERE name='Lexus'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Ford','США',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Focus' FROM vehicle_brands WHERE name='Ford'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Mondeo' FROM vehicle_brands WHERE name='Ford'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Kuga' FROM vehicle_brands WHERE name='Ford'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Explorer' FROM vehicle_brands WHERE name='Ford'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Mustang' FROM vehicle_brands WHERE name='Ford'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Ranger' FROM vehicle_brands WHERE name='Ford'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Transit' FROM vehicle_brands WHERE name='Ford'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'F-150' FROM vehicle_brands WHERE name='Ford'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Chevrolet','США',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cruze' FROM vehicle_brands WHERE name='Chevrolet'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Aveo' FROM vehicle_brands WHERE name='Chevrolet'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Niva' FROM vehicle_brands WHERE name='Chevrolet'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tahoe' FROM vehicle_brands WHERE name='Chevrolet'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Camaro' FROM vehicle_brands WHERE name='Chevrolet'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Captiva' FROM vehicle_brands WHERE name='Chevrolet'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Haval','Китай',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Jolion' FROM vehicle_brands WHERE name='Haval'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'F7' FROM vehicle_brands WHERE name='Haval'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'F7x' FROM vehicle_brands WHERE name='Haval'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'H6' FROM vehicle_brands WHERE name='Haval'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'H9' FROM vehicle_brands WHERE name='Haval'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Dargo' FROM vehicle_brands WHERE name='Haval'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'M6' FROM vehicle_brands WHERE name='Haval'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Chery','Китай',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tiggo 4 Pro' FROM vehicle_brands WHERE name='Chery'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tiggo 7 Pro' FROM vehicle_brands WHERE name='Chery'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tiggo 8 Pro' FROM vehicle_brands WHERE name='Chery'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Arrizo 8' FROM vehicle_brands WHERE name='Chery'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Geely','Китай',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Coolray' FROM vehicle_brands WHERE name='Geely'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Monjaro' FROM vehicle_brands WHERE name='Geely'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Atlas' FROM vehicle_brands WHERE name='Geely'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tugella' FROM vehicle_brands WHERE name='Geely'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Emgrand' FROM vehicle_brands WHERE name='Geely'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Okavango' FROM vehicle_brands WHERE name='Geely'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Exeed','Китай',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'LX' FROM vehicle_brands WHERE name='Exeed'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'TXL' FROM vehicle_brands WHERE name='Exeed'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'VX' FROM vehicle_brands WHERE name='Exeed'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'RX' FROM vehicle_brands WHERE name='Exeed'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Changan','Китай',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CS35 Plus' FROM vehicle_brands WHERE name='Changan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CS55 Plus' FROM vehicle_brands WHERE name='Changan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CS75 Plus' FROM vehicle_brands WHERE name='Changan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'UNI-K' FROM vehicle_brands WHERE name='Changan'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'UNI-V' FROM vehicle_brands WHERE name='Changan'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Omoda','Китай',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'C5' FROM vehicle_brands WHERE name='Omoda'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'S5' FROM vehicle_brands WHERE name='Omoda'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Tank','Китай',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'300' FROM vehicle_brands WHERE name='Tank'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'500' FROM vehicle_brands WHERE name='Tank'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('LiXiang','Китай',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'L6' FROM vehicle_brands WHERE name='LiXiang'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'L7' FROM vehicle_brands WHERE name='LiXiang'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'L8' FROM vehicle_brands WHERE name='LiXiang'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'L9' FROM vehicle_brands WHERE name='LiXiang'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Zeekr','Китай',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'001' FROM vehicle_brands WHERE name='Zeekr'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'007' FROM vehicle_brands WHERE name='Zeekr'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X' FROM vehicle_brands WHERE name='Zeekr'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'9X' FROM vehicle_brands WHERE name='Zeekr'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('BYD','Китай',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Han' FROM vehicle_brands WHERE name='BYD'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Song Plus' FROM vehicle_brands WHERE name='BYD'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Seal' FROM vehicle_brands WHERE name='BYD'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tang' FROM vehicle_brands WHERE name='BYD'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Atto 3' FROM vehicle_brands WHERE name='BYD'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Tesla','США',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Model 3' FROM vehicle_brands WHERE name='Tesla'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Model Y' FROM vehicle_brands WHERE name='Tesla'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Model S' FROM vehicle_brands WHERE name='Tesla'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Model X' FROM vehicle_brands WHERE name='Tesla'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cybertruck' FROM vehicle_brands WHERE name='Tesla'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Porsche','Германия',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'911' FROM vehicle_brands WHERE name='Porsche'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cayenne' FROM vehicle_brands WHERE name='Porsche'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Macan' FROM vehicle_brands WHERE name='Porsche'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Panamera' FROM vehicle_brands WHERE name='Porsche'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Taycan' FROM vehicle_brands WHERE name='Porsche'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Land Rover','Великобритания',1,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Range Rover' FROM vehicle_brands WHERE name='Land Rover'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Range Rover Sport' FROM vehicle_brands WHERE name='Land Rover'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Range Rover Velar' FROM vehicle_brands WHERE name='Land Rover'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Defender' FROM vehicle_brands WHERE name='Land Rover'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Discovery' FROM vehicle_brands WHERE name='Land Rover'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Volvo','Швеция',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XC40' FROM vehicle_brands WHERE name='Volvo'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XC60' FROM vehicle_brands WHERE name='Volvo'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XC90' FROM vehicle_brands WHERE name='Volvo'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'S60' FROM vehicle_brands WHERE name='Volvo'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'S90' FROM vehicle_brands WHERE name='Volvo'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Subaru','Япония',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Forester' FROM vehicle_brands WHERE name='Subaru'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Outback' FROM vehicle_brands WHERE name='Subaru'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XV' FROM vehicle_brands WHERE name='Subaru'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Impreza' FROM vehicle_brands WHERE name='Subaru'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'WRX' FROM vehicle_brands WHERE name='Subaru'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Infiniti','Япония',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'QX50' FROM vehicle_brands WHERE name='Infiniti'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'QX60' FROM vehicle_brands WHERE name='Infiniti'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'QX80' FROM vehicle_brands WHERE name='Infiniti'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Q50' FROM vehicle_brands WHERE name='Infiniti'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Genesis','Корея',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'G70' FROM vehicle_brands WHERE name='Genesis'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'G80' FROM vehicle_brands WHERE name='Genesis'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'G90' FROM vehicle_brands WHERE name='Genesis'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GV70' FROM vehicle_brands WHERE name='Genesis'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GV80' FROM vehicle_brands WHERE name='Genesis'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('UAZ','Россия',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Патриот' FROM vehicle_brands WHERE name='UAZ'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Хантер' FROM vehicle_brands WHERE name='UAZ'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Буханка' FROM vehicle_brands WHERE name='UAZ'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Профи' FROM vehicle_brands WHERE name='UAZ'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('ГАЗ','Россия',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Газель Next' FROM vehicle_brands WHERE name='ГАЗ'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Соболь' FROM vehicle_brands WHERE name='ГАЗ'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Валдай' FROM vehicle_brands WHERE name='ГАЗ'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Peugeot','Франция',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'308' FROM vehicle_brands WHERE name='Peugeot'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'408' FROM vehicle_brands WHERE name='Peugeot'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'3008' FROM vehicle_brands WHERE name='Peugeot'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'5008' FROM vehicle_brands WHERE name='Peugeot'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Opel','Германия',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Astra' FROM vehicle_brands WHERE name='Opel'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Insignia' FROM vehicle_brands WHERE name='Opel'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Mokka' FROM vehicle_brands WHERE name='Opel'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Zafira' FROM vehicle_brands WHERE name='Opel'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Jeep','США',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Grand Cherokee' FROM vehicle_brands WHERE name='Jeep'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Wrangler' FROM vehicle_brands WHERE name='Jeep'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Compass' FROM vehicle_brands WHERE name='Jeep'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cherokee' FROM vehicle_brands WHERE name='Jeep'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Cadillac','США',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Escalade' FROM vehicle_brands WHERE name='Cadillac'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XT5' FROM vehicle_brands WHERE name='Cadillac'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CT6' FROM vehicle_brands WHERE name='Cadillac'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Ferrari','Италия',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Roma' FROM vehicle_brands WHERE name='Ferrari'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'296 GTB' FROM vehicle_brands WHERE name='Ferrari'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Purosangue' FROM vehicle_brands WHERE name='Ferrari'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'F8 Tributo' FROM vehicle_brands WHERE name='Ferrari'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Lamborghini','Италия',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Urus' FROM vehicle_brands WHERE name='Lamborghini'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Huracán' FROM vehicle_brands WHERE name='Lamborghini'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Revuelto' FROM vehicle_brands WHERE name='Lamborghini'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Bentley','Великобритания',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Bentayga' FROM vehicle_brands WHERE name='Bentley'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Continental GT' FROM vehicle_brands WHERE name='Bentley'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Flying Spur' FROM vehicle_brands WHERE name='Bentley'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Rolls-Royce','Великобритания',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cullinan' FROM vehicle_brands WHERE name='Rolls-Royce'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Ghost' FROM vehicle_brands WHERE name='Rolls-Royce'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Phantom' FROM vehicle_brands WHERE name='Rolls-Royce'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Mini','Великобритания',0,0)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cooper' FROM vehicle_brands WHERE name='Mini'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Countryman' FROM vehicle_brands WHERE name='Mini'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Yamaha','Япония',0,1)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'MT-07' FROM vehicle_brands WHERE name='Yamaha'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'MT-09' FROM vehicle_brands WHERE name='Yamaha'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'R1' FROM vehicle_brands WHERE name='Yamaha'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tracer 9' FROM vehicle_brands WHERE name='Yamaha'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Honda Moto','Япония',0,1)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CB650R' FROM vehicle_brands WHERE name='Honda Moto'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Africa Twin' FROM vehicle_brands WHERE name='Honda Moto'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Gold Wing' FROM vehicle_brands WHERE name='Honda Moto'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Kawasaki','Япония',0,1)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Ninja 650' FROM vehicle_brands WHERE name='Kawasaki'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Z900' FROM vehicle_brands WHERE name='Kawasaki'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Versys 650' FROM vehicle_brands WHERE name='Kawasaki'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Harley-Davidson','США',0,1)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Sportster S' FROM vehicle_brands WHERE name='Harley-Davidson'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Fat Boy' FROM vehicle_brands WHERE name='Harley-Davidson'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Street Glide' FROM vehicle_brands WHERE name='Harley-Davidson'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('BMW Motorrad','Германия',0,1)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'R 1250 GS' FROM vehicle_brands WHERE name='BMW Motorrad'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'S 1000 RR' FROM vehicle_brands WHERE name='BMW Motorrad'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'F 900 R' FROM vehicle_brands WHERE name='BMW Motorrad'","INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Ducati','Италия',0,1)","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Monster' FROM vehicle_brands WHERE name='Ducati'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Panigale V4' FROM vehicle_brands WHERE name='Ducati'","INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Multistrada V4' FROM vehicle_brands WHERE name='Ducati'"];

// Автомаркет — сервер (Cloudflare Worker + D1 + R2).
// Сервер — единственный источник истины. Все права проверяются здесь, а не в приложении.
// Версия API: /v1/*. Админка: /admin. Медиа: /media/<key>.

const now = () => Math.floor(Date.now() / 1000);
const rid = (p) => p + '_' + crypto.randomUUID().replace(/-/g, '').slice(0, 20);

class HttpError extends Error {
  constructor(status, message, code) { super(message); this.status = status; this.code = code || 'error'; }
}
const bad = (m) => new HttpError(400, m, 'bad_request');
const unauthorized = () => new HttpError(401, 'Нужно войти в аккаунт', 'unauthorized');
const forbidden = (m = 'Недостаточно прав') => new HttpError(403, m, 'forbidden');
const notFound = (m = 'Не найдено') => new HttpError(404, m, 'not_found');

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET,POST,PATCH,PUT,DELETE,OPTIONS',
  'Access-Control-Allow-Headers': 'Authorization,Content-Type,X-Idem,X-Device',
};
const json = (data, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { 'Content-Type': 'application/json; charset=utf-8', ...CORS } });

async function sha256(s) {
  const b = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s));
  return [...new Uint8Array(b)].map((x) => x.toString(16).padStart(2, '0')).join('');
}
function randomToken() {
  const a = new Uint8Array(32); crypto.getRandomValues(a);
  return [...a].map((x) => x.toString(16).padStart(2, '0')).join('');
}

// ───────────── Валидация ─────────────
const V = {
  str(v, name, { min = 0, max = 2000, required = true } = {}) {
    if (v === undefined || v === null || v === '') { if (required) throw bad(`Поле «${name}» обязательно`); return null; }
    if (typeof v !== 'string') throw bad(`Поле «${name}» должно быть текстом`);
    const s = v.trim();
    if (s.length < min) throw bad(`Поле «${name}» слишком короткое`);
    if (s.length > max) throw bad(`Поле «${name}» слишком длинное`);
    return s;
  },
  int(v, name, { min = -1e15, max = 1e15, required = true } = {}) {
    if (v === undefined || v === null || v === '') { if (required) throw bad(`Поле «${name}» обязательно`); return null; }
    const n = Number(v);
    if (!Number.isFinite(n) || Math.floor(n) !== n) throw bad(`Поле «${name}» должно быть целым числом`);
    if (n < min || n > max) throw bad(`Поле «${name}» вне допустимого диапазона`);
    return n;
  },
  num(v, name, { min = -1e15, max = 1e15, required = false } = {}) {
    if (v === undefined || v === null || v === '') { if (required) throw bad(`Поле «${name}» обязательно`); return null; }
    const n = Number(v);
    if (!Number.isFinite(n) || n < min || n > max) throw bad(`Поле «${name}» некорректно`);
    return n;
  },
  oneOf(v, name, list, { required = true } = {}) {
    if (v === undefined || v === null || v === '') { if (required) throw bad(`Поле «${name}» обязательно`); return null; }
    if (!list.includes(v)) throw bad(`Поле «${name}»: недопустимое значение`);
    return v;
  },
  vin(v) {
    if (!v) return null;
    const s = String(v).toUpperCase().replace(/\s/g, '');
    if (!/^[A-HJ-NPR-Z0-9]{17}$/.test(s)) throw bad('VIN должен состоять из 17 символов (латиница без I, O, Q и цифры)');
    return s;
  },
};

const BODY_TYPES = ['sedan', 'hatchback', 'wagon', 'coupe', 'cabrio', 'suv', 'crossover', 'minivan', 'pickup', 'sport', 'commercial', 'moto', 'retro'];
const ENGINE_TYPES = ['petrol', 'diesel', 'hybrid', 'electric', 'gas'];
const TRANSMISSIONS = ['manual', 'automatic', 'robot', 'cvt'];
const DRIVES = ['fwd', 'rwd', 'awd'];
const STORE_KINDS = ['private', 'reseller', 'lot', 'showroom', 'dealer', 'company'];
const ROLES = ['owner', 'admin', 'manager', 'seller'];

// ───────────── Аудит ─────────────
async function audit(env, req, { actor, role, store, action, type, id, data }) {
  await env.DB.prepare(
    'INSERT INTO audit_logs(actor_id,actor_role,store_id,action,target_type,target_id,data_json,ip,created_at) VALUES(?,?,?,?,?,?,?,?,?)'
  ).bind(actor || null, role || null, store || null, action, type || null, id || null, JSON.stringify(data || {}),
    req.headers.get('CF-Connecting-IP') || null, now()).run();
}
async function listingEvent(env, listingId, actor, action, data) {
  await env.DB.prepare('INSERT INTO listing_events(listing_id,actor_id,action,data_json,created_at) VALUES(?,?,?,?,?)')
    .bind(listingId, actor, action, JSON.stringify(data || {}), now()).run();
}

// ───────────── Авторизация ─────────────
async function currentUser(env, req) {
  const h = req.headers.get('Authorization') || '';
  const m = h.match(/^Bearer\s+([a-f0-9]{64})$/i);
  if (!m) return null;
  const hash = await sha256(m[1]);
  const row = await env.DB.prepare(
    `SELECT u.*, p.name, p.avatar_url, p.city AS profile_city, p.mode FROM sessions s
     JOIN users u ON u.id = s.user_id LEFT JOIN user_profiles p ON p.user_id = u.id
     WHERE s.token_hash = ? AND s.expires_at > ?`
  ).bind(hash, now()).first();
  if (!row) return null;
  if (row.status !== 'active') throw forbidden('Аккаунт заблокирован');
  // обновляем last_seen не чаще раза в 5 минут
  env.ctx?.waitUntil(env.DB.prepare('UPDATE sessions SET last_seen=? WHERE token_hash=? AND last_seen<?').bind(now(), hash, now() - 300).run());
  return row;
}
async function requireUser(env, req) {
  const u = await currentUser(env, req);
  if (!u) throw unauthorized();
  return u;
}
function isStaff(u, min = 'moderator') {
  const order = ['user', 'moderator', 'admin', 'owner'];
  return u && order.indexOf(u.platform_role) >= order.indexOf(min);
}

async function createSession(env, userId, device) {
  const token = randomToken();
  await env.DB.prepare('INSERT INTO sessions(token_hash,user_id,device,created_at,last_seen,expires_at) VALUES(?,?,?,?,?,?)')
    .bind(await sha256(token), userId, device || null, now(), now(), now() + 3600 * 24 * 180).run();
  return token;
}

async function upsertTelegramUser(env, tg) {
  let u = await env.DB.prepare('SELECT * FROM users WHERE tg_id=?').bind(tg.id).first();
  const isOwner = String(env.OWNER_TG_ID || '') === String(tg.id);
  if (!u) {
    const id = rid('u');
    await env.DB.batch([
      env.DB.prepare('INSERT INTO users(id,tg_id,platform_role,created_at,updated_at) VALUES(?,?,?,?,?)').bind(id, tg.id, isOwner ? 'owner' : 'user', now(), now()),
      env.DB.prepare('INSERT INTO user_profiles(user_id,name) VALUES(?,?)').bind(id, [tg.first_name, tg.last_name].filter(Boolean).join(' ') || 'Пользователь'),
    ]);
    u = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(id).first();
  } else if (isOwner && u.platform_role !== 'owner') {
    await env.DB.prepare("UPDATE users SET platform_role='owner' WHERE id=?").bind(u.id).run();
  }
  return u;
}

// ───────────── Права в магазине ─────────────
async function storeAccess(env, storeId, user) {
  if (!user) return null;
  const row = await env.DB.prepare(
    `SELECT m.role, r.* FROM store_members m JOIN store_roles r ON r.role = m.role
     WHERE m.store_id=? AND m.user_id=? AND m.status='active'`
  ).bind(storeId, user.id).first();
  return row || null;
}
async function requireStorePerm(env, storeId, user, perm) {
  const store = await env.DB.prepare('SELECT * FROM stores WHERE id=?').bind(storeId).first();
  if (!store) throw notFound('Магазин не найден');
  if (store.moderation === 'blocked' && !isStaff(user)) throw forbidden('Магазин заблокирован модерацией');
  const acc = await storeAccess(env, storeId, user);
  if (!acc || !acc[perm]) throw forbidden('Ваша роль в магазине не позволяет это действие');
  return { store, acc };
}

// Может ли пользователь управлять объявлением (perm: can_edit / can_price / can_create ...)
async function listingAccess(env, listing, user, perm = 'can_edit') {
  if (!user) throw unauthorized();
  if (listing.store_id) {
    const acc = await storeAccess(env, listing.store_id, user);
    if (!acc) throw forbidden('Вы не сотрудник этого магазина');
    if (acc[perm]) return acc;
    // продавец может править только свои объявления (те, что ведёт сам)
    if (acc.role === 'seller' && listing.manager_user_id === user.id && ['can_edit'].includes(perm)) return acc;
    throw forbidden('Ваша роль в магазине не позволяет это действие');
  }
  if (listing.author_user_id !== user.id) throw forbidden('Это не ваше объявление');
  return { role: 'author' };
}

// ───────────── Тарифы и лимиты ─────────────
const LIMITS = {
  user: { free: 3, private: 10, pro: 50 },
  store: { free: 15, store: 200, showroom: 5000 },
};
async function checkLimit(env, user, storeId) {
  if (storeId) {
    const s = await env.DB.prepare('SELECT plan FROM stores WHERE id=?').bind(storeId).first();
    const c = await env.DB.prepare("SELECT COUNT(*) n FROM listings WHERE store_id=? AND status='active'").bind(storeId).first();
    const lim = LIMITS.store[s.plan] ?? 15;
    if (c.n >= lim) throw new HttpError(402, `Лимит тарифа магазина: ${lim} активных объявлений. Повысьте тариф в настройках магазина.`, 'limit');
  } else {
    const c = await env.DB.prepare("SELECT COUNT(*) n FROM listings WHERE author_user_id=? AND store_id IS NULL AND status='active'").bind(user.id).first();
    const lim = LIMITS.user[user.plan] ?? 3;
    if (c.n >= lim) throw new HttpError(402, `Бесплатно можно держать ${lim} активных объявления. Снимите одно или выберите тариф.`, 'limit');
  }
}

// ───────────── Представление объявления ─────────────
const LISTING_SELECT = `
  SELECT l.*, v.vin, v.year, v.body_type, v.engine_type, v.engine_volume, v.power_hp, v.transmission, v.drive, v.color,
         v.doors, v.seats, v.fuel_consumption, v.acceleration, v.trim, v.brand_id, v.model_id, v.generation_id,
         b.name AS brand, m.name AS model, g.name AS generation,
         s.name AS store_name, s.slug AS store_slug, s.logo_url AS store_logo, s.verification AS store_verification, s.rating AS store_rating, s.kind AS store_kind,
         up.name AS seller_name, up.avatar_url AS seller_avatar, au.identity_verified AS seller_verified, au.phone_verified AS seller_phone_verified,
         (SELECT url FROM listing_photos ph WHERE ph.listing_id=l.id ORDER BY ph.is_main DESC, ph.position LIMIT 1) AS cover,
         (SELECT group_concat(url, '|') FROM (SELECT url FROM listing_photos ph2 WHERE ph2.listing_id=l.id ORDER BY ph2.is_main DESC, ph2.position LIMIT 6)) AS photo_list,
         (SELECT price FROM price_history p0 WHERE p0.listing_id=l.id ORDER BY p0.created_at, p0.id LIMIT 1) AS first_price,
         (SELECT CAST(AVG(l2.price) AS INTEGER) FROM listings l2 JOIN vehicles v2 ON v2.id=l2.vehicle_id WHERE l2.status='active' AND v2.model_id=v.model_id AND ABS(v2.year-v.year)<=1 AND l2.id<>l.id) AS market_avg,
         (SELECT COUNT(*) FROM listings l3 JOIN vehicles v3 ON v3.id=l3.vehicle_id WHERE l3.status='active' AND v3.model_id=v.model_id AND ABS(v3.year-v.year)<=1 AND l3.id<>l.id) AS market_n
  FROM listings l
  JOIN vehicles v ON v.id = l.vehicle_id
  JOIN vehicle_brands b ON b.id = v.brand_id
  JOIN vehicle_models m ON m.id = v.model_id
  LEFT JOIN vehicle_generations g ON g.id = v.generation_id
  LEFT JOIN stores s ON s.id = l.store_id
  LEFT JOIN users au ON au.id = l.author_user_id
  LEFT JOIN user_profiles up ON up.user_id = l.author_user_id`;

function listingCard(r, base) {
  const seller = r.store_id
    ? { type: 'store', id: r.store_id, name: r.store_name, slug: r.store_slug, avatar: media(base, r.store_logo), verified: r.store_verification === 'verified', rating: r.store_rating, kind: r.store_kind }
    : { type: 'private', id: r.author_user_id, name: r.seller_name || 'Частный продавец', avatar: media(base, r.seller_avatar), verified: !!r.seller_verified, rating: null, kind: 'private' };
  return {
    id: r.id, title: `${r.brand} ${r.model}`, brand: r.brand, model: r.model, generation: r.generation,
    year: r.year, price: r.price, mileage: r.mileage, city: r.city,
    engine_type: r.engine_type, engine_volume: r.engine_volume, power_hp: r.power_hp,
    transmission: r.transmission, drive: r.drive, body_type: r.body_type, color: r.color,
    cover: media(base, r.cover), status: r.status, seller,
    photos: (r.photo_list || '').split('|').filter(Boolean).map((u) => media(base, u)),
    price_drop: r.first_price && r.first_price > r.price ? r.first_price - r.price : null,
    // оценка цены — только если на площадке есть минимум 3 похожих объявления
    price_badge: r.market_n >= 3 && r.market_avg ? (r.price <= r.market_avg * 0.88 ? 'great' : r.price <= r.market_avg * 0.97 ? 'good' : r.price >= r.market_avg * 1.15 ? 'high' : 'fair') : null,
    is_promoted: (r.promoted_until || 0) > now(), is_vip: (r.vip_until || 0) > now(),
    lat: r.lat, lng: r.lng, created_at: r.created_at, published_at: r.published_at,
  };
}
function media(base, u) {
  if (!u) return null;
  if (/^https?:\/\//.test(u)) return u;
  return base + (u.startsWith('/') ? u : '/media/' + u);
}

// ───────────── Поиск ─────────────
function buildFilter(q) {
  const where = ["l.status='active'"]; const args = [];
  const add = (sql, ...a) => { where.push(sql); args.push(...a); };
  const list = (k) => (q.get(k) || '').split(',').map((s) => s.trim()).filter(Boolean);
  const intv = (k) => { const v = q.get(k); return v !== null && v !== '' && Number.isFinite(+v) ? +v : null; };
  const brands = list('brand_id').map(Number).filter(Number.isFinite);
  if (brands.length) add(`v.brand_id IN (${brands.map(() => '?').join(',')})`, ...brands);
  const models = list('model_id').map(Number).filter(Number.isFinite);
  if (models.length) add(`v.model_id IN (${models.map(() => '?').join(',')})`, ...models);
  const gen = intv('generation_id'); if (gen !== null) add('v.generation_id=?', gen);
  const inList = (k, col, allowed) => { const vals = list(k).filter((x) => allowed.includes(x)); if (vals.length) add(`${col} IN (${vals.map(() => '?').join(',')})`, ...vals); };
  inList('body', 'v.body_type', BODY_TYPES);
  inList('engine', 'v.engine_type', ENGINE_TYPES);
  inList('transmission', 'v.transmission', TRANSMISSIONS);
  inList('drive', 'v.drive', DRIVES);
  inList('condition', 'l.condition', ['new', 'used', 'damaged']);
  const colors = list('color'); if (colors.length) add(`v.color IN (${colors.map(() => '?').join(',')})`, ...colors);
  const rng = (k, col) => { const a = intv(k + '_from'), b = intv(k + '_to'); if (a !== null) add(`${col}>=?`, a); if (b !== null) add(`${col}<=?`, b); };
  rng('year', 'v.year'); rng('price', 'l.price'); rng('mileage', 'l.mileage'); rng('power', 'v.power_hp');
  const ev = (k, col) => { const a = q.get(k + '_from'), b = q.get(k + '_to'); if (a) add(`${col}>=?`, +a); if (b) add(`${col}<=?`, +b); };
  ev('volume', 'v.engine_volume');
  const owners = intv('owners_max'); if (owners !== null) add('l.owners_count<=?', owners);
  const city = q.get('city'); if (city) add('l.city=?', city);
  const region = q.get('region'); if (region) add('l.region=?', region);
  const seller = list('seller');
  if (seller.length) {
    const parts = [];
    if (seller.includes('private')) parts.push("l.seller_type='private'");
    if (seller.includes('showroom')) parts.push("s.kind IN ('showroom','dealer')");
    if (seller.includes('reseller')) parts.push("s.kind IN ('reseller','lot','company')");
    if (parts.length) where.push('(' + parts.join(' OR ') + ')');
  }
  if (q.get('verified') === '1') where.push("(s.verification='verified' OR (l.store_id IS NULL AND au.identity_verified=1))");
  const text = (q.get('q') || '').trim();
  if (text) {
    for (const w of text.split(/\s+/).slice(0, 4)) {
      add('(b.name LIKE ? OR m.name LIKE ? OR CAST(v.year AS TEXT)=?)', `%${w}%`, `%${w}%`, w);
    }
  }
  const lat = +q.get('lat'), lng = +q.get('lng'), radius = +q.get('radius_km');
  if (Number.isFinite(lat) && Number.isFinite(lng) && radius > 0 && q.get('lat') !== null) {
    const dLat = radius / 111, dLng = radius / (111 * Math.cos((lat * Math.PI) / 180) || 1);
    add('l.lat BETWEEN ? AND ? AND l.lng BETWEEN ? AND ?', lat - dLat, lat + dLat, lng - dLng, lng + dLng);
  }
  const bbox = (q.get('bbox') || '').split(',').map(Number);
  if (bbox.length === 4 && bbox.every(Number.isFinite)) add('l.lat BETWEEN ? AND ? AND l.lng BETWEEN ? AND ?', bbox[0], bbox[2], bbox[1], bbox[3]);
  const store = q.get('store_id'); if (store) add('l.store_id=?', store);
  return { where, args };
}
const SORTS = {
  fresh: 'COALESCE(l.bumped_at,l.published_at,l.created_at) DESC',
  price_asc: 'l.price ASC', price_desc: 'l.price DESC',
  year_desc: 'v.year DESC', mileage_asc: 'l.mileage ASC',
  popular: 'l.views DESC',
};

async function searchListings(env, url, { limitDefault = 20 } = {}) {
  const q = url.searchParams;
  const { where, args } = buildFilter(q);
  const sort = SORTS[q.get('sort')] || SORTS.fresh;
  const limit = Math.min(Math.max(+q.get('limit') || limitDefault, 1), 50);
  const offset = Math.max(+q.get('cursor') || 0, 0);
  // VIP и продвигаемые объявления поднимаются наверх в «свежих»
  const order = (q.get('sort') || 'fresh') === 'fresh' ? `(CASE WHEN l.vip_until>${now()} THEN 0 WHEN l.promoted_until>${now()} THEN 1 ELSE 2 END), ${sort}` : sort;
  const rows = await env.DB.prepare(`${LISTING_SELECT} WHERE ${where.join(' AND ')} ORDER BY ${order} LIMIT ? OFFSET ?`)
    .bind(...args, limit + 1, offset).all();
  const items = rows.results.slice(0, limit).map((r) => listingCard(r, url.origin));
  const next = rows.results.length > limit ? String(offset + limit) : null;
  let total = null;
  if (q.get('count') === '1') {
    const c = await env.DB.prepare(`SELECT COUNT(*) n FROM listings l JOIN vehicles v ON v.id=l.vehicle_id JOIN vehicle_brands b ON b.id=v.brand_id JOIN vehicle_models m ON m.id=v.model_id LEFT JOIN stores s ON s.id=l.store_id LEFT JOIN users au ON au.id=l.author_user_id WHERE ${where.join(' AND ')}`).bind(...args).first();
    total = c.n;
  }
  return { items, next_cursor: next, total };
}

// ───────────── Роутер ─────────────
const routes = [];
const route = (method, pattern, handler) => {
  const keys = [];
  const re = new RegExp('^' + pattern.replace(/:(\w+)/g, (_, k) => { keys.push(k); return '([^/]+)'; }) + '$');
  routes.push({ method, re, keys, handler });
};

async function readJSON(req) {
  if (!(req.headers.get('Content-Type') || '').includes('application/json')) return {};
  try { return await req.json(); } catch { throw bad('Некорректный JSON'); }
}

// ───────────── База создаётся и обновляется сама ─────────────
// Все команды схемы идемпотентны (IF NOT EXISTS / INSERT OR IGNORE), поэтому их можно безопасно выполнить повторно
// при каждом изменении схемы. Версия хранится в таблице settings.
const schemaReady = new WeakSet();
async function ensureSchema(env) {
  if (schemaReady.has(env.DB)) return;
  try {
    const v = await env.DB.prepare("SELECT value FROM settings WHERE key='schema_version'").first();
    if (v?.value === SCHEMA_VERSION) { schemaReady.add(env.DB); return; }
  } catch { /* таблиц ещё нет */ }
  for (let i = 0; i < SCHEMA.length; i += 40) {
    await env.DB.batch(SCHEMA.slice(i, i + 40).map((q) => env.DB.prepare(q)));
  }
  await env.DB.prepare("INSERT INTO settings(key,value) VALUES('schema_version',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value").bind(SCHEMA_VERSION).run();
  schemaReady.add(env.DB);
}

export default {
  async fetch(req, env, ctx) {
    env.ctx = ctx;
    if (!env.DB) return json({ error: 'База не подключена: добавьте привязку D1 с именем DB в настройках воркера', code: 'no_db' }, 500);
    await ensureSchema(env);
    const url = new URL(req.url);
    if (req.method === 'OPTIONS') return new Response(null, { headers: CORS });
    try {
      if (url.pathname === '/' || url.pathname === '/health') return json({ ok: true, name: 'automarket', api: 'v1', time: now() });
      if (url.pathname === '/admin' || url.pathname === '/admin/') return new Response(ADMIN_HTML, { headers: { 'Content-Type': 'text/html; charset=utf-8' } });
      if (url.pathname.startsWith('/media/')) return serveMedia(env, url);
      if (url.pathname.startsWith('/s/')) return storeLanding(env, url);
      if (url.pathname === '/tg/webhook' && req.method === 'POST') return telegramWebhook(req, env);
      if (url.pathname === '/tg/setup') return telegramSetup(env, url);

      for (const r of routes) {
        if (r.method !== req.method) continue;
        const m = url.pathname.match(r.re);
        if (!m) continue;
        const params = Object.fromEntries(r.keys.map((k, i) => [k, decodeURIComponent(m[i + 1])]));
        // защита от повторных запросов: одинаковый X-Idem возвращает сохранённый ответ
        const idem = req.headers.get('X-Idem');
        if (idem && req.method !== 'GET') {
          const saved = await env.DB.prepare('SELECT response FROM idempotency WHERE key=?').bind(idem).first();
          if (saved) return json(JSON.parse(saved.response));
        }
        const result = await r.handler({ req, env, url, params });
        if (result instanceof Response) return result;
        if (idem && req.method !== 'GET') {
          await env.DB.prepare('INSERT OR IGNORE INTO idempotency(key,response,created_at) VALUES(?,?,?)').bind(idem, JSON.stringify(result ?? {}), now()).run();
        }
        return json(result ?? { ok: true });
      }
      throw notFound('Метод API не найден');
    } catch (e) {
      if (e instanceof HttpError) return json({ error: e.message, code: e.code }, e.status);
      const msg = String(e && e.message || e);
      if (msg.includes('UNIQUE constraint failed: listings.vehicle_id')) return json({ error: 'У этого автомобиля уже есть активное объявление', code: 'duplicate' }, 409);
      console.error(e);
      return json({ error: 'Внутренняя ошибка сервера', code: 'internal' }, 500);
    }
  },
  // раз в час: проверка сохранённых поисков, чистка
  async scheduled(event, env, ctx) {
    ctx.waitUntil(ensureSchema(env).then(() => cron(env)));
  },
};

// ───────────── Вход ─────────────
route('POST', '/v1/auth/start', async ({ req, env }) => {
  if (!env.BOT_USERNAME) throw new HttpError(503, 'Вход не настроен: укажите BOT_USERNAME и TG_BOT_TOKEN на сервере', 'not_configured');
  const code = randomToken().slice(0, 24);
  await env.DB.prepare('INSERT INTO auth_requests(code,device,created_at,expires_at) VALUES(?,?,?,?)')
    .bind(code, req.headers.get('X-Device'), now(), now() + 600).run();
  return { code, bot_url: `https://t.me/${env.BOT_USERNAME}?start=login_${code}`, expires_in: 600 };
});
route('GET', '/v1/auth/poll', async ({ env, url, req }) => {
  const code = url.searchParams.get('code') || '';
  const r = await env.DB.prepare('SELECT * FROM auth_requests WHERE code=?').bind(code).first();
  if (!r) throw notFound('Запрос входа не найден');
  if (r.expires_at < now() && r.status === 'pending') return { status: 'expired' };
  if (r.status !== 'confirmed') return { status: r.status };
  const upd = await env.DB.prepare("UPDATE auth_requests SET status='used' WHERE code=? AND status='confirmed'").bind(code).run();
  if (!upd.meta.changes) return { status: 'used' };
  const token = await createSession(env, r.user_id, r.device || req.headers.get('X-Device'));
  return { status: 'ok', token, user: await meDTO(env, r.user_id, new URL(req.url).origin) };
});
// Вход для разработки/проверки (включается переменной DEV_LOGIN=1, в проде выключен)
route('POST', '/v1/auth/dev', async ({ env, req }) => {
  if (env.DEV_LOGIN !== '1') throw forbidden('Отключено');
  const b = await readJSON(req);
  const tgId = V.int(b.tg_id, 'tg_id', { min: 1 });
  const u = await upsertTelegramUser(env, { id: tgId, first_name: V.str(b.name, 'name', { required: false }) || 'Тестовый' });
  return { token: await createSession(env, u.id, 'dev'), user: await meDTO(env, u.id, new URL(req.url).origin) };
});
route('POST', '/v1/auth/logout', async ({ env, req }) => {
  const h = (req.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '');
  if (h) await env.DB.prepare('DELETE FROM sessions WHERE token_hash=?').bind(await sha256(h)).run();
  return { ok: true };
});

// Диагностика и подключение бота: откройте https://<сервер>/tg/setup в браузере
async function telegramSetup(env, url) {
  const check = {
    'TG_BOT_TOKEN (секрет)': env.TG_BOT_TOKEN ? 'задан ✓' : 'НЕ ЗАДАН ✗',
    'BOT_USERNAME': env.BOT_USERNAME ? env.BOT_USERNAME + ' ✓' : 'НЕ ЗАДАН ✗',
    'TG_WEBHOOK_SECRET': env.TG_WEBHOOK_SECRET ? 'задан ✓' : 'не задан (можно и без него)',
    'База D1 (DB)': env.DB ? 'подключена ✓' : 'НЕ ПОДКЛЮЧЕНА ✗',
    'Хранилище фото (MEDIA)': env.MEDIA ? 'подключено ✓' : 'не подключено (фото не будут загружаться)',
  };
  const out = { 'Проверка настроек': check };
  if (env.TG_BOT_TOKEN) {
    const api = (m, body) => fetch(`https://api.telegram.org/bot${env.TG_BOT_TOKEN}/${m}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).then((r) => r.json()).catch((e) => ({ ok: false, description: String(e) }));
    const me = await api('getMe');
    out['Бот'] = me.ok ? `@${me.result.username} ✓` : `токен неверный: ${me.description}`;
    if (me.ok && env.BOT_USERNAME && me.result.username.toLowerCase() !== env.BOT_USERNAME.replace('@', '').toLowerCase()) {
      out['⚠️ BOT_USERNAME не совпадает'] = `в переменной «${env.BOT_USERNAME}», а токен от @${me.result.username}`;
    }
    if (me.ok) {
      const hook = { url: `${url.origin}/tg/webhook`, allowed_updates: ['message', 'callback_query'], drop_pending_updates: true };
      if (env.TG_WEBHOOK_SECRET) hook.secret_token = env.TG_WEBHOOK_SECRET;
      const set = await api('setWebhook', hook);
      out['Подключение вебхука'] = set.ok ? 'подключён ✓' : set.description;
      const info = await api('getWebhookInfo');
      out['Состояние'] = { 'адрес': info.result?.url, 'в очереди': info.result?.pending_update_count, 'последняя ошибка': info.result?.last_error_message || 'нет ✓' };
    }
  }
  out['Что дальше'] = 'Откройте бота в Telegram и нажмите «Старт» — он должен ответить. Затем войдите из приложения.';
  return new Response(JSON.stringify(out, null, 2), { headers: { 'Content-Type': 'application/json; charset=utf-8' } });
}

async function telegramWebhook(req, env) {
  if (env.TG_WEBHOOK_SECRET && req.headers.get('X-Telegram-Bot-Api-Secret-Token') !== env.TG_WEBHOOK_SECRET) return new Response('forbidden', { status: 403 });
  const upd = await req.json().catch(() => ({}));
  const tg = (method, body) => fetch(`https://api.telegram.org/bot${env.TG_BOT_TOKEN}/${method}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const msg = upd.message;
  if (msg && typeof msg.text === 'string') {
    const m = msg.text.match(/^\/start\s+login_([a-f0-9]{24})$/);
    if (m) {
      await tg('sendMessage', {
        chat_id: msg.chat.id,
        text: '🚗 Вход в Автомаркет\n\nНажмите кнопку, чтобы подтвердить вход в приложение. Если это были не вы — просто проигнорируйте сообщение.',
        reply_markup: { inline_keyboard: [[{ text: '✅ Подтвердить вход', callback_data: 'login:' + m[1] }]] },
      });
    } else if (msg.text.startsWith('/start')) {
      await tg('sendMessage', { chat_id: msg.chat.id, text: 'Это бот входа в приложение Автомаркет. Откройте приложение и нажмите «Войти через Telegram».' });
    }
  }
  const cb = upd.callback_query;
  if (cb && typeof cb.data === 'string' && cb.data.startsWith('login:')) {
    const code = cb.data.slice(6);
    const r = await env.DB.prepare("SELECT * FROM auth_requests WHERE code=? AND status='pending' AND expires_at>?").bind(code, now()).first();
    if (!r) {
      await tg('answerCallbackQuery', { callback_query_id: cb.id, text: 'Запрос устарел. Начните вход в приложении заново.', show_alert: true });
    } else {
      const u = await upsertTelegramUser(env, cb.from);
      await env.DB.prepare("UPDATE auth_requests SET status='confirmed', user_id=? WHERE code=?").bind(u.id, code).run();
      await tg('answerCallbackQuery', { callback_query_id: cb.id, text: 'Готово! Вернитесь в приложение.' });
      await tg('editMessageText', { chat_id: cb.message.chat.id, message_id: cb.message.message_id, text: '✅ Вход подтверждён. Вернитесь в приложение Автомаркет.' });
    }
  }
  return new Response('ok');
}

// ───────────── Профиль ─────────────
async function meDTO(env, userId, base) {
  const u = await env.DB.prepare('SELECT u.*, p.name, p.avatar_url, p.city, p.about, p.mode, p.show_phone FROM users u LEFT JOIN user_profiles p ON p.user_id=u.id WHERE u.id=?').bind(userId).first();
  const stores = await env.DB.prepare(
    `SELECT s.id, s.name, s.slug, s.logo_url, s.verification, s.kind, m.role FROM store_members m JOIN stores s ON s.id=m.store_id
     WHERE m.user_id=? AND m.status='active' ORDER BY m.role='owner' DESC, s.name`
  ).bind(userId).all();
  return {
    id: u.id, name: u.name, avatar: media(base, u.avatar_url), city: u.city, about: u.about, mode: u.mode,
    phone: u.phone, email: u.email, phone_verified: !!u.phone_verified, email_verified: !!u.email_verified,
    identity_verified: !!u.identity_verified, plan: u.plan, platform_role: u.platform_role, created_at: u.created_at,
    stores: stores.results.map((s) => ({ id: s.id, name: s.name, slug: s.slug, logo: media(base, s.logo_url), verified: s.verification === 'verified', kind: s.kind, role: s.role })),
  };
}
route('GET', '/v1/me', async ({ env, req, url }) => meDTO(env, (await requireUser(env, req)).id, url.origin));
route('PATCH', '/v1/me', async ({ env, req, url }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  const name = V.str(b.name, 'Имя', { required: false, min: 1, max: 60 });
  const city = V.str(b.city, 'Город', { required: false, max: 60 });
  const about = V.str(b.about, 'О себе', { required: false, max: 500 });
  const mode = V.oneOf(b.mode, 'Режим', ['buyer', 'seller'], { required: false });
  await env.DB.prepare('UPDATE user_profiles SET name=COALESCE(?,name), city=COALESCE(?,city), about=COALESCE(?,about), mode=COALESCE(?,mode), avatar_url=COALESCE(?,avatar_url) WHERE user_id=?')
    .bind(name, city, about, mode, V.str(b.avatar, 'avatar', { required: false, max: 300 }), u.id).run();
  return meDTO(env, u.id, url.origin);
});
route('POST', '/v1/me/push-token', async ({ env, req }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  await env.DB.prepare('INSERT OR REPLACE INTO push_tokens(token,user_id,created_at) VALUES(?,?,?)').bind(V.str(b.token, 'token', { max: 200 }), u.id, now()).run();
  return { ok: true };
});
route('GET', '/v1/me/listings', async ({ env, req, url }) => {
  const u = await requireUser(env, req);
  const status = url.searchParams.get('status');
  const rows = await env.DB.prepare(`${LISTING_SELECT} WHERE l.author_user_id=? AND l.store_id IS NULL ${status ? 'AND l.status=?' : ''} ORDER BY l.updated_at DESC LIMIT 100`)
    .bind(...[u.id, status].filter(Boolean)).all();
  return { items: rows.results.map((r) => ({ ...listingCard(r, url.origin), views: r.views, contacts: r.contacts, favorites: r.favorites })) };
});

// ───────────── Справочник ─────────────
route('GET', '/v1/catalog/brands', async ({ env, url }) => {
  const moto = url.searchParams.get('moto') === '1' ? 1 : 0;
  const rows = await env.DB.prepare(
    `SELECT b.id, b.name, b.country, b.popular, (SELECT COUNT(*) FROM listings l JOIN vehicles v ON v.id=l.vehicle_id WHERE v.brand_id=b.id AND l.status='active') AS count
     FROM vehicle_brands b WHERE b.is_moto=? ORDER BY b.popular DESC, b.name`).bind(moto).all();
  return { items: rows.results };
});
route('GET', '/v1/catalog/brands/:id/models', async ({ env, params }) => {
  const rows = await env.DB.prepare('SELECT id, name FROM vehicle_models WHERE brand_id=? ORDER BY name').bind(+params.id).all();
  return { items: rows.results };
});
route('GET', '/v1/catalog/models/:id/generations', async ({ env, params }) => {
  const rows = await env.DB.prepare('SELECT id, name, year_from, year_to FROM vehicle_generations WHERE model_id=? ORDER BY year_from DESC').bind(+params.id).all();
  return { items: rows.results };
});

// ───────────── Главная ─────────────
route('GET', '/v1/home', async ({ env, req, url }) => {
  const u = await currentUser(env, req);
  const base = url.origin;
  const sec = async (where, order, args = [], limit = 10) =>
    (await env.DB.prepare(`${LISTING_SELECT} WHERE l.status='active' ${where ? 'AND ' + where : ''} ORDER BY ${order} LIMIT ${limit}`).bind(...args).all()).results.map((r) => listingCard(r, base));
  const city = url.searchParams.get('city') || u?.profile_city || null;
  const [fresh, premium, deals, verified, nearby, brands, stores] = await Promise.all([
    sec('', 'l.published_at DESC'),
    sec('l.price>=?', 'l.price DESC', [6000000]),
    // «выгодно» = цена ниже средней по этой модели и году минимум на 10% (считается по реальным объявлениям)
    sec(`l.price < 0.9*(SELECT AVG(l2.price) FROM listings l2 JOIN vehicles v2 ON v2.id=l2.vehicle_id WHERE l2.status='active' AND v2.model_id=v.model_id AND ABS(v2.year-v.year)<=1)`, 'l.published_at DESC'),
    sec("(s.verification='verified' OR (l.store_id IS NULL AND au.identity_verified=1))", 'l.published_at DESC'),
    city ? sec('l.city=?', 'l.published_at DESC', [city]) : Promise.resolve([]),
    env.DB.prepare(`SELECT b.id, b.name, COUNT(l.id) AS count FROM vehicle_brands b LEFT JOIN vehicles v ON v.brand_id=b.id LEFT JOIN listings l ON l.vehicle_id=v.id AND l.status='active' WHERE b.is_moto=0 GROUP BY b.id ORDER BY b.popular DESC, count DESC LIMIT 16`).all(),
    env.DB.prepare(`SELECT id, name, slug, logo_url, cover_url, city, rating, reviews_count, verification, kind, (SELECT COUNT(*) FROM listings l WHERE l.store_id=s.id AND l.status='active') AS active FROM stores s WHERE moderation='active' ORDER BY verification='verified' DESC, followers_count DESC, rating DESC LIMIT 10`).all(),
  ]);
  let recent = [], searches = [];
  if (u) {
    recent = (await env.DB.prepare(`${LISTING_SELECT} JOIN view_history h ON h.listing_id=l.id AND h.user_id=? ORDER BY h.viewed_at DESC LIMIT 10`).bind(u.id).all()).results.map((r) => listingCard(r, base));
    searches = (await env.DB.prepare('SELECT id, title, filter_json FROM saved_searches WHERE user_id=? ORDER BY created_at DESC LIMIT 8').bind(u.id).all()).results.map((s) => ({ id: s.id, title: s.title, filter: JSON.parse(s.filter_json) }));
  }
  // рекомендации: те же марки, что пользователь смотрел, иначе — популярные
  let recommended = [];
  if (u && recent.length) {
    recommended = await sec(`v.brand_id IN (SELECT v3.brand_id FROM view_history h3 JOIN listings l3 ON l3.id=h3.listing_id JOIN vehicles v3 ON v3.id=l3.vehicle_id WHERE h3.user_id=?) AND l.id NOT IN (SELECT listing_id FROM view_history WHERE user_id=?)`, 'l.views DESC', [u.id, u.id]);
  } else recommended = await sec('', 'l.views DESC');
  return {
    greeting_name: u?.name || null, city,
    sections: { fresh, premium, deals, verified, nearby, recommended, recent },
    brands: brands.results,
    stores: stores.results.map((s) => ({ ...s, logo: media(base, s.logo_url), cover: media(base, s.cover_url), verified: s.verification === 'verified' })),
    saved_searches: searches,
  };
});

// ───────────── Объявления ─────────────
route('GET', '/v1/listings', async ({ env, url }) => searchListings(env, url));
route('GET', '/v1/listings/map', async ({ env, url }) => {
  const { where, args } = buildFilter(url.searchParams);
  const rows = await env.DB.prepare(`${LISTING_SELECT} WHERE ${where.join(' AND ')} AND l.lat IS NOT NULL ORDER BY l.published_at DESC LIMIT 500`).bind(...args).all();
  const stores = await env.DB.prepare("SELECT id, name, slug, lat, lng, city, verification, logo_url FROM stores WHERE moderation='active' AND lat IS NOT NULL LIMIT 300").all();
  return { items: rows.results.map((r) => listingCard(r, url.origin)), stores: stores.results.map((s) => ({ ...s, logo: media(url.origin, s.logo_url), verified: s.verification === 'verified' })) };
});

async function loadListing(env, id) {
  const r = await env.DB.prepare(`${LISTING_SELECT} WHERE l.id=?`).bind(id).first();
  if (!r) throw notFound('Объявление не найдено');
  return r;
}
route('GET', '/v1/listings/:id', async ({ env, req, url, params }) => {
  const u = await currentUser(env, req);
  const r = await loadListing(env, params.id);
  let canManage = false;
  if (u) { try { await listingAccess(env, r, u, 'can_edit'); canManage = true; } catch { /* нет прав */ } }
  if (!['active', 'sold'].includes(r.status) && !canManage && !isStaff(u)) throw notFound('Объявление снято с публикации');
  const [photos, videos, prices, sellerReviews] = await Promise.all([
    env.DB.prepare('SELECT id, url, position, is_main FROM listing_photos WHERE listing_id=? ORDER BY is_main DESC, position').bind(r.id).all(),
    env.DB.prepare('SELECT id, url, duration FROM listing_videos WHERE listing_id=?').bind(r.id).all(),
    env.DB.prepare('SELECT price, created_at FROM price_history WHERE listing_id=? ORDER BY created_at').bind(r.id).all(),
    r.store_id
      ? env.DB.prepare('SELECT COUNT(*) n, AVG(rating) avg FROM reviews WHERE store_id=? AND status=\'published\'').bind(r.store_id).first()
      : env.DB.prepare('SELECT COUNT(*) n, AVG(rating) avg FROM reviews WHERE seller_user_id=? AND status=\'published\'').bind(r.author_user_id).first(),
  ]);
  // счётчики просмотров (не считаем просмотры самого продавца)
  if (!canManage && r.status === 'active') {
    const day = new Date().toISOString().slice(0, 10);
    env.ctx.waitUntil(env.DB.batch([
      env.DB.prepare('UPDATE listings SET views=views+1 WHERE id=?').bind(r.id),
      env.DB.prepare('INSERT INTO listing_stats_daily(listing_id,day,views) VALUES(?,?,1) ON CONFLICT(listing_id,day) DO UPDATE SET views=views+1').bind(r.id, day),
      ...(u ? [env.DB.prepare('INSERT INTO view_history(user_id,listing_id,viewed_at) VALUES(?,?,?) ON CONFLICT(user_id,listing_id) DO UPDATE SET viewed_at=excluded.viewed_at').bind(u.id, r.id, now())] : []),
    ]));
  }
  const fav = u ? await env.DB.prepare('SELECT 1 FROM favorites WHERE user_id=? AND listing_id=?').bind(u.id, r.id).first() : null;
  // сравнение цены с похожими (реальные объявления этой модели ±1 год)
  const market = await env.DB.prepare(`SELECT COUNT(*) n, AVG(l.price) avg, MIN(l.price) min, MAX(l.price) max FROM listings l JOIN vehicles v ON v.id=l.vehicle_id
    WHERE l.status='active' AND v.model_id=? AND ABS(v.year-?)<=1 AND l.id<>?`).bind(r.model_id, r.year, r.id).first();
  return {
    ...listingCard(r, url.origin),
    vin: canManage || r.status === 'active' ? maskVin(r.vin, canManage) : null,
    trim: r.trim, engine_volume: r.engine_volume, doors: r.doors, seats: r.seats,
    fuel_consumption: r.fuel_consumption, acceleration: r.acceleration, owners_count: r.owners_count,
    condition: r.condition, description: r.description, options: JSON.parse(r.options_json || '[]'),
    service_history: JSON.parse(r.service_history_json || '[]'), region: r.region, updated_at: r.updated_at,
    views: r.views, favorites_count: r.favorites, contact_phone: r.contact_phone ? (u ? r.contact_phone : null) : null,
    photos: photos.results.map((p) => ({ ...p, url: media(url.origin, p.url) })),
    videos: videos.results.map((p) => ({ ...p, url: media(url.origin, p.url) })),
    price_history: prices.results,
    seller_reviews: { count: sellerReviews?.n || 0, avg: sellerReviews?.avg ? Math.round(sellerReviews.avg * 10) / 10 : null },
    market: market.n >= 3 ? { count: market.n, avg: Math.round(market.avg), min: market.min, max: market.max } : null,
    is_favorite: !!fav, can_manage: canManage, duplicate_of: canManage ? r.duplicate_of : null,
    purchase_price: canManage ? r.purchase_price : undefined,
    // Юридические проверки (залог, розыск, ДТП) требуют платного поставщика данных — сервер честно сообщает, что проверка не подключена.
    vin_check: { available: !!env.VIN_PROVIDER_URL, provider: env.VIN_PROVIDER_NAME || null },
  };
});
function maskVin(vin, full) { if (!vin) return null; return full ? vin : vin.slice(0, 11) + '******'; }

route('GET', '/v1/listings/:id/similar', async ({ env, url, params }) => {
  const r = await loadListing(env, params.id);
  const rows = await env.DB.prepare(`${LISTING_SELECT} WHERE l.status='active' AND l.id<>? AND (v.model_id=? OR (v.body_type=? AND l.price BETWEEN ? AND ?)) ORDER BY (v.model_id=?) DESC, ABS(l.price-?) LIMIT 10`)
    .bind(r.id, r.model_id, r.body_type, Math.round(r.price * 0.75), Math.round(r.price * 1.25), r.model_id, r.price).all();
  const more = await env.DB.prepare(`${LISTING_SELECT} WHERE l.status='active' AND l.id<>? AND ${r.store_id ? 'l.store_id=?' : 'l.author_user_id=? AND l.store_id IS NULL'} ORDER BY l.published_at DESC LIMIT 10`)
    .bind(r.id, r.store_id || r.author_user_id).all();
  return { similar: rows.results.map((x) => listingCard(x, url.origin)), seller_more: more.results.map((x) => listingCard(x, url.origin)) };
});
route('GET', '/v1/listings/:id/history', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const r = await loadListing(env, params.id);
  await listingAccess(env, r, u, 'can_view');
  const rows = await env.DB.prepare(`SELECT e.action, e.data_json, e.created_at, p.name AS actor FROM listing_events e LEFT JOIN user_profiles p ON p.user_id=e.actor_id WHERE e.listing_id=? ORDER BY e.created_at DESC LIMIT 200`).bind(r.id).all();
  return { items: rows.results.map((e) => ({ ...e, data: JSON.parse(e.data_json), data_json: undefined })) };
});
route('POST', '/v1/listings/:id/contact', async ({ env, params }) => {
  const day = new Date().toISOString().slice(0, 10);
  await env.DB.batch([
    env.DB.prepare("UPDATE listings SET contacts=contacts+1 WHERE id=? AND status='active'").bind(params.id),
    env.DB.prepare('INSERT INTO listing_stats_daily(listing_id,day,contacts) VALUES(?,?,1) ON CONFLICT(listing_id,day) DO UPDATE SET contacts=contacts+1').bind(params.id, day),
  ]);
  return { ok: true };
});

// Создание: автомобиль + объявление. mode: personal | store
route('POST', '/v1/listings', async ({ env, req, url }) => {
  const u = await requireUser(env, req);
  return createListing(env, req, url, u, await readJSON(req));
});

async function createListing(env, req, url, u, b) {
  const storeId = b.store_id || null;
  let role = 'author';
  if (storeId) role = (await requireStorePerm(env, storeId, u, 'can_create')).acc.role;
  const brandId = V.int(b.brand_id, 'Марка', { min: 1 });
  const modelId = V.int(b.model_id, 'Модель', { min: 1 });
  const model = await env.DB.prepare('SELECT id FROM vehicle_models WHERE id=? AND brand_id=?').bind(modelId, brandId).first();
  if (!model) throw bad('Модель не относится к выбранной марке');
  const year = V.int(b.year, 'Год', { min: 1900, max: new Date().getFullYear() + 1 });
  const vin = V.vin(b.vin);
  const v = {
    body_type: V.oneOf(b.body_type, 'Кузов', BODY_TYPES), engine_type: V.oneOf(b.engine_type, 'Двигатель', ENGINE_TYPES),
    transmission: V.oneOf(b.transmission, 'Коробка', TRANSMISSIONS), drive: V.oneOf(b.drive, 'Привод', DRIVES),
    engine_volume: V.num(b.engine_volume, 'Объём', { min: 0, max: 10 }), power_hp: V.int(b.power_hp, 'Мощность', { min: 1, max: 2500, required: false }),
    color: V.str(b.color, 'Цвет', { required: false, max: 30 }), doors: V.int(b.doors, 'Двери', { min: 1, max: 6, required: false }),
    seats: V.int(b.seats, 'Места', { min: 1, max: 60, required: false }), fuel_consumption: V.num(b.fuel_consumption, 'Расход', { min: 0, max: 50 }),
    acceleration: V.num(b.acceleration, 'Разгон', { min: 1, max: 60 }), trim: V.str(b.trim, 'Комплектация', { required: false, max: 80 }),
    generation_id: V.int(b.generation_id, 'Поколение', { required: false }),
  };
  const price = V.int(b.price, 'Цена', { min: 1000, max: 2_000_000_000 });
  const mileage = V.int(b.mileage, 'Пробег', { min: 0, max: 3_000_000 });
  const city = V.str(b.city, 'Город', { max: 60 });
  const description = V.str(b.description, 'Описание', { required: false, max: 5000 }) || '';
  const condition = V.oneOf(b.condition || 'used', 'Состояние', ['new', 'used', 'damaged']);
  const owners = V.int(b.owners_count, 'Владельцы', { min: 0, max: 30, required: false });
  const publish = b.publish !== false;
  if (publish) await checkLimit(env, u, storeId);

  // автомобиль: по VIN ищем существующий (один VIN = один автомобиль в базе)
  let vehicleId = null, duplicateOf = null;
  if (vin) {
    const ex = await env.DB.prepare('SELECT id FROM vehicles WHERE vin=?').bind(vin).first();
    if (ex) {
      vehicleId = ex.id;
      const active = await env.DB.prepare("SELECT id, author_user_id, store_id FROM listings WHERE vehicle_id=? AND status='active'").bind(ex.id).first();
      if (active) {
        const same = storeId ? active.store_id === storeId : active.author_user_id === u.id && !active.store_id;
        if (same) throw new HttpError(409, 'Этот автомобиль уже опубликован у вас. Отредактируйте существующее объявление.', 'duplicate');
        duplicateOf = active.id; // законная перепродажа возможна — отправляем на проверку модератору, не блокируем
      }
      await env.DB.prepare('UPDATE vehicles SET year=?, body_type=?, engine_type=?, engine_volume=?, power_hp=?, transmission=?, drive=?, color=?, doors=?, seats=?, fuel_consumption=?, acceleration=?, trim=?, generation_id=? WHERE id=?')
        .bind(year, v.body_type, v.engine_type, v.engine_volume, v.power_hp, v.transmission, v.drive, v.color, v.doors, v.seats, v.fuel_consumption, v.acceleration, v.trim, v.generation_id, ex.id).run();
    }
  } else {
    // без VIN — мягкая проверка: такое же авто у этого же продавца
    const near = await env.DB.prepare(`SELECT l.id FROM listings l JOIN vehicles vv ON vv.id=l.vehicle_id WHERE l.status='active' AND vv.model_id=? AND vv.year=? AND ABS(l.mileage-?)<=1000 AND ${storeId ? 'l.store_id=?' : 'l.author_user_id=?'} LIMIT 1`)
      .bind(modelId, year, mileage, storeId || u.id).first();
    if (near) duplicateOf = near.id;
  }
  const ts = now();
  const stmts = [];
  if (!vehicleId) {
    vehicleId = rid('v');
    stmts.push(env.DB.prepare('INSERT INTO vehicles(id,vin,brand_id,model_id,generation_id,year,body_type,engine_type,engine_volume,power_hp,transmission,drive,color,doors,seats,fuel_consumption,acceleration,trim,created_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)')
      .bind(vehicleId, vin, brandId, modelId, v.generation_id, year, v.body_type, v.engine_type, v.engine_volume, v.power_hp, v.transmission, v.drive, v.color, v.doors, v.seats, v.fuel_consumption, v.acceleration, v.trim, ts));
  }
  const id = rid('l');
  const status = !publish ? 'draft' : duplicateOf ? 'moderation' : 'active';
  stmts.push(env.DB.prepare(`INSERT INTO listings(id,vehicle_id,author_user_id,manager_user_id,store_id,seller_type,price,mileage,condition,owners_count,description,options_json,service_history_json,city,region,lat,lng,contact_phone,status,duplicate_of,created_at,updated_at,published_at,bumped_at)
    VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`).bind(
    id, vehicleId, u.id, u.id, storeId, storeId ? 'store' : 'private', price, mileage, condition, owners, description,
    JSON.stringify(Array.isArray(b.options) ? b.options.slice(0, 100).map(String) : []),
    JSON.stringify(Array.isArray(b.service_history) ? b.service_history.slice(0, 50) : []),
    city, V.str(b.region, 'Регион', { required: false, max: 60 }), V.num(b.lat, 'lat', { min: -90, max: 90 }), V.num(b.lng, 'lng', { min: -180, max: 180 }),
    V.str(b.contact_phone, 'Телефон', { required: false, max: 20 }), status, duplicateOf, ts, ts, status === 'active' ? ts : null, ts));
  if (b.purchase_price) stmts.push(env.DB.prepare('UPDATE listings SET purchase_price=? WHERE id=?').bind(V.int(b.purchase_price, 'Закупочная цена', { min: 0, max: 2_000_000_000 }), id));
  stmts.push(env.DB.prepare('INSERT INTO price_history(listing_id,price,changed_by,created_at) VALUES(?,?,?,?)').bind(id, price, u.id, ts));
  await env.DB.batch(stmts);
  // фото, уже загруженные через /v1/media
  if (Array.isArray(b.photos)) await setPhotos(env, id, b.photos);
  await listingEvent(env, id, u.id, 'created', { status, store_id: storeId, duplicate_of: duplicateOf });
  await audit(env, req, { actor: u.id, role, store: storeId, action: 'listing.create', type: 'listing', id, data: { status, duplicate_of: duplicateOf } });
  const r = await loadListing(env, id);
  return { ...listingCard(r, url.origin), duplicate_of: duplicateOf, notice: duplicateOf ? 'Похоже, этот автомобиль уже продаётся. Объявление отправлено на проверку модератору.' : null };
}

async function setPhotos(env, listingId, photos) {
  const list = photos.slice(0, 40).map((p) => (typeof p === 'string' ? { url: p } : p)).filter((p) => p && typeof p.url === 'string' && (/^(media\/|\/media\/|https:\/\/)/.test(p.url) || /^\d{4}-\d{2}\/u_[a-z0-9]+\/[a-f0-9-]+\.(jpg|png|heic|webp)$/.test(p.url)));
  const stmts = [env.DB.prepare('DELETE FROM listing_photos WHERE listing_id=?').bind(listingId)];
  list.forEach((p, i) => stmts.push(env.DB.prepare('INSERT INTO listing_photos(id,listing_id,url,position,is_main,width,height) VALUES(?,?,?,?,?,?,?)')
    .bind(rid('ph'), listingId, p.url.replace(/^\/media\//, 'media/').replace(/^media\//, ''), i, i === 0 ? 1 : 0, p.width || null, p.height || null)));
  await env.DB.batch(stmts);
}

route('PATCH', '/v1/listings/:id', async ({ env, req, url, params }) => {
  const u = await requireUser(env, req);
  const r = await loadListing(env, params.id);
  const b = await readJSON(req);
  if (['blocked'].includes(r.status)) throw forbidden('Объявление заблокировано модерацией');
  let acc;
  if (b.price !== undefined) acc = await listingAccess(env, r, u, 'can_price');
  acc = acc || await listingAccess(env, r, u, 'can_edit');
  const ts = now(); const stmts = []; const changes = {};
  if (b.price !== undefined) {
    const price = V.int(b.price, 'Цена', { min: 1000, max: 2_000_000_000 });
    if (price !== r.price) {
      stmts.push(env.DB.prepare('UPDATE listings SET price=? WHERE id=?').bind(price, r.id));
      stmts.push(env.DB.prepare('INSERT INTO price_history(listing_id,price,changed_by,created_at) VALUES(?,?,?,?)').bind(r.id, price, u.id, ts));
      changes.price = { from: r.price, to: price };
      if (price < r.price) await notifyPriceDrop(env, r, price);
    }
  }
  const fields = {
    mileage: () => V.int(b.mileage, 'Пробег', { min: 0, max: 3_000_000 }),
    description: () => V.str(b.description, 'Описание', { required: false, max: 5000 }) || '',
    city: () => V.str(b.city, 'Город', { max: 60 }),
    condition: () => V.oneOf(b.condition, 'Состояние', ['new', 'used', 'damaged']),
    owners_count: () => V.int(b.owners_count, 'Владельцы', { min: 0, max: 30, required: false }),
    contact_phone: () => V.str(b.contact_phone, 'Телефон', { required: false, max: 20 }),
    lat: () => V.num(b.lat, 'lat', { min: -90, max: 90 }), lng: () => V.num(b.lng, 'lng', { min: -180, max: 180 }),
    purchase_price: () => V.int(b.purchase_price, 'Закупочная цена', { min: 0, max: 2_000_000_000, required: false }),
  };
  for (const [k, f] of Object.entries(fields)) if (b[k] !== undefined) { const val = f(); stmts.push(env.DB.prepare(`UPDATE listings SET ${k}=? WHERE id=?`).bind(val, r.id)); changes[k] = val; }
  if (Array.isArray(b.options)) stmts.push(env.DB.prepare('UPDATE listings SET options_json=? WHERE id=?').bind(JSON.stringify(b.options.slice(0, 100).map(String)), r.id));
  stmts.push(env.DB.prepare('UPDATE listings SET updated_at=? WHERE id=?').bind(ts, r.id));
  await env.DB.batch(stmts);
  if (Array.isArray(b.photos)) await setPhotos(env, r.id, b.photos);
  await listingEvent(env, r.id, u.id, changes.price ? 'price' : 'edited', changes);
  await audit(env, req, { actor: u.id, role: acc.role, store: r.store_id, action: 'listing.edit', type: 'listing', id: r.id, data: changes });
  return listingCard(await loadListing(env, r.id), url.origin);
});

// Смена статуса: publish | unpublish | sold | archive | republish
const TRANSITIONS = {
  publish: { from: ['draft', 'unpublished', 'rejected'], to: 'active' },
  republish: { from: ['archived', 'sold', 'unpublished'], to: 'active' },
  unpublish: { from: ['active', 'moderation'], to: 'unpublished' },
  sold: { from: ['active', 'unpublished'], to: 'sold' },
  archive: { from: ['draft', 'active', 'unpublished', 'sold', 'rejected'], to: 'archived' },
};
route('POST', '/v1/listings/:id/status', async ({ env, req, url, params }) => {
  const u = await requireUser(env, req);
  const r = await loadListing(env, params.id);
  const b = await readJSON(req);
  const action = V.oneOf(b.action, 'Действие', Object.keys(TRANSITIONS));
  const acc = await listingAccess(env, r, u, 'can_edit');
  const t = TRANSITIONS[action];
  if (!t.from.includes(r.status)) throw bad(`Нельзя выполнить «${action}» для объявления в статусе «${r.status}»`);
  if (t.to === 'active') await checkLimit(env, u, r.store_id);
  const ts = now();
  await env.DB.prepare(`UPDATE listings SET status=?, updated_at=?, published_at=CASE WHEN ?='active' THEN ? ELSE published_at END, bumped_at=CASE WHEN ?='active' THEN ? ELSE bumped_at END, sold_at=CASE WHEN ?='sold' THEN ? ELSE sold_at END WHERE id=?`)
    .bind(t.to, ts, t.to, ts, t.to, ts, t.to, ts, r.id).run();
  if (t.to === 'sold') {
    if (r.store_id) await env.DB.prepare('UPDATE stores SET sold_count=sold_count+1 WHERE id=?').bind(r.store_id).run();
    // закрываем открытые предложения цены
    await env.DB.prepare("UPDATE price_offers SET status='expired' WHERE listing_id=? AND status='pending'").bind(r.id).run();
  }
  await listingEvent(env, r.id, u.id, action, { from: r.status, to: t.to });
  await audit(env, req, { actor: u.id, role: acc.role, store: r.store_id, action: 'listing.' + action, type: 'listing', id: r.id });
  return listingCard(await loadListing(env, r.id), url.origin);
});
route('DELETE', '/v1/listings/:id', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const r = await loadListing(env, params.id);
  const acc = r.store_id ? (await requireStorePerm(env, r.store_id, u, 'can_manage_store')).acc : await listingAccess(env, r, u, 'can_edit');
  // мягкое удаление: история и аудит сохраняются
  await env.DB.prepare("UPDATE listings SET status='archived', updated_at=? WHERE id=?").bind(now(), r.id).run();
  await listingEvent(env, r.id, u.id, 'deleted', {});
  await audit(env, req, { actor: u.id, role: acc.role, store: r.store_id, action: 'listing.delete', type: 'listing', id: r.id });
  return { ok: true };
});
route('POST', '/v1/listings/:id/bump', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const r = await loadListing(env, params.id);
  const acc = await listingAccess(env, r, u, 'can_edit');
  if (r.status !== 'active') throw bad('Поднять можно только активное объявление');
  // бесплатно — раз в 7 дней; чаще — платная услуга (см. /v1/payments)
  if ((r.bumped_at || 0) > now() - 7 * 86400 && !b_paid(r)) throw new HttpError(402, 'Бесплатное поднятие доступно раз в 7 дней. Используйте платное продвижение.', 'limit');
  await env.DB.prepare('UPDATE listings SET bumped_at=? WHERE id=?').bind(now(), r.id).run();
  await listingEvent(env, r.id, u.id, 'bumped', {});
  await audit(env, req, { actor: u.id, role: acc.role, store: r.store_id, action: 'listing.bump', type: 'listing', id: r.id });
  return { ok: true };
});
function b_paid(r) { return (r.promoted_until || 0) > now(); }

// Перенос между магазинами (нужны права управления в обоих) или в личный профиль
route('POST', '/v1/listings/:id/transfer', async ({ env, req, url, params }) => {
  const u = await requireUser(env, req);
  const r = await loadListing(env, params.id);
  const b = await readJSON(req);
  const target = b.store_id || null;
  if (r.store_id) await requireStorePerm(env, r.store_id, u, 'can_manage_store');
  else if (r.author_user_id !== u.id) throw forbidden('Это не ваше объявление');
  if (target) await requireStorePerm(env, target, u, 'can_create');
  if (target === r.store_id) throw bad('Объявление уже в этом магазине');
  await env.DB.prepare('UPDATE listings SET store_id=?, seller_type=?, updated_at=? WHERE id=?').bind(target, target ? 'store' : 'private', now(), r.id).run();
  await listingEvent(env, r.id, u.id, 'transferred', { from: r.store_id, to: target });
  await audit(env, req, { actor: u.id, store: r.store_id, action: 'listing.transfer', type: 'listing', id: r.id, data: { to: target } });
  return listingCard(await loadListing(env, r.id), url.origin);
});
// Передать управление объявлением другому сотруднику магазина
route('POST', '/v1/listings/:id/assign', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const r = await loadListing(env, params.id);
  if (!r.store_id) throw bad('Передача доступна только для объявлений магазина');
  const { acc } = await requireStorePerm(env, r.store_id, u, 'can_edit');
  const b = await readJSON(req);
  const target = await storeAccess(env, r.store_id, { id: V.str(b.user_id, 'Сотрудник') });
  if (!target) throw bad('Этот человек не работает в магазине');
  await env.DB.prepare('UPDATE listings SET manager_user_id=?, updated_at=? WHERE id=?').bind(b.user_id, now(), r.id).run();
  await listingEvent(env, r.id, u.id, 'reassigned', { to: b.user_id });
  await audit(env, req, { actor: u.id, role: acc.role, store: r.store_id, action: 'listing.assign', type: 'listing', id: r.id, data: { to: b.user_id } });
  return { ok: true };
});
route('GET', '/v1/listings/:id/stats', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const r = await loadListing(env, params.id);
  if (r.store_id) await requireStorePerm(env, r.store_id, u, 'can_stats'); else await listingAccess(env, r, u);
  const rows = await env.DB.prepare('SELECT day, views, contacts, favorites FROM listing_stats_daily WHERE listing_id=? ORDER BY day DESC LIMIT 60').bind(r.id).all();
  return { totals: { views: r.views, contacts: r.contacts, favorites: r.favorites }, days: rows.results.reverse() };
});

// ───────────── Медиа (R2) ─────────────
route('POST', '/v1/media', async ({ env, req }) => {
  const u = await requireUser(env, req);
  if (!env.MEDIA) throw new HttpError(503, 'Хранилище фото не подключено (R2 bucket MEDIA)', 'not_configured');
  const type = req.headers.get('Content-Type') || '';
  const ext = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/heic': 'heic', 'image/webp': 'webp', 'video/mp4': 'mp4', 'video/quicktime': 'mov', 'audio/m4a': 'm4a', 'audio/mp4': 'm4a' }[type];
  if (!ext) throw bad('Поддерживаются JPEG, PNG, HEIC, WebP, MP4, MOV, M4A');
  const len = +req.headers.get('Content-Length') || 0;
  const max = type.startsWith('video') ? 200e6 : 15e6;
  if (len > max) throw bad('Файл слишком большой');
  const key = `${new Date().toISOString().slice(0, 7)}/${u.id}/${crypto.randomUUID()}.${ext}`;
  await env.MEDIA.put(key, req.body, { httpMetadata: { contentType: type } });
  return { key, url: '/media/' + key };
});
async function serveMedia(env, url) {
  if (!env.MEDIA) return new Response('not configured', { status: 404 });
  const key = decodeURIComponent(url.pathname.slice(7));
  const obj = await env.MEDIA.get(key);
  if (!obj) return new Response('not found', { status: 404 });
  return new Response(obj.body, { headers: { 'Content-Type': obj.httpMetadata?.contentType || 'application/octet-stream', 'Cache-Control': 'public, max-age=31536000, immutable', ...CORS } });
}

// ───────────── Избранное, поиски, история ─────────────
route('GET', '/v1/favorites', async ({ env, req, url }) => {
  const u = await requireUser(env, req);
  const rows = await env.DB.prepare(`${LISTING_SELECT} JOIN favorites f ON f.listing_id=l.id AND f.user_id=? ORDER BY f.created_at DESC LIMIT 200`).bind(u.id).all();
  const stores = await env.DB.prepare('SELECT s.id, s.name, s.slug, s.logo_url, s.city, s.rating, s.verification FROM store_follows f JOIN stores s ON s.id=f.store_id WHERE f.user_id=? ORDER BY f.created_at DESC').bind(u.id).all();
  const searches = await env.DB.prepare('SELECT id, title, filter_json, notify, created_at FROM saved_searches WHERE user_id=? ORDER BY created_at DESC').bind(u.id).all();
  return {
    listings: rows.results.map((r) => ({ ...listingCard(r, url.origin), price_at_add: r.price_at_add })),
    stores: stores.results.map((s) => ({ ...s, logo: media(url.origin, s.logo_url), verified: s.verification === 'verified' })),
    searches: searches.results.map((s) => ({ id: s.id, title: s.title, filter: JSON.parse(s.filter_json), notify: !!s.notify, created_at: s.created_at })),
  };
});
route('PUT', '/v1/favorites/:id', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const l = await env.DB.prepare('SELECT price FROM listings WHERE id=?').bind(params.id).first();
  if (!l) throw notFound();
  const res = await env.DB.prepare('INSERT OR IGNORE INTO favorites(user_id,listing_id,price_at_add,created_at) VALUES(?,?,?,?)').bind(u.id, params.id, l.price, now()).run();
  if (res.meta.changes) await env.DB.prepare('UPDATE listings SET favorites=favorites+1 WHERE id=?').bind(params.id).run();
  return { ok: true, is_favorite: true };
});
route('DELETE', '/v1/favorites/:id', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const res = await env.DB.prepare('DELETE FROM favorites WHERE user_id=? AND listing_id=?').bind(u.id, params.id).run();
  if (res.meta.changes) await env.DB.prepare('UPDATE listings SET favorites=MAX(favorites-1,0) WHERE id=?').bind(params.id).run();
  return { ok: true, is_favorite: false };
});
route('GET', '/v1/history', async ({ env, req, url }) => {
  const u = await requireUser(env, req);
  const rows = await env.DB.prepare(`${LISTING_SELECT} JOIN view_history h ON h.listing_id=l.id AND h.user_id=? ORDER BY h.viewed_at DESC LIMIT 100`).bind(u.id).all();
  return { items: rows.results.map((r) => listingCard(r, url.origin)) };
});
route('DELETE', '/v1/history', async ({ env, req }) => {
  const u = await requireUser(env, req);
  await env.DB.prepare('DELETE FROM view_history WHERE user_id=?').bind(u.id).run();
  return { ok: true };
});
route('POST', '/v1/saved-searches', async ({ env, req }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  const c = await env.DB.prepare('SELECT COUNT(*) n FROM saved_searches WHERE user_id=?').bind(u.id).first();
  if (c.n >= 30) throw bad('Можно сохранить до 30 поисков');
  const id = rid('ss');
  await env.DB.prepare('INSERT INTO saved_searches(id,user_id,title,filter_json,notify,last_checked_at,created_at) VALUES(?,?,?,?,?,?,?)')
    .bind(id, u.id, V.str(b.title, 'Название', { max: 80 }), JSON.stringify(b.filter || {}), b.notify === false ? 0 : 1, now(), now()).run();
  return { id };
});
route('PATCH', '/v1/saved-searches/:id', async ({ env, req, params }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  await env.DB.prepare('UPDATE saved_searches SET notify=COALESCE(?,notify), title=COALESCE(?,title) WHERE id=? AND user_id=?')
    .bind(b.notify === undefined ? null : (b.notify ? 1 : 0), V.str(b.title, 'Название', { required: false, max: 80 }), params.id, u.id).run();
  return { ok: true };
});
route('DELETE', '/v1/saved-searches/:id', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  await env.DB.prepare('DELETE FROM saved_searches WHERE id=? AND user_id=?').bind(params.id, u.id).run();
  return { ok: true };
});

// ───────────── Магазины ─────────────
function slugify(s) {
  const map = { а: 'a', б: 'b', в: 'v', г: 'g', д: 'd', е: 'e', ё: 'e', ж: 'zh', з: 'z', и: 'i', й: 'y', к: 'k', л: 'l', м: 'm', н: 'n', о: 'o', п: 'p', р: 'r', с: 's', т: 't', у: 'u', ф: 'f', х: 'h', ц: 'c', ч: 'ch', ш: 'sh', щ: 'sch', ы: 'y', э: 'e', ю: 'yu', я: 'ya' };
  return s.toLowerCase().split('').map((c) => map[c] ?? c).join('').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 40) || 'store';
}
function storeDTO(s, base, extra = {}) {
  return {
    id: s.id, slug: s.slug, name: s.name, kind: s.kind, logo: media(base, s.logo_url), cover: media(base, s.cover_url),
    description: s.description, city: s.city, address: s.address, lat: s.lat, lng: s.lng, phone: s.phone, email: s.email,
    website: s.website, socials: JSON.parse(s.socials_json || '{}'), schedule: JSON.parse(s.schedule_json || '{}'), extra_info: s.extra_info,
    verification: s.verification, verified: s.verification === 'verified', moderation: s.moderation, plan: s.plan,
    rating: s.rating, reviews_count: s.reviews_count, sold_count: s.sold_count, followers_count: s.followers_count,
    created_at: s.created_at, share_url: `${base}/s/${s.slug}`, ...extra,
  };
}
function storeFields(b, partial) {
  const o = {
    name: V.str(b.name, 'Название', { min: 2, max: 60, required: !partial }),
    kind: V.oneOf(b.kind, 'Тип продавца', STORE_KINDS, { required: !partial }),
    description: V.str(b.description, 'Описание', { required: false, max: 3000 }),
    city: V.str(b.city, 'Город', { max: 60, required: !partial }),
    address: V.str(b.address, 'Адрес', { required: false, max: 200 }),
    lat: V.num(b.lat, 'lat', { min: -90, max: 90 }), lng: V.num(b.lng, 'lng', { min: -180, max: 180 }),
    phone: V.str(b.phone, 'Телефон', { required: !partial, max: 20, min: 5 }),
    email: V.str(b.email, 'Email', { required: false, max: 100 }),
    website: V.str(b.website, 'Сайт', { required: false, max: 200 }),
    logo_url: V.str(b.logo, 'Логотип', { required: false, max: 300 }),
    cover_url: V.str(b.cover, 'Обложка', { required: false, max: 300 }),
    extra_info: V.str(b.extra_info, 'Дополнительно', { required: false, max: 2000 }),
    socials_json: b.socials && typeof b.socials === 'object' ? JSON.stringify(b.socials) : null,
    schedule_json: b.schedule && typeof b.schedule === 'object' ? JSON.stringify(b.schedule) : null,
  };
  if (o.logo_url) o.logo_url = o.logo_url.replace(/^\/media\//, '');
  if (o.cover_url) o.cover_url = o.cover_url.replace(/^\/media\//, '');
  return o;
}
route('POST', '/v1/stores', async ({ env, req, url }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  const owned = await env.DB.prepare('SELECT COUNT(*) n FROM stores WHERE owner_user_id=?').bind(u.id).first();
  if (owned.n >= 10) throw bad('Можно создать до 10 магазинов на один аккаунт');
  const f = storeFields(b, false);
  let slug = slugify(b.slug || f.name);
  if (await env.DB.prepare('SELECT 1 FROM stores WHERE slug=?').bind(slug).first()) slug = slug + '-' + Math.random().toString(36).slice(2, 6);
  const id = rid('s'); const ts = now();
  await env.DB.batch([
    env.DB.prepare(`INSERT INTO stores(id,slug,owner_user_id,name,kind,logo_url,cover_url,description,city,address,lat,lng,phone,email,website,socials_json,schedule_json,extra_info,created_at,updated_at)
      VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`).bind(id, slug, u.id, f.name, f.kind, f.logo_url, f.cover_url, f.description, f.city, f.address, f.lat, f.lng, f.phone, f.email, f.website, f.socials_json || '{}', f.schedule_json || '{}', f.extra_info, ts, ts),
    env.DB.prepare("INSERT INTO store_members(store_id,user_id,role,status,created_at) VALUES(?,?,'owner','active',?)").bind(id, u.id, ts),
    env.DB.prepare("UPDATE user_profiles SET mode='seller' WHERE user_id=?").bind(u.id),
  ]);
  await audit(env, req, { actor: u.id, role: 'owner', store: id, action: 'store.create', type: 'store', id, data: { name: f.name, kind: f.kind } });
  return storeDTO(await env.DB.prepare('SELECT * FROM stores WHERE id=?').bind(id).first(), url.origin, { my_role: 'owner' });
});
async function findStore(env, idOrSlug) {
  const s = await env.DB.prepare('SELECT * FROM stores WHERE id=? OR slug=?').bind(idOrSlug, idOrSlug).first();
  if (!s) throw notFound('Магазин не найден');
  return s;
}
route('GET', '/v1/stores/:id', async ({ env, req, url, params }) => {
  const u = await currentUser(env, req);
  const s = await findStore(env, params.id);
  const acc = await storeAccess(env, s.id, u);
  if (s.moderation === 'blocked' && !acc && !isStaff(u)) throw notFound('Магазин недоступен');
  const c = await env.DB.prepare("SELECT SUM(status='active') active, SUM(status='sold') sold FROM listings WHERE store_id=?").bind(s.id).first();
  const follow = u ? await env.DB.prepare('SELECT 1 FROM store_follows WHERE store_id=? AND user_id=?').bind(s.id, u.id).first() : null;
  return storeDTO(s, url.origin, { active_count: c.active || 0, sold_listings: c.sold || 0, is_following: !!follow, my_role: acc?.role || null });
});
route('PATCH', '/v1/stores/:id', async ({ env, req, url, params }) => {
  const u = await requireUser(env, req);
  const { store, acc } = await requireStorePerm(env, params.id, u, 'can_manage_store');
  const b = await readJSON(req); const f = storeFields(b, true);
  const sets = Object.entries(f).filter(([, v]) => v !== null);
  if (sets.length) await env.DB.prepare(`UPDATE stores SET ${sets.map(([k]) => k + '=?').join(',')}, updated_at=? WHERE id=?`).bind(...sets.map(([, v]) => v), now(), store.id).run();
  await audit(env, req, { actor: u.id, role: acc.role, store: store.id, action: 'store.edit', type: 'store', id: store.id, data: Object.fromEntries(sets) });
  return storeDTO(await env.DB.prepare('SELECT * FROM stores WHERE id=?').bind(store.id).first(), url.origin, { my_role: acc.role });
});
route('GET', '/v1/stores/:id/listings', async ({ env, req, url, params }) => {
  const s = await findStore(env, params.id);
  const tab = url.searchParams.get('tab') || 'active';
  if (tab === 'sold' || tab === 'all' || tab === 'new') {
    const where = tab === 'sold' ? "l.status='sold'" : tab === 'new' ? `l.status='active' AND l.published_at>${now() - 7 * 86400}` : "l.status IN ('active','sold')";
    const order = SORTS[url.searchParams.get('sort')] || 'l.published_at DESC';
    const rows = await env.DB.prepare(`${LISTING_SELECT} WHERE l.store_id=? AND ${where} ORDER BY ${order} LIMIT 100`).bind(s.id).all();
    return { items: rows.results.map((r) => listingCard(r, url.origin)), next_cursor: null };
  }
  url.searchParams.set('store_id', s.id);
  return searchListings(env, url);
});
// Закрытый каталог для кабинета (все статусы)
route('GET', '/v1/stores/:id/manage/listings', async ({ env, req, url, params }) => {
  const u = await requireUser(env, req);
  const { acc } = await requireStorePerm(env, params.id, u, 'can_view');
  const status = url.searchParams.get('status');
  const mine = url.searchParams.get('mine') === '1' || acc.role === 'seller' && url.searchParams.get('mine') !== '0';
  const rows = await env.DB.prepare(`${LISTING_SELECT} WHERE l.store_id=? ${status ? 'AND l.status=?' : ''} ${mine ? 'AND l.manager_user_id=?' : ''} ORDER BY l.updated_at DESC LIMIT 300`)
    .bind(...[params.id, status, mine ? u.id : null].filter((x) => x !== null && x !== undefined)).all();
  return { items: rows.results.map((r) => ({ ...listingCard(r, url.origin), views: r.views, contacts: r.contacts, favorites: r.favorites, author_name: r.seller_name, manager_user_id: r.manager_user_id })) };
});
route('POST', '/v1/stores/:id/follow', async ({ env, req, params }) => {
  const u = await requireUser(env, req); const s = await findStore(env, params.id);
  const r = await env.DB.prepare('INSERT OR IGNORE INTO store_follows(store_id,user_id,created_at) VALUES(?,?,?)').bind(s.id, u.id, now()).run();
  if (r.meta.changes) await env.DB.prepare('UPDATE stores SET followers_count=followers_count+1 WHERE id=?').bind(s.id).run();
  return { is_following: true };
});
route('DELETE', '/v1/stores/:id/follow', async ({ env, req, params }) => {
  const u = await requireUser(env, req); const s = await findStore(env, params.id);
  const r = await env.DB.prepare('DELETE FROM store_follows WHERE store_id=? AND user_id=?').bind(s.id, u.id).run();
  if (r.meta.changes) await env.DB.prepare('UPDATE stores SET followers_count=MAX(followers_count-1,0) WHERE id=?').bind(s.id).run();
  return { is_following: false };
});

// Кабинет: обзор и аналитика
route('GET', '/v1/stores/:id/dashboard', async ({ env, req, url, params }) => {
  const u = await requireUser(env, req);
  const { store, acc } = await requireStorePerm(env, params.id, u, 'can_view');
  const days = { day: 1, week: 7, month: 30 }[url.searchParams.get('period') || 'week'] || 7;
  const since = new Date(Date.now() - days * 86400e3).toISOString().slice(0, 10);
  const counts = await env.DB.prepare("SELECT SUM(status='active') active, SUM(status='sold') sold, SUM(status='draft') drafts, SUM(status='moderation') moderation, SUM(favorites) favorites FROM listings WHERE store_id=?").bind(store.id).first();
  const stats = acc.can_stats ? await env.DB.prepare(`SELECT d.day, SUM(d.views) views, SUM(d.contacts) contacts, SUM(d.favorites) favorites FROM listing_stats_daily d JOIN listings l ON l.id=d.listing_id WHERE l.store_id=? AND d.day>=? GROUP BY d.day ORDER BY d.day`).bind(store.id, since).all() : { results: [] };
  const top = acc.can_stats ? await env.DB.prepare(`${LISTING_SELECT} WHERE l.store_id=? AND l.status='active' ORDER BY l.views DESC LIMIT 5`).bind(store.id).all() : { results: [] };
  const offers = await env.DB.prepare("SELECT COUNT(*) n FROM price_offers o JOIN listings l ON l.id=o.listing_id WHERE l.store_id=? AND o.status='pending'").bind(store.id).first();
  const unread = acc.can_chat ? await env.DB.prepare('SELECT COUNT(*) n FROM messages m JOIN chats c ON c.id=m.chat_id WHERE c.store_id=? AND m.read_at IS NULL AND m.sender_id=c.buyer_id').bind(store.id).first() : { n: 0 };
  const sum = stats.results.reduce((a, d) => ({ views: a.views + d.views, contacts: a.contacts + d.contacts }), { views: 0, contacts: 0 });
  return {
    store: storeDTO(store, url.origin, { my_role: acc.role }),
    permissions: Object.fromEntries(Object.entries(acc).filter(([k]) => k.startsWith('can_')).map(([k, v]) => [k, !!v])),
    counts: { active: counts.active || 0, sold: counts.sold || 0, drafts: counts.drafts || 0, moderation: counts.moderation || 0, favorites: counts.favorites || 0, pending_offers: offers.n, unread_messages: unread.n },
    period: { days, views: sum.views, contacts: sum.contacts, conversion: sum.views ? Math.round((sum.contacts / sum.views) * 1000) / 10 : 0 },
    chart: stats.results,
    top: top.results.map((r) => ({ ...listingCard(r, url.origin), views: r.views, contacts: r.contacts })),
  };
});
route('GET', '/v1/stores/:id/offers', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  await requireStorePerm(env, params.id, u, 'can_chat');
  const rows = await env.DB.prepare(`SELECT o.*, b.name AS brand, m.name AS model, v.year, l.price AS listing_price, p.name AS buyer_name FROM price_offers o
    JOIN listings l ON l.id=o.listing_id JOIN vehicles v ON v.id=l.vehicle_id JOIN vehicle_brands b ON b.id=v.brand_id JOIN vehicle_models m ON m.id=v.model_id
    LEFT JOIN user_profiles p ON p.user_id=o.buyer_id WHERE l.store_id=? ORDER BY o.status='pending' DESC, o.created_at DESC LIMIT 200`).bind(params.id).all();
  return { items: rows.results };
});
route('GET', '/v1/stores/:id/audit', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  await requireStorePerm(env, params.id, u, 'can_manage_members');
  const rows = await env.DB.prepare('SELECT a.*, p.name AS actor_name FROM audit_logs a LEFT JOIN user_profiles p ON p.user_id=a.actor_id WHERE a.store_id=? ORDER BY a.created_at DESC LIMIT 200').bind(params.id).all();
  return { items: rows.results.map((a) => ({ ...a, data: JSON.parse(a.data_json || '{}'), data_json: undefined, ip: undefined })) };
});

// Сотрудники
route('GET', '/v1/stores/:id/members', async ({ env, req, url, params }) => {
  const u = await requireUser(env, req);
  const { acc } = await requireStorePerm(env, params.id, u, 'can_view');
  const rows = await env.DB.prepare(`SELECT m.user_id, m.role, m.status, m.created_at, p.name, p.avatar_url,
      (SELECT COUNT(*) FROM listings l WHERE l.store_id=m.store_id AND l.manager_user_id=m.user_id AND l.status='active') AS active_listings
    FROM store_members m LEFT JOIN user_profiles p ON p.user_id=m.user_id WHERE m.store_id=? AND m.status='active' ORDER BY CASE m.role WHEN 'owner' THEN 0 WHEN 'admin' THEN 1 WHEN 'manager' THEN 2 ELSE 3 END`).bind(params.id).all();
  const roles = await env.DB.prepare('SELECT * FROM store_roles').all();
  return { my_role: acc.role, can_manage: !!acc.can_manage_members, items: rows.results.map((m) => ({ ...m, avatar: media(url.origin, m.avatar_url) })), roles: roles.results };
});
route('POST', '/v1/stores/:id/invites', async ({ env, req, url, params }) => {
  const u = await requireUser(env, req);
  const { acc } = await requireStorePerm(env, params.id, u, 'can_manage_members');
  const b = await readJSON(req);
  const role = V.oneOf(b.role, 'Роль', ['admin', 'manager', 'seller']);
  if (role === 'admin' && acc.role !== 'owner') throw forbidden('Назначать администраторов может только владелец');
  const code = randomToken().slice(0, 16);
  await env.DB.prepare('INSERT INTO store_invites(code,store_id,role,created_by,expires_at) VALUES(?,?,?,?,?)').bind(code, params.id, role, u.id, now() + 7 * 86400).run();
  await audit(env, req, { actor: u.id, role: acc.role, store: params.id, action: 'member.invite', type: 'invite', id: code, data: { role } });
  return { code, role, link: `${url.origin}/invite/${code}`, app_link: `automarket://invite/${code}`, expires_in: 7 * 86400 };
});
route('POST', '/v1/invites/:code/accept', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const inv = await env.DB.prepare('SELECT * FROM store_invites WHERE code=? AND used_by IS NULL AND expires_at>?').bind(params.code, now()).first();
  if (!inv) throw notFound('Приглашение недействительно или устарело');
  const existing = await storeAccess(env, inv.store_id, u);
  if (existing) throw bad('Вы уже работаете в этом магазине');
  await env.DB.batch([
    env.DB.prepare(`INSERT INTO store_members(store_id,user_id,role,status,invited_by,created_at) VALUES(?,?,?,'active',?,?)
      ON CONFLICT(store_id,user_id) DO UPDATE SET role=excluded.role, status='active', removed_at=NULL, invited_by=excluded.invited_by`).bind(inv.store_id, u.id, inv.role, inv.created_by, now()),
    env.DB.prepare('UPDATE store_invites SET used_by=? WHERE code=?').bind(u.id, inv.code),
  ]);
  await audit(env, req, { actor: u.id, role: inv.role, store: inv.store_id, action: 'member.join', type: 'user', id: u.id });
  return { store_id: inv.store_id, role: inv.role };
});
route('PATCH', '/v1/stores/:id/members/:uid', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const { store, acc } = await requireStorePerm(env, params.id, u, 'can_manage_members');
  const b = await readJSON(req);
  const role = V.oneOf(b.role, 'Роль', ['admin', 'manager', 'seller']);
  const target = await storeAccess(env, store.id, { id: params.uid });
  if (!target) throw notFound('Сотрудник не найден');
  if (target.role === 'owner') throw forbidden('Роль владельца изменить нельзя');
  if ((role === 'admin' || target.role === 'admin') && acc.role !== 'owner') throw forbidden('Управлять администраторами может только владелец');
  await env.DB.prepare('UPDATE store_members SET role=? WHERE store_id=? AND user_id=?').bind(role, store.id, params.uid).run();
  await audit(env, req, { actor: u.id, role: acc.role, store: store.id, action: 'member.role', type: 'user', id: params.uid, data: { from: target.role, to: role } });
  return { ok: true };
});
// Увольнение: сотрудник сразу теряет доступ, его объявления переходят владельцу
route('DELETE', '/v1/stores/:id/members/:uid', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const self = params.uid === u.id;
  const { store, acc } = self ? { store: await findStore(env, params.id), acc: await storeAccess(env, params.id, u) } : await requireStorePerm(env, params.id, u, 'can_manage_members');
  if (!acc) throw forbidden();
  const target = await storeAccess(env, store.id, { id: params.uid });
  if (!target) throw notFound('Сотрудник не найден');
  if (target.role === 'owner') throw forbidden('Владельца нельзя удалить из магазина. Передайте магазин или удалите его.');
  if (target.role === 'admin' && acc.role !== 'owner' && !self) throw forbidden('Удалить администратора может только владелец');
  const ts = now();
  const moved = await env.DB.prepare('SELECT COUNT(*) n FROM listings WHERE store_id=? AND manager_user_id=?').bind(store.id, params.uid).first();
  await env.DB.batch([
    env.DB.prepare("UPDATE store_members SET status='removed', removed_at=? WHERE store_id=? AND user_id=?").bind(ts, store.id, params.uid),
    env.DB.prepare('UPDATE listings SET manager_user_id=? WHERE store_id=? AND manager_user_id=?').bind(store.owner_user_id, store.id, params.uid),
    env.DB.prepare('UPDATE store_invites SET expires_at=? WHERE store_id=? AND created_by=? AND used_by IS NULL').bind(ts, store.id, params.uid),
  ]);
  await audit(env, req, { actor: u.id, role: acc.role, store: store.id, action: self ? 'member.leave' : 'member.remove', type: 'user', id: params.uid, data: { role: target.role, listings_reassigned: moved.n } });
  return { ok: true, listings_reassigned: moved.n };
});

// Отзывы
route('GET', '/v1/stores/:id/reviews', async ({ env, url, params }) => {
  const s = await findStore(env, params.id);
  const rows = await env.DB.prepare("SELECT r.id, r.rating, r.text, r.created_at, p.name AS author, p.avatar_url FROM reviews r LEFT JOIN user_profiles p ON p.user_id=r.author_id WHERE r.store_id=? AND r.status='published' ORDER BY r.created_at DESC LIMIT 100").bind(s.id).all();
  return { items: rows.results.map((r) => ({ ...r, avatar: media(url.origin, r.avatar_url) })) };
});
route('POST', '/v1/reviews', async ({ env, req }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  const rating = V.int(b.rating, 'Оценка', { min: 1, max: 5 });
  const storeId = b.store_id || null, sellerId = b.seller_user_id || null;
  if (!storeId && !sellerId) throw bad('Укажите магазин или продавца');
  if (storeId && await storeAccess(env, storeId, u)) throw forbidden('Нельзя оставить отзыв своему магазину');
  // отзыв можно оставить только после реального общения с продавцом
  const chat = await env.DB.prepare(`SELECT 1 FROM chats WHERE buyer_id=? AND ${storeId ? 'store_id=?' : 'seller_user_id=?'} LIMIT 1`).bind(u.id, storeId || sellerId).first();
  if (!chat) throw forbidden('Отзыв доступен после переписки с продавцом');
  await env.DB.prepare('INSERT INTO reviews(id,author_id,store_id,seller_user_id,listing_id,rating,text,created_at) VALUES(?,?,?,?,?,?,?,?)')
    .bind(rid('r'), u.id, storeId, sellerId, b.listing_id || null, rating, V.str(b.text, 'Текст', { required: false, max: 2000 }) || '', now()).run();
  if (storeId) await env.DB.prepare("UPDATE stores SET rating=(SELECT ROUND(AVG(rating),1) FROM reviews WHERE store_id=? AND status='published'), reviews_count=(SELECT COUNT(*) FROM reviews WHERE store_id=? AND status='published') WHERE id=?").bind(storeId, storeId, storeId).run();
  return { ok: true };
});

// ───────────── Мессенджер ─────────────
async function chatAccess(env, chatId, u) {
  const c = await env.DB.prepare('SELECT * FROM chats WHERE id=?').bind(chatId).first();
  if (!c) throw notFound('Чат не найден');
  if (c.buyer_id === u.id || c.seller_user_id === u.id) return c;
  if (c.store_id) { const a = await storeAccess(env, c.store_id, u); if (a?.can_chat) return c; }
  throw forbidden('Нет доступа к чату');
}
route('POST', '/v1/chats', async ({ env, req }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  const l = await env.DB.prepare("SELECT * FROM listings WHERE id=? AND status IN ('active','sold')").bind(V.str(b.listing_id, 'Объявление')).first();
  if (!l) throw notFound('Объявление не найдено');
  if (!l.store_id && l.author_user_id === u.id) throw bad('Это ваше объявление');
  if (l.store_id && await storeAccess(env, l.store_id, u)) throw bad('Это объявление вашего магазина');
  let c = await env.DB.prepare('SELECT * FROM chats WHERE listing_id=? AND buyer_id=?').bind(l.id, u.id).first();
  if (!c) {
    const id = rid('c');
    await env.DB.prepare('INSERT INTO chats(id,listing_id,buyer_id,seller_user_id,store_id,created_at) VALUES(?,?,?,?,?,?)').bind(id, l.id, u.id, l.store_id ? null : l.author_user_id, l.store_id, now()).run();
    c = { id };
  }
  return { id: c.id };
});
route('GET', '/v1/chats', async ({ env, req, url }) => {
  const u = await requireUser(env, req);
  const storeId = url.searchParams.get('store_id');
  let where, args;
  if (storeId) { await requireStorePerm(env, storeId, u, 'can_chat'); where = 'c.store_id=?'; args = [storeId]; }
  else { where = '(c.buyer_id=? OR c.seller_user_id=?)'; args = [u.id, u.id]; }
  const rows = await env.DB.prepare(`SELECT c.*, b.name AS brand, mo.name AS model, v.year, l.price, s.name AS store_name, s.logo_url AS store_logo,
      bp.name AS buyer_name, sp.name AS seller_name,
      (SELECT url FROM listing_photos ph WHERE ph.listing_id=l.id ORDER BY ph.is_main DESC, ph.position LIMIT 1) AS cover,
      (SELECT body FROM messages m WHERE m.chat_id=c.id ORDER BY m.created_at DESC LIMIT 1) AS last_text,
      (SELECT kind FROM messages m WHERE m.chat_id=c.id ORDER BY m.created_at DESC LIMIT 1) AS last_kind,
      (SELECT COUNT(*) FROM messages m WHERE m.chat_id=c.id AND m.read_at IS NULL AND m.sender_id<>?) AS unread
    FROM chats c LEFT JOIN listings l ON l.id=c.listing_id LEFT JOIN vehicles v ON v.id=l.vehicle_id LEFT JOIN vehicle_brands b ON b.id=v.brand_id LEFT JOIN vehicle_models mo ON mo.id=v.model_id
    LEFT JOIN stores s ON s.id=c.store_id LEFT JOIN user_profiles bp ON bp.user_id=c.buyer_id LEFT JOIN user_profiles sp ON sp.user_id=c.seller_user_id
    WHERE ${where} AND c.last_message_at IS NOT NULL ORDER BY c.last_message_at DESC LIMIT 200`).bind(u.id, ...args).all();
  return {
    items: rows.results.map((c) => {
      const iAmBuyer = c.buyer_id === u.id;
      return {
        id: c.id, listing_id: c.listing_id, title: c.brand ? `${c.brand} ${c.model}, ${c.year}` : 'Объявление удалено', price: c.price,
        cover: media(url.origin, c.cover), peer_name: iAmBuyer ? (c.store_name || c.seller_name) : c.buyer_name,
        peer_avatar: iAmBuyer && c.store_logo ? media(url.origin, c.store_logo) : null, is_store: !!c.store_id && iAmBuyer,
        last_text: c.last_kind === 'text' ? c.last_text : ({ image: '📷 Фото', voice: '🎤 Голосовое', listing: '🚗 Автомобиль', offer: '💰 Предложение цены', viewing: '📅 Приглашение на осмотр', video: '🎬 Видеообзор', system: c.last_text }[c.last_kind] || ''),
        last_message_at: c.last_message_at, unread: c.unread, role: iAmBuyer ? 'buyer' : 'seller',
      };
    }),
  };
});
route('GET', '/v1/chats/:id/messages', async ({ env, req, url, params }) => {
  const u = await requireUser(env, req);
  const c = await chatAccess(env, params.id, u);
  const after = +url.searchParams.get('after') || 0;
  const rows = await env.DB.prepare(`SELECT m.*, o.amount AS offer_amount, o.status AS offer_status FROM messages m LEFT JOIN price_offers o ON m.kind='offer' AND o.id=m.ref_id WHERE m.chat_id=? AND m.created_at>=? ORDER BY m.created_at, m.id LIMIT 300`).bind(c.id, after).all();
  // отмечаем доставку/прочтение входящих
  await env.DB.prepare('UPDATE messages SET delivered_at=COALESCE(delivered_at,?), read_at=COALESCE(read_at,?) WHERE chat_id=? AND sender_id<>? AND read_at IS NULL').bind(now(), now(), c.id, u.id).run();
  const blocked = await env.DB.prepare('SELECT 1 FROM chat_blocks WHERE user_id=? AND blocked_id IN (?,?)').bind(u.id, c.buyer_id, c.seller_user_id || '').first();
  const listing = c.listing_id ? await env.DB.prepare(`${LISTING_SELECT} WHERE l.id=?`).bind(c.listing_id).first() : null;
  return {
    chat: { id: c.id, my_side: c.buyer_id === u.id ? 'buyer' : 'seller', store_id: c.store_id, blocked: !!blocked, listing: listing ? listingCard(listing, url.origin) : null },
    items: rows.results.map((m) => ({ id: m.id, mine: m.sender_id === u.id, kind: m.kind, body: m.body, media: media(url.origin, m.media_url), ref_id: m.ref_id, offer: m.kind === 'offer' ? { amount: m.offer_amount, status: m.offer_status } : null, created_at: m.created_at, delivered: !!m.delivered_at, read: !!m.read_at })),
  };
});
route('POST', '/v1/chats/:id/messages', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const c = await chatAccess(env, params.id, u);
  const b = await readJSON(req);
  const kind = V.oneOf(b.kind || 'text', 'Тип', ['text', 'image', 'voice', 'listing', 'video']);
  const peer = c.buyer_id === u.id ? c.seller_user_id : c.buyer_id;
  if (peer && await env.DB.prepare('SELECT 1 FROM chat_blocks WHERE user_id=? AND blocked_id=?').bind(peer, u.id).first()) throw forbidden('Собеседник ограничил переписку');
  const body = kind === 'text' ? V.str(b.body, 'Сообщение', { max: 4000 }) : V.str(b.body, 'Подпись', { required: false, max: 500 });
  const mediaUrl = ['image', 'voice', 'video'].includes(kind) ? V.str(b.media, 'Файл', { max: 300 }).replace(/^\/media\//, '') : null;
  const id = rid('m'); const ts = now();
  await env.DB.batch([
    env.DB.prepare('INSERT INTO messages(id,chat_id,sender_id,kind,body,media_url,ref_id,created_at) VALUES(?,?,?,?,?,?,?,?)').bind(id, c.id, u.id, kind, body, mediaUrl, kind === 'listing' ? V.str(b.ref_id, 'Объявление') : null, ts),
    env.DB.prepare('UPDATE chats SET last_message_at=? WHERE id=?').bind(ts, c.id),
  ]);
  await notifyChat(env, c, u, kind === 'text' ? body : 'Новое вложение');
  // автоответ магазина на первое сообщение покупателя
  if (c.store_id && c.buyer_id === u.id) {
    const cnt = await env.DB.prepare('SELECT COUNT(*) n FROM messages WHERE chat_id=?').bind(c.id).first();
    const set = cnt.n === 1 ? await env.DB.prepare('SELECT auto_reply FROM store_chat_settings WHERE store_id=?').bind(c.store_id).first() : null;
    const owner = set?.auto_reply ? await env.DB.prepare('SELECT owner_user_id FROM stores WHERE id=?').bind(c.store_id).first() : null;
    if (owner) await env.DB.prepare("INSERT INTO messages(id,chat_id,sender_id,kind,body,created_at) VALUES(?,?,?,'text',?,?)").bind(rid('m'), c.id, owner.owner_user_id, set.auto_reply, ts + 1).run();
  }
  return { id, created_at: ts };
});
// Запись на осмотр: сообщение-приглашение с датой и местом
route('POST', '/v1/chats/:id/viewing', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const c = await chatAccess(env, params.id, u);
  const b = await readJSON(req);
  const at = V.int(b.at, 'Время осмотра', { min: now() - 3600, max: now() + 90 * 86400 });
  const data = { at, address: V.str(b.address, 'Место', { max: 200 }), lat: V.num(b.lat, 'lat', { min: -90, max: 90 }), lng: V.num(b.lng, 'lng', { min: -180, max: 180 }) };
  const id = rid('m'); const ts = now();
  await env.DB.batch([
    env.DB.prepare("INSERT INTO messages(id,chat_id,sender_id,kind,body,created_at) VALUES(?,?,?,'viewing',?,?)").bind(id, c.id, u.id, JSON.stringify(data), ts),
    env.DB.prepare('UPDATE chats SET last_message_at=? WHERE id=?').bind(ts, c.id),
  ]);
  const when = new Date(at * 1000).toLocaleString('ru-RU', { timeZone: 'Asia/Yekaterinburg', day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' });
  await notifyChat(env, c, u, `Осмотр автомобиля: ${when}, ${data.address}`, 'viewing');
  return { id, created_at: ts };
});
route('POST', '/v1/chats/:id/block', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const c = await chatAccess(env, params.id, u);
  const peer = c.buyer_id === u.id ? c.seller_user_id : c.buyer_id;
  if (!peer) throw bad('Магазин можно только пожаловаться, а не заблокировать');
  await env.DB.prepare('INSERT OR IGNORE INTO chat_blocks(user_id,blocked_id,created_at) VALUES(?,?,?)').bind(u.id, peer, now()).run();
  return { ok: true };
});

async function notifyChat(env, c, sender, text, kind = 'message') {
  const recipients = [];
  if (c.buyer_id !== sender.id) recipients.push(c.buyer_id);
  if (c.seller_user_id && c.seller_user_id !== sender.id) recipients.push(c.seller_user_id);
  if (c.store_id && c.buyer_id === sender.id) {
    const staff = await env.DB.prepare("SELECT m.user_id FROM store_members m JOIN store_roles r ON r.role=m.role WHERE m.store_id=? AND m.status='active' AND r.can_chat=1").bind(c.store_id).all();
    recipients.push(...staff.results.map((s) => s.user_id));
  }
  for (const r of recipients) await notify(env, r, kind, sender.name || 'Новое сообщение', text.slice(0, 140), 'chat', c.id);
}

// Предложение цены
route('POST', '/v1/listings/:id/offers', async ({ env, req, params }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  const l = await env.DB.prepare("SELECT * FROM listings WHERE id=? AND status='active'").bind(params.id).first();
  if (!l) throw notFound('Объявление не найдено');
  if (l.author_user_id === u.id && !l.store_id) throw bad('Это ваше объявление');
  const amount = V.int(b.amount, 'Сумма', { min: 1000, max: l.price });
  if (amount < l.price * 0.5) throw bad('Предложение меньше 50% цены выглядит несерьёзно — продавец его не увидит');
  let chat = await env.DB.prepare('SELECT * FROM chats WHERE listing_id=? AND buyer_id=?').bind(l.id, u.id).first();
  if (!chat) {
    chat = { id: rid('c'), buyer_id: u.id, seller_user_id: l.store_id ? null : l.author_user_id, store_id: l.store_id };
    await env.DB.prepare('INSERT INTO chats(id,listing_id,buyer_id,seller_user_id,store_id,created_at) VALUES(?,?,?,?,?,?)').bind(chat.id, l.id, u.id, chat.seller_user_id, chat.store_id, now()).run();
  }
  const oid = rid('o'); const ts = now();
  await env.DB.batch([
    env.DB.prepare("UPDATE price_offers SET status='withdrawn' WHERE listing_id=? AND buyer_id=? AND status='pending'").bind(l.id, u.id),
    env.DB.prepare('INSERT INTO price_offers(id,listing_id,chat_id,buyer_id,amount,created_at) VALUES(?,?,?,?,?,?)').bind(oid, l.id, chat.id, u.id, amount, ts),
    env.DB.prepare("INSERT INTO messages(id,chat_id,sender_id,kind,body,ref_id,created_at) VALUES(?,?,?,'offer',?,?,?)").bind(rid('m'), chat.id, u.id, V.str(b.comment, 'Комментарий', { required: false, max: 300 }), oid, ts),
    env.DB.prepare('UPDATE chats SET last_message_at=? WHERE id=?').bind(ts, chat.id),
  ]);
  await notifyChat(env, chat, u, `Предложение цены: ${amount.toLocaleString('ru-RU')} ₽`);
  return { id: oid, chat_id: chat.id };
});
route('POST', '/v1/offers/:id/answer', async ({ env, req, params }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  const o = await env.DB.prepare("SELECT o.*, l.store_id, l.author_user_id FROM price_offers o JOIN listings l ON l.id=o.listing_id WHERE o.id=? AND o.status='pending'").bind(params.id).first();
  if (!o) throw notFound('Предложение не найдено или уже рассмотрено');
  if (o.store_id) await requireStorePerm(env, o.store_id, u, 'can_price');
  else if (o.author_user_id !== u.id) throw forbidden();
  const status = V.oneOf(b.answer, 'Ответ', ['accepted', 'declined']);
  const ts = now();
  await env.DB.batch([
    env.DB.prepare('UPDATE price_offers SET status=?, answered_by=?, answered_at=? WHERE id=?').bind(status, u.id, ts, o.id),
    env.DB.prepare("INSERT INTO messages(id,chat_id,sender_id,kind,body,ref_id,created_at) VALUES(?,?,?,'system',?,?,?)").bind(rid('m'), o.chat_id, u.id, status === 'accepted' ? 'Продавец принял предложение цены' : 'Продавец отклонил предложение цены', o.id, ts),
    env.DB.prepare('UPDATE chats SET last_message_at=? WHERE id=?').bind(ts, o.chat_id),
  ]);
  await notify(env, o.buyer_id, 'offer', status === 'accepted' ? 'Предложение принято' : 'Предложение отклонено', `${o.amount.toLocaleString('ru-RU')} ₽`, 'chat', o.chat_id);
  await audit(env, req, { actor: u.id, store: o.store_id, action: 'offer.' + status, type: 'offer', id: o.id, data: { amount: o.amount } });
  return { ok: true };
});

// ───────────── Доверие: жалобы и верификация ─────────────
route('POST', '/v1/reports', async ({ env, req }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  await env.DB.prepare('INSERT INTO reports(id,reporter_id,target_type,target_id,reason,comment,created_at) VALUES(?,?,?,?,?,?,?)')
    .bind(rid('rp'), u.id, V.oneOf(b.target_type, 'Тип', ['listing', 'store', 'user', 'message']), V.str(b.target_id, 'Объект', { max: 60 }),
      V.oneOf(b.reason, 'Причина', ['fraud', 'wrong_info', 'sold', 'duplicate', 'spam', 'offensive', 'other']), V.str(b.comment, 'Комментарий', { required: false, max: 1000 }), now()).run();
  return { ok: true };
});
route('POST', '/v1/verification', async ({ env, req }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  const kind = V.oneOf(b.kind, 'Тип проверки', ['identity', 'company', 'showroom']);
  if (b.store_id) await requireStorePerm(env, b.store_id, u, 'can_manage_store');
  const pending = await env.DB.prepare("SELECT 1 FROM verification_requests WHERE user_id=? AND kind=? AND status='pending' AND COALESCE(store_id,'')=?").bind(u.id, kind, b.store_id || '').first();
  if (pending) throw bad('Заявка уже на рассмотрении');
  await env.DB.batch([
    env.DB.prepare('INSERT INTO verification_requests(id,user_id,store_id,kind,documents_json,created_at) VALUES(?,?,?,?,?,?)')
      .bind(rid('vr'), u.id, b.store_id || null, kind, JSON.stringify((b.documents || []).slice(0, 10)), now()),
    ...(b.store_id ? [env.DB.prepare("UPDATE stores SET verification='pending' WHERE id=? AND verification<>'verified'").bind(b.store_id)] : []),
  ]);
  return { ok: true, status: 'pending' };
});

// ───────────── Уведомления ─────────────
const NOTIFY_KINDS = ['message', 'offer', 'price_drop', 'saved_search', 'deal', 'moderation', 'viewing', 'store'];
async function prefsOf(env, userId) {
  const r = await env.DB.prepare('SELECT prefs_json FROM notification_prefs WHERE user_id=?').bind(userId).first();
  const p = r ? JSON.parse(r.prefs_json) : {};
  return Object.fromEntries(NOTIFY_KINDS.map((k) => [k, p[k] !== false]));
}
async function notify(env, userId, kind, title, body, refType, refId) {
  const prefs = await prefsOf(env, userId);
  if (prefs[kind] === false) return;
  await env.DB.prepare('INSERT INTO notifications(id,user_id,kind,title,body,ref_type,ref_id,created_at) VALUES(?,?,?,?,?,?,?,?)').bind(rid('n'), userId, kind, title, body, refType, refId, now()).run();
  env.ctx?.waitUntil(sendPush(env, userId, title, body, { ref_type: refType, ref_id: refId, kind }).catch(() => {}));
}
async function notifyPriceDrop(env, listing, newPrice) {
  const favs = await env.DB.prepare('SELECT user_id FROM favorites WHERE listing_id=?').bind(listing.id).all();
  for (const f of favs.results) await notify(env, f.user_id, 'price_drop', `${listing.brand} ${listing.model} подешевел`, `${listing.price.toLocaleString('ru-RU')} → ${newPrice.toLocaleString('ru-RU')} ₽`, 'listing', listing.id);
}
route('GET', '/v1/me/notification-prefs', async ({ env, req }) => prefsOf(env, (await requireUser(env, req)).id));
route('PUT', '/v1/me/notification-prefs', async ({ env, req }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  const clean = Object.fromEntries(NOTIFY_KINDS.filter((k) => typeof b[k] === 'boolean').map((k) => [k, b[k]]));
  const cur = await prefsOf(env, u.id);
  const next = { ...cur, ...clean };
  await env.DB.prepare('INSERT INTO notification_prefs(user_id,prefs_json,updated_at) VALUES(?,?,?) ON CONFLICT(user_id) DO UPDATE SET prefs_json=excluded.prefs_json, updated_at=excluded.updated_at').bind(u.id, JSON.stringify(next), now()).run();
  return next;
});
route('GET', '/v1/notifications', async ({ env, req }) => {
  const u = await requireUser(env, req);
  const rows = await env.DB.prepare('SELECT * FROM notifications WHERE user_id=? ORDER BY created_at DESC LIMIT 100').bind(u.id).all();
  const unread = await env.DB.prepare('SELECT COUNT(*) n FROM notifications WHERE user_id=? AND read_at IS NULL').bind(u.id).first();
  return { items: rows.results, unread: unread.n };
});
route('POST', '/v1/notifications/read', async ({ env, req }) => {
  const u = await requireUser(env, req);
  await env.DB.prepare('UPDATE notifications SET read_at=? WHERE user_id=? AND read_at IS NULL').bind(now(), u.id).run();
  return { ok: true };
});
route('GET', '/v1/badges', async ({ env, req }) => {
  const u = await requireUser(env, req);
  const n = await env.DB.prepare('SELECT COUNT(*) n FROM notifications WHERE user_id=? AND read_at IS NULL').bind(u.id).first();
  const m = await env.DB.prepare(`SELECT COUNT(*) n FROM messages m JOIN chats c ON c.id=m.chat_id WHERE m.read_at IS NULL AND m.sender_id<>? AND (c.buyer_id=? OR c.seller_user_id=? OR c.store_id IN (SELECT store_id FROM store_members sm JOIN store_roles r ON r.role=sm.role WHERE sm.user_id=? AND sm.status='active' AND r.can_chat=1))`).bind(u.id, u.id, u.id, u.id).first();
  return { notifications: n.n, messages: m.n };
});

// Push через APNs (работает, когда на сервере заданы APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY, APNS_TOPIC)
async function sendPush(env, userId, title, body, data) {
  if (!env.APNS_PRIVATE_KEY || !env.APNS_KEY_ID || !env.APNS_TEAM_ID || !env.APNS_TOPIC) return;
  const tokens = await env.DB.prepare('SELECT token FROM push_tokens WHERE user_id=?').bind(userId).all();
  if (!tokens.results.length) return;
  const jwt = await apnsJWT(env);
  const host = env.APNS_SANDBOX === '1' ? 'api.sandbox.push.apple.com' : 'api.push.apple.com';
  for (const t of tokens.results) {
    const r = await fetch(`https://${host}/3/device/${t.token}`, {
      method: 'POST',
      headers: { authorization: `bearer ${jwt}`, 'apns-topic': env.APNS_TOPIC, 'apns-push-type': 'alert' },
      body: JSON.stringify({ aps: { alert: { title, body }, sound: 'default' }, ...data }),
    });
    if (r.status === 410) await env.DB.prepare('DELETE FROM push_tokens WHERE token=?').bind(t.token).run();
  }
}
let apnsCache = null;
async function apnsJWT(env) {
  if (apnsCache && apnsCache.exp > Date.now()) return apnsCache.jwt;
  const b64 = (o) => btoa(typeof o === 'string' ? o : String.fromCharCode(...new Uint8Array(o))).replace(/=+$/, '').replace(/\+/g, '-').replace(/\//g, '_');
  const header = b64(JSON.stringify({ alg: 'ES256', kid: env.APNS_KEY_ID }));
  const payload = b64(JSON.stringify({ iss: env.APNS_TEAM_ID, iat: now() }));
  const pem = env.APNS_PRIVATE_KEY.replace(/-----[^-]+-----/g, '').replace(/\s/g, '');
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, new TextEncoder().encode(`${header}.${payload}`));
  const jwt = `${header}.${payload}.${b64(sig)}`;
  apnsCache = { jwt, exp: Date.now() + 40 * 60e3 };
  return jwt;
}

// ───────────── Платежи (архитектура без привязки к провайдеру) ─────────────
const PRODUCTS = {
  bump: { amount: 19900, title: 'Поднятие объявления', days: 0 },
  top7: { amount: 99000, title: 'Продвижение на 7 дней', days: 7 },
  vip7: { amount: 199000, title: 'VIP на 7 дней', days: 7 },
  store_month: { amount: 490000, title: 'Тариф «Автомобильный магазин» на месяц', days: 30 },
  showroom_month: { amount: 1490000, title: 'Тариф «Автосалон» на месяц', days: 30 },
  private_month: { amount: 29900, title: 'Тариф «Частный продавец» на месяц', days: 30 },
  pro_month: { amount: 99000, title: 'Тариф «Профессиональный продавец» на месяц', days: 30 },
};
route('GET', '/v1/products', async () => ({ items: Object.entries(PRODUCTS).map(([id, p]) => ({ id, ...p })) }));
// Создаёт платёж. Подтверждение приходит от провайдера (вебхук) или из StoreKit (проверка подписи Apple) — бизнес-логика одна.
route('POST', '/v1/payments', async ({ env, req }) => {
  const u = await requireUser(env, req); const b = await readJSON(req);
  const product = V.oneOf(b.product, 'Услуга', Object.keys(PRODUCTS));
  const provider = V.oneOf(b.provider || 'manual', 'Провайдер', ['appstore', 'yookassa', 'cloudpayments', 'manual']);
  if (b.listing_id) { const l = await loadListing(env, b.listing_id); await listingAccess(env, l, u, 'can_edit'); }
  if (b.store_id) await requireStorePerm(env, b.store_id, u, 'can_manage_store');
  const id = rid('pay');
  await env.DB.prepare('INSERT INTO payments(id,user_id,store_id,amount,provider,purpose,created_at) VALUES(?,?,?,?,?,?,?)').bind(id, u.id, b.store_id || null, PRODUCTS[product].amount, provider, JSON.stringify({ product, listing_id: b.listing_id || null }), now()).run();
  const configured = provider === 'manual' ? false : provider === 'appstore' ? !!env.APPSTORE_ISSUER_ID : !!env[provider.toUpperCase() + '_SECRET'];
  return { id, amount: PRODUCTS[product].amount, status: 'pending', provider_configured: configured, message: configured ? null : 'Приём оплаты не подключён на сервере. Платёж создан и может быть подтверждён администратором.' };
});
async function applyPayment(env, paymentId, actorId) {
  const p = await env.DB.prepare("SELECT * FROM payments WHERE id=? AND status='pending'").bind(paymentId).first();
  if (!p) throw notFound('Платёж не найден или уже обработан');
  const { product, listing_id } = JSON.parse(p.purpose);
  const pr = PRODUCTS[product]; const ts = now();
  const stmts = [
    env.DB.prepare("UPDATE payments SET status='paid' WHERE id=?").bind(p.id),
    env.DB.prepare("INSERT INTO transactions(payment_id,user_id,store_id,amount,kind,note,created_at) VALUES(?,?,?,?,'charge',?,?)").bind(p.id, p.user_id, p.store_id, p.amount, product, ts),
  ];
  if (listing_id && product === 'bump') stmts.push(env.DB.prepare('UPDATE listings SET bumped_at=? WHERE id=?').bind(ts, listing_id));
  if (listing_id && product === 'top7') stmts.push(env.DB.prepare('UPDATE listings SET promoted_until=MAX(COALESCE(promoted_until,0),?)+? WHERE id=?').bind(ts, pr.days * 86400, listing_id));
  if (listing_id && product === 'vip7') stmts.push(env.DB.prepare('UPDATE listings SET vip_until=MAX(COALESCE(vip_until,0),?)+? WHERE id=?').bind(ts, pr.days * 86400, listing_id));
  if (listing_id && ['bump', 'top7', 'vip7'].includes(product)) stmts.push(env.DB.prepare('INSERT INTO promotions(id,listing_id,kind,payment_id,starts_at,ends_at) VALUES(?,?,?,?,?,?)').bind(rid('pr'), listing_id, { bump: 'bump', top7: 'top', vip7: 'vip' }[product], p.id, ts, ts + pr.days * 86400));
  if (p.store_id && ['store_month', 'showroom_month'].includes(product)) {
    stmts.push(env.DB.prepare('UPDATE stores SET plan=? WHERE id=?').bind(product === 'store_month' ? 'store' : 'showroom', p.store_id));
    stmts.push(env.DB.prepare("INSERT INTO store_subscriptions(id,store_id,plan,status,provider,started_at,ends_at) VALUES(?,?,?,'active',?,?,?)").bind(rid('sub'), p.store_id, product, p.provider, ts, ts + pr.days * 86400));
  }
  if (['private_month', 'pro_month'].includes(product)) stmts.push(env.DB.prepare('UPDATE users SET plan=? WHERE id=?').bind(product === 'pro_month' ? 'pro' : 'private', p.user_id));
  await env.DB.batch(stmts);
  await env.DB.prepare("INSERT INTO audit_logs(actor_id,action,target_type,target_id,data_json,created_at) VALUES(?,'payment.apply','payment',?,?,?)").bind(actorId, p.id, JSON.stringify({ product }), ts).run();
}

// ───────────── Учёт затрат на автомобиль ─────────────
const COST_KINDS = ['repair', 'parts', 'detailing', 'docs', 'transport', 'other'];
async function costAccess(env, req, id) {
  const u = await requireUser(env, req);
  const l = await loadListing(env, id);
  if (l.store_id) await requireStorePerm(env, l.store_id, u, 'can_price'); else await listingAccess(env, l, u);
  return { u, l };
}
route('GET', '/v1/listings/:id/costs', async ({ env, req, params }) => {
  const { l } = await costAccess(env, req, params.id);
  const rows = await env.DB.prepare('SELECT c.id, c.kind, c.amount, c.note, c.created_at, p.name AS author FROM listing_costs c LEFT JOIN user_profiles p ON p.user_id=c.created_by WHERE c.listing_id=? ORDER BY c.created_at DESC').bind(l.id).all();
  const total = rows.results.reduce((a, c) => a + c.amount, 0);
  const invested = (l.purchase_price || 0) + total;
  return { items: rows.results, purchase_price: l.purchase_price, costs_total: total, invested, price: l.price, status: l.status,
    expected_profit: l.purchase_price ? l.price - invested : null };
});
route('POST', '/v1/listings/:id/costs', async ({ env, req, params }) => {
  const { u, l } = await costAccess(env, req, params.id); const b = await readJSON(req);
  await env.DB.prepare('INSERT INTO listing_costs(id,listing_id,kind,amount,note,created_by,created_at) VALUES(?,?,?,?,?,?,?)')
    .bind(rid('cost'), l.id, V.oneOf(b.kind, 'Тип', COST_KINDS), V.int(b.amount, 'Сумма', { min: 1, max: 100_000_000 }), V.str(b.note, 'Комментарий', { required: false, max: 200 }), u.id, now()).run();
  await audit(env, req, { actor: u.id, store: l.store_id, action: 'listing.cost', type: 'listing', id: l.id, data: { amount: b.amount, kind: b.kind } });
  return { ok: true };
});
route('DELETE', '/v1/listings/:id/costs/:cid', async ({ env, req, params }) => {
  const { l } = await costAccess(env, req, params.id);
  await env.DB.prepare('DELETE FROM listing_costs WHERE id=? AND listing_id=?').bind(params.cid, l.id).run();
  return { ok: true };
});
route('GET', '/v1/stores/:id/profit', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  await requireStorePerm(env, params.id, u, 'can_stats');
  const r = await env.DB.prepare(`SELECT COUNT(*) sold, COALESCE(SUM(l.price),0) revenue, COALESCE(SUM(l.purchase_price),0) purchases,
      COALESCE(SUM((SELECT SUM(amount) FROM listing_costs c WHERE c.listing_id=l.id)),0) costs, SUM(l.purchase_price IS NULL) without_purchase
    FROM listings l WHERE l.store_id=? AND l.status='sold'`).bind(params.id).first();
  const stock = await env.DB.prepare(`SELECT COUNT(*) n, COALESCE(SUM(l.purchase_price),0) purchases, COALESCE(SUM((SELECT SUM(amount) FROM listing_costs c WHERE c.listing_id=l.id)),0) costs
    FROM listings l WHERE l.store_id=? AND l.status IN ('active','unpublished','draft','moderation')`).bind(params.id).first();
  return { sold: r.sold, revenue: r.revenue, purchases: r.purchases, costs: r.costs, profit: r.revenue - r.purchases - r.costs, sold_without_purchase: r.without_purchase || 0,
    stock_count: stock.n, stock_invested: stock.purchases + stock.costs };
});

// ───────────── Автоответ и шаблоны магазина ─────────────
route('GET', '/v1/stores/:id/chat-settings', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  await requireStorePerm(env, params.id, u, 'can_chat');
  const r = await env.DB.prepare('SELECT auto_reply, templates_json FROM store_chat_settings WHERE store_id=?').bind(params.id).first();
  return { auto_reply: r?.auto_reply || '', templates: JSON.parse(r?.templates_json || '[]') };
});
route('PUT', '/v1/stores/:id/chat-settings', async ({ env, req, params }) => {
  const u = await requireUser(env, req);
  const { acc } = await requireStorePerm(env, params.id, u, 'can_manage_store');
  const b = await readJSON(req);
  const templates = (Array.isArray(b.templates) ? b.templates : []).map((t) => String(t).trim().slice(0, 300)).filter(Boolean).slice(0, 20);
  const auto = V.str(b.auto_reply, 'Автоответ', { required: false, max: 500 }) || null;
  await env.DB.prepare('INSERT INTO store_chat_settings(store_id,auto_reply,templates_json,updated_at) VALUES(?,?,?,?) ON CONFLICT(store_id) DO UPDATE SET auto_reply=excluded.auto_reply, templates_json=excluded.templates_json, updated_at=excluded.updated_at')
    .bind(params.id, auto, JSON.stringify(templates), now()).run();
  await audit(env, req, { actor: u.id, role: acc.role, store: params.id, action: 'store.chat_settings', type: 'store', id: params.id });
  return { auto_reply: auto || '', templates };
});

// ───────────── Импорт объявлений: фид Авито Автозагрузки (XML) или CSV ─────────────
function xmlTag(block, tag) {
  const m = block.match(new RegExp(`<${tag}>([\\s\\S]*?)</${tag}>`, 'i'));
  if (!m) return null;
  return m[1].replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1').replace(/<[^>]+>/g, ' ').replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').trim();
}
function parseCSV(text) {
  const rows = []; let row = [], cur = '', q = false;
  const sep = (text.split('\n')[0].match(/;/g) || []).length > (text.split('\n')[0].match(/,/g) || []).length ? ';' : ',';
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (q) { if (ch === '"' && text[i + 1] === '"') { cur += '"'; i++; } else if (ch === '"') q = false; else cur += ch; }
    else if (ch === '"') q = true;
    else if (ch === sep) { row.push(cur); cur = ''; }
    else if (ch === '\n' || ch === '\r') { if (ch === '\r' && text[i + 1] === '\n') i++; row.push(cur); cur = ''; if (row.some((x) => x.trim())) rows.push(row); row = []; }
    else cur += ch;
  }
  row.push(cur); if (row.some((x) => x.trim())) rows.push(row);
  const head = (rows.shift() || []).map((h) => h.trim().toLowerCase());
  return rows.map((r) => Object.fromEntries(head.map((h, i) => [h, (r[i] || '').trim()])));
}
const MAP = {
  body: { 'седан': 'sedan', 'хетчбэк': 'hatchback', 'хэтчбек': 'hatchback', 'универсал': 'wagon', 'купе': 'coupe', 'кабриолет': 'cabrio', 'внедорожник': 'suv', 'кроссовер': 'crossover', 'минивэн': 'minivan', 'пикап': 'pickup', 'лифтбек': 'hatchback', 'фургон': 'commercial' },
  engine: { 'бензин': 'petrol', 'дизель': 'diesel', 'гибрид': 'hybrid', 'электро': 'electric', 'газ': 'gas' },
  tr: { 'автомат': 'automatic', 'механика': 'manual', 'робот': 'robot', 'вариатор': 'cvt' },
  drive: { 'передний': 'fwd', 'задний': 'rwd', 'полный': 'awd' },
};
const pick = (map, v, def) => { const k = String(v || '').toLowerCase(); for (const [ru, en] of Object.entries(map)) if (k.includes(ru)) return en; return def; };
route('POST', '/v1/stores/:id/import', async ({ env, req, url, params }) => {
  const u = await requireUser(env, req);
  await requireStorePerm(env, params.id, u, 'can_create');
  const b = await readJSON(req);
  let text = typeof b.content === 'string' ? b.content : '';
  if (!text && b.url) {
    const src = V.str(b.url, 'Ссылка на фид', { max: 500 });
    if (!/^https:\/\//.test(src)) throw bad('Ссылка на фид должна начинаться с https://');
    const r = await fetch(src, { headers: { 'User-Agent': 'AutomarketImport/1.0' } });
    if (!r.ok) throw bad(`Не удалось скачать фид: ${r.status}`);
    text = await r.text();
  }
  if (!text) throw bad('Пустой файл');
  if (text.length > 5_000_000) throw bad('Файл больше 5 МБ — разбейте на части');
  const items = [];
  if (/<Ads[\s>]/i.test(text) || /<Ad>/i.test(text)) {
    for (const m of text.matchAll(/<Ad>([\s\S]*?)<\/Ad>/gi)) {
      const a = m[1];
      const images = [...a.matchAll(/<Image[^>]*url="([^"]+)"/gi)].map((x) => x[1]).slice(0, 20);
      items.push({ make: xmlTag(a, 'Make'), model: xmlTag(a, 'Model'), year: xmlTag(a, 'Year'), price: xmlTag(a, 'Price'), mileage: xmlTag(a, 'Kilometrage'),
        vin: xmlTag(a, 'VIN'), body: xmlTag(a, 'BodyType'), engine: xmlTag(a, 'FuelType'), tr: xmlTag(a, 'Transmission'), drive: xmlTag(a, 'DriveType'),
        power: xmlTag(a, 'Power'), volume: xmlTag(a, 'EngineSize'), color: xmlTag(a, 'Color'), description: xmlTag(a, 'Description'), city: xmlTag(a, 'Address'), images });
    }
  } else {
    for (const r of parseCSV(text)) items.push({ make: r['марка'] || r.make, model: r['модель'] || r.model, year: r['год'] || r.year, price: r['цена'] || r.price,
      mileage: r['пробег'] || r.mileage, vin: r.vin, body: r['кузов'] || r.body, engine: r['двигатель'] || r.engine, tr: r['коробка'] || r.transmission,
      drive: r['привод'] || r.drive, power: r['мощность'] || r.power, volume: r['объём'] || r['объем'] || r.volume, color: r['цвет'] || r.color,
      description: r['описание'] || r.description, city: r['город'] || r.city, purchase: r['закупка'] || r.purchase_price, images: (r['фото'] || r.photos || '').split(/[ |]+/).filter((x) => /^https:\/\//.test(x)).slice(0, 20) });
  }
  if (!items.length) throw bad('Не нашёл объявлений: нужен фид Авито (<Ad>…</Ad>) или CSV с заголовками марка;модель;год;цена;пробег');
  if (items.length > 500) throw bad('За раз можно импортировать до 500 автомобилей');
  const store = await env.DB.prepare('SELECT city FROM stores WHERE id=?').bind(params.id).first();
  const created = [], skipped = [];
  for (const [i, it] of items.entries()) {
    try {
      const brand = await env.DB.prepare('SELECT id FROM vehicle_brands WHERE lower(name)=lower(?)').bind((it.make || '').trim()).first();
      if (!brand) throw bad(`марка «${it.make || '—'}» не найдена в справочнике`);
      const model = await env.DB.prepare('SELECT id FROM vehicle_models WHERE brand_id=? AND lower(name)=lower(?)').bind(brand.id, (it.model || '').trim()).first();
      if (!model) throw bad(`модель «${it.model || '—'}» не найдена`);
      const num = (v) => { const n = Number(String(v || '').replace(/[^\d.,]/g, '').replace(',', '.')); return Number.isFinite(n) && n > 0 ? n : null; };
      const r = await createListing(env, req, url, u, {
        store_id: params.id, brand_id: brand.id, model_id: model.id, year: Math.round(num(it.year)), price: Math.round(num(it.price)), mileage: Math.round(num(it.mileage) || 0),
        vin: it.vin || null, body_type: pick(MAP.body, it.body, 'sedan'), engine_type: pick(MAP.engine, it.engine, 'petrol'), transmission: pick(MAP.tr, it.tr, 'automatic'),
        drive: pick(MAP.drive, it.drive, 'fwd'), power_hp: num(it.power) ? Math.round(num(it.power)) : null, engine_volume: num(it.volume) ? (num(it.volume) > 20 ? num(it.volume) / 1000 : num(it.volume)) : null,
        color: it.color || null, description: (it.description || '').slice(0, 5000), city: (it.city || store.city).split(',')[0].slice(0, 60),
        photos: it.images, purchase_price: it.purchase ? Math.round(num(it.purchase)) : null,
      });
      created.push(r.id);
    } catch (e) { skipped.push({ row: i + 1, title: `${it.make || ''} ${it.model || ''}`.trim(), reason: e.message }); }
  }
  await audit(env, req, { actor: u.id, store: params.id, action: 'store.import', type: 'store', id: params.id, data: { created: created.length, skipped: skipped.length } });
  return { created: created.length, skipped };
});

// ───────────── Публичная страница магазина по ссылке/QR ─────────────
async function storeLanding(env, url) {
  const slug = url.pathname.split('/')[2] || '';
  const s = await env.DB.prepare("SELECT name, city, description FROM stores WHERE slug=? AND moderation='active'").bind(slug).first();
  if (!s) return new Response('Магазин не найден', { status: 404, headers: { 'Content-Type': 'text/plain; charset=utf-8' } });
  const esc = (x) => String(x || '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  return new Response(`<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(s.name)} — Автомаркет</title>
<style>body{font:17px -apple-system,system-ui;background:#0c0d10;color:#f2f2f5;display:grid;place-items:center;min-height:100vh;margin:0;padding:24px;text-align:center}a{display:inline-block;margin-top:20px;padding:14px 24px;border-radius:999px;background:#ff6a1a;color:#fff;text-decoration:none;font-weight:600}p{color:#a0a3ad}</style>
<div><h1>${esc(s.name)}</h1><p>${esc(s.city)}</p><p>${esc((s.description || '').slice(0, 200))}</p><a href="automarket://store/${esc(slug)}">Открыть в приложении</a></div></html>`, { headers: { 'Content-Type': 'text/html; charset=utf-8' } });
}

// ───────────── Администрирование ─────────────
async function requireStaff(env, req, min = 'moderator') {
  const u = await requireUser(env, req);
  if (!isStaff(u, min)) throw forbidden('Только для администраторов платформы');
  return u;
}
route('GET', '/v1/admin/stats', async ({ env, req }) => {
  await requireStaff(env, req);
  const q = (sql) => env.DB.prepare(sql).first();
  const [users, stores, listings, active, reports, verif, paid, dupes] = await Promise.all([
    q('SELECT COUNT(*) n FROM users'), q('SELECT COUNT(*) n FROM stores'), q('SELECT COUNT(*) n FROM listings'),
    q("SELECT COUNT(*) n FROM listings WHERE status='active'"), q("SELECT COUNT(*) n FROM reports WHERE status='open'"),
    q("SELECT COUNT(*) n FROM verification_requests WHERE status='pending'"), q("SELECT COALESCE(SUM(amount),0) n FROM payments WHERE status='paid'"),
    q("SELECT COUNT(*) n FROM listings WHERE status='moderation'"),
  ]);
  return { users: users.n, stores: stores.n, listings: listings.n, active: active.n, open_reports: reports.n, pending_verification: verif.n, revenue_kop: paid.n, moderation_queue: dupes.n };
});
route('GET', '/v1/admin/listings', async ({ env, req, url }) => {
  await requireStaff(env, req);
  const status = url.searchParams.get('status') || 'moderation';
  const rows = await env.DB.prepare(`${LISTING_SELECT} WHERE l.status=? ORDER BY l.updated_at DESC LIMIT 100`).bind(status).all();
  return { items: rows.results.map((r) => ({ ...listingCard(r, url.origin), duplicate_of: r.duplicate_of, vin: r.vin, author_user_id: r.author_user_id })) };
});
route('POST', '/v1/admin/listings/:id/moderate', async ({ env, req, params }) => {
  const u = await requireStaff(env, req); const b = await readJSON(req);
  const action = V.oneOf(b.action, 'Действие', ['approve', 'reject', 'block']);
  const r = await loadListing(env, params.id);
  if (action === 'approve' && r.duplicate_of) {
    // одобрение перепродажи: старое объявление того же автомобиля считается проданным
    await env.DB.prepare("UPDATE listings SET status='sold', sold_at=? WHERE id=? AND status='active'").bind(now(), r.duplicate_of).run();
  }
  const to = { approve: 'active', reject: 'rejected', block: 'blocked' }[action];
  await env.DB.prepare('UPDATE listings SET status=?, updated_at=?, published_at=CASE WHEN ?=\'active\' THEN ? ELSE published_at END WHERE id=?').bind(to, now(), to, now(), r.id).run();
  await listingEvent(env, r.id, u.id, 'moderation.' + action, { comment: b.comment || null });
  await notify(env, r.author_user_id, 'moderation', action === 'approve' ? 'Объявление опубликовано' : 'Объявление отклонено модератором', `${r.brand} ${r.model}${b.comment ? ': ' + b.comment : ''}`, 'listing', r.id);
  await audit(env, req, { actor: u.id, role: u.platform_role, store: r.store_id, action: 'admin.listing.' + action, type: 'listing', id: r.id, data: { comment: b.comment } });
  return { ok: true };
});
route('GET', '/v1/admin/reports', async ({ env, req }) => {
  await requireStaff(env, req);
  const rows = await env.DB.prepare("SELECT r.*, p.name AS reporter FROM reports r LEFT JOIN user_profiles p ON p.user_id=r.reporter_id WHERE r.status='open' ORDER BY r.created_at DESC LIMIT 200").all();
  return { items: rows.results };
});
route('POST', '/v1/admin/reports/:id', async ({ env, req, params }) => {
  const u = await requireStaff(env, req); const b = await readJSON(req);
  const status = V.oneOf(b.status, 'Статус', ['resolved', 'rejected']);
  await env.DB.prepare('UPDATE reports SET status=?, resolved_by=? WHERE id=?').bind(status, u.id, params.id).run();
  await audit(env, req, { actor: u.id, role: u.platform_role, action: 'admin.report.' + status, type: 'report', id: params.id });
  return { ok: true };
});
route('GET', '/v1/admin/verification', async ({ env, req }) => {
  await requireStaff(env, req);
  const rows = await env.DB.prepare("SELECT v.*, p.name AS user_name, s.name AS store_name FROM verification_requests v LEFT JOIN user_profiles p ON p.user_id=v.user_id LEFT JOIN stores s ON s.id=v.store_id WHERE v.status='pending' ORDER BY v.created_at").all();
  return { items: rows.results };
});
route('POST', '/v1/admin/verification/:id', async ({ env, req, params }) => {
  const u = await requireStaff(env, req, 'admin'); const b = await readJSON(req);
  const status = V.oneOf(b.status, 'Решение', ['approved', 'rejected']);
  const v = await env.DB.prepare("SELECT * FROM verification_requests WHERE id=? AND status='pending'").bind(params.id).first();
  if (!v) throw notFound();
  const stmts = [env.DB.prepare('UPDATE verification_requests SET status=?, reviewer_id=?, comment=?, reviewed_at=? WHERE id=?').bind(status, u.id, b.comment || null, now(), v.id)];
  if (v.store_id) stmts.push(env.DB.prepare('UPDATE stores SET verification=? WHERE id=?').bind(status === 'approved' ? 'verified' : 'rejected', v.store_id));
  else if (status === 'approved') stmts.push(env.DB.prepare('UPDATE users SET identity_verified=1 WHERE id=?').bind(v.user_id));
  await env.DB.batch(stmts);
  await notify(env, v.user_id, 'moderation', status === 'approved' ? 'Проверка пройдена' : 'Проверка отклонена', b.comment || (v.store_id ? 'Статус магазина обновлён' : 'Статус профиля обновлён'), v.store_id ? 'store' : 'user', v.store_id || v.user_id);
  await audit(env, req, { actor: u.id, role: u.platform_role, store: v.store_id, action: 'admin.verification.' + status, type: 'verification', id: v.id });
  return { ok: true };
});
route('GET', '/v1/admin/users', async ({ env, req, url }) => {
  await requireStaff(env, req);
  const q = (url.searchParams.get('q') || '').trim();
  const rows = await env.DB.prepare(`SELECT u.id, u.tg_id, u.phone, u.status, u.platform_role, u.plan, u.created_at, p.name FROM users u LEFT JOIN user_profiles p ON p.user_id=u.id ${q ? 'WHERE p.name LIKE ? OR u.id=? OR CAST(u.tg_id AS TEXT)=?' : ''} ORDER BY u.created_at DESC LIMIT 100`).bind(...(q ? [`%${q}%`, q, q] : [])).all();
  return { items: rows.results };
});
route('POST', '/v1/admin/users/:id', async ({ env, req, params }) => {
  const u = await requireStaff(env, req, 'admin'); const b = await readJSON(req);
  const target = await env.DB.prepare('SELECT * FROM users WHERE id=?').bind(params.id).first();
  if (!target) throw notFound();
  if (target.platform_role === 'owner') throw forbidden('Владельца платформы изменить нельзя');
  if (b.status) {
    const st = V.oneOf(b.status, 'Статус', ['active', 'blocked']);
    await env.DB.prepare('UPDATE users SET status=? WHERE id=?').bind(st, target.id).run();
    if (st === 'blocked') await env.DB.batch([
      env.DB.prepare('DELETE FROM sessions WHERE user_id=?').bind(target.id),
      env.DB.prepare("UPDATE listings SET status='blocked' WHERE author_user_id=? AND store_id IS NULL AND status='active'").bind(target.id),
    ]);
  }
  if (b.platform_role) {
    if (u.platform_role !== 'owner') throw forbidden('Роли платформы меняет только владелец');
    await env.DB.prepare('UPDATE users SET platform_role=? WHERE id=?').bind(V.oneOf(b.platform_role, 'Роль', ['user', 'moderator', 'admin']), target.id).run();
  }
  await audit(env, req, { actor: u.id, role: u.platform_role, action: 'admin.user.update', type: 'user', id: target.id, data: b });
  return { ok: true };
});
route('GET', '/v1/admin/stores', async ({ env, req }) => {
  await requireStaff(env, req);
  const rows = await env.DB.prepare('SELECT s.id, s.name, s.slug, s.city, s.kind, s.plan, s.verification, s.moderation, s.created_at, (SELECT COUNT(*) FROM listings l WHERE l.store_id=s.id AND l.status=\'active\') active FROM stores s ORDER BY s.created_at DESC LIMIT 200').all();
  return { items: rows.results };
});
route('POST', '/v1/admin/stores/:id', async ({ env, req, params }) => {
  const u = await requireStaff(env, req, 'admin'); const b = await readJSON(req);
  const m = V.oneOf(b.moderation, 'Статус', ['active', 'blocked']);
  await env.DB.prepare('UPDATE stores SET moderation=? WHERE id=?').bind(m, params.id).run();
  if (m === 'blocked') await env.DB.prepare("UPDATE listings SET status='blocked' WHERE store_id=? AND status='active'").bind(params.id).run();
  await audit(env, req, { actor: u.id, role: u.platform_role, store: params.id, action: 'admin.store.' + m, type: 'store', id: params.id });
  return { ok: true };
});
route('GET', '/v1/admin/payments', async ({ env, req }) => {
  await requireStaff(env, req, 'admin');
  const rows = await env.DB.prepare('SELECT p.*, pr.name AS user_name FROM payments p LEFT JOIN user_profiles pr ON pr.user_id=p.user_id ORDER BY p.created_at DESC LIMIT 200').all();
  return { items: rows.results };
});
route('POST', '/v1/admin/payments/:id/confirm', async ({ env, req, params }) => {
  const u = await requireStaff(env, req, 'owner');
  await applyPayment(env, params.id, u.id);
  return { ok: true };
});
route('POST', '/v1/admin/brands', async ({ env, req }) => {
  const u = await requireStaff(env, req, 'admin'); const b = await readJSON(req);
  const name = V.str(b.name, 'Марка', { max: 60 });
  await env.DB.prepare('INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES(?,?,?,?)').bind(name, b.country || null, b.popular ? 1 : 0, b.is_moto ? 1 : 0).run();
  if (Array.isArray(b.models)) for (const m of b.models.slice(0, 200)) await env.DB.prepare('INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,? FROM vehicle_brands WHERE name=?').bind(String(m).slice(0, 60), name).run();
  await audit(env, req, { actor: u.id, role: u.platform_role, action: 'admin.brand.add', type: 'brand', id: name });
  return { ok: true };
});
route('GET', '/v1/admin/audit', async ({ env, req }) => {
  await requireStaff(env, req, 'admin');
  const rows = await env.DB.prepare('SELECT a.*, p.name AS actor_name FROM audit_logs a LEFT JOIN user_profiles p ON p.user_id=a.actor_id ORDER BY a.created_at DESC LIMIT 300').all();
  return { items: rows.results };
});

// ───────────── Фоновые задачи (cron) ─────────────
async function cron(env) {
  const ts = now();
  // 1) сохранённые поиски: новые подходящие объявления
  const searches = await env.DB.prepare('SELECT * FROM saved_searches WHERE notify=1 LIMIT 500').all();
  for (const s of searches.results) {
    const f = JSON.parse(s.filter_json || '{}');
    const u = new URL('https://x/v1/listings');
    for (const [k, v] of Object.entries(f)) if (v !== null && v !== undefined && v !== '') u.searchParams.set(k, Array.isArray(v) ? v.join(',') : String(v));
    const { where, args } = buildFilter(u.searchParams);
    const c = await env.DB.prepare(`SELECT COUNT(*) n FROM listings l JOIN vehicles v ON v.id=l.vehicle_id JOIN vehicle_brands b ON b.id=v.brand_id JOIN vehicle_models m ON m.id=v.model_id LEFT JOIN stores s ON s.id=l.store_id LEFT JOIN users au ON au.id=l.author_user_id WHERE ${where.join(' AND ')} AND l.published_at>?`).bind(...args, s.last_checked_at || s.created_at).first();
    if (c.n > 0) await notify(env, s.user_id, 'saved_search', `Новые автомобили: ${s.title}`, `Появилось ${c.n} подходящих объявлений`, 'search', s.id);
    // выгодные: новые подходящие объявления дешевле рынка на 10% и больше
    const deals = await env.DB.prepare(`SELECT COUNT(*) n FROM listings l JOIN vehicles v ON v.id=l.vehicle_id JOIN vehicle_brands b ON b.id=v.brand_id JOIN vehicle_models m ON m.id=v.model_id LEFT JOIN stores s ON s.id=l.store_id LEFT JOIN users au ON au.id=l.author_user_id WHERE ${where.join(' AND ')} AND l.published_at>?
      AND l.price <= 0.9 * (SELECT AVG(l2.price) FROM listings l2 JOIN vehicles v2 ON v2.id=l2.vehicle_id WHERE l2.status='active' AND v2.model_id=v.model_id AND ABS(v2.year-v.year)<=1 AND l2.id<>l.id HAVING COUNT(*)>=3)`).bind(...args, s.last_checked_at || s.created_at).first();
    if (deals.n > 0) await notify(env, s.user_id, 'deal', `Выгодно: ${s.title}`, `${deals.n} авто дешевле рынка на 10% и больше`, 'search', s.id);
    await env.DB.prepare('UPDATE saved_searches SET last_checked_at=? WHERE id=?').bind(ts, s.id).run();
  }
  // 2) чистка
  await env.DB.batch([
    env.DB.prepare('DELETE FROM idempotency WHERE created_at<?').bind(ts - 86400),
    env.DB.prepare("UPDATE auth_requests SET status='expired' WHERE status='pending' AND expires_at<?").bind(ts),
    env.DB.prepare('DELETE FROM sessions WHERE expires_at<?').bind(ts),
  ]);
}
