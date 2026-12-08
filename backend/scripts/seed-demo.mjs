// Демо-наполнение ЛОКАЛЬНОГО сервера для автоматических скриншотов в CI.
// Работает только с localhost и только при DEV_LOGIN=1 — на боевой сервер не попадёт.
// Все данные создаются через настоящий API (те же проверки прав, что у живых пользователей).
// Фото подтягиваются с Wikimedia Commons (свободные лицензии) — только для скриншотов.
//
// Запуск: node backend/scripts/seed-demo.mjs http://127.0.0.1:8787 > demo-ids.json

const BASE = process.argv[2] || 'http://127.0.0.1:8787';
if (!/^http:\/\/(127\.0\.0\.1|localhost)/.test(BASE)) { console.error('Только для локального сервера'); process.exit(1); }

async function api(method, path, { token, body, raw, type } = {}) {
  const headers = {};
  if (token) headers.Authorization = 'Bearer ' + token;
  if (body) headers['Content-Type'] = 'application/json';
  if (raw) headers['Content-Type'] = type;
  const r = await fetch(BASE + path, { method, headers, body: raw || (body ? JSON.stringify(body) : undefined) });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(`${method} ${path} → ${r.status}: ${j.error}`);
  return j;
}
const login = async (tg_id, name) => (await api('POST', '/v1/auth/dev', { body: { tg_id, name } })).token;

async function commonsPhotos(query, n = 3, attempt = 0) {
  await new Promise((r) => setTimeout(r, 1500 + attempt * 4000)); // бережём лимиты Wikimedia
  try {
    const u = new URL('https://commons.wikimedia.org/w/api.php');
    Object.entries({ action: 'query', generator: 'search', gsrsearch: `filetype:bitmap ${query}`, gsrnamespace: '6', gsrlimit: String(n + 4),
      prop: 'imageinfo', iiprop: 'url|size', iiurlwidth: '1280', format: 'json' }).forEach(([k, v]) => u.searchParams.set(k, v));
    const r = await fetch(u, { headers: { 'User-Agent': 'AutomarketScreenshots/1.0 (github.com/broot-ai/automarket-ios)' } });
    const txt = await r.text();
    if (!txt.startsWith('{')) { if (attempt < 3) return commonsPhotos(query, n, attempt + 1); throw new Error('лимит Wikimedia'); }
    const j = JSON.parse(txt);
    const pages = Object.values(j.query?.pages || {}).sort((a, b) => a.index - b.index);
    const urls = pages.map((p) => p.imageinfo?.[0]).filter((i) => i && i.width > i.height && i.thumburl).map((i) => i.thumburl).slice(0, n);
    const keys = [];
    for (const url of urls) {
      const img = await fetch(url, { headers: { 'User-Agent': 'AutomarketScreenshots/1.0' } });
      if (!img.ok) continue;
      const buf = Buffer.from(await img.arrayBuffer());
      keys.push(buf);
    }
    console.error(`фото «${query}»: найдено ${urls.length}, скачано ${keys.length}`);
    return keys;
  } catch (e) { console.error(`фото «${query}»: ошибка ${e.message}`); return []; }
}

const brands = (await api('GET', '/v1/catalog/brands')).items;
const modelId = async (brand, model) => {
  const b = brands.find((x) => x.name === brand);
  const m = (await api('GET', `/v1/catalog/brands/${b.id}/models`)).items.find((x) => x.name === model);
  return { brand_id: b.id, model_id: m.id };
};

// ── Люди ──
const owner = await login(1001, 'Алексей Смирнов');          // владелец магазина, от его лица снимаются кабинет и профиль
const manager = await login(1002, 'Ирина Котова');
const seller = await login(1003, 'Дмитрий Орлов');
const buyer = await login(1004, 'Марина Белова');
const showroomOwner = await login(1005, 'Сергей Ким');
const privateSeller = await login(1006, 'Олег Петров');

// ── Магазины ──
const north = await api('POST', '/v1/stores', { token: owner, body: {
  name: 'Север Авто', kind: 'reseller', city: 'Сургут', address: 'ул. Профсоюзов, 52', lat: 61.2620, lng: 73.4060,
  phone: '+7 912 555-20-20', description: 'Проверенные автомобили с пробегом. Диагностика перед продажей, помощь с кредитом и trade-in.',
  website: 'sever-avto.ru', socials: { Telegram: 't.me/severavto' }, schedule: { 'Пн–Пт': '09:00–20:00', 'Сб–Вс': '10:00–18:00' },
  extra_info: 'Trade-in, кредит от 9 банков, выездная проверка.' } });
const premium = await api('POST', '/v1/stores', { token: showroomOwner, body: {
  name: 'Премиум Моторс', kind: 'showroom', city: 'Сургут', address: 'пр. Ленина, 15', lat: 61.2540, lng: 73.3960,
  phone: '+7 3462 77-77-77', description: 'Автосалон премиальных автомобилей. Гарантия юридической чистоты.' } });

