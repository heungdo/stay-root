// STAY ROOT 가입·로그인·내 추천 기록 서버 함수 (Vercel)
//
// 내 컴퓨터용 테스트 서버(scripts/stay-test-server.ps1)와 같은 규칙으로 동작해요. 저장 위치만 JSON 파일 대신 Supabase 데이터베이스예요.
// - 가입은 아이디와 비밀번호만 받아요. 이름·전화번호·이메일은 받지 않아요.
// - 비밀번호는 저장하지 않고 PBKDF2-SHA256(12만 번, 사람마다 다른 소금) 해시만 저장해요.
// - 로그인 열쇠(token)는 브라우저에 주고, 데이터베이스에는 그 열쇠의 SHA-256 해시만 둬요.
// - 기록의 주인은 서버가 로그인 열쇠로 확인한 아이디예요. 다른 사람의 기록은 열 수도 지울 수도 없어요.
//
// 필요한 환경 변수 (Vercel → Settings → Environment Variables 에만 넣어요. 코드·GitHub에는 넣지 않아요)
//   SUPABASE_URL               예: https://abcd1234.supabase.co
//   SUPABASE_SERVICE_ROLE_KEY  Supabase → Project Settings → API Keys 의 service_role(secret) 키
//
// 주소: vercel.json 이 /api/<무엇> 을 이 함수로 보내요 (/api/health, /api/signup, /api/records/r-… 등)
'use strict';
const crypto = require('crypto');

const HASH_ITER = 120000;
const SESSION_HOURS = 8;
const MAX_RECORDS = 100;
const SOURCES = ['concierge', 'planner'];
const CATEGORIES = ['맛집', '가 볼 곳', '질문', '행사·맛집'];
const TRANSPORTS = ['자동차', '버스(대중교통)', '걸어서', '자전거', '선택 안 함'];
const TIMES = ['아침', '낮', '노을 무렵', '저녁', '상관없음'];
const COMPANIONS = ['혼자', '커플', '가족(아이와)', '부모님과', '친구와', '선택 안 함'];
const DUMMY_SALT = crypto.randomBytes(16);

// ---------- Supabase (PostgREST) ----------
function cfg() {
  const url = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY || '';
  if (!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(url) || !key) return null;
  return { url, key };
}
async function db(method, table, query, body, prefer) {
  const c = cfg();
  const headers = { apikey: c.key, Authorization: 'Bearer ' + c.key, 'Content-Type': 'application/json' };
  if (prefer) headers.Prefer = prefer;
  const res = await fetch(c.url + '/rest/v1/' + table + (query ? '?' + query : ''), { method, headers, body: body ? JSON.stringify(body) : undefined });
  const text = await res.text();
  let data = null; try { data = text ? JSON.parse(text) : null; } catch (e) { data = null; }
  if (!res.ok) { const err = new Error('db ' + res.status); err.status = res.status; err.code = data && data.code; throw err; }
  return data;
}
const eq = v => 'eq.' + encodeURIComponent(v);

// ---------- 해시 ----------
const pwHash = (pw, salt, iter) => crypto.pbkdf2Sync(pw, salt, iter, 32, 'sha256').toString('base64');
const sha256 = s => crypto.createHash('sha256').update(s).digest('hex');
function same(a, b) {   // 걸린 시간으로 답을 짐작하지 못하게 끝까지 비교해요
  const x = Buffer.from(String(a)), y = Buffer.from(String(b));
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

// ---------- 주고받기 ----------
function send(res, code, obj) {
  res.statusCode = code;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.end(JSON.stringify(obj));
}
function readBody(req, max) {
  const b = req.body;
  if (b && typeof b === 'object' && !Buffer.isBuffer(b)) return JSON.stringify(b).length <= max ? b : null;
  const s = Buffer.isBuffer(b) ? b.toString('utf8') : typeof b === 'string' ? b : '';
  if (!s || s.length > max) return null;
  try { return JSON.parse(s); } catch (e) { return null; }
}
const cut = (v, n) => String(v == null ? '' : v).replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F]/g, '').trim().slice(0, n);
const pick = (v, list, def) => (list.includes(v) ? v : def);
const isDate = s => /^\d{4}-\d{2}-\d{2}$/.test(s || '') && !isNaN(Date.parse(s + 'T00:00:00Z'));

