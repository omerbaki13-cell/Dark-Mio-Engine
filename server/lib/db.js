'use strict';

/**
 * Veri katmani.
 *
 * Iki uygulamasi var:
 *   - supabase : SUPABASE_URL + SUPABASE_SERVICE_ROLE_KEY tanimliysa kullanilir (production)
 *   - memory   : anahtarlar yoksa devreye girer (yerel gelistirme / demo)
 *
 * Arayuz (hepsi async):
 *   init(), health(), findUserByUsername(), createUser(), getUser(),
 *   listUsers(), deleteUser(), addPoints(), recordMatch(), leaderboard(),
 *   rawLeaderboard(), userStats(), logAction(), listLogs()
 */

/* ------------------------------------------------------------------ */
/* MEMORY (demo / test)                                               */
/* ------------------------------------------------------------------ */

function createMemoryDb() {
  const now = () => new Date().toISOString();
  const todayStr = () => new Date().toISOString().slice(0, 10);
  const yesterdayStr = () => {
    const d = new Date();
    d.setUTCDate(d.getUTCDate() - 1);
    return d.toISOString().slice(0, 10);
  };
  const users = new Map(); // id -> {id, username, password, points, daily_streak, last_daily_claim, created_at}
  const scores = []; // {id, user_id, score, song_name, created_at}
  const matches = new Map(); // match_id -> {user_id, points}
  const logs = []; // admin islem gecmisi
  const matchArchive = []; // mac kaydi arsivi (match_records kopyasi)
  let userSeq = 1;
  let scoreSeq = 1;
  let logSeq = 1;

  // Demo kullanicilari (hepsinin sifresi: 1234)
  const seed = [
    ['baki', 40],
    ['mio', 25],
    ['player1', 12],
    ['test', 3],
  ];
  for (const [name, pts] of seed) {
    const id = userSeq++;
    users.set(id, {
      id,
      username: name,
      password: '$2a$10$oUq4zloWlPf8IeO2Oe.z4.bJXc74dhnL/bVb0IRv.bRKdm7yH347K',
      points: pts,
      daily_streak: 0,
      last_daily_claim: null,
      created_at: now(),
    });
  }

  const findByName = (username) =>
    [...users.values()].find(
      (u) => String(u.username).toLowerCase() === String(username).toLowerCase()
    );

  return {
    kind: 'memory',
    async init() {},

    async health() {
      return { ok: true, detail: { users: users.size, scores: scores.length } };
    },

    async findUserByUsername(username) {
      const u = findByName(username);
      return u ? { ...u } : null;
    },

    async setAvatar(userId, avatar) {
      const u = [...users.values()].find((x) => Number(x.id) === Number(userId));
      if (!u) return null;
      u.avatar = avatar;
      return { id: u.id, avatar: avatar };
    },

    async createUser({ username, passwordHash }) {
      if (findByName(username)) {
        const err = new Error('Bu kullanici adi zaten alinmis');
        err.code = 'USER_EXISTS';
        throw err;
      }
      const id = userSeq++;
      const user = { id, username, password: passwordHash, points: 0, created_at: now() };
      users.set(id, user);
      return { id, username, points: user.points };
    },

    async getUser(id) {
      const u = users.get(Number(id));
      return u ? { ...u } : null;
    },

    async listUsers(q, limit = 20) {
      const needle = String(q || '').toLowerCase();
      return [...users.values()]
        .filter((u) => !needle || String(u.username).toLowerCase().includes(needle))
        .sort((a, b) => b.points - a.points)
        .slice(0, limit)
        .map((u) => ({ id: u.id, username: u.username, points: u.points, created_at: u.created_at }));
    },

    async deleteUser(id) {
      const uid = Number(id);
      if (!users.has(uid)) return false;
      users.delete(uid);
      for (let i = scores.length - 1; i >= 0; i--) if (scores[i].user_id === uid) scores.splice(i, 1);
      for (const [key, m] of matches) if (m.user_id === uid) matches.delete(key);
      return true;
    },

    async addPoints(id, amount) {
      const uid = Number(id);
      const u = users.get(uid);
      if (!u) return null;
      u.points = Math.max(0, Number(u.points || 0) + Number(amount || 0));
      return u.points;
    },

    async recordMatch({ userId, points, score, songName, matchId }) {
      const uid = Number(userId);
      if (!users.has(uid)) return null;

      if (matchId && matches.has(matchId)) return { duplicate: true, points: users.get(uid).points };
      if (matchId) matches.set(matchId, { user_id: uid, points: Number(points || 0) });

      if (score != null) {
        scores.push({
          id: scoreSeq++,
          user_id: uid,
          score: Number(score),
          song_name: songName || null,
          created_at: now(),
        });
      }
      const u = users.get(uid);
      if (Number(points || 0) > 0) u.points = Math.max(0, u.points + Number(points));
      return { duplicate: false, points: u.points };
    },

    async userStats(id) {
      const uid = Number(id);
      const mine = scores.filter((s) => s.user_id === uid);
      return {
        songs_played: mine.length,
        best_score: mine.length ? Math.max(...mine.map((s) => s.score)) : 0,
        last_played: mine.length ? mine[mine.length - 1].created_at : null,
      };
    },

    async leaderboard(limit = 50) {
      const rows = [];
      for (const u of users.values()) {
        const mine = scores.filter((s) => s.user_id === u.id);
        rows.push({
          user_id: u.id,
          username: u.username,
          points: u.points,
          songs_played: mine.length,
          best_score: mine.length ? Math.max(...mine.map((s) => s.score)) : 0,
          last_played: mine.length ? mine[mine.length - 1].created_at : null,
        });
      }
      rows.sort((a, b) => b.points - a.points || String(a.username).localeCompare(String(b.username)));
      return rows.slice(0, limit).map((r, i) => ({ rank: i + 1, ...r }));
    },

    async rawLeaderboard(limit = 50) {
      return scores
        .slice()
        .sort((a, b) => b.score - a.score)
        .slice(0, limit)
        .map((s) => ({
          score: s.score,
          song_name: s.song_name,
          created_at: s.created_at,
          users: { username: (users.get(s.user_id) || {}).username || 'bilinmeyen' },
        }));
    },

    /**
     * Mac kaydi arsivi (oyunun Supabase'e dogrudan yazabildigi tablonun
     * sunucu tarafi kopyasi). match_records tablosu yoksa bellege yazilir.
     */
    async saveMatchRecord(rec) {
      if (matchArchive.some((m) => m.match_id === rec.matchId)) {
        return { archived: true, duplicate: true, storage: 'memory' };
      }
      matchArchive.unshift({
        match_id: rec.matchId,
        username: rec.username || null,
        user_id: rec.userId != null ? Number(rec.userId) : null,
        song: rec.song || null,
        difficulty: rec.difficulty || null,
        score: Number(rec.score) || 0,
        max_combo: Number(rec.maxCombo) || 0,
        misses: Number(rec.misses) || 0,
        accuracy: rec.accuracy != null ? Number(rec.accuracy) : null,
        points: Number(rec.points) || 0,
        played_at: rec.playedAt || null,
        created_at: now(),
      });
      while (matchArchive.length > 500) matchArchive.pop();
      return { archived: true, storage: 'memory' };
    },

    async listMatchRecords(limit = 50) {
      return matchArchive.slice(0, Math.min(200, limit));
    },

    async logAction(entry) {
      const item = { id: logSeq++, created_at: now(), ...entry };
      logs.unshift(item);
      while (logs.length > 500) logs.pop();
      return item;
    },

    async listLogs(limit = 50) {
      return logs.slice(0, limit);
    },

    async getDailyStatus(userId) {
      const u = users.get(Number(userId));
      if (!u) return null;
      const today = todayStr();
      const yesterday = yesterdayStr();
      const last = u.last_daily_claim || null;
      const claimedToday = last === today;
      const currentStreak = last === today
        ? Number(u.daily_streak || 1)
        : (last === yesterday ? Number(u.daily_streak || 0) : 0);
      const nextStreak = claimedToday ? currentStreak : ((currentStreak % 7) + 1);
      const rewardTable = [5, 7, 10, 12, 15, 20, 35];
      const nextReward = rewardTable[(nextStreak - 1) % rewardTable.length];
      return {
        can_claim: !claimedToday,
        claimed_today: claimedToday,
        streak: currentStreak,
        next_streak: nextStreak,
        next_reward: nextReward,
        last_claim: last,
        reward_table: rewardTable,
      };
    },

    async claimDailyReward(userId) {
      const u = users.get(Number(userId));
      if (!u) return null;
      const today = todayStr();
      const yesterday = yesterdayStr();
      if (u.last_daily_claim === today) {
        return {
          already_claimed: true,
          streak: Number(u.daily_streak || 1),
          reward: 0,
          points: Number(u.points || 0),
          last_claim: u.last_daily_claim,
        };
      }
      const prevStreak = u.last_daily_claim === yesterday ? Number(u.daily_streak || 0) : 0;
      const nextStreak = (prevStreak % 7) + 1;
      const rewardTable = [5, 7, 10, 12, 15, 20, 35];
      const reward = rewardTable[(nextStreak - 1) % rewardTable.length];
      u.daily_streak = nextStreak;
      u.last_daily_claim = today;
      u.points = Math.max(0, Number(u.points || 0) + reward);
      return {
        already_claimed: false,
        streak: nextStreak,
        reward,
        points: u.points,
        last_claim: today,
      };
    },

    async userQuests(userId, username) {
      const uid = Number(userId);
      const uname = username ? String(username).toLowerCase() : '';
      const today = todayStr();
      const todayScores = scores.filter(
        (s) => s.user_id === uid && String(s.created_at || '').slice(0, 10) === today
      );
      const todayMatches = matchArchive.filter((m) => {
        const sameUser = (m.user_id && Number(m.user_id) === uid) ||
          (uname && String(m.username || '').toLowerCase() === uname);
        const day = String(m.created_at || m.played_at || '').slice(0, 10);
        return sameUser && day === today;
      });
      const songsToday = Math.max(todayScores.length, todayMatches.length);
      const highAccToday = todayMatches.filter((m) => Number(m.accuracy || 0) >= 90).length;
      const fullComboToday = todayMatches.filter((m) => Number(m.misses || 0) === 0 && Number(m.max_combo || 0) >= 20).length;
      const bestComboToday = todayMatches.reduce((mx, m) => Math.max(mx, Number(m.max_combo || 0)), 0);

      return [
        {
          id: 'daily_play_3',
          title: 'Bugün 3 şarkı tamamla',
          progress: Math.min(3, songsToday),
          goal: 3,
          reward: 10,
          completed: songsToday >= 3,
        },
        {
          id: 'daily_acc_90',
          title: '%90+ doğrulukla 1 maç bitir',
          progress: Math.min(1, highAccToday),
          goal: 1,
          reward: 15,
          completed: highAccToday >= 1,
        },
        {
          id: 'daily_fc_1',
          title: 'Hiç Miss yapmadan (FC) 1 şarkı bitir',
          progress: Math.min(1, fullComboToday),
          goal: 1,
          reward: 20,
          completed: fullComboToday >= 1,
        },
        {
          id: 'daily_combo_100',
          title: 'Tek maçta 100+ komboya ulaş',
          progress: Math.min(100, bestComboToday),
          goal: 100,
          reward: 15,
          completed: bestComboToday >= 100,
        },
      ];
    },

    async listUserNotifications({ userId, username, sinceId = 0, limit = 25 }) {
      const uid = userId != null ? Number(userId) : null;
      const uname = username ? String(username).toLowerCase() : null;
      const allowed = new Set(['add_points', 'remove_points', 'send_message']);

      return logs
        .filter((l) => {
          if (!allowed.has(l.action)) return false;
          if (sinceId > 0 && Number(l.id || 0) <= sinceId) return false;
          if (uname && String(l.target_username || '').toLowerCase() === uname) return true;
          if (uid && Number(l.target_user_id) === uid) return true;
          return false;
        })
        .slice(0, Math.min(100, limit))
        .map((l) => ({
          id: l.id,
          action: l.action,
          target_user_id: l.target_user_id,
          target_username: l.target_username,
          amount: l.amount != null ? Number(l.amount) : 0,
          reason: l.reason || null,
          created_at: l.created_at,
        }));
    },
  };
}

