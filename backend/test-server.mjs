// 后端契约自测：验证码 → 注册 → 登录 → 同步 → 拉取
// 用法: node test-server.mjs http://127.0.0.1:8787

const base = process.argv[2] || 'http://127.0.0.1:8787';

async function post(path, body, token) {
  const res = await fetch(base + path, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: JSON.stringify(body ?? {}),
  });
  const json = await res.json().catch(() => ({}));
  return { status: res.status, json };
}

async function get(path, token) {
  const res = await fetch(base + path, {
    headers: token ? { Authorization: `Bearer ${token}` } : {},
  });
  const json = await res.json().catch(() => ({}));
  return { status: res.status, json };
}

function check(name, cond, extra = '') {
  console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}${extra ? '  ' + extra : ''}`);
  if (!cond) process.exitCode = 1;
}

const email = `t${Date.now()}@example.com`;
const password = 'secret123';

// 1. 健康检查
const health = await get('/health');
check('health', health.status === 200 && health.json.ok === true);

// 2. 拿验证码
const cap = await post('/api/auth/captcha');
check('captcha issued', cap.status === 200 && typeof cap.json.target === 'number' && !!cap.json.id,
  `target=${cap.json.target} tol=${cap.json.tolerance}`);

// 3. 错的滑动位置应该被拒
const bad = await post('/api/auth/register', {
  email, password,
  captchaId: cap.json.id,
  offset: cap.json.target > 0.5 ? 0.02 : 0.98,
});
check('captcha rejects wrong offset', bad.status === 400, `status=${bad.status}`);

// 4. 正确位置注册
const cap2 = await post('/api/auth/captcha');
const reg = await post('/api/auth/register', {
  email, password,
  captchaId: cap2.json.id,
  offset: cap2.json.target,
});
check('register ok', reg.status === 200 && !!reg.json.token, `status=${reg.status}`);

// 5. 重复注册应 409
const cap3 = await post('/api/auth/captcha');
const dup = await post('/api/auth/register', {
  email, password, captchaId: cap3.json.id, offset: cap3.json.target,
});
check('duplicate email rejected', dup.status === 409);

// 6. 登录
const cap4 = await post('/api/auth/captcha');
const login = await post('/api/auth/login', {
  email, password, captchaId: cap4.json.id, offset: cap4.json.target,
});
check('login ok', login.status === 200 && !!login.json.token);
const token = login.json.token;

// 7. 未登录访问应 401
const noauth = await get('/api/conversations');
check('conversations require auth', noauth.status === 401);

// 8. 同步一个对话
const convo = {
  id: '11111111-2222-3333-4444-555555555555',
  title: '测试对话',
  messages: [{ id: 'm1', role: 'user', content: '你好', createdAt: new Date().toISOString() }],
  createdAt: new Date().toISOString(),
  updatedAt: new Date().toISOString(),
};
const sync = await post('/api/conversations/sync', { conversations: [convo] }, token);
check('sync uploads', sync.status === 200 && sync.json.conversations.length === 1);

// 9. 再拉一次
const list = await get('/api/conversations', token);
check('sync readback', list.status === 200 && list.json.conversations[0].title === '测试对话');

// 10. 验证码一次性
const cap5 = await post('/api/auth/captcha');
await post('/api/auth/login', { email, password, captchaId: cap5.json.id, offset: cap5.json.target });
const reuse = await post('/api/auth/login', { email, password, captchaId: cap5.json.id, offset: cap5.json.target });
check('captcha is single-use', reuse.status === 400);

console.log(process.exitCode ? '\n=== 有失败项 ===' : '\n=== 全部通过 ===');
