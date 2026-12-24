import { createClient } from '@supabase/supabase-js';
import { SUPABASE_URL, SUPABASE_KEY } from './config.js';

export const db = createClient(SUPABASE_URL, SUPABASE_KEY);
export const emailFor = (nick) => `${nick.trim().toLowerCase()}@players.kbp-app.vercel.app`;

// Every call either returns data or throws a readable message.
export async function ok(request) {
  const { data, error } = await request;
  if (error) throw new Error(error.message);
  return data;
}

export async function loadAll(userId) {
  const [me, games, picks] = await Promise.all([
    ok(db.from('players').select('*').eq('id', userId).single()),
    ok(db.from('games').select('*, contests(*, questions(*), entries(score, payout, place, tied))').order('locks_at')),
    ok(db.from('picks').select('question_id, choice'))
  ]);
  for (const g of games) {
    g.contests.sort((a, b) => a.id - b.id);
    for (const c of g.contests) { c.questions.sort((a, b) => a.id - b.id); c.entry = c.entries[0]; }
  }
  const asks = me.is_admin ? (await ok(db.from('players').select('id').not('asked_at', 'is', null))).length : 0;
  return { me, games, asks, picks: Object.fromEntries(picks.map((p) => [p.question_id, p.choice])) };
}

export const locked = (g, now) => new Date(g.locks_at).getTime() <= now;
export const done = (g) => g.contests.every((c) => c.status !== 'open');

export function when(iso) {
  const d = new Date(iso), today = new Date();
  const time = d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', hour12: false });
  if (d.toDateString() === today.toDateString()) return `today ${time}`;
  return `${d.toLocaleDateString([], { weekday: 'short', day: 'numeric', month: 'short' })}, ${time}`;
}

// "in 2h" for the last three hours before lock, otherwise nothing.
export function soon(iso, now) {
  const mins = Math.ceil((new Date(iso).getTime() - now) / 60000);
  if (mins <= 0 || mins > 180) return '';
  return mins < 60 ? `in ${mins}m` : `in ${Math.floor(mins / 60)}h`;
}

export const indiaDay = (offset = 0) =>
  new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Kolkata' }).format(Date.now() + offset * 86400000);