async function newSession(id) {
  const token = crypto.randomBytes(32).toString('hex');
  await db('POST', 'stay_sessions', '', { token_hash: sha256(token), user_id: id, expires_at: new Date(Date.now() + SESSION_HOURS * 3600e3).toISOString() }, 'return=minimal');
  return token;
}
async function getSession(req) {
  const m = /^Bearer ([0-9a-f]{64})$/.exec(req.headers.authorization || '');
  if (!m) return null;
  const th = sha256(m[1]);
  const rows = await db('GET', 'stay_sessions', 'token_hash=' + eq(th) + '&select=user_id,expires_at');
  if (!rows || !rows.length || new Date(rows[0].expires_at) < new Date()) return null;
  return { id: rows[0].user_id, th };
}

// 받은 기록에서 표에 있는 칸만, 정해진 값·길이만 골라 담아요. 번호·날짜시간은 서버가 정해요.
function cleanRecord(r, userId) {
  if (!r || !SOURCES.includes(r.source) || !CATEGORIES.includes(r.category)) return null;
  const c = r.conditions || {};
  const cond = { transport: pick(c.transport, TRANSPORTS, '선택 안 함'), time: pick(c.time, TIMES, '상관없음'), companion: pick(c.companion, COMPANIONS, '선택 안 함') };
  if (r.source === 'concierge') cond.want = cut(c.want, 30);
  else {
    if (!isDate(c.start) || !isDate(c.end)) return null;
    cond.start = c.start; cond.end = c.end; cond.region = cut(c.region, 20);
  }
  const items = (Array.isArray(r.items) ? r.items : []).slice(0, 10)
    .map(it => ({ name: cut(it && it.name, 60), kind: cut(it && it.kind, 10), distance: cut(it && it.distance, 40), reason: cut(it && it.reason, 240) }))
    .filter(it => it.name && it.reason);
  const question = cut(r.question, 300);
  if (!question) return null;
  const kst = new Date(Date.now() + 9 * 3600e3).toISOString();
  return {
    id: 'r-' + kst.slice(0, 10).replace(/-/g, '') + '-' + crypto.randomBytes(3).toString('hex'),
    user_id: userId, source: r.source, category: r.category, conditions: cond,
    question, answer: cut(r.answer, 600), items, answer_source: cut(r.answerSource, 20)
  };
}
// 화면이 쓰는 모양 (createdAt 은 한국 시간 +09:00 으로)
function toKst(iso) { const d = new Date(new Date(iso).getTime() + 9 * 3600e3).toISOString(); return d.slice(0, 19) + '+09:00'; }
function view(r, full) {
  const v = { id: r.id, createdAt: toKst(r.created_at), source: r.source, category: r.category, conditions: r.conditions, question: r.question };
  if (full) { v.answer = r.answer; v.items = r.items || []; v.answerSource = r.answer_source; }
  else v.itemCount = (r.items || []).length;
  return v;
}

