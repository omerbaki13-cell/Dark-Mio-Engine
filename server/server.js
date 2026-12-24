'use strict';

/**
 * dark-engine-service
 * ------------------------------------------------------------------
 * Dark Mio Engine icin hesap / puan / liderlik servisi.
 *
 * Oyun istemcisinin kullandigi endpointler (geriye donuk uyumlu):
 *   POST /register   { username, password }
 *   POST /login      { username, password }  -> { success, user_id, username, points }
 *   POST /score      { user_id, score, song_name, points?, match_id? }
 *   GET  /leaderboard[?limit=50&raw=1]
 *   GET  /health
 *
 * Yonetim (X-Admin-Key gerekir):
 *   GET    /users?q=&limit=
 *   GET    /users/:id
 *   DELETE /users/:id
 *   POST   /points            { user_id, amount, reason }
 *   GET    /admin/logs?limit=
 *   GET    /admin/summary
 * ------------------------------------------------------------------
 */

const path = require('path');
const crypto = require('crypto');
const express = require('express');
const cors = require('cors');
const bcrypt = require('bcryptjs');

const { createDb } = require('./lib/db');

const PORT = Number(process.env.PORT || 3000);
const HOST = process.env.HOST || '0.0.0.0';

const db = createDb();
const isMemory = db.kind === 'memory';

// ADMIN_KEY yoksa: memory modunda demo anahtari uret, gercek modda yonetim kapali kalir.
let ADMIN_KEY = process.env.ADMIN_KEY || '';
if (!ADMIN_KEY && isMemory) ADMIN_KEY = 'dev-admin-key';

const app = express();
app.disable('x-powered-by');
app.use(cors());
app.use(express.json({ limit: '64kb' }));

/* ---------------------------- yardimcilar ---------------------------- */

const asyncRoute = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);

const bad = (res, code, message) => res.status(code).json({ success: false, error: message });

const USERNAME_RE = /^[A-Za-z0-9_\-]{2,24}$/;

function validateCredentials(username, password) {
  if (typeof username !== 'string' || typeof password !== 'string') return 'username ve password gerekli';
  if (!USERNAME_RE.test(username)) return 'Kullanici adi 2-24 karakter olmali (harf, rakam, _ veya -)';
  if (password.length < 4) return 'Sifre en az 4 karakter olmali';
  return null;
}

// basit hiz siniri (ayni IP, dakikada N istek)
// Oyun trafigi icin ayri ve daha yuksek bir sinir kullaniyoruz: ayni IP
// arkasinda birden fazla oyuncu olabilir (mobil operator NAT'i gibi) ve
// 20/dk siniri mac sonu puanlarinin sessizce dusmesine yol aciyordu.
function makeLimit(max) {
  const hits = new Map(); // her sinirin kendi sayaci var (birbirini etkilemesin)
  return function rateLimit(req, res, next) {
    const ip = req.ip || 'unknown';
    const now = Date.now();
    const item = hits.get(ip) || { count: 0, reset: now + 60_000 };
    if (now > item.reset) {
      item.count = 0;
      item.reset = now + 60_000;
    }
    item.count++;
    hits.set(ip, item);
    if (item.count > max) return bad(res, 429, 'Cok fazla istek, biraz bekleyin');
    next();
  };
}

const authLimit = makeLimit(20); // giris / kayit (deneme saldirisina karsi)
const rateLimit = makeLimit(300); // skor, profil, sync

function safeEqual(a, b) {
  const bufA = Buffer.from(String(a));
  const bufB = Buffer.from(String(b));
  if (bufA.length !== bufB.length) return false;
  return crypto.timingSafeEqual(bufA, bufB);
}

function requireAdmin(req, res, next) {
  if (!ADMIN_KEY) {
    return bad(res, 503, 'Yonetim kapali: ADMIN_KEY ortam degiskeni tanimli degil');
  }
  const header = req.get('x-admin-key') || (req.get('authorization') || '').replace(/^Bearer\s+/i, '');
  if (!header || !safeEqual(header, ADMIN_KEY)) {
    return bad(res, 401, 'Yetkisiz: X-Admin-Key hatali veya eksik');
  }
  next();
}

