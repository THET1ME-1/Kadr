// Вход продлевается, пока человек пользуется приложением. Запуск: node --test server/test/
// Хозяин 09.12.2026: «вылетело из аккаунта» — вход 10.09 истёк ровно через 90 дней,
// хотя приложением пользовались каждый день.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { renewedExpiry, TOKEN_TTL_MS } from '../src/index.js';

const DAY = 24 * 60 * 60 * 1000;
const now = Date.UTC(2026, 11, 9, 12);

test('вход, которому осталось меньше 89 дней, продлевается на 90 дней от сейчас', () => {
  assert.equal(renewedExpiry(now + 10 * DAY, now), now + TOKEN_TTL_MS);
  assert.equal(renewedExpiry(now + 60 * 1000, now), now + TOKEN_TTL_MS);
});

test('свежий вход не переписывается на каждом запросе: раз в сутки', () => {
  assert.equal(renewedExpiry(now + TOKEN_TTL_MS - 2 * 60 * 60 * 1000, now), null);
});

test('истёкший вход не оживает', () => {
  assert.equal(renewedExpiry(now - 1, now), null);
});
