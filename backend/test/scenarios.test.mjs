// Сквозные проверки сервера на настоящей SQLite (та же база, что у D1).
// Запуск: node --test backend/test/  (нужен Node 22+)
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { readFileSync } from 'node:fs';
import worker from '../src/worker.js';

// ── Минимальная копия API Cloudflare D1 поверх node:sqlite ──
function makeD1() {
  const db = new DatabaseSync(':memory:');
  db.exec(readFileSync(new URL('../schema.sql', import.meta.url), 'utf8'));
  db.exec(readFileSync(new URL('../seed.sql', import.meta.url), 'utf8'));
  const norm = (v) => (v === undefined ? null : typeof v === 'boolean' ? (v ? 1 : 0) : v);
  class Stmt {
    constructor(sql, args = []) { this.sql = sql; this.args = args; }
    bind(...a) { return new Stmt(this.sql, a.map(norm)); }
    first() { const r = db.prepare(this.sql).get(...this.args); return Promise.resolve(r ? { ...r } : null); }
    all() { return Promise.resolve({ results: db.prepare(this.sql).all(...this.args).map((r) => ({ ...r })) }); }
    run() { const r = db.prepare(this.sql).run(...this.args); return Promise.resolve({ meta: { changes: Number(r.changes) } }); }
    _run() { const r = db.prepare(this.sql).run(...this.args); return { meta: { changes: Number(r.changes) } }; }
  }
  return {
    raw: db,
    prepare: (sql) => new Stmt(sql),
    batch: async (stmts) => {
      db.exec('BEGIN');
      try { const out = stmts.map((s) => s._run()); db.exec('COMMIT'); return out; } catch (e) { db.exec('ROLLBACK'); throw e; }
    },
  };
}

function setup() {
  const env = { DB: makeD1(), DEV_LOGIN: '1', OWNER_TG_ID: '6254951831' };
  const ctx = { waitUntil: (p) => p && p.catch && p.catch(() => {}) };
  const call = async (method, path, { token, body } = {}) => {
    const headers = {};
    if (token) headers.Authorization = 'Bearer ' + token;
    if (body) headers['Content-Type'] = 'application/json';
    const res = await worker.fetch(new Request('https://api.test' + path, { method, headers, body: body ? JSON.stringify(body) : undefined }), env, ctx);
    const j = await res.json();
    return { ...j, http: res.status };
  };
  const login = async (tg_id, name) => (await call('POST', '/v1/auth/dev', { body: { tg_id, name } })).token;
  return { env, call, login };
}

const toyotaCamry = (env) => {
  const b = env.DB.raw.prepare("SELECT id FROM vehicle_brands WHERE name='Toyota'").get();
  const m = env.DB.raw.prepare("SELECT id FROM vehicle_models WHERE name='Camry'").get();
  return { brand_id: b.id, model_id: m.id };
};
const car = (env, extra = {}) => ({
  ...toyotaCamry(env), year: 2021, body_type: 'sedan', engine_type: 'petrol', transmission: 'automatic', drive: 'fwd',
  engine_volume: 2.5, power_hp: 200, price: 2950000, mileage: 45000, city: 'Сургут', description: 'Один владелец', ...extra,
});

test('владелец платформы получает роль owner по Telegram ID', async () => {
  const { call, login } = setup();
  const t = await login(6254951831, 'Владелец');
  const me = await call('GET', '/v1/me', { token: t });
  assert.equal(me.platform_role, 'owner');
});

test('создание магазина: магазин — отдельная сущность, создатель становится владельцем', async () => {
  const { call, login } = setup();
  const t = await login(1, 'Иван');
  const s = await call('POST', '/v1/stores', { token: t, body: { name: 'Авто Север', kind: 'reseller', city: 'Сургут', phone: '+79990001122' } });
  assert.equal(s.http, 200, s.error);
  assert.equal(s.my_role, 'owner');
  assert.match(s.share_url, /\/s\/avto-sever$/);
  const me = await call('GET', '/v1/me', { token: t });
  assert.equal(me.stores.length, 1);
  assert.equal(me.stores[0].role, 'owner');
});

test('личное объявление: продавец — пользователь', async () => {
  const { env, call, login } = setup();
  const t = await login(2, 'Пётр');
  const l = await call('POST', '/v1/listings', { token: t, body: car(env) });
  assert.equal(l.http, 200, l.error);
  assert.equal(l.seller.type, 'private');
  assert.equal(l.seller.name, 'Пётр');
});

