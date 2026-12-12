/**
 * 光语 GlassChat 配套后端（零依赖，Node 18+）
 *
 * 启动:  node server.mjs
 * 环境:  PORT=8787  DATA_DIR=./data  JWT_SECRET=换成随机串
 *
 * 接口
 *   POST /api/auth/captcha          → { id, target, tolerance, expiresIn }
 *   POST /api/auth/register         { email, password, captchaId, offset } → { token, user }
 *   POST /api/auth/login            { email, password, captchaId, offset } → { token, user }
 *   GET  /api/me                    需要 Authorization: Bearer <token>
 *   GET  /api/conversations         拉取该账号全部对话
 *   PUT  /api/conversations/:id     上传/覆盖单个对话
 *   DELETE /api/conversations/:id
 *   POST /api/conversations/sync    { conversations: [...] } 合并上传，返回服务端全量
 */

import http from 'node:http';
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

const PORT = Number(process.env.PORT || 8787);
const DATA_DIR = process.env.DATA_DIR || './data';
const JWT_SECRET = process.env.JWT_SECRET || 'change-me-please-use-a-random-string';
const TOKEN_TTL = 60 * 60 * 24 * 30;      // 30 天
const CAPTCHA_TTL = 120;                   // 2 分钟
const CAPTCHA_TOLERANCE = 0.06;            // 滑动位置误差（0~1 归一化）

fs.mkdirSync(DATA_DIR, { recursive: true });
const DB_FILE = path.join(DATA_DIR, 'db.json');

/** @type {{users: any[], conversations: any[]}} */
let db = { users: [], conversations: [] };
try {
  db = JSON.parse(fs.readFileSync(DB_FILE, 'utf8'));
} catch {
  /* 首次启动 */
}

let writing = false;
function persist() {
  if (writing) return;
  writing = true;
  const tmp = DB_FILE + '.tmp';
  fs.writeFileSync(tmp, JSON.stringify(db, null, 2));
  fs.renameSync(tmp, DB_FILE);
  writing = false;
}

// ── 工具 ────────────────────────────────────────────────────────────────
const b64url = (buf) => Buffer.from(buf).toString('base64url');
const now = () => Math.floor(Date.now() / 1000);

function signToken(payload) {
  const body = b64url(JSON.stringify(payload));
  const sig = crypto.createHmac('sha256', JWT_SECRET).update(body).digest('base64url');
  return `${body}.${sig}`;
}

function verifyToken(token) {
  if (!token || !token.includes('.')) return null;
  const [body, sig] = token.split('.');
  const expect = crypto.createHmac('sha256', JWT_SECRET).update(body).digest('base64url');
  if (sig !== expect) return null;
  try {
    const payload = JSON.parse(Buffer.from(body, 'base64url').toString());
    if (payload.exp < now()) return null;
    return payload;
  } catch {
    return null;
  }
}

function hashPassword(password, salt = crypto.randomBytes(16).toString('hex')) {
  const hash = crypto.scryptSync(password, salt, 64).toString('hex');
  return `${salt}:${hash}`;
}

function checkPassword(password, stored) {
  const [salt, hash] = String(stored).split(':');
  if (!salt || !hash) return false;
  const test = crypto.scryptSync(password, salt, 64).toString('hex');
  return crypto.timingSafeEqual(Buffer.from(hash, 'hex'), Buffer.from(test, 'hex'));
}

// ── 滑块验证码（服务端签发 + 校验）──────────────────────────────────────
const captchas = new Map(); // id -> { target, exp }

function issueCaptcha() {
  const id = crypto.randomUUID();
  const target = 0.15 + Math.random() * 0.7;   // 0.15 ~ 0.85
  captchas.set(id, { target, exp: now() + CAPTCHA_TTL });
  // 清理过期
  for (const [k, v] of captchas) if (v.exp < now()) captchas.delete(k);
  return { id, target: Number(target.toFixed(3)), tolerance: CAPTCHA_TOLERANCE, expiresIn: CAPTCHA_TTL };
}

function consumeCaptcha(id, offset) {
  const c = captchas.get(id);
  if (!c) return { ok: false, error: '验证码已失效，请刷新' };
  if (c.exp < now()) { captchas.delete(id); return { ok: false, error: '验证码已过期' }; }
  if (typeof offset !== 'number' || Number.isNaN(offset)) return { ok: false, error: '验证码参数错误' };
  const delta = Math.abs(offset - c.target);
  captchas.delete(id);                        // 一次性
  if (delta > CAPTCHA_TOLERANCE) return { ok: false, error: '滑块没对准，再来一次' };
  return { ok: true };
}

// ── HTTP ────────────────────────────────────────────────────────────────
function send(res, code, obj) {
  const body = JSON.stringify(obj);
  res.writeHead(code, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
  });
  res.end(body);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > 8 * 1024 * 1024) { reject(new Error('body too large')); req.destroy(); return; }
      chunks.push(c);
    });
    req.on('end', () => {
      if (!chunks.length) return resolve({});
      try { resolve(JSON.parse(Buffer.concat(chunks).toString('utf8'))); }
      catch { reject(new Error('invalid json')); }
    });
    req.on('error', reject);
  });
}