for (const [tok, role] of [[manager, 'manager'], [seller, 'seller']]) {
  const inv = await api('POST', `/v1/stores/${north.id}/invites`, { token: owner, body: { role } });
  await api('POST', `/v1/invites/${inv.code}/accept`, { token: tok });
}

// ── Объявления ──
const cars = [
  { by: owner, store: north.id, b: 'Toyota', m: 'Camry', year: 2021, price: 2890000, mileage: 48000, body_type: 'sedan', engine_type: 'petrol', engine_volume: 2.5, power_hp: 200, transmission: 'automatic', drive: 'fwd', color: 'Белый', owners_count: 1, trim: 'Prestige', vin: 'XW7BF4FK40S123456' },
  { by: seller, store: north.id, b: 'Kia', m: 'Sportage', year: 2022, price: 3150000, mileage: 31000, body_type: 'crossover', engine_type: 'petrol', engine_volume: 2.0, power_hp: 150, transmission: 'automatic', drive: 'awd', color: 'Серый', owners_count: 1 },
  { by: manager, store: north.id, b: 'Volkswagen', m: 'Tiguan', year: 2020, price: 2650000, mileage: 72000, body_type: 'crossover', engine_type: 'petrol', engine_volume: 1.4, power_hp: 150, transmission: 'robot', drive: 'awd', color: 'Синий', owners_count: 2 },
  { by: owner, store: north.id, b: 'Hyundai', m: 'Solaris', year: 2019, price: 1190000, mileage: 88000, body_type: 'sedan', engine_type: 'petrol', engine_volume: 1.6, power_hp: 123, transmission: 'automatic', drive: 'fwd', color: 'Серебристый', owners_count: 2 },
  { by: owner, store: north.id, b: 'Lada', m: 'Vesta', year: 2023, price: 1390000, mileage: 12000, body_type: 'sedan', engine_type: 'petrol', engine_volume: 1.6, power_hp: 106, transmission: 'manual', drive: 'fwd', color: 'Оранжевый', owners_count: 1 },
  { by: owner, store: north.id, b: 'Haval', m: 'Jolion', year: 2023, price: 2150000, mileage: 15000, body_type: 'crossover', engine_type: 'petrol', engine_volume: 1.5, power_hp: 143, transmission: 'robot', drive: 'fwd', color: 'Красный', owners_count: 1 },
  { by: showroomOwner, store: premium.id, b: 'BMW', m: 'X5', year: 2022, price: 8900000, mileage: 26000, body_type: 'suv', engine_type: 'diesel', engine_volume: 3.0, power_hp: 249, transmission: 'automatic', drive: 'awd', color: 'Чёрный', owners_count: 1, trim: 'M Sport' },
  { by: showroomOwner, store: premium.id, b: 'Mercedes-Benz', m: 'E-класс', year: 2021, price: 5450000, mileage: 39000, body_type: 'sedan', engine_type: 'petrol', engine_volume: 2.0, power_hp: 197, transmission: 'automatic', drive: 'rwd', color: 'Чёрный', owners_count: 1 },
  { by: showroomOwner, store: premium.id, b: 'Porsche', m: 'Cayenne', year: 2020, price: 9700000, mileage: 54000, body_type: 'suv', engine_type: 'petrol', engine_volume: 3.0, power_hp: 340, transmission: 'automatic', drive: 'awd', color: 'Белый', owners_count: 2 },
  { by: showroomOwner, store: premium.id, b: 'Lexus', m: 'RX', year: 2021, price: 6200000, mileage: 41000, body_type: 'crossover', engine_type: 'hybrid', engine_volume: 3.5, power_hp: 313, transmission: 'cvt', drive: 'awd', color: 'Серый', owners_count: 1 },
  { by: privateSeller, store: null, b: 'Toyota', m: 'RAV4', year: 2019, price: 2590000, mileage: 96000, body_type: 'crossover', engine_type: 'petrol', engine_volume: 2.0, power_hp: 149, transmission: 'cvt', drive: 'awd', color: 'Зелёный', owners_count: 2 },
  { by: privateSeller, store: null, b: 'Tesla', m: 'Model 3', year: 2021, price: 3400000, mileage: 44000, body_type: 'sedan', engine_type: 'electric', power_hp: 283, transmission: 'automatic', drive: 'rwd', color: 'Белый', owners_count: 1 },
  { by: owner, store: null, b: 'Skoda', m: 'Octavia', year: 2020, price: 1750000, mileage: 67000, body_type: 'hatchback', engine_type: 'petrol', engine_volume: 1.4, power_hp: 150, transmission: 'robot', drive: 'fwd', color: 'Серый', owners_count: 1 },
  { by: privateSeller, store: null, b: 'Kia', m: 'Rio', year: 2020, price: 1290000, mileage: 59000, body_type: 'sedan', engine_type: 'petrol', engine_volume: 1.6, power_hp: 123, transmission: 'automatic', drive: 'fwd', color: 'Белый', owners_count: 1 },
];
const options = ['Климат-контроль', 'Подогрев сидений', 'Камера заднего вида', 'CarPlay / Android Auto', 'Бесключевой доступ', 'LED-фары'];
const ids = [];
for (const [i, c] of cars.entries()) {
  const photos = [];
  for (const buf of await commonsPhotos(`${c.b} ${c.m} car`, 3)) {
    try { photos.push((await api('POST', '/v1/media', { token: c.by, raw: buf, type: 'image/jpeg' })).key); } catch (e) { console.error('загрузка фото: ' + e.message); }
  }
  const l = await api('POST', '/v1/listings', { token: c.by, body: {
    ...(await modelId(c.b, c.m)), year: c.year, body_type: c.body_type, engine_type: c.engine_type, engine_volume: c.engine_volume, power_hp: c.power_hp,
    transmission: c.transmission, drive: c.drive, color: c.color, owners_count: c.owners_count, trim: c.trim, vin: c.vin,
    price: c.price, mileage: c.mileage, city: 'Сургут', region: 'ХМАО', contact_phone: '+79125552020',
    lat: 61.25 + (i % 5) * 0.008 - 0.016, lng: 73.39 + (i % 7) * 0.01 - 0.03,
    description: 'Обслуживался по регламенту, все ключи и документы на месте. Готов показать на подъёмнике.',
    options: options.slice(0, 3 + (i % 4)), service_history: [{ date: '03.2025', mileage: c.mileage - 9000, work: 'ТО, замена масла и фильтров' }],
    photos, store_id: c.store || undefined } });
  ids.push(l.id);
}
// снижение цены (история цены) и продажа
await api('PATCH', `/v1/listings/${ids[0]}`, { token: owner, body: { price: 2790000 } });
await api('PATCH', `/v1/listings/${ids[2]}`, { token: manager, body: { price: 2590000 } });
const sold = await api('POST', '/v1/listings', { token: owner, body: { ...(await modelId('Nissan', 'Qashqai')), year: 2018, body_type: 'crossover', engine_type: 'petrol', engine_volume: 2.0, power_hp: 144, transmission: 'cvt', drive: 'awd', price: 1650000, mileage: 102000, city: 'Сургут', store_id: north.id } });
await api('POST', `/v1/listings/${sold.id}/status`, { token: owner, body: { action: 'sold' } });