test('объявление от магазина: покупатель видит магазин, автор сохранён для аудита', async () => {
  const { env, call, login } = setup();
  const owner = await login(3, 'Владелец');
  const s = await call('POST', '/v1/stores', { token: owner, body: { name: 'Премиум Моторс', kind: 'showroom', city: 'Москва', phone: '+79990001122' } });
  const inv = await call('POST', `/v1/stores/${s.id}/invites`, { token: owner, body: { role: 'seller' } });
  const seller = await login(4, 'Менеджер Олег');
  const acc = await call('POST', `/v1/invites/${inv.code}/accept`, { token: seller });
  assert.equal(acc.role, 'seller');
  const l = await call('POST', '/v1/listings', { token: seller, body: { ...car(env), store_id: s.id } });
  assert.equal(l.http, 200, l.error);
  const buyer = await login(5, 'Покупатель');
  const view = await call('GET', `/v1/listings/${l.id}`, { token: buyer });
  assert.equal(view.seller.type, 'store');
  assert.equal(view.seller.name, 'Премиум Моторс');
  assert.ok(!JSON.stringify(view).includes('Менеджер Олег'), 'имя сотрудника не должно утекать покупателю');
  const row = env.DB.raw.prepare('SELECT author_user_id FROM listings WHERE id=?').get(l.id);
  assert.ok(row.author_user_id, 'реальный автор записан');
  const log = env.DB.raw.prepare("SELECT * FROM audit_logs WHERE action='listing.create' AND target_id=?").get(l.id);
  assert.equal(log.actor_role, 'seller');
});

test('права: продавец не может менять цену, чужой пользователь не может редактировать', async () => {
  const { env, call, login } = setup();
  const owner = await login(10, 'Влад');
  const s = await call('POST', '/v1/stores', { token: owner, body: { name: 'Тест', kind: 'lot', city: 'Тюмень', phone: '+79990001122' } });
  const inv = await call('POST', `/v1/stores/${s.id}/invites`, { token: owner, body: { role: 'seller' } });
  const seller = await login(11, 'Сотрудник');
  await call('POST', `/v1/invites/${inv.code}/accept`, { token: seller });
  const l = await call('POST', '/v1/listings', { token: owner, body: { ...car(env), store_id: s.id } });
  const r1 = await call('PATCH', `/v1/listings/${l.id}`, { token: seller, body: { price: 100000 } });
  assert.equal(r1.http, 403);
  const stranger = await login(12, 'Чужой');
  const r2 = await call('PATCH', `/v1/listings/${l.id}`, { token: stranger, body: { description: 'взлом' } });
  assert.equal(r2.http, 403);
  // продавец не может приглашать сотрудников
  const r3 = await call('POST', `/v1/stores/${s.id}/invites`, { token: seller, body: { role: 'seller' } });
  assert.equal(r3.http, 403);
});

test('увольнение сотрудника: доступ отзывается сразу, объявления переходят владельцу', async () => {
  const { env, call, login } = setup();
  const owner = await login(20, 'Хозяин');
  const s = await call('POST', '/v1/stores', { token: owner, body: { name: 'Площадка', kind: 'lot', city: 'Сургут', phone: '+79990001122' } });
  const inv = await call('POST', `/v1/stores/${s.id}/invites`, { token: owner, body: { role: 'manager' } });
  const mgr = await login(21, 'Менеджер');
  await call('POST', `/v1/invites/${inv.code}/accept`, { token: mgr });
  const l = await call('POST', '/v1/listings', { token: mgr, body: { ...car(env), store_id: s.id } });
  const members = await call('GET', `/v1/stores/${s.id}/members`, { token: owner });
  const mgrId = members.items.find((m) => m.role === 'manager').user_id;
  const del = await call('DELETE', `/v1/stores/${s.id}/members/${mgrId}`, { token: owner });
  assert.equal(del.listings_reassigned, 1);
  const after = await call('PATCH', `/v1/listings/${l.id}`, { token: mgr, body: { description: 'ещё могу?' } });
  assert.equal(after.http, 403);
  const dash = await call('GET', `/v1/stores/${s.id}/dashboard`, { token: mgr });
  assert.equal(dash.http, 403);
  const row = env.DB.raw.prepare('SELECT manager_user_id FROM listings WHERE id=?').get(l.id);
  const ownerId = env.DB.raw.prepare('SELECT owner_user_id FROM stores WHERE id=?').get(s.id).owner_user_id;
  assert.equal(row.manager_user_id, ownerId);
  // владельца удалить нельзя
  const self = await call('DELETE', `/v1/stores/${s.id}/members/${ownerId}`, { token: owner });
  assert.equal(self.http, 403);
});

