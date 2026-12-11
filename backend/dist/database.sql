-- Автомаркет: схема базы + справочник марок. Вставить целиком в D1 → Console → Execute
-- Автомаркет — схема базы данных (Cloudflare D1 / SQLite).
-- Главные правила:
--  * Пользователь, Магазин, Автомобиль и Объявление — разные сущности.
--  * Объявление принадлежит либо пользователю (store_id IS NULL), либо магазину (store_id NOT NULL).
--  * author_user_id — реальный автор публикации (для аудита), покупатель его не видит, если продаёт магазин.
--  * Все важные действия пишутся в audit_logs.

-- ───────────────────────── Пользователи ─────────────────────────
CREATE TABLE IF NOT EXISTS users (
  id            TEXT PRIMARY KEY,               -- u_xxx
  tg_id         INTEGER UNIQUE,                 -- вход через Telegram-бота
  apple_sub     TEXT UNIQUE,                    -- Sign in with Apple
  phone         TEXT UNIQUE,
  email         TEXT UNIQUE,
  phone_verified INTEGER NOT NULL DEFAULT 0,
  email_verified INTEGER NOT NULL DEFAULT 0,
  identity_verified INTEGER NOT NULL DEFAULT 0,
  platform_role TEXT NOT NULL DEFAULT 'user' CHECK (platform_role IN ('user','moderator','admin','owner')),
  status        TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','blocked','deleted')),
  plan          TEXT NOT NULL DEFAULT 'free' CHECK (plan IN ('free','private','pro')),
  created_at    INTEGER NOT NULL,
  updated_at    INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS user_profiles (
  user_id     TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  name        TEXT NOT NULL DEFAULT '',
  avatar_url  TEXT,
  city        TEXT,
  about       TEXT,
  show_phone  INTEGER NOT NULL DEFAULT 1,
  mode        TEXT NOT NULL DEFAULT 'buyer' CHECK (mode IN ('buyer','seller'))
);

CREATE TABLE IF NOT EXISTS sessions (
  token_hash  TEXT PRIMARY KEY,                 -- SHA-256 токена, сам токен не храним
  user_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  device      TEXT,
  created_at  INTEGER NOT NULL,
  last_seen   INTEGER NOT NULL,
  expires_at  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions(user_id);

CREATE TABLE IF NOT EXISTS auth_requests (       -- вход через бота: приложение ждёт подтверждения
  code        TEXT PRIMARY KEY,
  status      TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','confirmed','used','expired')),
  user_id     TEXT REFERENCES users(id),
  device      TEXT,
  created_at  INTEGER NOT NULL,
  expires_at  INTEGER NOT NULL
);

-- ───────────────────────── Справочник авто ─────────────────────────
CREATE TABLE IF NOT EXISTS vehicle_brands (
  id        INTEGER PRIMARY KEY AUTOINCREMENT,
  name      TEXT NOT NULL UNIQUE,
  country   TEXT,
  popular   INTEGER NOT NULL DEFAULT 0,
  is_moto   INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS vehicle_models (
  id        INTEGER PRIMARY KEY AUTOINCREMENT,
  brand_id  INTEGER NOT NULL REFERENCES vehicle_brands(id) ON DELETE CASCADE,
  name      TEXT NOT NULL,
  UNIQUE (brand_id, name)
);
CREATE TABLE IF NOT EXISTS vehicle_generations (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  model_id   INTEGER NOT NULL REFERENCES vehicle_models(id) ON DELETE CASCADE,
  name       TEXT NOT NULL,
  year_from  INTEGER NOT NULL,
  year_to    INTEGER,
  UNIQUE (model_id, name)
);

-- Автомобиль — физический объект. Один VIN = один автомобиль (защита от дублей).
CREATE TABLE IF NOT EXISTS vehicles (
  id            TEXT PRIMARY KEY,               -- v_xxx
  vin           TEXT UNIQUE,                    -- может быть NULL (мото/ретро без VIN)
  brand_id      INTEGER NOT NULL REFERENCES vehicle_brands(id),
  model_id      INTEGER NOT NULL REFERENCES vehicle_models(id),
  generation_id INTEGER REFERENCES vehicle_generations(id),
  year          INTEGER NOT NULL CHECK (year BETWEEN 1900 AND 2100),
  body_type     TEXT NOT NULL,                  -- sedan, hatchback, wagon, coupe, cabrio, suv, crossover, minivan, pickup, sport, commercial, moto
  engine_type   TEXT NOT NULL,                  -- petrol, diesel, hybrid, electric, gas
  engine_volume REAL,                           -- литры
  power_hp      INTEGER,
  transmission  TEXT NOT NULL,                  -- manual, automatic, robot, cvt
  drive         TEXT NOT NULL,                  -- fwd, rwd, awd
  color         TEXT,
  doors         INTEGER,
  seats         INTEGER,
  fuel_consumption REAL,
  acceleration  REAL,
  trim          TEXT,
  created_at    INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_vehicles_brand_model ON vehicles(brand_id, model_id);

-- ───────────────────────── Магазины ─────────────────────────
CREATE TABLE IF NOT EXISTS stores (
  id            TEXT PRIMARY KEY,               -- s_xxx
  slug          TEXT NOT NULL UNIQUE,           -- для ссылки и QR: automarket.app/s/<slug>
  owner_user_id TEXT NOT NULL REFERENCES users(id),
  name          TEXT NOT NULL,
  kind          TEXT NOT NULL CHECK (kind IN ('private','reseller','lot','showroom','dealer','company')),
  logo_url      TEXT,
  cover_url     TEXT,
  description   TEXT,
  city          TEXT NOT NULL,
  address       TEXT,
  lat           REAL,
  lng           REAL,
  phone         TEXT,
  email         TEXT,
  website       TEXT,
  socials_json  TEXT NOT NULL DEFAULT '{}',
  schedule_json TEXT NOT NULL DEFAULT '{}',
  extra_info    TEXT,
  plan          TEXT NOT NULL DEFAULT 'free' CHECK (plan IN ('free','store','showroom')),
  verification  TEXT NOT NULL DEFAULT 'none' CHECK (verification IN ('none','pending','verified','rejected')),
  moderation    TEXT NOT NULL DEFAULT 'active' CHECK (moderation IN ('active','pending','blocked')),
  rating        REAL NOT NULL DEFAULT 0,
  reviews_count INTEGER NOT NULL DEFAULT 0,
  sold_count    INTEGER NOT NULL DEFAULT 0,
  followers_count INTEGER NOT NULL DEFAULT 0,
  created_at    INTEGER NOT NULL,
  updated_at    INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_stores_owner ON stores(owner_user_id);
CREATE INDEX IF NOT EXISTS idx_stores_city ON stores(city);

-- Роли магазина и их права (права — битовая маска не используется: читаемые флаги).
CREATE TABLE IF NOT EXISTS store_roles (
  role              TEXT PRIMARY KEY CHECK (role IN ('owner','admin','manager','seller')),
  title             TEXT NOT NULL,
  can_view          INTEGER NOT NULL,
  can_create        INTEGER NOT NULL,
  can_edit          INTEGER NOT NULL,
  can_chat          INTEGER NOT NULL,
  can_price         INTEGER NOT NULL,
  can_stats         INTEGER NOT NULL,
  can_manage_store  INTEGER NOT NULL,
  can_manage_members INTEGER NOT NULL
);
INSERT OR IGNORE INTO store_roles VALUES
 ('owner',  'Владелец',      1,1,1,1,1,1,1,1),
 ('admin',  'Администратор', 1,1,1,1,1,1,1,1),
 ('manager','Менеджер',      1,1,1,1,1,1,0,0),
 ('seller', 'Продавец',      1,1,0,1,0,0,0,0);

CREATE TABLE IF NOT EXISTS store_members (
  store_id   TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role       TEXT NOT NULL REFERENCES store_roles(role),
  status     TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('invited','active','removed')),
  invited_by TEXT REFERENCES users(id),
  created_at INTEGER NOT NULL,
  removed_at INTEGER,
  PRIMARY KEY (store_id, user_id)
);
CREATE INDEX IF NOT EXISTS idx_members_user ON store_members(user_id, status);

CREATE TABLE IF NOT EXISTS store_invites (
  code       TEXT PRIMARY KEY,
  store_id   TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  role       TEXT NOT NULL REFERENCES store_roles(role),
  created_by TEXT NOT NULL REFERENCES users(id),
  expires_at INTEGER NOT NULL,
  used_by    TEXT REFERENCES users(id)
);

CREATE TABLE IF NOT EXISTS store_subscriptions (
  id         TEXT PRIMARY KEY,
  store_id   TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  plan       TEXT NOT NULL,
  status     TEXT NOT NULL CHECK (status IN ('active','past_due','canceled')),
  provider   TEXT NOT NULL,                     -- appstore, yookassa, manual — не привязываемся к одному
  started_at INTEGER NOT NULL,
  ends_at    INTEGER
);

CREATE TABLE IF NOT EXISTS store_follows (
  store_id   TEXT NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (store_id, user_id)
);

-- ───────────────────────── Объявления ─────────────────────────
CREATE TABLE IF NOT EXISTS listings (
  id             TEXT PRIMARY KEY,              -- l_xxx
  vehicle_id     TEXT NOT NULL REFERENCES vehicles(id),
  author_user_id TEXT NOT NULL REFERENCES users(id),   -- кто создал (аудит)
  manager_user_id TEXT REFERENCES users(id),           -- кто ведёт сейчас (передача управления)
  store_id       TEXT REFERENCES stores(id),            -- NULL = личное объявление
  seller_type    TEXT NOT NULL CHECK (seller_type IN ('private','store')),
  price          INTEGER NOT NULL CHECK (price > 0),    -- рубли
  mileage        INTEGER NOT NULL CHECK (mileage >= 0), -- км
  condition      TEXT NOT NULL DEFAULT 'used' CHECK (condition IN ('new','used','damaged')),
  owners_count   INTEGER,
  description    TEXT NOT NULL DEFAULT '',
  options_json   TEXT NOT NULL DEFAULT '[]',
  service_history_json TEXT NOT NULL DEFAULT '[]',
  city           TEXT NOT NULL,
  region         TEXT,
  lat            REAL,
  lng            REAL,
  contact_phone  TEXT,
  status         TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','moderation','active','unpublished','sold','archived','rejected','blocked')),
  purchase_price INTEGER,                                -- закупочная цена (видна только продавцу/магазину)
  promoted_until INTEGER,
  vip_until      INTEGER,
  bumped_at      INTEGER,
  views          INTEGER NOT NULL DEFAULT 0,
  contacts       INTEGER NOT NULL DEFAULT 0,
  favorites      INTEGER NOT NULL DEFAULT 0,
  duplicate_of   TEXT REFERENCES listings(id),          -- подозрение на дубль (не блокирует)
  created_at     INTEGER NOT NULL,
  updated_at     INTEGER NOT NULL,
  published_at   INTEGER,
  sold_at        INTEGER
  -- Ограничение: seller_type='store' ⇔ store_id NOT NULL
  , CHECK ((seller_type = 'store') = (store_id IS NOT NULL))
);
-- Только ОДНО активное объявление на один автомобиль — защита от случайных дублей.
CREATE UNIQUE INDEX IF NOT EXISTS uq_listing_active_vehicle ON listings(vehicle_id) WHERE status = 'active';
CREATE INDEX IF NOT EXISTS idx_listings_feed ON listings(status, bumped_at DESC);
CREATE INDEX IF NOT EXISTS idx_listings_price ON listings(status, price);
CREATE INDEX IF NOT EXISTS idx_listings_city ON listings(status, city);
CREATE INDEX IF NOT EXISTS idx_listings_store ON listings(store_id, status);
CREATE INDEX IF NOT EXISTS idx_listings_author ON listings(author_user_id, status);
CREATE INDEX IF NOT EXISTS idx_listings_geo ON listings(status, lat, lng);

CREATE TABLE IF NOT EXISTS listing_photos (
  id         TEXT PRIMARY KEY,
  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
  url        TEXT NOT NULL,
  position   INTEGER NOT NULL DEFAULT 0,
  is_main    INTEGER NOT NULL DEFAULT 0,
  width      INTEGER,
  height     INTEGER
);
CREATE INDEX IF NOT EXISTS idx_photos_listing ON listing_photos(listing_id, position);

CREATE TABLE IF NOT EXISTS listing_videos (
  id         TEXT PRIMARY KEY,
  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
  url        TEXT NOT NULL,
  duration   INTEGER
);

CREATE TABLE IF NOT EXISTS price_history (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
  price      INTEGER NOT NULL,
  changed_by TEXT REFERENCES users(id),
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_price_history ON price_history(listing_id, created_at);

CREATE TABLE IF NOT EXISTS listing_events (      -- история всех изменений объявления
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
  actor_id   TEXT REFERENCES users(id),
  action     TEXT NOT NULL,                     -- created, published, edited, price, unpublished, sold, archived, transferred, reassigned, republished
  data_json  TEXT NOT NULL DEFAULT '{}',
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_listing_events ON listing_events(listing_id, created_at);

CREATE TABLE IF NOT EXISTS listing_stats_daily (
  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
  day        TEXT NOT NULL,                     -- YYYY-MM-DD
  views      INTEGER NOT NULL DEFAULT 0,
  contacts   INTEGER NOT NULL DEFAULT 0,
  favorites  INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (listing_id, day)
);

-- ───────────────────────── Избранное, поиски, просмотры ─────────────────────────
CREATE TABLE IF NOT EXISTS favorites (
  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
  price_at_add INTEGER,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, listing_id)
);
CREATE TABLE IF NOT EXISTS saved_searches (
  id         TEXT PRIMARY KEY,
  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title      TEXT NOT NULL,
  filter_json TEXT NOT NULL,
  notify     INTEGER NOT NULL DEFAULT 1,
  last_checked_at INTEGER,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_saved_searches_user ON saved_searches(user_id);
CREATE TABLE IF NOT EXISTS view_history (
  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
  viewed_at  INTEGER NOT NULL,
  PRIMARY KEY (user_id, listing_id)
);

-- ───────────────────────── Мессенджер ─────────────────────────
CREATE TABLE IF NOT EXISTS chats (
  id            TEXT PRIMARY KEY,
  listing_id    TEXT REFERENCES listings(id) ON DELETE SET NULL,
  buyer_id      TEXT NOT NULL REFERENCES users(id),
  seller_user_id TEXT REFERENCES users(id),     -- если продаёт частник
  store_id      TEXT REFERENCES stores(id),     -- если продаёт магазин: чат видят сотрудники с can_chat
  last_message_at INTEGER,
  created_at    INTEGER NOT NULL,
  UNIQUE (listing_id, buyer_id)
);
CREATE INDEX IF NOT EXISTS idx_chats_buyer ON chats(buyer_id, last_message_at DESC);
CREATE INDEX IF NOT EXISTS idx_chats_seller ON chats(seller_user_id, last_message_at DESC);
CREATE INDEX IF NOT EXISTS idx_chats_store ON chats(store_id, last_message_at DESC);

CREATE TABLE IF NOT EXISTS messages (
  id         TEXT PRIMARY KEY,
  chat_id    TEXT NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
  sender_id  TEXT NOT NULL REFERENCES users(id),
  kind       TEXT NOT NULL DEFAULT 'text' CHECK (kind IN ('text','image','voice','listing','offer','system','viewing','video')),
  body       TEXT,
  media_url  TEXT,
  ref_id     TEXT,                              -- listing_id или offer_id
  created_at INTEGER NOT NULL,
  delivered_at INTEGER,
  read_at    INTEGER
);
CREATE INDEX IF NOT EXISTS idx_messages_chat ON messages(chat_id, created_at);

CREATE TABLE IF NOT EXISTS chat_blocks (
  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  blocked_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, blocked_id)
);

CREATE TABLE IF NOT EXISTS price_offers (
  id         TEXT PRIMARY KEY,
  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
  chat_id    TEXT REFERENCES chats(id) ON DELETE SET NULL,
  buyer_id   TEXT NOT NULL REFERENCES users(id),
  amount     INTEGER NOT NULL CHECK (amount > 0),
  status     TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','accepted','declined','withdrawn','expired')),
  answered_by TEXT REFERENCES users(id),
  created_at INTEGER NOT NULL,
  answered_at INTEGER
);
CREATE INDEX IF NOT EXISTS idx_offers_listing ON price_offers(listing_id, status);

-- ───────────────────────── Доверие ─────────────────────────
CREATE TABLE IF NOT EXISTS reviews (
  id         TEXT PRIMARY KEY,
  author_id  TEXT NOT NULL REFERENCES users(id),
  store_id   TEXT REFERENCES stores(id) ON DELETE CASCADE,
  seller_user_id TEXT REFERENCES users(id),
  listing_id TEXT REFERENCES listings(id) ON DELETE SET NULL,
  rating     INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 5),
  text       TEXT NOT NULL DEFAULT '',
  status     TEXT NOT NULL DEFAULT 'published' CHECK (status IN ('published','hidden')),
  created_at INTEGER NOT NULL,
  CHECK (store_id IS NOT NULL OR seller_user_id IS NOT NULL)
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_review_once ON reviews(author_id, COALESCE(store_id, seller_user_id));

CREATE TABLE IF NOT EXISTS verification_requests (
  id         TEXT PRIMARY KEY,
  user_id    TEXT NOT NULL REFERENCES users(id),
  store_id   TEXT REFERENCES stores(id) ON DELETE CASCADE,
  kind       TEXT NOT NULL CHECK (kind IN ('identity','company','showroom')),
  documents_json TEXT NOT NULL DEFAULT '[]',
  status     TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  reviewer_id TEXT REFERENCES users(id),
  comment    TEXT,
  created_at INTEGER NOT NULL,
  reviewed_at INTEGER
);

CREATE TABLE IF NOT EXISTS reports (
  id          TEXT PRIMARY KEY,
  reporter_id TEXT NOT NULL REFERENCES users(id),
  target_type TEXT NOT NULL CHECK (target_type IN ('listing','store','user','message')),
  target_id   TEXT NOT NULL,
  reason      TEXT NOT NULL,
  comment     TEXT,
  status      TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','resolved','rejected')),
  resolved_by TEXT REFERENCES users(id),
  created_at  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_reports_status ON reports(status, created_at);

CREATE TABLE IF NOT EXISTS notifications (
  id         TEXT PRIMARY KEY,
  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  kind       TEXT NOT NULL,                     -- message, offer, price_drop, saved_search, moderation, member
  title      TEXT NOT NULL,
  body       TEXT NOT NULL,
  ref_type   TEXT,
  ref_id     TEXT,
  read_at    INTEGER,
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id, created_at DESC);

-- Затраты на автомобиль (учёт для перекупщиков): ремонт, детали, оформление
CREATE TABLE IF NOT EXISTS listing_costs (
  id         TEXT PRIMARY KEY,
  listing_id TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
  kind       TEXT NOT NULL CHECK (kind IN ('repair','parts','detailing','docs','transport','other')),
  amount     INTEGER NOT NULL CHECK (amount > 0),
  note       TEXT,
  created_by TEXT REFERENCES users(id),
  created_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_costs_listing ON listing_costs(listing_id);

-- Автоответ и шаблоны сообщений магазина
CREATE TABLE IF NOT EXISTS store_chat_settings (
  store_id       TEXT PRIMARY KEY REFERENCES stores(id) ON DELETE CASCADE,
  auto_reply     TEXT,
  templates_json TEXT NOT NULL DEFAULT '[]',
  updated_at     INTEGER NOT NULL
);

-- Настройки уведомлений пользователя (какие типы присылать)
CREATE TABLE IF NOT EXISTS notification_prefs (
  user_id    TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  prefs_json TEXT NOT NULL DEFAULT '{}',
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS push_tokens (
  token      TEXT PRIMARY KEY,
  user_id    TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  platform   TEXT NOT NULL DEFAULT 'ios',
  created_at INTEGER NOT NULL
);

-- ───────────────────────── Деньги ─────────────────────────
CREATE TABLE IF NOT EXISTS payments (
  id          TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL REFERENCES users(id),
  store_id    TEXT REFERENCES stores(id),
  amount      INTEGER NOT NULL,                 -- копейки
  currency    TEXT NOT NULL DEFAULT 'RUB',
  provider    TEXT NOT NULL,                    -- appstore, yookassa, cloudpayments, manual
  provider_ref TEXT,
  purpose     TEXT NOT NULL,                    -- promotion, bump, vip, subscription, placement
  status      TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','paid','failed','refunded')),
  created_at  INTEGER NOT NULL,
  UNIQUE (provider, provider_ref)
);
CREATE TABLE IF NOT EXISTS promotions (
  id          TEXT PRIMARY KEY,
  listing_id  TEXT NOT NULL REFERENCES listings(id) ON DELETE CASCADE,
  kind        TEXT NOT NULL CHECK (kind IN ('bump','top','vip','highlight')),
  payment_id  TEXT REFERENCES payments(id),
  starts_at   INTEGER NOT NULL,
  ends_at     INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS transactions (        -- журнал движения денег (неизменяемый)
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  payment_id  TEXT REFERENCES payments(id),
  user_id     TEXT REFERENCES users(id),
  store_id    TEXT REFERENCES stores(id),
  amount      INTEGER NOT NULL,
  kind        TEXT NOT NULL,                    -- charge, refund, bonus
  note        TEXT,
  created_at  INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS promo_codes (
  code        TEXT PRIMARY KEY,
  discount_pct INTEGER NOT NULL CHECK (discount_pct BETWEEN 1 AND 100),
  uses_left   INTEGER NOT NULL DEFAULT 1,
  expires_at  INTEGER
);

-- ───────────────────────── Аудит и защита ─────────────────────────
CREATE TABLE IF NOT EXISTS audit_logs (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  actor_id    TEXT,
  actor_role  TEXT,                             -- роль в момент действия
  store_id    TEXT,
  action      TEXT NOT NULL,
  target_type TEXT,
  target_id   TEXT,
  data_json   TEXT NOT NULL DEFAULT '{}',
  ip          TEXT,
  created_at  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_audit_store ON audit_logs(store_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_actor ON audit_logs(actor_id, created_at DESC);

CREATE TABLE IF NOT EXISTS idempotency (         -- защита от повторных запросов (X-Idem)
  key         TEXT PRIMARY KEY,
  user_id     TEXT,
  response    TEXT NOT NULL,
  created_at  INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS settings (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
-- Справочник марок и моделей (реальные марки и модели, без объявлений).
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Lada','Россия',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Granta' FROM vehicle_brands WHERE name='Lada';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Vesta' FROM vehicle_brands WHERE name='Lada';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Niva Legend' FROM vehicle_brands WHERE name='Lada';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Niva Travel' FROM vehicle_brands WHERE name='Lada';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Largus' FROM vehicle_brands WHERE name='Lada';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XRAY' FROM vehicle_brands WHERE name='Lada';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Priora' FROM vehicle_brands WHERE name='Lada';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Kalina' FROM vehicle_brands WHERE name='Lada';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'2107' FROM vehicle_brands WHERE name='Lada';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Toyota','Япония',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Camry' FROM vehicle_brands WHERE name='Toyota';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Corolla' FROM vehicle_brands WHERE name='Toyota';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'RAV4' FROM vehicle_brands WHERE name='Toyota';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Land Cruiser' FROM vehicle_brands WHERE name='Toyota';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Land Cruiser Prado' FROM vehicle_brands WHERE name='Toyota';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Highlander' FROM vehicle_brands WHERE name='Toyota';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'C-HR' FROM vehicle_brands WHERE name='Toyota';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Hilux' FROM vehicle_brands WHERE name='Toyota';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Alphard' FROM vehicle_brands WHERE name='Toyota';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Prius' FROM vehicle_brands WHERE name='Toyota';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Kia','Корея',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Rio' FROM vehicle_brands WHERE name='Kia';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Ceed' FROM vehicle_brands WHERE name='Kia';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Sportage' FROM vehicle_brands WHERE name='Kia';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Sorento' FROM vehicle_brands WHERE name='Kia';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'K5' FROM vehicle_brands WHERE name='Kia';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Seltos' FROM vehicle_brands WHERE name='Kia';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Carnival' FROM vehicle_brands WHERE name='Kia';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Mohave' FROM vehicle_brands WHERE name='Kia';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Soul' FROM vehicle_brands WHERE name='Kia';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Optima' FROM vehicle_brands WHERE name='Kia';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Hyundai','Корея',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Solaris' FROM vehicle_brands WHERE name='Hyundai';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Creta' FROM vehicle_brands WHERE name='Hyundai';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tucson' FROM vehicle_brands WHERE name='Hyundai';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Santa Fe' FROM vehicle_brands WHERE name='Hyundai';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Elantra' FROM vehicle_brands WHERE name='Hyundai';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Sonata' FROM vehicle_brands WHERE name='Hyundai';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Palisade' FROM vehicle_brands WHERE name='Hyundai';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'i30' FROM vehicle_brands WHERE name='Hyundai';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Staria' FROM vehicle_brands WHERE name='Hyundai';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Volkswagen','Германия',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Polo' FROM vehicle_brands WHERE name='Volkswagen';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Golf' FROM vehicle_brands WHERE name='Volkswagen';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Passat' FROM vehicle_brands WHERE name='Volkswagen';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tiguan' FROM vehicle_brands WHERE name='Volkswagen';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Touareg' FROM vehicle_brands WHERE name='Volkswagen';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Jetta' FROM vehicle_brands WHERE name='Volkswagen';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Teramo' FROM vehicle_brands WHERE name='Volkswagen';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Multivan' FROM vehicle_brands WHERE name='Volkswagen';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Amarok' FROM vehicle_brands WHERE name='Volkswagen';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('BMW','Германия',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'1 серии' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'3 серии' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'5 серии' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'7 серии' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X1' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X3' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X5' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X6' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X7' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'M3' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'M5' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'i4' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'iX' FROM vehicle_brands WHERE name='BMW';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Mercedes-Benz','Германия',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'A-класс' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'C-класс' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'E-класс' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'S-класс' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GLA' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GLC' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GLE' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GLS' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'G-класс' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'V-класс' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'EQS' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'AMG GT' FROM vehicle_brands WHERE name='Mercedes-Benz';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Audi','Германия',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'A3' FROM vehicle_brands WHERE name='Audi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'A4' FROM vehicle_brands WHERE name='Audi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'A6' FROM vehicle_brands WHERE name='Audi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'A8' FROM vehicle_brands WHERE name='Audi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Q3' FROM vehicle_brands WHERE name='Audi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Q5' FROM vehicle_brands WHERE name='Audi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Q7' FROM vehicle_brands WHERE name='Audi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Q8' FROM vehicle_brands WHERE name='Audi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'e-tron GT' FROM vehicle_brands WHERE name='Audi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'RS6' FROM vehicle_brands WHERE name='Audi';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Skoda','Чехия',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Octavia' FROM vehicle_brands WHERE name='Skoda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Rapid' FROM vehicle_brands WHERE name='Skoda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Kodiaq' FROM vehicle_brands WHERE name='Skoda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Karoq' FROM vehicle_brands WHERE name='Skoda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Superb' FROM vehicle_brands WHERE name='Skoda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Fabia' FROM vehicle_brands WHERE name='Skoda';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Renault','Франция',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Logan' FROM vehicle_brands WHERE name='Renault';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Sandero' FROM vehicle_brands WHERE name='Renault';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Duster' FROM vehicle_brands WHERE name='Renault';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Arkana' FROM vehicle_brands WHERE name='Renault';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Kaptur' FROM vehicle_brands WHERE name='Renault';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Megane' FROM vehicle_brands WHERE name='Renault';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Nissan','Япония',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Qashqai' FROM vehicle_brands WHERE name='Nissan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X-Trail' FROM vehicle_brands WHERE name='Nissan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Almera' FROM vehicle_brands WHERE name='Nissan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Teana' FROM vehicle_brands WHERE name='Nissan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Murano' FROM vehicle_brands WHERE name='Nissan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Patrol' FROM vehicle_brands WHERE name='Nissan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Terrano' FROM vehicle_brands WHERE name='Nissan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Juke' FROM vehicle_brands WHERE name='Nissan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GT-R' FROM vehicle_brands WHERE name='Nissan';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Mitsubishi','Япония',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Outlander' FROM vehicle_brands WHERE name='Mitsubishi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Pajero' FROM vehicle_brands WHERE name='Mitsubishi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Pajero Sport' FROM vehicle_brands WHERE name='Mitsubishi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'ASX' FROM vehicle_brands WHERE name='Mitsubishi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'L200' FROM vehicle_brands WHERE name='Mitsubishi';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Lancer' FROM vehicle_brands WHERE name='Mitsubishi';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Mazda','Япония',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'3' FROM vehicle_brands WHERE name='Mazda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'6' FROM vehicle_brands WHERE name='Mazda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CX-5' FROM vehicle_brands WHERE name='Mazda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CX-30' FROM vehicle_brands WHERE name='Mazda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CX-9' FROM vehicle_brands WHERE name='Mazda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'MX-5' FROM vehicle_brands WHERE name='Mazda';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Honda','Япония',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Civic' FROM vehicle_brands WHERE name='Honda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Accord' FROM vehicle_brands WHERE name='Honda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CR-V' FROM vehicle_brands WHERE name='Honda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Pilot' FROM vehicle_brands WHERE name='Honda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Fit' FROM vehicle_brands WHERE name='Honda';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Lexus','Япония',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'ES' FROM vehicle_brands WHERE name='Lexus';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'IS' FROM vehicle_brands WHERE name='Lexus';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'LS' FROM vehicle_brands WHERE name='Lexus';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'NX' FROM vehicle_brands WHERE name='Lexus';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'RX' FROM vehicle_brands WHERE name='Lexus';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'LX' FROM vehicle_brands WHERE name='Lexus';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GX' FROM vehicle_brands WHERE name='Lexus';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'UX' FROM vehicle_brands WHERE name='Lexus';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Ford','США',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Focus' FROM vehicle_brands WHERE name='Ford';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Mondeo' FROM vehicle_brands WHERE name='Ford';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Kuga' FROM vehicle_brands WHERE name='Ford';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Explorer' FROM vehicle_brands WHERE name='Ford';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Mustang' FROM vehicle_brands WHERE name='Ford';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Ranger' FROM vehicle_brands WHERE name='Ford';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Transit' FROM vehicle_brands WHERE name='Ford';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'F-150' FROM vehicle_brands WHERE name='Ford';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Chevrolet','США',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cruze' FROM vehicle_brands WHERE name='Chevrolet';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Aveo' FROM vehicle_brands WHERE name='Chevrolet';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Niva' FROM vehicle_brands WHERE name='Chevrolet';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tahoe' FROM vehicle_brands WHERE name='Chevrolet';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Camaro' FROM vehicle_brands WHERE name='Chevrolet';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Captiva' FROM vehicle_brands WHERE name='Chevrolet';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Haval','Китай',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Jolion' FROM vehicle_brands WHERE name='Haval';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'F7' FROM vehicle_brands WHERE name='Haval';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'F7x' FROM vehicle_brands WHERE name='Haval';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'H6' FROM vehicle_brands WHERE name='Haval';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'H9' FROM vehicle_brands WHERE name='Haval';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Dargo' FROM vehicle_brands WHERE name='Haval';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'M6' FROM vehicle_brands WHERE name='Haval';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Chery','Китай',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tiggo 4 Pro' FROM vehicle_brands WHERE name='Chery';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tiggo 7 Pro' FROM vehicle_brands WHERE name='Chery';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tiggo 8 Pro' FROM vehicle_brands WHERE name='Chery';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Arrizo 8' FROM vehicle_brands WHERE name='Chery';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Geely','Китай',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Coolray' FROM vehicle_brands WHERE name='Geely';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Monjaro' FROM vehicle_brands WHERE name='Geely';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Atlas' FROM vehicle_brands WHERE name='Geely';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tugella' FROM vehicle_brands WHERE name='Geely';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Emgrand' FROM vehicle_brands WHERE name='Geely';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Okavango' FROM vehicle_brands WHERE name='Geely';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Exeed','Китай',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'LX' FROM vehicle_brands WHERE name='Exeed';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'TXL' FROM vehicle_brands WHERE name='Exeed';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'VX' FROM vehicle_brands WHERE name='Exeed';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'RX' FROM vehicle_brands WHERE name='Exeed';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Changan','Китай',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CS35 Plus' FROM vehicle_brands WHERE name='Changan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CS55 Plus' FROM vehicle_brands WHERE name='Changan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CS75 Plus' FROM vehicle_brands WHERE name='Changan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'UNI-K' FROM vehicle_brands WHERE name='Changan';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'UNI-V' FROM vehicle_brands WHERE name='Changan';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Omoda','Китай',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'C5' FROM vehicle_brands WHERE name='Omoda';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'S5' FROM vehicle_brands WHERE name='Omoda';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Tank','Китай',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'300' FROM vehicle_brands WHERE name='Tank';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'500' FROM vehicle_brands WHERE name='Tank';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('LiXiang','Китай',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'L6' FROM vehicle_brands WHERE name='LiXiang';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'L7' FROM vehicle_brands WHERE name='LiXiang';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'L8' FROM vehicle_brands WHERE name='LiXiang';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'L9' FROM vehicle_brands WHERE name='LiXiang';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Zeekr','Китай',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'001' FROM vehicle_brands WHERE name='Zeekr';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'007' FROM vehicle_brands WHERE name='Zeekr';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'X' FROM vehicle_brands WHERE name='Zeekr';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'9X' FROM vehicle_brands WHERE name='Zeekr';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('BYD','Китай',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Han' FROM vehicle_brands WHERE name='BYD';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Song Plus' FROM vehicle_brands WHERE name='BYD';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Seal' FROM vehicle_brands WHERE name='BYD';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tang' FROM vehicle_brands WHERE name='BYD';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Atto 3' FROM vehicle_brands WHERE name='BYD';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Tesla','США',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Model 3' FROM vehicle_brands WHERE name='Tesla';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Model Y' FROM vehicle_brands WHERE name='Tesla';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Model S' FROM vehicle_brands WHERE name='Tesla';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Model X' FROM vehicle_brands WHERE name='Tesla';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cybertruck' FROM vehicle_brands WHERE name='Tesla';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Porsche','Германия',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'911' FROM vehicle_brands WHERE name='Porsche';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cayenne' FROM vehicle_brands WHERE name='Porsche';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Macan' FROM vehicle_brands WHERE name='Porsche';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Panamera' FROM vehicle_brands WHERE name='Porsche';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Taycan' FROM vehicle_brands WHERE name='Porsche';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Land Rover','Великобритания',1,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Range Rover' FROM vehicle_brands WHERE name='Land Rover';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Range Rover Sport' FROM vehicle_brands WHERE name='Land Rover';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Range Rover Velar' FROM vehicle_brands WHERE name='Land Rover';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Defender' FROM vehicle_brands WHERE name='Land Rover';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Discovery' FROM vehicle_brands WHERE name='Land Rover';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Volvo','Швеция',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XC40' FROM vehicle_brands WHERE name='Volvo';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XC60' FROM vehicle_brands WHERE name='Volvo';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XC90' FROM vehicle_brands WHERE name='Volvo';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'S60' FROM vehicle_brands WHERE name='Volvo';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'S90' FROM vehicle_brands WHERE name='Volvo';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Subaru','Япония',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Forester' FROM vehicle_brands WHERE name='Subaru';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Outback' FROM vehicle_brands WHERE name='Subaru';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XV' FROM vehicle_brands WHERE name='Subaru';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Impreza' FROM vehicle_brands WHERE name='Subaru';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'WRX' FROM vehicle_brands WHERE name='Subaru';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Infiniti','Япония',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'QX50' FROM vehicle_brands WHERE name='Infiniti';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'QX60' FROM vehicle_brands WHERE name='Infiniti';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'QX80' FROM vehicle_brands WHERE name='Infiniti';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Q50' FROM vehicle_brands WHERE name='Infiniti';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Genesis','Корея',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'G70' FROM vehicle_brands WHERE name='Genesis';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'G80' FROM vehicle_brands WHERE name='Genesis';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'G90' FROM vehicle_brands WHERE name='Genesis';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GV70' FROM vehicle_brands WHERE name='Genesis';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'GV80' FROM vehicle_brands WHERE name='Genesis';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('UAZ','Россия',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Патриот' FROM vehicle_brands WHERE name='UAZ';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Хантер' FROM vehicle_brands WHERE name='UAZ';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Буханка' FROM vehicle_brands WHERE name='UAZ';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Профи' FROM vehicle_brands WHERE name='UAZ';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('ГАЗ','Россия',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Газель Next' FROM vehicle_brands WHERE name='ГАЗ';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Соболь' FROM vehicle_brands WHERE name='ГАЗ';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Валдай' FROM vehicle_brands WHERE name='ГАЗ';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Peugeot','Франция',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'308' FROM vehicle_brands WHERE name='Peugeot';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'408' FROM vehicle_brands WHERE name='Peugeot';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'3008' FROM vehicle_brands WHERE name='Peugeot';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'5008' FROM vehicle_brands WHERE name='Peugeot';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Opel','Германия',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Astra' FROM vehicle_brands WHERE name='Opel';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Insignia' FROM vehicle_brands WHERE name='Opel';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Mokka' FROM vehicle_brands WHERE name='Opel';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Zafira' FROM vehicle_brands WHERE name='Opel';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Jeep','США',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Grand Cherokee' FROM vehicle_brands WHERE name='Jeep';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Wrangler' FROM vehicle_brands WHERE name='Jeep';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Compass' FROM vehicle_brands WHERE name='Jeep';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cherokee' FROM vehicle_brands WHERE name='Jeep';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Cadillac','США',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Escalade' FROM vehicle_brands WHERE name='Cadillac';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'XT5' FROM vehicle_brands WHERE name='Cadillac';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CT6' FROM vehicle_brands WHERE name='Cadillac';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Ferrari','Италия',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Roma' FROM vehicle_brands WHERE name='Ferrari';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'296 GTB' FROM vehicle_brands WHERE name='Ferrari';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Purosangue' FROM vehicle_brands WHERE name='Ferrari';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'F8 Tributo' FROM vehicle_brands WHERE name='Ferrari';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Lamborghini','Италия',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Urus' FROM vehicle_brands WHERE name='Lamborghini';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Huracán' FROM vehicle_brands WHERE name='Lamborghini';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Revuelto' FROM vehicle_brands WHERE name='Lamborghini';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Bentley','Великобритания',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Bentayga' FROM vehicle_brands WHERE name='Bentley';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Continental GT' FROM vehicle_brands WHERE name='Bentley';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Flying Spur' FROM vehicle_brands WHERE name='Bentley';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Rolls-Royce','Великобритания',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cullinan' FROM vehicle_brands WHERE name='Rolls-Royce';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Ghost' FROM vehicle_brands WHERE name='Rolls-Royce';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Phantom' FROM vehicle_brands WHERE name='Rolls-Royce';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Mini','Великобритания',0,0);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Cooper' FROM vehicle_brands WHERE name='Mini';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Countryman' FROM vehicle_brands WHERE name='Mini';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Yamaha','Япония',0,1);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'MT-07' FROM vehicle_brands WHERE name='Yamaha';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'MT-09' FROM vehicle_brands WHERE name='Yamaha';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'R1' FROM vehicle_brands WHERE name='Yamaha';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Tracer 9' FROM vehicle_brands WHERE name='Yamaha';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Honda Moto','Япония',0,1);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'CB650R' FROM vehicle_brands WHERE name='Honda Moto';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Africa Twin' FROM vehicle_brands WHERE name='Honda Moto';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Gold Wing' FROM vehicle_brands WHERE name='Honda Moto';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Kawasaki','Япония',0,1);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Ninja 650' FROM vehicle_brands WHERE name='Kawasaki';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Z900' FROM vehicle_brands WHERE name='Kawasaki';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Versys 650' FROM vehicle_brands WHERE name='Kawasaki';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Harley-Davidson','США',0,1);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Sportster S' FROM vehicle_brands WHERE name='Harley-Davidson';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Fat Boy' FROM vehicle_brands WHERE name='Harley-Davidson';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Street Glide' FROM vehicle_brands WHERE name='Harley-Davidson';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('BMW Motorrad','Германия',0,1);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'R 1250 GS' FROM vehicle_brands WHERE name='BMW Motorrad';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'S 1000 RR' FROM vehicle_brands WHERE name='BMW Motorrad';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'F 900 R' FROM vehicle_brands WHERE name='BMW Motorrad';
INSERT OR IGNORE INTO vehicle_brands(name,country,popular,is_moto) VALUES('Ducati','Италия',0,1);
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Monster' FROM vehicle_brands WHERE name='Ducati';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Panigale V4' FROM vehicle_brands WHERE name='Ducati';
INSERT OR IGNORE INTO vehicle_models(brand_id,name) SELECT id,'Multistrada V4' FROM vehicle_brands WHERE name='Ducati';