function authOf(req) {
  const h = req.headers.authorization || '';
  const token = h.startsWith('Bearer ') ? h.slice(7) : '';
  return verifyToken(token);
}

const publicUser = (u) => ({ id: u.id, email: u.email, createdAt: u.createdAt });

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://${req.headers.host}`);
  const p = url.pathname;

  if (req.method === 'OPTIONS') return send(res, 204, {});

  try {
    if (p === '/api/auth/captcha' && req.method === 'POST') {
      return send(res, 200, issueCaptcha());
    }

    if (p === '/api/auth/register' && req.method === 'POST') {
      const { email, password, captchaId, offset } = await readBody(req);
      if (!email || !password) return send(res, 400, { error: '邮箱和密码不能为空' });
      if (String(password).length < 6) return send(res, 400, { error: '密码至少 6 位' });
      if (!/^\S+@\S+\.\S+$/.test(email)) return send(res, 400, { error: '邮箱格式不对' });

      const cap = consumeCaptcha(captchaId, offset);
      if (!cap.ok) return send(res, 400, { error: cap.error });

      if (db.users.some((u) => u.email.toLowerCase() === String(email).toLowerCase())) {
        return send(res, 409, { error: '这个邮箱已经注册过了' });
      }

      const user = {
        id: crypto.randomUUID(),
        email: String(email),
        password: hashPassword(String(password)),
        createdAt: new Date().toISOString(),
      };
      db.users.push(user);
      persist();

      const token = signToken({ uid: user.id, exp: now() + TOKEN_TTL });
      return send(res, 200, { token, user: publicUser(user) });
    }

    if (p === '/api/auth/login' && req.method === 'POST') {
      const { email, password, captchaId, offset } = await readBody(req);
      if (!email || !password) return send(res, 400, { error: '邮箱和密码不能为空' });

      const cap = consumeCaptcha(captchaId, offset);
      if (!cap.ok) return send(res, 400, { error: cap.error });

      const user = db.users.find((u) => u.email.toLowerCase() === String(email).toLowerCase());
      if (!user || !checkPassword(String(password), user.password)) {
        return send(res, 401, { error: '邮箱或密码不对' });
      }

      const token = signToken({ uid: user.id, exp: now() + TOKEN_TTL });
      return send(res, 200, { token, user: publicUser(user) });
    }

    if (p === '/api/me' && req.method === 'GET') {
      const auth = authOf(req);
      if (!auth) return send(res, 401, { error: '未登录' });
      const user = db.users.find((u) => u.id === auth.uid);
      if (!user) return send(res, 401, { error: '账号不存在' });
      return send(res, 200, { user: publicUser(user) });
    }

    if (p === '/api/conversations' && req.method === 'GET') {
      const auth = authOf(req);
      if (!auth) return send(res, 401, { error: '未登录' });
      const list = db.conversations
        .filter((c) => c.uid === auth.uid)
        .map((c) => c.payload);
      return send(res, 200, { conversations: list });
    }

    if (p === '/api/conversations/sync' && req.method === 'POST') {
      const auth = authOf(req);
      if (!auth) return send(res, 401, { error: '未登录' });
      const { conversations } = await readBody(req);
      if (!Array.isArray(conversations)) return send(res, 400, { error: 'conversations 必须是数组' });

      for (const convo of conversations) {
        if (!convo || !convo.id) continue;
        const idx = db.conversations.findIndex((c) => c.uid === auth.uid && c.payload.id === convo.id);
        const row = { uid: auth.uid, payload: convo, updatedAt: new Date().toISOString() };
        if (idx >= 0) db.conversations[idx] = row;
        else db.conversations.push(row);
      }
      persist();

      const list = db.conversations.filter((c) => c.uid === auth.uid).map((c) => c.payload);
      return send(res, 200, { conversations: list });
    }

    const m = p.match(/^\/api\/conversations\/([^/]+)$/);
    if (m) {
      const auth = authOf(req);
      if (!auth) return send(res, 401, { error: '未登录' });
      const id = decodeURIComponent(m[1]);

      if (req.method === 'PUT') {
        const convo = await readBody(req);
        const idx = db.conversations.findIndex((c) => c.uid === auth.uid && c.payload.id === id);
        const row = { uid: auth.uid, payload: { ...convo, id }, updatedAt: new Date().toISOString() };
        if (idx >= 0) db.conversations[idx] = row;
        else db.conversations.push(row);
        persist();
        return send(res, 200, { ok: true });
      }

      if (req.method === 'DELETE') {
        db.conversations = db.conversations.filter((c) => !(c.uid === auth.uid && c.payload.id === id));
        persist();
        return send(res, 200, { ok: true });
      }
    }

    if (p === '/health') return send(res, 200, { ok: true, users: db.users.length });

    return send(res, 404, { error: 'not found' });
  } catch (err) {
    return send(res, 400, { error: err.message || 'bad request' });
  }
});

server.listen(PORT, () => {
  console.log(`GlassChat server listening on :${PORT}  (data: ${DATA_DIR})`);
});