const publicUser = (u) => (u ? { user_id: u.id, username: u.username, points: Number(u.points || 0) } : null);

/* ------------------------------ saglik ------------------------------ */

app.get('/health', asyncRoute(async (req, res) => {
  const h = await db.health();
  res.json({
    status: h.ok ? 'ok' : 'degraded',
    storage: db.kind,
    admin_enabled: Boolean(ADMIN_KEY),
    time: new Date().toISOString(),
    detail: h.detail,
  });
}));

/* --------------------------- hesap islemleri ------------------------ */

app.post('/register', authLimit, asyncRoute(async (req, res) => {
  const { username, password } = req.body || {};
  const err = validateCredentials(username, password);
  if (err) return bad(res, 400, err);

  const existing = await db.findUserByUsername(username);
  if (existing) return bad(res, 409, 'Bu kullanici adi zaten alinmis');

  const hash = await bcrypt.hash(password, 10);
  try {
    const created = await db.createUser({ username, passwordHash: hash });
    res.status(201).json({ success: true, user_id: created.id, username: created.username, points: 0 });
  } catch (e) {
    if (e.code === 'USER_EXISTS') return bad(res, 409, 'Bu kullanici adi zaten alinmis');
    throw e;
  }
}));

app.post('/login', authLimit, asyncRoute(async (req, res) => {
  const { username, password } = req.body || {};
  if (!username || !password) return bad(res, 400, 'username ve password gerekli');

  const user = await db.findUserByUsername(username);
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');

  const ok = await bcrypt.compare(String(password), String(user.password || ''));
  if (!ok) return bad(res, 401, 'Sifre yanlis');

  res.json({
    success: true,
    user_id: user.id,
    username: user.username,
    points: Number(user.points || 0),
    avatar: user.avatar || null,
  });
}));

/* ------------------------- mac sonu / puan -------------------------- */

// Eski istemci: POST /score { user_id, score, song_name }
// Yeni istemci:  POST /score { user_id, points, match_id, song_name }
// `points` verilmezse `score` puan olarak kullanilir (eski oyun build'i boyle gonderiyor).
app.post('/score', rateLimit, asyncRoute(async (req, res) => {
  const body = req.body || {};
  const userId = Number(body.user_id);
  if (!userId) return bad(res, 400, 'user_id gerekli');

  const rawScore = body.score != null ? Number(body.score) : null;
  let points = body.points != null ? Number(body.points) : rawScore;
  if (body.add_points === false) points = 0;
  if (points == null || Number.isNaN(points)) points = 0;
  if (points < 0) points = 0;
  if (points > 10000) return bad(res, 400, 'points cok buyuk');

  const result = await db.recordMatch({
    userId,
    points,
    score: rawScore != null && rawScore >= 0 ? rawScore : (points || 0),
    songName: body.song_name || null,
    matchId: body.match_id || null,
  });

  if (!result) return bad(res, 404, 'Kullanici bulunamadi');
  res.json({ success: true, points: result.points, added: result.duplicate ? 0 : points, duplicate: Boolean(result.duplicate) });
}));

/* ---------------------------- liderlik ------------------------------ */

app.get('/leaderboard', asyncRoute(async (req, res) => {
  const limit = Math.min(200, Math.max(1, Number(req.query.limit) || 50));

  if (req.query.raw === '1') {
    // Eski istemci formati: { leaderboard: [{score, song_name, created_at, users:{username}}] }
    return res.json({ leaderboard: await db.rawLeaderboard(limit) });
  }

  res.json({ leaderboard: await db.leaderboard(limit), updated_at: new Date().toISOString() });
}));

/* --------------------- mac kaydi arsivi (oyun) --------------------- */