/* ------------------------------------------------------------------ */
/* SUPABASE                                                           */
/* ------------------------------------------------------------------ */

function createSupabaseDb(url, serviceKey) {
  const { createClient } = require('@supabase/supabase-js');
  const supabase = createClient(url, serviceKey, { auth: { persistSession: false } });

  let pointsColumn = true; // users.points var mi? (migration calistirilmadiysa false olur)

  const isMissingColumn = (error) => {
    if (!error) return false;
    const msg = String(error.message || '');
    return error.code === '42703' || /column .* does not exist/i.test(msg);
  };

  const mapUser = (u) => ({
    id: u.id,
    username: u.username,
    points: pointsColumn ? Number(u.points || 0) : 0,
    created_at: u.created_at,
  });

  async function selectUsers(columns, apply) {
    let query = supabase.from('users').select(columns);
    if (apply) query = apply(query);
    const res = await query;
    if (res.error && isMissingColumn(res.error) && pointsColumn) {
      // points kolonu yok -> onsuz tekrar dene
      pointsColumn = false;
      return selectUsers(columns.replace(/,\s*points/, ''), apply);
    }
    return res;
  }

  return {
    kind: 'supabase',
    async init() {
      const res = await selectUsers('id, username, points, created_at', (q) => q.limit(1));
      if (res.error && !isMissingColumn(res.error)) {
        // tablo hic yok olabilir; loglayip devam ediyoruz (health gosterecek)
        console.warn('[db] Supabase uyarisi:', res.error.message);
      }
    },

    async health() {
      const res = await selectUsers('id, username, points', (q) => q.limit(1));

      // Servisin ihtiyac duydugu tablolar gercekten var mi?
      // (Supabase'de SQL calistirilmadiysa burada gorunur.)
      const required = ['users', 'scores', 'matches', 'admin_logs'];
      const missing = [];
      await Promise.all(required.map(async (table) => {
        const r = await supabase.from(table).select('*', { head: true, count: 'exact' }).limit(1);
        if (r.error) {
          const msg = String(r.error.message || '');
          if (r.error.code === 'PGRST205' || /could not find the table|does not exist/i.test(msg)) {
            missing.push(table);
          }
        }
      }));

      return {
        ok: !res.error,
        detail: {
          points_column: pointsColumn,
          missing_tables: missing.sort(),
          setup_hint: missing.length
            ? 'Supabase > SQL Editor: server/supabase/migration.sql calistir'
            : null,
          error: res.error ? res.error.message : null,
        },
      };
    },

    async setAvatar(userId, avatar) {
      const res = await supabase.from('users')
        .update({ avatar: avatar })
        .eq('id', Number(userId))
        .select('id, avatar')
        .maybeSingle();
      if (res.error) {
        // avatar sutunu yoksa (eski kurulum) build kirilmasin, sessizce gec
        if (String(res.error.message || '').indexOf('avatar') !== -1) return null;
        throw new Error(res.error.message);
      }
      return res.data;
    },

    async findUserByUsername(username) {
      const res = await selectUsers('*', (q) => q.eq('username', username).limit(1));
      if (res.error) throw new Error(res.error.message);
      const row = (res.data || [])[0];
      return row ? { ...row, points: pointsColumn ? Number(row.points || 0) : 0 } : null;
    },

    async createUser({ username, passwordHash }) {
      const payload = { username, password: passwordHash };
      if (pointsColumn) payload.points = 0;
      const res = await supabase.from('users').insert(payload).select('id, username').maybeSingle();
      if (res.error) {
        if (res.error.code === '23505') {
          const err = new Error('Bu kullanici adi zaten alinmis');
          err.code = 'USER_EXISTS';
          throw err;
        }
        throw new Error(res.error.message);
      }
      return res.data;
    },

    async getUser(id) {
      const res = await selectUsers('*', (q) => q.eq('id', Number(id)).limit(1));
      if (res.error) throw new Error(res.error.message);
      const row = (res.data || [])[0];
      return row ? mapUser(row) : null;
    },

    async listUsers(q, limit = 20) {
      const apply = (query) => {
        let out = query.order(pointsColumn ? 'points' : 'username', { ascending: false }).limit(limit);
        if (q) out = out.ilike('username', `%${q}%`);
        return out;
      };
      const res = await selectUsers('id, username, points, created_at', apply);
      if (res.error) throw new Error(res.error.message);
      return (res.data || []).map(mapUser);
    },

    async deleteUser(id) {
      const uid = Number(id);
      await supabase.from('scores').delete().eq('user_id', uid);
      await supabase.from('matches').delete().eq('user_id', uid);
      const res = await supabase.from('users').delete().eq('id', uid);
      if (res.error) throw new Error(res.error.message);
      return true;
    },

    async addPoints(id, amount) {
      const uid = Number(id);
      if (!pointsColumn) {
        throw new Error('users.points kolonu yok. supabase/migration.sql dosyasini calistir.');
      }
      const cur = await this.getUser(uid);
      if (!cur) return null;
      const next = Math.max(0, Number(cur.points || 0) + Number(amount || 0));
      const res = await supabase.from('users').update({ points: next }).eq('id', uid);
      if (res.error) throw new Error(res.error.message);
      return next;
    },

    async recordMatch({ userId, points, score, songName, matchId }) {
      const uid = Number(userId);
      const user = await this.getUser(uid);
      if (!user) return null;

      if (matchId) {
        const ins = await supabase
          .from('matches')
          .insert({ match_id: matchId, user_id: uid, points: Number(points || 0) })
          .select('match_id');
        if (ins.error) {
          if (ins.error.code === '23505') return { duplicate: true, points: user.points };
          // matches tablosu yoksa akisi bozmayalim
          if (!/relation .* does not exist/i.test(ins.error.message)) {
            console.warn('[db] match kaydi:', ins.error.message);
          }
        }
      }

      if (score != null) {
        const sres = await supabase
          .from('scores')
          .insert({ user_id: uid, score: Number(score), song_name: songName || null });
        if (sres.error) console.warn('[db] score kaydi:', sres.error.message);
      }

      let current = user.points;
      if (Number(points || 0) > 0) {
        current = await this.addPoints(uid, Number(points));
      }
      return { duplicate: false, points: current };
    },

    async userStats(id) {
      const uid = Number(id);
      const res = await supabase
        .from('scores')
        .select('score, created_at')
        .eq('user_id', uid)
        .order('created_at', { ascending: false })
        .limit(500);
      if (res.error) return { songs_played: 0, best_score: 0, last_played: null };
      const rows = res.data || [];
      return {
        songs_played: rows.length,
        best_score: rows.length ? Math.max(...rows.map((r) => Number(r.score) || 0)) : 0,
        last_played: rows.length ? rows[0].created_at : null,
      };
    },

    async leaderboard(limit = 50) {
      const usersRes = await selectUsers('id, username, points, created_at', (q) => q.limit(1000));
      if (usersRes.error) throw new Error(usersRes.error.message);

      // Skorlari tek seferde cekip JS'te topluyoruz (RPC gerektirmez)
      const scoresRes = await supabase
        .from('scores')
        .select('user_id, score, created_at')
        .order('created_at', { ascending: false })
        .limit(5000);
      const scores = scoresRes.error ? [] : scoresRes.data || [];

      const agg = new Map(); // user_id -> {songs_played, best_score, last_played}
      for (const s of scores) {
        const key = Number(s.user_id);
        const cur = agg.get(key) || { songs_played: 0, best_score: 0, last_played: null };
        cur.songs_played += 1;
        cur.best_score = Math.max(cur.best_score, Number(s.score) || 0);
        if (!cur.last_played) cur.last_played = s.created_at;
        agg.set(key, cur);
      }

      const rows = (usersRes.data || []).map((u) => {
        const a = agg.get(Number(u.id)) || { songs_played: 0, best_score: 0, last_played: null };
        return {
          user_id: u.id,
          username: u.username,
          points: pointsColumn ? Number(u.points || 0) : 0,
          songs_played: a.songs_played,
          best_score: a.best_score,
          last_played: a.last_played,
        };
      });

      rows.sort((a, b) => b.points - a.points || String(a.username).localeCompare(String(b.username)));
      return rows.slice(0, limit).map((r, i) => ({ rank: i + 1, ...r }));
    },

    async rawLeaderboard(limit = 50) {
      const res = await supabase
        .from('scores')
        .select('score, song_name, created_at, users(username)')
        .order('score', { ascending: false })
        .limit(limit);
      if (res.error) throw new Error(res.error.message);
      return res.data || [];
    },

    /**
     * Mac kaydini match_records tablosuna yazar.
     * Tablo yoksa (PGRST205 / 404) hata firlatmaz; bellek arsivine yazar.
     */
    async saveMatchRecord(rec) {
      const payload = {
        match_id: rec.matchId,
        username: rec.username || null,
        user_id: Number(rec.userId) || null,
        song: rec.song || null,
        difficulty: rec.difficulty || null,
        score: Number(rec.score) || 0,
        max_combo: Number(rec.maxCombo) || 0,
        misses: Number(rec.misses) || 0,
        accuracy: rec.accuracy != null ? Number(rec.accuracy) : null,
        points: Number(rec.points) || 0,
        botplay: rec.botplay === true,
        infinite_mode: rec.infiniteMode === true,
        practice_mode: rec.practiceMode === true,
        story_mode: rec.storyMode === true,
        played_at: rec.playedAt || null,
      };

      const res = await supabase
        .from('match_records')
        .upsert(payload, { onConflict: 'match_id' })
        .select('match_id');

      if (res.error) {
        if (res.error.code === '23505') return { archived: true, duplicate: true };
        const msg = String(res.error.message || '');
        const missing = res.error.code === 'PGRST205' || /could not find the table|relation .* does not exist/i.test(msg);
        if (!missing) console.warn('[db] mac kaydi:', msg);
        return { archived: false, missingTable: missing, error: msg };
      }
      return { archived: true };
    },

    async listMatchRecords(limit = 50) {
      const res = await supabase
        .from('match_records')
        .select('match_id, username, song, difficulty, score, max_combo, points, played_at, created_at')
        .order('created_at', { ascending: false })
        .limit(Math.min(200, limit));
      if (res.error) return [];
      return res.data || [];
    },

    async logAction(entry) {
      const res = await supabase.from('admin_logs').insert(entry).select('id, created_at').maybeSingle();
      if (res.error && !/relation .* does not exist/i.test(res.error.message)) {
        console.warn('[db] admin_logs:', res.error.message);
      }
      return res.data || null;
    },

    async listLogs(limit = 50) {
      const res = await supabase
        .from('admin_logs')
        .select('*')
        .order('created_at', { ascending: false })
        .limit(limit);
      if (res.error) return [];
      return res.data || [];
    },

    async listUserNotifications({ userId, username, sinceId = 0, limit = 25 }) {
      const uid = userId != null ? Number(userId) : null;
      const uname = username ? String(username).trim() : '';
      let query = supabase
        .from('admin_logs')
        .select('id, action, target_user_id, target_username, amount, reason, created_at')
        .in('action', ['add_points', 'remove_points', 'send_message'])
        .order('id', { ascending: false })
        .limit(Math.min(100, limit));

      if (sinceId > 0) query = query.gt('id', Number(sinceId));
      if (uname) query = query.ilike('target_username', uname);
      else if (uid) query = query.eq('target_user_id', uid);
      else return [];

      const res = await query;
      if (res.error) return [];
      return (res.data || []).map((l) => ({
        id: l.id,
        action: l.action,
        target_user_id: l.target_user_id,
        target_username: l.target_username,
        amount: l.amount != null ? Number(l.amount) : 0,
        reason: l.reason || null,
        created_at: l.created_at,
      }));
    },

    async getDailyStatus(userId) {
      const uid = Number(userId);
      const res = await supabase
        .from('users')
        .select('id, points, daily_streak, last_daily_claim')
        .eq('id', uid)
        .maybeSingle();
      if (res.error || !res.data) return null;

      const u = res.data;
      const today = new Date().toISOString().slice(0, 10);
      const yd = new Date();
      yd.setUTCDate(yd.getUTCDate() - 1);
      const yesterday = yd.toISOString().slice(0, 10);

      const last = u.last_daily_claim ? String(u.last_daily_claim).slice(0, 10) : null;
      const claimedToday = last === today;
      const currentStreak = claimedToday
        ? Number(u.daily_streak || 1)
        : (last === yesterday ? Number(u.daily_streak || 0) : 0);
      const nextStreak = claimedToday ? currentStreak : ((currentStreak % 7) + 1);
      const rewardTable = [5, 7, 10, 12, 15, 20, 35];
      const nextReward = rewardTable[(nextStreak - 1) % rewardTable.length];

      return {
        can_claim: !claimedToday,
        claimed_today: claimedToday,
        streak: currentStreak,
        next_streak: nextStreak,
        next_reward: nextReward,
        last_claim: last,
        reward_table: rewardTable,
      };
    },

    async claimDailyReward(userId) {
      const uid = Number(userId);
      const res = await supabase
        .from('users')
        .select('id, points, daily_streak, last_daily_claim')
        .eq('id', uid)
        .maybeSingle();
      if (res.error || !res.data) return null;

      const u = res.data;
      const today = new Date().toISOString().slice(0, 10);
      const yd = new Date();
      yd.setUTCDate(yd.getUTCDate() - 1);
      const yesterday = yd.toISOString().slice(0, 10);
      const last = u.last_daily_claim ? String(u.last_daily_claim).slice(0, 10) : null;

      if (last === today) {
        return {
          already_claimed: true,
          streak: Number(u.daily_streak || 1),
          reward: 0,
          points: Number(u.points || 0),
          last_claim: last,
        };
      }

      const prevStreak = last === yesterday ? Number(u.daily_streak || 0) : 0;
      const nextStreak = (prevStreak % 7) + 1;
      const rewardTable = [5, 7, 10, 12, 15, 20, 35];
      const reward = rewardTable[(nextStreak - 1) % rewardTable.length];
      const nextPoints = Math.max(0, Number(u.points || 0) + reward);

      const upd = await supabase
        .from('users')
        .update({ points: nextPoints, daily_streak: nextStreak, last_daily_claim: today })
        .eq('id', uid);
      if (upd.error) throw new Error(upd.error.message);

      return {
        already_claimed: false,
        streak: nextStreak,
        reward,
        points: nextPoints,
        last_claim: today,
      };
    },

    async userQuests(userId, username) {
      const uid = Number(userId);
      const uname = username ? String(username).trim() : '';
      const today = new Date().toISOString().slice(0, 10);
      const startIso = today + 'T00:00:00.000Z';

      const scoresRes = await supabase
        .from('scores')
        .select('id, score, created_at')
        .eq('user_id', uid)
        .gte('created_at', startIso);
      const todayScores = scoresRes.error ? [] : (scoresRes.data || []);

      let mq = supabase
        .from('match_records')
        .select('score, max_combo, misses, accuracy, created_at')
        .gte('created_at', startIso)
        .limit(100);
      if (uname) mq = mq.ilike('username', uname);
      else mq = mq.eq('user_id', uid);
      const matchRes = await mq;
      const todayMatches = matchRes.error ? [] : (matchRes.data || []);

      const songsToday = Math.max(todayScores.length, todayMatches.length);
      const highAccToday = todayMatches.filter((m) => Number(m.accuracy || 0) >= 90).length;
      const fullComboToday = todayMatches.filter((m) => Number(m.misses || 0) === 0 && Number(m.max_combo || 0) >= 20).length;
      const bestComboToday = todayMatches.reduce((mx, m) => Math.max(mx, Number(m.max_combo || 0)), 0);

      return [
        {
          id: 'daily_play_3',
          title: 'Bugün 3 şarkı tamamla',
          progress: Math.min(3, songsToday),
          goal: 3,
          reward: 10,
          completed: songsToday >= 3,
        },
        {
          id: 'daily_acc_90',
          title: '%90+ doğrulukla 1 maç bitir',
          progress: Math.min(1, highAccToday),
          goal: 1,
          reward: 15,
          completed: highAccToday >= 1,
        },
        {
          id: 'daily_fc_1',
          title: 'Hiç Miss yapmadan (FC) 1 şarkı bitir',
          progress: Math.min(1, fullComboToday),
          goal: 1,
          reward: 20,
          completed: fullComboToday >= 1,
        },
        {
          id: 'daily_combo_100',
          title: 'Tek maçta 100+ komboya ulaş',
          progress: Math.min(100, bestComboToday),
          goal: 100,
          reward: 15,
          completed: bestComboToday >= 100,
        },
      ];
    },
  };
}

function createDb() {
  const url = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (url && key) return createSupabaseDb(url, key);
  return createMemoryDb();
}

module.exports = { createDb, createMemoryDb, createSupabaseDb };
