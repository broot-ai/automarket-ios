# Автомаркет — архитектурный аудит

Документ закрывает пункт 24.D технического задания: схема базы, связи, роли, сценарии, API и структура проекта.
Всё описанное ниже реально реализовано в коде (`backend/`, `App/`) и проверено автотестами (`backend/test/scenarios.test.mjs`).

## 0. Коротко о решениях

| Решение | Почему | Цена решения |
|---|---|---|
| Сервер — Cloudflare Worker (один «модульный монолит») | Без своих серверов, бесплатно на старте, тот же стек, что в других проектах | Один файл-роутер; при росте режется на сервисы по папкам |
| База — Cloudflare D1 (SQLite) | Реляционная, внешние ключи, транзакции (`batch`), миграции SQL-файлами | **Лимит 10 ГБ на базу.** Для «миллионов объявлений» нужен переезд на PostgreSQL (см. п. 11) |
| Фото/видео — Cloudflare R2 | Дёшево, без платы за трафик | Нет авто-ресайза — нужен Cloudflare Images или своя обработка |
| Вход — подтверждение в Telegram-боте | Бесплатно, без SMS-провайдера | Для App Store нужен ещё Sign in with Apple (таблица уже готова: `users.apple_sub`) |
| iOS — SwiftUI, iOS 26, Liquid Glass | Нативный «стеклянный» интерфейс | Работает только на iOS 26+ |
| Сборка IPA — GitHub Actions (облачный Mac) | Не нужен свой Mac для сборки | Без платного Apple Developer IPA ставится только через Sideloadly на 7 дней |

## 1. ER-диаграмма базы данных

```mermaid
erDiagram
  users ||--|| user_profiles : "профиль"
  users ||--o{ sessions : "входы"
  users ||--o{ stores : "владеет (owner_user_id)"
  users ||--o{ store_members : "работает в"
  stores ||--o{ store_members : "сотрудники"
  store_roles ||--o{ store_members : "роль"
  stores ||--o{ store_invites : "приглашения"
  stores ||--o{ store_subscriptions : "тариф"
  stores ||--o{ store_follows : "подписчики"
  vehicle_brands ||--o{ vehicle_models : ""
  vehicle_models ||--o{ vehicle_generations : ""
  vehicle_brands ||--o{ vehicles : ""
  vehicle_models ||--o{ vehicles : ""
  vehicles ||--o{ listings : "публикации авто"
  users ||--o{ listings : "author_user_id (аудит)"
  users ||--o{ listings : "manager_user_id (ведёт)"
  stores |o--o{ listings : "store_id (NULL = личное)"
  listings ||--o{ listing_photos : ""
  listings ||--o{ listing_videos : ""
  listings ||--o{ price_history : ""
  listings ||--o{ listing_events : "история изменений"
  listings ||--o{ listing_stats_daily : "статистика"
  users ||--o{ favorites : ""
  listings ||--o{ favorites : ""
  users ||--o{ saved_searches : ""
  users ||--o{ view_history : ""
  listings ||--o{ chats : ""
  chats ||--o{ messages : ""
  listings ||--o{ price_offers : ""
  stores ||--o{ reviews : ""
  users ||--o{ verification_requests : ""
  users ||--o{ reports : ""
  users ||--o{ notifications : ""
  users ||--o{ payments : ""
  payments ||--o{ transactions : ""
  listings ||--o{ promotions : ""
  users ||--o{ audit_logs : "actor"
```

Полная схема с ограничениями и индексами: `backend/schema.sql` (39 таблиц).

## 2. Связь Users — Stores — StoreMembers — Vehicles — Listings