// Oyun, mac kaydini normalde dogrudan Supabase'e yazar. Tablo yoksa
// (PGRST205/404) buraya duser; boylece ekranda "HATA 404" kalmaz.
// Hem Supabase hem sunucu icin ayni govde kullanilir.
app.post(['/matches', '/match-records'], rateLimit, asyncRoute(async (req, res) => {
  const body = req.body || {};
  const matchId = String(body.match_id || body.matchId || '').trim();
  if (!matchId) return bad(res, 400, 'match_id gerekli');

  const result = await db.saveMatchRecord({
    matchId,
    username: body.username || null,
    userId: body.user_id != null ? body.user_id : body.userId,
    song: body.song || null,
    difficulty: body.difficulty || null,
    score: body.score,
    maxCombo: body.max_combo != null ? body.max_combo : body.maxCombo,
    misses: body.misses,
    accuracy: body.accuracy,
    points: body.points,
    botplay: body.botplay,
    infiniteMode: body.infinite_mode != null ? body.infinite_mode : body.infiniteMode,
    practiceMode: body.practice_mode != null ? body.practice_mode : body.practiceMode,
    storyMode: body.story_mode != null ? body.story_mode : body.storyMode,
    playedAt: body.played_at || body.playedAt || null,
  });

  res.json({
    success: true,
    match_id: matchId,
    archived: Boolean(result && result.archived),
    duplicate: Boolean(result && result.duplicate),
    missing_table: Boolean(result && result.missingTable),
    storage: db.kind,
  });
}));

app.get('/matches', rateLimit, asyncRoute(async (req, res) => {
  const limit = Math.min(200, Math.max(1, Number(req.query.limit) || 50));
  res.json({ matches: await db.listMatchRecords(limit) });
}));

/* ------------------------- oyuncu: puan yenileme -------------------- */

// Oyunun "PUANI YENILE" dugmesi ve web "HESABIM" karti icin. Sadece okuma yapar, sifre/hash donmez.
// Kullanim: GET /profile/12   veya   GET /profile?username=baki
app.get('/profile/:id', rateLimit, asyncRoute(async (req, res) => {
  const user = await db.getUser(req.params.id);
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');

  const sinceId = Math.max(0, Number(req.query.since_id || 0));
  const [stats, notifications, daily, quests] = await Promise.all([
    db.userStats(user.id),
    db.listUserNotifications({ userId: user.id, username: user.username, sinceId, limit: 20 }),
    db.getDailyStatus ? db.getDailyStatus(user.id) : Promise.resolve(null),
    db.userQuests ? db.userQuests(user.id, user.username) : Promise.resolve([]),
  ]);
  res.json({
    success: true,
    user_id: user.id,
    username: user.username,
    points: Number(user.points || 0),
    avatar: user.avatar || null,
    songs_played: stats.songs_played || 0,
    best_score: stats.best_score || 0,
    last_played: stats.last_played || null,
    daily,
    quests,
    notifications,
  });
}));

// Kullanici adiyla arama: istemci eski bir user_id tasiyorsa (sunucu degisti)
// dogru kimligi buradan bulur.
app.get('/profile', rateLimit, asyncRoute(async (req, res) => {
  const username = String(req.query.username || '').trim();
  if (!USERNAME_RE.test(username)) return bad(res, 400, 'username gerekli');

  const user = await db.findUserByUsername(username);
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');

  const sinceId = Math.max(0, Number(req.query.since_id || 0));
  const [stats, notifications, daily, quests] = await Promise.all([
    db.userStats(user.id),
    db.listUserNotifications({ userId: user.id, username: user.username, sinceId, limit: 20 }),
    db.getDailyStatus ? db.getDailyStatus(user.id) : Promise.resolve(null),
    db.userQuests ? db.userQuests(user.id, user.username) : Promise.resolve([]),
  ]);
  res.json({
    success: true,
    user_id: user.id,
    username: user.username,
    points: Number(user.points || 0),
    avatar: user.avatar || null,
    songs_played: stats.songs_played || 0,
    best_score: stats.best_score || 0,
    last_played: stats.last_played || null,
    daily,
    quests,
    notifications,
  });
}));


/* ----------------------------- avatar ------------------------------- */

const AVATAR_MAX_BYTES = 300 * 1024;   // 300 KB yeterli (kare, kucuk)
const AVATAR_RE = /^data:image\/(png|jpeg|jpg|webp);base64,[A-Za-z0-9+/=]+$/;