test('продажа: статус sold, счётчик магазина, предложения закрываются, повторная публикация', async () => {
  const { env, call, login } = setup();
  const owner = await login(30, 'Салон');
  const s = await call('POST', '/v1/stores', { token: owner, body: { name: 'Салон', kind: 'showroom', city: 'Сургут', phone: '+79990001122' } });
  const l = await call('POST', '/v1/listings', { token: owner, body: { ...car(env), store_id: s.id } });
  const buyer = await login(31, 'Покупатель');
  const offer = await call('POST', `/v1/listings/${l.id}/offers`, { token: buyer, body: { amount: 2800000 } });
  assert.equal(offer.http, 200, offer.error);
  const sold = await call('POST', `/v1/listings/${l.id}/status`, { token: owner, body: { action: 'sold' } });
  assert.equal(sold.status, 'sold');
  const st = await call('GET', `/v1/stores/${s.id}`, {});
  assert.equal(st.sold_count, 1);
  const o = env.DB.raw.prepare('SELECT status FROM price_offers WHERE id=?').get(offer.id);
  assert.equal(o.status, 'expired');
  const again = await call('POST', `/v1/listings/${l.id}/status`, { token: owner, body: { action: 'republish' } });
  assert.equal(again.status, 'active');
});

test('дубли: тот же VIN у того же продавца — отказ, у другого — на модерацию', async () => {
  const { env, call, login } = setup();
  const a = await login(40, 'A');
  const vin = 'JTNB11HK103456789';
  const l1 = await call('POST', '/v1/listings', { token: a, body: car(env, { vin }) });
  assert.equal(l1.status, 'active');
  const l2 = await call('POST', '/v1/listings', { token: a, body: car(env, { vin }) });
  assert.equal(l2.http, 409);
  const b = await login(41, 'B');
  const l3 = await call('POST', '/v1/listings', { token: b, body: car(env, { vin }) });
  assert.equal(l3.status, 'moderation');
  assert.equal(l3.duplicate_of, l1.id);
  // в базе один автомобиль
  assert.equal(env.DB.raw.prepare('SELECT COUNT(*) n FROM vehicles WHERE vin=?').get(vin).n, 1);
});

test('фото: ключ из /v1/media сохраняется и отдаётся полным адресом', async () => {
  const { env, call, login } = setup();
  const t = await login(70, 'Фото');
  const key = '2026-12/u_abc123/0f8fad5b-d9cb-469f-a165-70867728950e.jpg';
  const l = await call('POST', '/v1/listings', { token: t, body: car(env, { photos: [key, 'javascript:alert(1)'] }) });
  const d = await call('GET', `/v1/listings/${l.id}`);
  assert.equal(d.photos.length, 1);
  assert.equal(d.photos[0].url, 'https://api.test/media/' + key);
  assert.equal(d.cover, 'https://api.test/media/' + key);
});

test('осмотр и настройки уведомлений: выключенный тип не приходит', async () => {
  const { env, call, login } = setup();
  const seller = await login(80, 'Продавец');
  const l = await call('POST', '/v1/listings', { token: seller, body: car(env) });
  const buyer = await login(81, 'Покупатель');
  const p = await call('PUT', '/v1/me/notification-prefs', { token: seller, body: { message: false, viewing: true, hack: true } });
  assert.equal(p.message, false); assert.equal(p.hack, undefined);
  const chat = await call('POST', '/v1/chats', { token: buyer, body: { listing_id: l.id } });
  await call('POST', `/v1/chats/${chat.id}/messages`, { token: buyer, body: { body: 'Привет' } });
  const at = Math.floor(Date.now() / 1000) + 86400;
  const v = await call('POST', `/v1/chats/${chat.id}/viewing`, { token: buyer, body: { at, address: 'ул. Ленина, 1' } });
  assert.equal(v.http, 200, v.error);
  const n = await call('GET', '/v1/notifications', { token: seller });
  assert.deepEqual(n.items.map((x) => x.kind), ['viewing']);
  const msgs = await call('GET', `/v1/chats/${chat.id}/messages`, { token: seller });
  assert.equal(JSON.parse(msgs.items.find((m) => m.kind === 'viewing').body).address, 'ул. Ленина, 1');
});