```
Пользователь (users)            — личный аккаунт, вход, профиль
   │ владеет 0..10
   ▼
Магазин (stores)                — самостоятельная бизнес-страница: свой ID, slug-ссылка, логотип, тариф, рейтинг, модерация
   │ 1..N сотрудников
   ▼
Сотрудник (store_members)       — пара (магазин, пользователь) + роль + статус active/removed

Автомобиль (vehicles)           — физический объект: VIN (уникален), марка, модель, характеристики
   │ 1..N публикаций за всю жизнь (продали — перепродали)
   ▼
Объявление (listings)           — публикация авто: цена, пробег, статус, статистика
     author_user_id  — кто создал (видит только аудит/кабинет)
     manager_user_id — кто ведёт сейчас (можно передать)
     store_id        — NULL ⇒ личное; иначе — от имени магазина
     CHECK: seller_type='store' ⇔ store_id NOT NULL
```

**Защита от дублей.** Уникальный индекс `uq_listing_active_vehicle`: у одного автомобиля может быть только одно *активное* объявление.
- Тот же VIN у того же продавца → отказ 409 «уже опубликован».
- Тот же VIN у другого продавца (законная перепродажа) → объявление уходит в статус `moderation` с пометкой `duplicate_of`. Модератор одобряет — старое объявление становится «Продано».
- Без VIN — мягкая проверка (та же модель, год, пробег ±1000 км у того же продавца) → пометка, без блокировки.

## 3. Роли и права

Роли магазина хранятся в таблице `store_roles` — права меняются без релиза приложения.

| Право | Владелец | Администратор | Менеджер | Продавец |
|---|:-:|:-:|:-:|:-:|
| Просмотр автомобилей магазина | ✅ | ✅ | ✅ | ✅ |
| Добавление объявлений | ✅ | ✅ | ✅ | ✅ |
| Редактирование | ✅ | ✅ | ✅ | только свои |
| Общение с покупателями | ✅ | ✅ | ✅ | ✅ |
| Управление ценами | ✅ | ✅ | ✅ | ❌ |
| Статистика | ✅ | ✅ | ✅ | ❌ |
| Настройки магазина, удаление объявлений | ✅ | ✅ | ❌ | ❌ |
| Сотрудники | ✅ | ✅ (кроме админов) | ❌ | ❌ |

Роли платформы (`users.platform_role`): `user`, `moderator` (модерация, жалобы), `admin` (+ блокировки, верификация), `owner` (+ роли, подтверждение платежей). Владелец назначается по Telegram ID из `OWNER_TG_ID`.

**Все проверки — на сервере**: функции `requireStorePerm`, `listingAccess`, `chatAccess`, `requireStaff` в `backend/src/worker.js`. Приложение только скрывает недоступные кнопки.

## 4. Сценарий: создание магазина

1. Профиль → «Создать магазин» → мастер из 4 шагов (название и тип → оформление → контакты и адрес → график и соцсети).
2. `POST /v1/stores` — валидация, генерация уникального slug.
3. В одной транзакции: `stores` + `store_members(role=owner)` + режим профиля «продавец».
4. Запись `audit_logs: store.create`.
5. Приложение открывает кабинет магазина. Публичная страница: `/s/<slug>`, QR-код в приложении.

## 5. Сценарий: личное объявление

1. «Продать» → мастер 12 шагов → «Где публикуем: Личный профиль».
2. Фото грузятся заранее: `POST /v1/media` → ключи R2.
3. `POST /v1/listings` без `store_id`: проверка лимита тарифа (бесплатно 3 активных), поиск авто по VIN, проверка дублей.
4. Транзакция: `vehicles` (если новый) + `listings(seller_type=private)` + `price_history`.
5. `listing_events: created`, `audit_logs: listing.create`.

## 6. Сценарий: публикация от имени магазина

Как п. 5, но с `store_id`:
- сервер проверяет `can_create` у роли пользователя в этом магазине;
- лимит считается по тарифу магазина (бесплатно 15);
- покупатель видит в карточке **магазин** (`seller.type = "store"`), имя сотрудника не отдаётся (покрыто тестом);
- `author_user_id` и роль в момент действия остаются в `audit_logs`.

## 7. Сценарий: увольнение сотрудника