// Profil fotografi guncelle. Web sitesi yukler, oyun isim yaninda kare gosterir.
app.post('/avatar', authLimit, asyncRoute(async (req, res) => {
  const body = req.body || {};
  const username = String(body.username || '').trim();
  const password = body.password != null ? String(body.password) : null;
  const avatar = body.avatar != null ? String(body.avatar) : null;

  if (!USERNAME_RE.test(username)) return bad(res, 400, 'username gerekli');

  const user = await db.findUserByUsername(username);
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');

  // Sifre zorunlu: baskasi senin avatarini degistiremesin
  if (!password) return bad(res, 400, 'sifre gerekli');
  const ok = await bcrypt.compare(password, String(user.password || ''));
  if (!ok) return bad(res, 401, 'Sifre yanlis');

  if (avatar == null) {
    await db.setAvatar(user.id, null);
    return res.json({ success: true, avatar: null });
  }

  if (!AVATAR_RE.test(avatar)) return bad(res, 400, 'Gecersiz resim (png/jpeg/webp base64 olmali)');
  if (avatar.length > AVATAR_MAX_BYTES * 1.4) return bad(res, 413, 'Resim cok buyuk (en fazla 300 KB)');

  await db.setAvatar(user.id, avatar);
  res.json({ success: true, avatar });
}));

// Avatar okuma (oyun ve site kullanir)
app.get('/avatar', rateLimit, asyncRoute(async (req, res) => {
  const username = String(req.query.username || '').trim();
  if (!USERNAME_RE.test(username)) return bad(res, 400, 'username gerekli');

  const user = await db.findUserByUsername(username);
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');
  res.json({ success: true, username: user.username, avatar: user.avatar || null });
}));

// Gunluk giris odulu (streak) alma ucu
app.post('/daily-claim', authLimit, asyncRoute(async (req, res) => {
  const body = req.body || {};
  const username = String(body.username || '').trim();
  const password = body.password != null ? String(body.password) : null;
  let user = null;

  if (username) {
    user = await db.findUserByUsername(username);
  } else if (body.user_id) {
    user = await db.getUser(body.user_id);
  }
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');

  // Sifre gonderildiyse dogrula (web uzerinden guvenli gunluk odul alma)
  if (password != null && password.length > 0) {
    const ok = await bcrypt.compare(password, String(user.password || ''));
    if (!ok) return bad(res, 401, 'Sifre yanlis');
  }

  const claimed = await db.claimDailyReward(user.id);
  if (!claimed) return bad(res, 404, 'Kullanici bulunamadi');

  if (!claimed.already_claimed && claimed.reward > 0) {
    await db.logAction({
      action: 'add_points',
      target_user_id: user.id,
      target_username: user.username,
      amount: claimed.reward,
      reason: `Günlük giriş ödülü (${claimed.streak}. gün serisi)`,
      admin_ip: 'daily-reward',
    });
  }

  res.json({
    success: true,
    user_id: user.id,
    username: user.username,
    ...claimed,
  });
}));

// Oyuncunun admin tarafindan gonderilen puan / mesaj bildirimlerini cektigi uc
app.get('/notifications', rateLimit, asyncRoute(async (req, res) => {
  const username = String(req.query.username || '').trim();
  const userId = req.query.user_id != null ? Number(req.query.user_id) : null;
  const sinceId = Math.max(0, Number(req.query.since_id || 0));
  const limit = Math.min(50, Math.max(1, Number(req.query.limit) || 20));

  if (!username && !userId) return bad(res, 400, 'username veya user_id gerekli');

  let user = null;
  if (username && USERNAME_RE.test(username)) user = await db.findUserByUsername(username);
  else if (userId) user = await db.getUser(userId);

  const notifications = await db.listUserNotifications({
    userId: user ? user.id : userId,
    username: user ? user.username : username,
    sinceId,
    limit,
  });

  res.json({
    success: true,
    points: user ? Number(user.points || 0) : null,
    user_id: user ? user.id : userId,
    username: user ? user.username : username,
    notifications,
  });
}));

