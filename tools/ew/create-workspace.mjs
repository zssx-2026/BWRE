import { createRequire } from 'node:module';
import crypto from 'node:crypto';
const require = createRequire('D:/dev/aiew/EasyWork/package.json');
const Database = require('better-sqlite3');
const db = new Database('D:/dev/aiew/EasyWork/data/easywork.db');
const cols = db.prepare('PRAGMA table_info(workspaces)').all().map(c => c.name + ':' + c.type + (c.notnull ? ':NOTNULL' : ''));
console.log('cols', cols.join(', '));
const id = crypto.randomBytes(8).toString('hex');
const token = crypto.randomBytes(16).toString('hex');
const now = new Date().toISOString();
const row = { id, name: 'BWRE 多语言自绘窗口引擎', preset: 'code', fields_config: '[]',
  state: JSON.stringify({ ai_fields: {}, goals: [], self_audit: null }), status: 'idle', progress: 0,
  task: '等待任务', summary: '环境已创建', updated_at: now, created_at: now };
const keys = Object.keys(row).filter(k => cols.some(c => c.startsWith(k + ':')));
db.prepare('INSERT INTO workspaces (' + keys.join(',') + ') VALUES (' + keys.map(k => '@' + k).join(',') + ')').run(row);
db.prepare('INSERT OR REPLACE INTO tokens (name, value, created_at) VALUES (?,?,?)').run('ws_' + id, token, now);
console.log('ID=' + id);
console.log('TOKEN=' + token);
db.close();