test('карточка: фото для листания, снижение цены, оценка рынка', async () => {
  const { env, call, login } = setup();
  const t = await login(90, 'Рынок');
  const t2 = await login(91, 'Рынок2');
  const ids = [];
  for (const [tok, price, mileage] of [[t, 3000000, 10000], [t, 3100000, 30000], [t2, 2900000, 50000], [t2, 2400000, 70000]]) ids.push((await call('POST', '/v1/listings', { token: tok, body: car(env, { price, mileage, photos: ['2026-12/u_abc/0f8fad5b-d9cb-469f-a165-70867728950e.jpg'] }) })).id);
  await call('PATCH', `/v1/listings/${ids[0]}`, { token: t, body: { price: 2950000 } });
  const all = (await call('GET', '/v1/listings?limit=10')).items;
  const cheap = all.find((x) => x.id === ids[3]);
  assert.equal(cheap.price_badge, 'great');
  assert.equal(cheap.photos.length, 1);
  assert.equal(all.find((x) => x.id === ids[0]).price_drop, 50000);
});

test('магазин: импорт CSV, учёт затрат и прибыль, автоответ; покупатель закупку не видит', async () => {
  const { env, call, login } = setup();
  const owner = await login(100, 'Перекуп');
  const s = await call('POST', '/v1/stores', { token: owner, body: { name: 'Импорт', kind: 'reseller', city: 'Сургут', phone: '+79990001122' } });
  const csv = 'марка;модель;год;цена;пробег;коробка;привод;кузов;закупка\nToyota;Camry;2020;2500000;60000;автомат;передний;седан;2100000\nНетТакой;Х;2020;1;1;;;;\nKia;Rio;2019;1100000;80000;механика;передний;седан;';
  const imp = await call('POST', `/v1/stores/${s.id}/import`, { token: owner, body: { content: csv } });
  assert.equal(imp.created, 2, JSON.stringify(imp.skipped));
  assert.equal(imp.skipped.length, 1);
  const list = (await call('GET', `/v1/stores/${s.id}/manage/listings`, { token: owner })).items;
  const camry = list.find((x) => x.title === 'Toyota Camry');
  await call('POST', `/v1/listings/${camry.id}/costs`, { token: owner, body: { kind: 'repair', amount: 150000, note: 'Ходовая' } });
  const costs = await call('GET', `/v1/listings/${camry.id}/costs`, { token: owner });
  assert.equal(costs.invested, 2250000);
  assert.equal(costs.expected_profit, 250000);
  await call('POST', `/v1/listings/${camry.id}/status`, { token: owner, body: { action: 'sold' } });
  const profit = await call('GET', `/v1/stores/${s.id}/profit`, { token: owner });
  assert.equal(profit.profit, 250000);
  const buyer = await login(101, 'Покупатель');
  const kia = list.find((x) => x.title === 'Kia Rio');
  const view = await call('GET', `/v1/listings/${kia.id}`, { token: buyer });
  assert.equal(view.purchase_price, undefined);
  const denied = await call('GET', `/v1/listings/${kia.id}/costs`, { token: buyer });
  assert.equal(denied.http, 403);
  await call('PUT', `/v1/stores/${s.id}/chat-settings`, { token: owner, body: { auto_reply: 'Спасибо! Ответим в течение 15 минут.', templates: ['В наличии', ''] } });
  const chat = await call('POST', '/v1/chats', { token: buyer, body: { listing_id: kia.id } });
  await call('POST', `/v1/chats/${chat.id}/messages`, { token: buyer, body: { body: 'Здравствуйте' } });
  const msgs = await call('GET', `/v1/chats/${chat.id}/messages`, { token: buyer });
  assert.equal(msgs.items.length, 2);
  assert.equal(msgs.items[1].body, 'Спасибо! Ответим в течение 15 минут.');
  const set = await call('GET', `/v1/stores/${s.id}/chat-settings`, { token: owner });
  assert.deepEqual(set.templates, ['В наличии']);
});