// ── Покупатель: просмотры, избранное, чаты, предложение цены, отзыв ──
for (const id of ids.slice(0, 6)) await api('GET', `/v1/listings/${id}`, { token: buyer });
for (const id of [ids[0], ids[6], ids[10]]) await api('PUT', `/v1/favorites/${id}`, { token: buyer });
for (const id of [ids[1], ids[6]]) await api('PUT', `/v1/favorites/${id}`, { token: owner });
await api('POST', `/v1/stores/${north.id}/follow`, { token: buyer });
await api('POST', '/v1/saved-searches', { token: owner, body: { title: 'Toyota до 3 млн · от 2019 г.', filter: { brand_id: String(brands.find((b) => b.name === 'Toyota').id), price_to: '3000000', year_from: '2019', _brand_names: 'Toyota' } } });
const chat = await api('POST', '/v1/chats', { token: buyer, body: { listing_id: ids[0] } });
await api('POST', `/v1/chats/${chat.id}/messages`, { token: buyer, body: { body: 'Здравствуйте! Автомобиль ещё в продаже?' } });
await api('POST', `/v1/chats/${chat.id}/messages`, { token: owner, body: { body: 'Добрый день! Да, можно посмотреть сегодня после 17:00.' } });
await api('POST', `/v1/chats/${chat.id}/messages`, { token: buyer, body: { body: 'Отлично, а торг возможен?' } });
await api('POST', `/v1/listings/${ids[0]}/offers`, { token: buyer, body: { amount: 2700000, comment: 'Готова забрать на этой неделе' } });
await api('POST', '/v1/reviews', { token: buyer, body: { store_id: north.id, rating: 5, text: 'Честно показали машину, все документы в порядке. Рекомендую!' } });
const chat2 = await api('POST', '/v1/chats', { token: buyer, body: { listing_id: ids[12] } });
await api('POST', `/v1/chats/${chat2.id}/messages`, { token: buyer, body: { body: 'Здравствуйте, пришлите VIN, пожалуйста' } });
const chat3 = await api('POST', '/v1/chats', { token: owner, body: { listing_id: ids[6] } });
await api('POST', `/v1/chats/${chat3.id}/messages`, { token: owner, body: { body: 'Добрый день! Рассматриваете обмен на Camry 2021?' } });
for (const id of ids.slice(3, 9)) await api('GET', `/v1/listings/${id}`, { token: owner });

console.log(JSON.stringify({ stores: [north.id, premium.id], listings: ids, compare: [ids[0], ids[1], ids[2]] }));