1. Кабинет → Сотрудники → свайп «Удалить» (нужно `can_manage_members`; админа может удалить только владелец; владельца — никто).
2. `DELETE /v1/stores/:id/members/:uid` — одна транзакция:
   - `store_members.status = removed` — **все проверки прав сразу перестают пропускать** этого пользователя (они читают только `status='active'`);
   - объявления, которые он вёл, переходят владельцу (`manager_user_id`);
   - его неиспользованные приглашения аннулируются.
3. `audit_logs: member.remove` с числом переданных объявлений.
4. Сессия уволенного не трогается — он остаётся пользователем платформы, но магазин для него закрыт (покрыто тестом).

## 8. Сценарий: продажа автомобиля

1. Покупатель пишет или делает предложение цены (`POST /v1/listings/:id/offers`) — создаётся чат, сообщение-оффер, уведомление сотрудникам с `can_chat`.
2. Продавец принимает (`POST /v1/offers/:id/answer`, нужно `can_price`).
3. «Пометить проданным» → `POST /v1/listings/:id/status {action: sold}`: статус `sold`, `sold_at`, +1 к `stores.sold_count`, все ожидающие предложения закрываются.
4. После переписки покупатель может оставить отзыв магазину — рейтинг пересчитывается.
5. Если сделка сорвалась — «Опубликовать снова» (`republish`).

## 9. API-контракты (v1)

Формат: JSON, `Authorization: Bearer <токен>`. Ошибки: `{ "error": "текст для человека", "code": "..." }` + HTTP-код (400/401/402/403/404/409/500).
Повтор запроса при плохой связи: заголовок `X-Idem` — сервер вернёт сохранённый ответ и не выполнит действие второй раз.
Пагинация: `limit` + `cursor` → `next_cursor`.