test('импорт фида Авито (XML)', async () => {
  const { call, login } = setup();
  const owner = await login(110, 'Салон');
  const s = await call('POST', '/v1/stores', { token: owner, body: { name: 'Фид', kind: 'showroom', city: 'Тюмень', phone: '+79990001122' } });
  const xml = `<Ads formatVersion="3" target="Avito.ru"><Ad><Id>1</Id><Make>BMW</Make><Model>X5</Model><Year>2021</Year><Price>7900000</Price><Kilometrage>30000</Kilometrage><BodyType>Внедорожник</BodyType><FuelType>Дизель</FuelType><Transmission>Автомат</Transmission><DriveType>Полный</DriveType><Power>249</Power><EngineSize>3.0</EngineSize><Description><![CDATA[<p>Отличное состояние</p>]]></Description></Ad></Ads>`;
  const imp = await call('POST', `/v1/stores/${s.id}/import`, { token: owner, body: { content: xml } });
  assert.equal(imp.created, 1, JSON.stringify(imp.skipped));
  const l = (await call('GET', `/v1/stores/${s.id}/listings`)).items[0];
  assert.equal(l.drive, 'awd'); assert.equal(l.engine_type, 'diesel'); assert.equal(l.power_hp, 249);
});

test('поиск, фильтры, главная, избранное', async () => {
  const { env, call, login } = setup();
  const t = await login(50, 'Продавец');
  await call('POST', '/v1/listings', { token: t, body: car(env, { price: 2000000 }) });
  await call('POST', '/v1/listings', { token: t, body: car(env, { price: 3500000, mileage: 1000, engine_type: 'hybrid' }) });
  const all = await call('GET', '/v1/listings?count=1');
  assert.equal(all.total, 2);
  const cheap = await call('GET', '/v1/listings?price_to=2500000');
  assert.equal(cheap.items.length, 1);
  const hybrid = await call('GET', '/v1/listings?engine=hybrid&q=camry');
  assert.equal(hybrid.items.length, 1);
  const home = await call('GET', '/v1/home');
  assert.ok(home.sections.fresh.length >= 2);
  const buyer = await login(51, 'Покупатель');
  await call('PUT', `/v1/favorites/${all.items[0].id}`, { token: buyer });
  const fav = await call('GET', '/v1/favorites', { token: buyer });
  assert.equal(fav.listings.length, 1);
});

test('мессенджер: сотрудник магазина видит чат, уволенный — нет', async () => {
  const { env, call, login } = setup();
  const owner = await login(60, 'Владелец');
  const s = await call('POST', '/v1/stores', { token: owner, body: { name: 'Чаты', kind: 'reseller', city: 'Сургут', phone: '+79990001122' } });
  const l = await call('POST', '/v1/listings', { token: owner, body: { ...car(env), store_id: s.id } });
  const buyer = await login(61, 'Покупатель');
  const chat = await call('POST', '/v1/chats', { token: buyer, body: { listing_id: l.id } });
  await call('POST', `/v1/chats/${chat.id}/messages`, { token: buyer, body: { body: 'Торг уместен?' } });
  const inbox = await call('GET', `/v1/chats?store_id=${s.id}`, { token: owner });
  assert.equal(inbox.items.length, 1);
  const msgs = await call('GET', `/v1/chats/${chat.id}/messages`, { token: owner });
  assert.equal(msgs.items[0].body, 'Торг уместен?');
  const stranger = await login(62, 'Посторонний');
  const denied = await call('GET', `/v1/chats/${chat.id}/messages`, { token: stranger });
  assert.equal(denied.http, 403);
});

test('пустая база создаётся сама при первом запросе', async () => {
  const db = new DatabaseSync(':memory:');
  const norm = (v) => (v === undefined ? null : v);
  class S { constructor(q, a = []) { this.q = q; this.a = a; } bind(...a) { return new S(this.q, a.map(norm)); }
    first() { return Promise.resolve(db.prepare(this.q).get(...this.a) ?? null); } all() { return Promise.resolve({ results: db.prepare(this.q).all(...this.a) }); }
    run() { db.prepare(this.q).run(...this.a); return Promise.resolve({ meta: { changes: 1 } }); } _run() { db.prepare(this.q).run(...this.a); } }
  const env = { DB: { prepare: (q) => new S(q), batch: async (st) => st.map((s) => s._run()) } };
  const r = await worker.fetch(new Request('https://x/v1/catalog/brands'), env, { waitUntil() {} });
  const j = await r.json();
  assert.equal(r.status, 200, j.error);
  assert.ok(j.items.length > 40);
});
