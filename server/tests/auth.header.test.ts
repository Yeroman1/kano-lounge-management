import assert from 'node:assert/strict';
import test from 'node:test';
import { extractBearerToken } from '../src/modules/auth/auth.middleware';

test('extractBearerToken returns null for a missing header', () => {
  assert.equal(extractBearerToken(undefined), null);
});

test('extractBearerToken returns null for an empty header', () => {
  assert.equal(extractBearerToken(''), null);
});

test('extractBearerToken accepts a valid bearer token case-insensitively', () => {
  assert.equal(extractBearerToken('Bearer abc.def.ghi'), 'abc.def.ghi');
  assert.equal(extractBearerToken('bearer   token-value  '), 'token-value');
});

test('extractBearerToken rejects non-bearer schemes', () => {
  assert.equal(extractBearerToken('Basic dXNlcjpwYXNz'), null);
  assert.equal(extractBearerToken('Token abc'), null);
});

test('extractBearerToken rejects malformed header shapes', () => {
  assert.equal(extractBearerToken('Bearer'), null);
  assert.equal(extractBearerToken('Bearer one two'), null);
  assert.equal(extractBearerToken('Bearer   '), null);
});
