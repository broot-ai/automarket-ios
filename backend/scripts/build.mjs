// Сборка: src/schema.js (SQL внутри кода — сервер сам создаёт и обновляет базу) и dist/worker-single.js (один файл для панели Cloudflare)
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createHash } from 'node:crypto';
const root = new URL('..', import.meta.url);
const sql = ['schema.sql', 'seed.sql'].map((f) => readFileSync(new URL(f, root), 'utf8')).join('\n');
const statements = sql.split('\n').filter((l) => !/^\s*--/.test(l) && !/^PRAGMA/i.test(l)).join('\n')
  .split(/;\s*\n/).map((s) => s.trim()).filter(Boolean);
const version = createHash('sha256').update(statements.join(';')).digest('hex').slice(0, 12);
writeFileSync(new URL('src/schema.js', root), `// Создано scripts/build.mjs из schema.sql и seed.sql — не править вручную\nexport const SCHEMA_VERSION = '${version}';\nexport const SCHEMA = ${JSON.stringify(statements)};\n`);
const admin = readFileSync(new URL('src/admin.js', root), 'utf8').replace('export const ADMIN_HTML', 'const ADMIN_HTML');
const schema = readFileSync(new URL('src/schema.js', root), 'utf8').replace(/export const/g, 'const');
const worker = readFileSync(new URL('src/worker.js', root), 'utf8').split('\n').filter((l) => !/^import .* from '\.\/(admin|schema)\.js';$/.test(l)).join('\n');
mkdirSync(new URL('dist', root), { recursive: true });
writeFileSync(new URL('dist/worker-single.js', root), `// Автомаркет — весь сервер одним файлом. Вставить в редактор Cloudflare Worker. База создаётся сама при первом запросе.\n${admin}\n${schema}\n${worker}`);
console.log('schema', version, statements.length, 'statements');