// ---------- 처리 ----------
module.exports = async function handler(req, res) {
  const path = '/' + String((req.query && req.query.path) || '').replace(/^\/+|\/+$/g, '');
  const method = req.method;
  if (!cfg()) return send(res, 503, { error: '서버 설정(Supabase 환경 변수)이 아직 없어요' });
  try {
    if (method === 'GET' && path === '/health') return send(res, 200, { ok: true });

    if (method === 'POST' && (path === '/signup' || path === '/login')) {
      const b = readBody(req, 2000);
      if (!b) return send(res, 400, { error: '요청 형식이 맞지 않아요' });
      const id = String(b.id || '').trim().toLowerCase(), pw = String(b.password || '');
      if (path === '/signup') {
        if (!/^[a-z0-9_]{4,20}$/.test(id)) return send(res, 400, { error: '아이디는 영문 소문자·숫자·밑줄(_)로 4~20자예요' });
        if (pw.length < 8 || pw.length > 64) return send(res, 400, { error: '비밀번호는 8~64자로 적어 주세요' });
        if (pw.toLowerCase() === id) return send(res, 400, { error: '비밀번호를 아이디와 다르게 정해 주세요' });
        const salt = crypto.randomBytes(16);
        try { await db('POST', 'stay_users', '', { id, alg: 'PBKDF2-SHA256', iter: HASH_ITER, salt: salt.toString('base64'), hash: pwHash(pw, salt, HASH_ITER) }, 'return=minimal'); }
        catch (e) { if (e.code === '23505' || e.status === 409) return send(res, 409, { error: '이미 쓰고 있는 아이디예요' }); throw e; }
        return send(res, 200, { ok: true, id, token: await newSession(id) });
      }
      // 로그인: 없는 아이디여도 같은 계산을 해서, 아이디가 있는지 알아내지 못하게 해요
      const rows = /^[a-z0-9_]{4,20}$/.test(id) ? await db('GET', 'stay_users', 'id=' + eq(id) + '&select=id,iter,salt,hash,fail_count,locked_until') : [];
      const u = rows && rows[0];
      if (u && u.fail_count >= 5 && u.locked_until && new Date(u.locked_until) > new Date()) return send(res, 429, { error: '여러 번 틀렸어요. 1분 뒤에 다시 해 주세요' });
      const calc = pwHash(pw, u ? Buffer.from(u.salt, 'base64') : DUMMY_SALT, u ? u.iter : HASH_ITER);
      if (u && same(calc, u.hash)) {
        if (u.fail_count) await db('PATCH', 'stay_users', 'id=' + eq(id), { fail_count: 0, locked_until: null }, 'return=minimal');
        return send(res, 200, { ok: true, id, token: await newSession(id) });
      }
      if (u) await db('PATCH', 'stay_users', 'id=' + eq(id), { fail_count: (u.fail_count || 0) + 1, locked_until: new Date(Date.now() + 60e3).toISOString() }, 'return=minimal');
      return send(res, 401, { error: '아이디 또는 비밀번호가 맞지 않아요' });
    }

    const s = await getSession(req);
    if (!s) return send(res, 401, { error: '로그인이 필요해요' });
    const mine = 'user_id=' + eq(s.id);

    if (method === 'GET' && path === '/me') return send(res, 200, { ok: true, id: s.id });
    if (method === 'POST' && path === '/logout') { await db('DELETE', 'stay_sessions', 'token_hash=' + eq(s.th)); return send(res, 200, { ok: true }); }

    if (method === 'GET' && path === '/records') {
      const rows = await db('GET', 'stay_records', mine + '&select=id,created_at,source,category,conditions,question,items&order=created_at.desc&limit=' + MAX_RECORDS);
      return send(res, 200, { ok: true, records: (rows || []).map(r => view(r, false)) });
    }
    const m = /^\/records\/(r-\d{8}-[0-9a-f]{6})$/.exec(path);
    if (m) {
      const q = mine + '&id=' + eq(m[1]);   // 언제나 '내 아이디' 조건을 함께 걸어요
      if (method === 'GET') {
        const rows = await db('GET', 'stay_records', q + '&select=*');
        return rows && rows.length ? send(res, 200, { ok: true, record: view(rows[0], true) }) : send(res, 404, { error: '기록을 찾을 수 없어요' });
      }
      if (method === 'DELETE') {
        const rows = await db('DELETE', 'stay_records', q, null, 'return=representation');
        return rows && rows.length ? send(res, 200, { ok: true }) : send(res, 404, { error: '기록을 찾을 수 없어요' });
      }
    }
    if (method === 'POST' && path === '/records') {
      const rec = cleanRecord(readBody(req, 20000), s.id);
      if (!rec) return send(res, 400, { error: '저장할 기록이 맞지 않아요' });
      await db('POST', 'stay_records', '', rec, 'return=minimal');
      // 사람마다 최근 100개만 남겨요
      const old = await db('GET', 'stay_records', mine + '&select=id&order=created_at.desc&offset=' + MAX_RECORDS);
      if (old && old.length) await db('DELETE', 'stay_records', mine + '&id=in.(' + old.map(o => o.id).join(',') + ')');
      return send(res, 200, { ok: true, id: rec.id });
    }
    if (method === 'DELETE' && path === '/records') { await db('DELETE', 'stay_records', mine); return send(res, 200, { ok: true }); }
    if (method === 'DELETE' && path === '/account') {   // 표가 연결돼 있어서 세션·기록도 함께 지워져요
      await db('DELETE', 'stay_users', 'id=' + eq(s.id));
      return send(res, 200, { ok: true });
    }
    return send(res, 404, { error: 'not found' });
  } catch (e) {
    console.error('stay api error', e.status || '', e.code || '', e.message);
    return send(res, 500, { error: '서버 오류' });
  }
};
