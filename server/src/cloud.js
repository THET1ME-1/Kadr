// Облако Kadr: вся библиотека аккаунта по записям.
//
// Один Durable Object на аккаунт (`idFromName(userId)`): записи телефона и
// правки коннектора идут через него по одной, гонок нет. Пока Kadr открыт,
// телефон держит WebSocket `/cloud/live`; после каждой записи объект шлёт
// всем соединениям `{"rev": N}`, и телефон забирает новое.

import { DurableObject } from 'cloudflare:workers';
import { CloudStore } from './cloud_store.js';

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET,POST,PATCH,DELETE,OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type,Authorization',
};

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', ...CORS },
  });

const err = (message, status = 400) => json({ error: message }, status);

const PAGE = 500;
const MAX_PUSH = 500;

export class KadrCloud extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.store = new CloudStore(ctx.storage.sql, (fn) => ctx.storage.transactionSync(fn));
  }

  changes(since, limit) {
    return this.store.changes(since, limit);
  }

  push(items, tz) {
    if (tz) this.store.setMeta('tz', tz);
    const out = this.store.push(items, 'phone');
    if (out.accepted.length) this.notify();
    return out;
  }

  wipe() {
    this.store.wipe();
    this.notify();
  }

  /** Сказать открытым телефонам, что в облаке новое. */
  notify() {
    const message = JSON.stringify({ rev: this.store.rev() });
    for (const socket of this.ctx.getWebSockets()) {
      try {
        socket.send(message);
      } catch {
        // Закрытое соединение уберёт сама платформа.
      }
    }
  }

  async fetch(request) {
    if (request.headers.get('Upgrade') !== 'websocket') return err('expected_websocket', 426);
    const [client, server] = Object.values(new WebSocketPair());
    // Гибернация: соединение живёт, пока объект спит, и ничего не стоит.
    this.ctx.acceptWebSocket(server);
    server.send(JSON.stringify({ rev: this.store.rev() }));
    return new Response(null, { status: 101, webSocket: client });
  }

  webSocketMessage(socket, message) {
    if (message === 'ping') socket.send('pong');
  }

  webSocketClose(socket, code) {
    try {
      socket.close(code, 'bye');
    } catch {
      // Уже закрыто.
    }
  }
}

export const cloudOf = (env, userId) => env.CLOUD.get(env.CLOUD.idFromName(userId));

async function sha256Hex(text) {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function randomKey() {
  const bytes = new Uint8Array(24);
  crypto.getRandomValues(bytes);
  return [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/** Владелец ключа коннектора или null. */
export async function connectorUser(env, key) {
  if (!/^[0-9a-f]{48}$/.test(key)) return null;
  const row = await env.DB.prepare('SELECT user_id FROM connector_keys WHERE key_hash = ?')
    .bind(await sha256Hex(key))
    .first();
  return row ? row.user_id : null;
}

/** Маршруты `/cloud/*` для вошедшего [me]. null — путь не облака. */
export async function handleCloud(request, env, me, url) {
  const path = url.pathname;
  const method = request.method;
  if (!path.startsWith('/cloud')) return null;
  const cloud = cloudOf(env, me.id);

  if (path === '/cloud/changes' && method === 'GET') {
    const since = Math.max(0, Number(url.searchParams.get('since')) || 0);
    return json(await cloud.changes(since, PAGE));
  }

  if (path === '/cloud/push' && method === 'POST') {
    let body;
    try {
      body = await request.json();
    } catch {
      return err('bad_json');
    }
    const items = Array.isArray(body.items) ? body.items : null;
    if (!items || items.length > MAX_PUSH) return err('bad_items');
    for (const item of items) {
      if (typeof item.key !== 'string' || !/^(m:|s:|l:|diary$)/.test(item.key)) return err('bad_key');
      if (item.data != null && typeof item.data !== 'object') return err('bad_data');
    }
    const tz = typeof body.tz === 'string' && body.tz.length < 64 ? body.tz : null;
    return json(await cloud.push(items, tz));
  }

  if (path === '/cloud/live' && method === 'GET') return cloud.fetch(request);

  if (path === '/cloud' && method === 'DELETE') {
    await cloud.wipe();
    await env.DB.prepare('DELETE FROM connector_keys WHERE user_id = ?').bind(me.id).run();
    return json({ ok: true });
  }

  if (path === '/cloud/connector') {
    if (method === 'GET') {
      const row = await env.DB.prepare('SELECT created_at FROM connector_keys WHERE user_id = ?')
        .bind(me.id)
        .first();
      return json({ active: !!row, createdAt: row ? row.created_at : null });
    }
    if (method === 'POST') {
      // Новая ссылка отзывает старую: ссылка одна на аккаунт.
      const key = randomKey();
      await env.DB.batch([
        env.DB.prepare('DELETE FROM connector_keys WHERE user_id = ?').bind(me.id),
        env.DB.prepare('INSERT INTO connector_keys (key_hash, user_id, created_at) VALUES (?, ?, ?)').bind(
          await sha256Hex(key),
          me.id,
          Date.now(),
        ),
      ]);
      return json({ url: `${url.origin}/mcp/${key}` });
    }
    if (method === 'DELETE') {
      await env.DB.prepare('DELETE FROM connector_keys WHERE user_id = ?').bind(me.id).run();
      return json({ ok: true });
    }
  }

  return err('not_found', 404);
}