| Метод | Путь | Что делает | Права |
|---|---|---|---|
| POST | /v1/auth/start | Начать вход через бота → `{code, bot_url}` | — |
| GET | /v1/auth/poll?code= | Ждать подтверждения → `{status, token, user}` | — |
| GET/PATCH | /v1/me | Профиль, магазины пользователя с ролями | вход |
| GET | /v1/home | Все секции главной | — |
| GET | /v1/catalog/brands, /brands/:id/models, /models/:id/generations | Справочник | — |
| GET | /v1/listings | Поиск: `q, brand_id, model_id, body, engine, transmission, drive, color, year_from/to, price_from/to, mileage_from/to, power_from/to, volume_from/to, owners_max, condition, city, region, seller, verified, lat,lng,radius_km, bbox, sort, count` | — |
| GET | /v1/listings/map | Объявления и магазины на карте | — |
| GET | /v1/listings/:id | Карточка: фото, видео, история цены, рынок, отзывы продавца | — |
| GET | /v1/listings/:id/similar | Похожие и другие авто продавца | — |
| POST | /v1/listings | Создать (личное или `store_id`) | `can_create` |
| PATCH | /v1/listings/:id | Изменить (цена — `can_price`) | `can_edit` |
| POST | /v1/listings/:id/status | publish / unpublish / sold / archive / republish | `can_edit` |
| POST | /v1/listings/:id/transfer | Перенести в другой магазин / в личный профиль | управление в обоих |
| POST | /v1/listings/:id/assign | Передать сотруднику | `can_edit` |
| POST | /v1/listings/:id/bump | Поднять (раз в 7 дней бесплатно) | `can_edit` |
| GET | /v1/listings/:id/history, /stats | История изменений, статистика | доступ к объявлению |
| POST | /v1/media | Загрузка фото/видео/голоса в R2 | вход |
| GET/PUT/DELETE | /v1/favorites(/:id) | Избранное (авто, магазины, поиски) | вход |
| POST/PATCH/DELETE | /v1/saved-searches | Сохранённые поиски с уведомлениями | вход |
| POST | /v1/stores | Создать магазин | вход |
| GET/PATCH | /v1/stores/:id | Страница / настройки | — / `can_manage_store` |
| GET | /v1/stores/:id/listings?tab=active,new,sold,all | Витрина | — |
| GET | /v1/stores/:id/dashboard?period=day,week,month | Кабинет: счётчики, график, топ | `can_view` (+`can_stats`) |
| GET | /v1/stores/:id/manage/listings | Все объявления магазина | `can_view` |
| GET/POST/PATCH/DELETE | /v1/stores/:id/members, /invites | Сотрудники | `can_manage_members` |
| POST | /v1/invites/:code/accept | Принять приглашение | вход |
| GET | /v1/stores/:id/offers, /audit | Заявки, журнал | `can_chat`, `can_manage_members` |
| GET/POST | /v1/chats, /v1/chats/:id/messages | Мессенджер | участник / `can_chat` |
| POST | /v1/listings/:id/offers, /v1/offers/:id/answer | Предложение цены | вход / `can_price` |
| POST | /v1/reviews, /v1/reports, /v1/verification | Отзывы, жалобы, проверка | вход |
| GET | /v1/notifications, /v1/badges | Уведомления, счётчики | вход |
| POST | /v1/payments | Создать платёж (appstore / yookassa / cloudpayments / manual) | вход |
| * | /v1/admin/* | Админка: статистика, модерация, жалобы, верификация, пользователи, магазины, платежи, справочник, аудит | moderator+ |

## 10. Структура проекта

```
automarket-ios/
├─ project.yml                 XcodeGen: из него облако собирает .xcodeproj
├─ App/
│  ├─ AutomarketApp.swift      точка входа, вкладки, глубокие ссылки
│  ├─ Core/                    сеть, модели, сессия, кэш, форматирование, демо-режим
│  ├─ DesignSystem/            Glass-компоненты, цвета, тактильный отклик, скелетоны
│  └─ Features/
│     ├─ Home/  Catalog/  Listing/  Sell/  Favorites/  Compare/
│     ├─ Stores/ (витрина, создание, кабинет, сотрудники, аналитика)
│     ├─ Chats/  Map/  Profile/  Auth/
├─ AutomarketWidgets/          виджеты (WidgetKit)
├─ backend/
│  ├─ schema.sql  seed.sql     база и справочник марок
│  ├─ src/worker.js            API, права, аудит, cron
│  ├─ src/admin.js             веб-админка /admin
│  └─ test/                    сквозные сценарии на SQLite
└─ .github/workflows/          сборка IPA, скриншоты, деплой сервера
```

## 11. Честно о масштабе

| Цель из ТЗ | D1 справится? | Что делать |
|---|---|---|
| Сотни тысяч пользователей | Да | — |
| Десятки тысяч магазинов | Да | — |
| Миллионы объявлений с фильтрами | **Нет** (10 ГБ, поиск через LIKE) | PostgreSQL (Neon/Supabase) через Cloudflare Hyperdrive + полнотекстовый поиск (Meilisearch/Typesense). SQL-схема переносится почти без изменений |
| Большие объёмы фото | Да (R2) | + Cloudflare Images для превью |
| Одновременная работа продавцов | Да | Чат на опросе раз в 3 сек; при росте — Durable Objects/WebSocket |

## 12. Что требует серверной настройки (без этого функция честно сообщает, что не подключена)

| Функция | Что нужно |
|---|---|
| Вход | Telegram-бот: `BOT_USERNAME`, `TG_BOT_TOKEN`, webhook на `/tg/webhook` |
| Фото и видео | R2 bucket `automarket-media` |
| Push-уведомления | Платный Apple Developer + ключ APNs (`APNS_*`) |
| Оплата | ЮKassa/CloudPayments ключи или StoreKit (App Store Connect). Сейчас — подтверждение админом |
| Проверка VIN (залог, розыск, ДТП) | Платный поставщик данных (`VIN_PROVIDER_URL`) |
| AI-подбор, распознавание авто по фото | Модель на сервере — интерфейс заложен, модель не подключена |
| Live Activities / Dynamic Island от сервера | Push-ключ APNs |