// Yerel puan sunucudan yuksek kaldiysa (istekler ulasmadiysa) aradaki farki
// tasir. Sadece YUKARI yazar; puan asla azalmaz.
// Not: bu oyun istemci tabanli puan kullaniyor, /score de istemciden gelen
// puan degerini kabul ediyor; bu uc yeni bir yetki genisligi getirmiyor.
app.post('/sync', rateLimit, asyncRoute(async (req, res) => {
  const body = req.body || {};
  const user = await db.getUser(body.user_id);
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');

  const points = Number(body.points);
  if (!Number.isFinite(points) || points < 0) return bad(res, 400, 'points gerekli');
  if (points > 1000000) return bad(res, 400, 'points cok buyuk');

  const before = Number(user.points || 0);
  if (points <= before) {
    return res.json({ success: true, points: before, added: 0, user_id: user.id });
  }

  const next = await db.addPoints(user.id, points - before);
  if (next == null) return bad(res, 404, 'Kullanici bulunamadi');

  res.json({ success: true, points: next, added: points - before, user_id: user.id });
}));

/* ------------------------- yonetim: kullanicilar -------------------- */

app.get('/users', requireAdmin, asyncRoute(async (req, res) => {
  const limit = Math.min(100, Math.max(1, Number(req.query.limit) || 20));
  const users = await db.listUsers(String(req.query.q || '').trim(), limit);
  res.json({ users: users.map(publicUser) });
}));

app.get('/users/:id', requireAdmin, asyncRoute(async (req, res) => {
  const user = await db.getUser(req.params.id);
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');
  const stats = await db.userStats(req.params.id);
  res.json({ user: { ...publicUser(user), created_at: user.created_at, ...stats } });
}));

app.delete('/users/:id', requireAdmin, asyncRoute(async (req, res) => {
  const user = await db.getUser(req.params.id);
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');

  const ok = await db.deleteUser(user.id);
  if (!ok) return bad(res, 404, 'Kullanici bulunamadi');

  await db.logAction({
    action: 'delete_user',
    target_user_id: user.id,
    target_username: user.username,
    amount: null,
    reason: String((req.body && req.body.reason) || 'panelden silindi'),
    admin_ip: req.ip,
  });

  res.json({ success: true, deleted_user_id: user.id, username: user.username });
}));

/* --------------------------- yonetim: puan & mesaj ------------------ */

async function applyPoints(req, res, userId) {
  const body = req.body || {};
  const rawAmount = body.amount != null ? Number(body.amount) : 0;
  const message = String(body.reason != null ? body.reason : (body.message || '')).trim().slice(0, 200) || null;

  if (!Number.isFinite(rawAmount)) return bad(res, 400, 'amount gecersiz sayi');
  if (rawAmount === 0 && !message) {
    return bad(res, 400, 'Puan eklemeden bildirim gondermek icin bir mesaj yazin');
  }
  if (Math.abs(rawAmount) > 100000) return bad(res, 400, 'amount cok buyuk');

  const user = await db.getUser(userId);
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');

  let next = Number(user.points || 0);
  let action = 'send_message';

  if (rawAmount !== 0) {
    next = await db.addPoints(user.id, rawAmount);
    if (next == null) return bad(res, 404, 'Kullanici bulunamadi');
    action = rawAmount > 0 ? 'add_points' : 'remove_points';
  }

  const logRow = await db.logAction({
    action,
    target_user_id: user.id,
    target_username: user.username,
    amount: rawAmount,
    reason: message,
    admin_ip: req.ip,
  });

  res.json({
    success: true,
    user_id: user.id,
    username: user.username,
    points: next,
    change: rawAmount,
    message,
    action,
    notification_id: logRow && logRow.id ? logRow.id : null,
  });
}

async function sendAdminMessage(req, res, userId) {
  const body = req.body || {};
  const message = String(body.message != null ? body.message : (body.reason || '')).trim().slice(0, 200);
  if (!message) return bad(res, 400, 'Mesaj metni gerekli');

  let user = null;
  if (userId != null) user = await db.getUser(userId);
  else if (body.username) user = await db.findUserByUsername(String(body.username).trim());
  if (!user) return bad(res, 404, 'Kullanici bulunamadi');

  const logRow = await db.logAction({
    action: 'send_message',
    target_user_id: user.id,
    target_username: user.username,
    amount: 0,
    reason: message,
    admin_ip: req.ip,
  });

  res.json({
    success: true,
    user_id: user.id,
    username: user.username,
    points: Number(user.points || 0),
    change: 0,
    message,
    action: 'send_message',
    notification_id: logRow && logRow.id ? logRow.id : null,
  });
}

app.post('/points', requireAdmin, asyncRoute((req, res) => applyPoints(req, res, (req.body || {}).user_id)));
app.post('/users/:id/points', requireAdmin, asyncRoute((req, res) => applyPoints(req, res, req.params.id)));
app.post('/admin/message', requireAdmin, asyncRoute((req, res) => sendAdminMessage(req, res, (req.body || {}).user_id)));
app.post('/users/:id/message', requireAdmin, asyncRoute((req, res) => sendAdminMessage(req, res, req.params.id)));

/* --------------------------- yonetim: loglar ------------------------ */

app.get('/admin/logs', requireAdmin, asyncRoute(async (req, res) => {
  const limit = Math.min(200, Math.max(1, Number(req.query.limit) || 50));
  res.json({ logs: await db.listLogs(limit) });
}));

app.get('/admin/summary', requireAdmin, asyncRoute(async (req, res) => {
  const users = await db.listUsers('', 100);
  const board = await db.leaderboard(1000);
  const totalPoints = board.reduce((sum, r) => sum + Number(r.points || 0), 0);
  res.json({
    success: true,
    storage: db.kind,
    users: users.length,
    total_points: totalPoints,
    top_user: board[0] || null,
  });
}));

/* ------------------------- statik dosyalar --------------------------- */
// DIKKAT: API rotalarindan SONRA gelmeli, yoksa /leaderboard istegi
// leaderboard.html dosyasini dondurur.
// /leaderboard ve /users API'dir; sayfalar /board ve /panel adreslerinde.
app.get(['/board', '/panel'], (req, res) => {
  res.sendFile(path.join(__dirname, 'web', req.path === '/board' ? 'leaderboard.html' : 'admin.html'));
});
app.use(express.static(path.join(__dirname, 'web'), { extensions: ['html'], index: ['index.html'] }));

/* ------------------------- ONLINE ODA SISTEMI ----------------------- */
/*
 * Arkadas maclari: oda kodu (6 hane) ile eslesme.
 * Tum durum surec icinde (RAM) tutulur; sunucu yeniden baslarsa odalar duser.
 * Oyun karesini BLOKLAMAMAK icin istemci bu cagrilari ayri thread'de yapar.
 *
 *   POST /room                { user }              -> { code }
 *   POST /room/:code/join     { user }              -> { ok, host }
 *   POST /room/:code/start    { user }              -> { ok, start_at }
 *   POST /room/:code/score    { user, score, misses, done }
 *   POST /room/:code/leave    { user }
 *   GET  /room/:code                                -> oda durumu
 */

const rooms = new Map();
const ROOM_TTL_MS = 2 * 60 * 60 * 1000; // 2 saat

function roomCode() {
  let code;
  let guard = 0;
  do {
    code = String(Math.floor(100000 + Math.random() * 900000));
    guard += 1;
  } while (rooms.has(code) && guard < 50);
  return code;
}

function newRoom(host) {
  return {
    code: null,
    host,
    guest: null,
    host_score: 0,
    guest_score: 0,
    host_misses: 0,
    guest_misses: 0,
    start_at: null,
    song: null,
    diff: 0,
    host_char: null,
    guest_char: null,
    host_ready: false,
    guest_ready: false,
    finished: false,
    winner: null,
    created: Date.now(),
    updated: Date.now(),
  };
}

function roomView(r) {
  return {
    code: r.code,
    host: r.host,
    guest: r.guest,
    host_score: r.host_score,
    guest_score: r.guest_score,
    start_at: r.start_at,
    song: r.song,
    diff: r.diff,
    host_char: r.host_char,
    guest_char: r.guest_char,
    host_ready: r.host_ready,
    guest_ready: r.guest_ready,
    finished: r.finished,
    winner: r.winner,
  };
}

// Eski odalari temizle (her istekte hafif bir supurme)
function sweepRooms() {
  const now = Date.now();
  for (const [code, r] of rooms) {
    if (now - r.updated > ROOM_TTL_MS || now - r.created > ROOM_TTL_MS) rooms.delete(code);
  }
}

app.post('/room', rateLimit, asyncRoute(async (req, res) => {
  sweepRooms();
  const user = String((req.body || {}).user || '').slice(0, 24);
  if (!user) return bad(res, 400, 'user gerekli');

  const r = newRoom(user);
  r.code = roomCode();
  rooms.set(r.code, r);
  res.json({ success: true, code: r.code });
}));

app.post('/room/:code/join', rateLimit, asyncRoute(async (req, res) => {
  const code = String(req.params.code || '');
  const user = String((req.body || {}).user || '').slice(0, 24);
  const r = rooms.get(code);
  if (!r) return bad(res, 404, 'Oda bulunamadi');
  if (!user) return bad(res, 400, 'user gerekli');
  if (r.host === user) return res.json({ success: true, ok: true, host: r.host, self: true });

  r.guest = user;
  r.updated = Date.now();
  res.json({ success: true, ok: true, host: r.host });
}));

app.post('/room/:code/start', rateLimit, asyncRoute(async (req, res) => {
  const code = String(req.params.code || '');
  const r = rooms.get(code);
  if (!r) return bad(res, 404, 'Oda bulunamadi');
  if (!r.guest) return bad(res, 400, 'Rakip henuz katilmadi');

  // Iki taraf da AYNI zamani alir: 3 saniye sonra basla.
  if (!r.start_at) r.start_at = Date.now() + 3000;
  r.updated = Date.now();
  res.json({ success: true, ok: true, start_at: r.start_at });
}));

app.post('/room/:code/score', rateLimit, asyncRoute(async (req, res) => {
  const code = String(req.params.code || '');
  const body = req.body || {};
  const user = String(body.user || '').slice(0, 24);
  const score = Math.max(0, Math.min(99999999, Number(body.score) || 0));
  const misses = Math.max(0, Math.min(99999, Number(body.misses) || 0));
  const done = body.done === true;

  const r = rooms.get(code);
  if (!r) return bad(res, 404, 'Oda bulunamadi');

  if (user === r.host) {
    r.host_score = score;
    r.host_misses = misses;
  } else if (user === r.guest) {
    r.guest_score = score;
    r.guest_misses = misses;
  } else {
    return bad(res, 403, 'Bu odada degilsin');
  }

  if (done && r.guest && (r.host_score > 0 || r.guest_score > 0)) {
    r.finished = r.host_score !== r.guest_score;
    r.winner = r.host_score > r.guest_score ? r.host : r.guest_score > r.host_score ? r.guest : null;
  }

  r.updated = Date.now();
  res.json({ success: true, ok: true });
}));

/*
 * Kurulum: secilen sarki + zorluk sunucuda tutulur ki IKI TARAF AYNI
 * sarkiyi oynasin. onceki surumde her cihaz kendi sarkisini seciyordu.
 */
app.post('/room/:code/config', rateLimit, asyncRoute(async (req, res) => {
  const code = String(req.params.code || '');
  const body = req.body || {};
  const user = String(body.user || '').slice(0, 24);
  const r = rooms.get(code);
  if (!r) return bad(res, 404, 'Oda bulunamadi');
  if (user !== r.host && user !== r.guest) return bad(res, 403, 'Bu odada degilsin');

  // SARKI/ZORLUK: SADECE ODAYI KURAN belirler.
  // Konuk gonderirse YOK SAYILIR (kullanici: "ayarlari sadece odayi kuran
  // ayarlayabilsin"). Konuk yalnizca kendi karakterini bildirebilir.
  if (user === r.host && body.song) {
    r.song = String(body.song).slice(0, 64);
    r.diff = Math.max(0, Math.min(9, Number(body.diff) || 0));
  }
  if (user !== r.host && body.song) {
    // sessizce yok say, ama teshis icin log
    if (process.env.DEBUG_ROOMS) console.log('[room] konuk sarki gondermeye calisti:', user);
  }
  // Her oyuncu KENDI karakterini bildirir; rakip onu SOL tarafta gorur.
  // Boylece biri BF biri rakip olur ve birbirlerine karsi oynarlar.
  if (body.character) {
    const ch = String(body.character).slice(0, 32);
    if (user === r.host) r.host_char = ch;
    else r.guest_char = ch;
  }
  r.updated = Date.now();
  res.json({ success: true, ok: true, song: r.song, diff: r.diff, host_char: r.host_char, guest_char: r.guest_char });
}));

/*
 * Hazir isareti. IKISI DE hazir olunca mac baslar (start_at verilir).
 */
app.post('/room/:code/ready', rateLimit, asyncRoute(async (req, res) => {
  const code = String(req.params.code || '');
  const body = req.body || {};
  const user = String(body.user || '').slice(0, 24);
  const isReady = body.ready !== false;
  const r = rooms.get(code);
  if (!r) return bad(res, 404, 'Oda bulunamadi');
  if (user === r.host) r.host_ready = isReady;
  else if (user === r.guest) r.guest_ready = isReady;
  else return bad(res, 403, 'Bu odada degilsin');

  // DIKKAT: Burada "sarki yok" diye 400 DONMEK yanlisti. Hazir bayragi
  // yukarida ZATEN kaydedilmis oluyordu; konuk host'tan once HAZIRIM'a
  // basinca istemci hata goruyor, hazir SAYILMIYOR ve mac hic baslamiyordu
  // (kullanici: "bir cihazda baslio digerinde bekleniyordu").
  // Artik hazir her zaman kaydedilir; sarki yoksa start_at verilmez,
  // sarki secilince bir sonraki hazir cagrisinda baslar.
  if (!r.song) {
    return res.json({
      success: true, ok: true, waiting_song: true,
      start_at: null, song: null, diff: 0,
      both_ready: false,
      host_ready: r.host_ready, guest_ready: r.guest_ready,
    });
  }

  if (r.host_ready && r.guest_ready && !r.start_at) r.start_at = Date.now() + 3000;
  r.updated = Date.now();
  res.json({
    success: true,
    ok: true,
    start_at: r.start_at,
    song: r.song,
    diff: r.diff,
    both_ready: r.host_ready && r.guest_ready,
  });
}));

app.post('/room/:code/leave', rateLimit, asyncRoute(async (req, res) => {
  const code = String(req.params.code || '');
  const user = String((req.body || {}).user || '').slice(0, 24);
  const r = rooms.get(code);
  if (r) {
    if (user === r.host) rooms.delete(code);
    else {
      r.guest = null;
      r.guest_score = 0;
      r.updated = Date.now();
    }
  }
  res.json({ success: true, ok: true });
}));

app.get('/room/:code', rateLimit, asyncRoute(async (req, res) => {
  const r = rooms.get(String(req.params.code || ''));
  if (!r) return bad(res, 404, 'Oda bulunamadi');
  res.json({ success: true, ...roomView(r) });
}));

/* ----------------------------- hata yakalama ------------------------ */

app.use((req, res) => bad(res, 404, 'Endpoint bulunamadi: ' + req.method + ' ' + req.path));

// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  console.error('[server] hata:', err);
  const message = err && err.message ? err.message : 'Sunucu hatasi';
  bad(res, 500, message);
});

db.init()
  .catch((e) => console.warn('[db] init uyarisi:', e.message))
  .finally(() => {
    app.listen(PORT, HOST, () => {
      console.log(`dark-engine-service http://${HOST}:${PORT} (storage: ${db.kind})`);
      if (isMemory) {
        console.log('UYARI: Supabase anahtarlari yok, DEMO (memory) modunda calisiyor.');
        console.log(`Yonetim paneli icin ADMIN_KEY: ${ADMIN_KEY}`);
      } else if (!process.env.ADMIN_KEY) {
        console.log('UYARI: ADMIN_KEY tanimli degil, yonetim endpointleri kapali.');
      }
    });
  });

module.exports = app;
