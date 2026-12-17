import assert from 'node:assert/strict';
import test from 'node:test';
import { env } from '../src/config/env';
import { validateImageBuffer } from '../src/modules/menu/images.service';
import { AppError } from '../src/utils/appError';

const PNG = Buffer.from([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00,
]);
const JPEG = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]);
const WEBP = Buffer.concat([
  Buffer.from('RIFF', 'ascii'),
  Buffer.alloc(4),
  Buffer.from('WEBP', 'ascii'),
]);

function isAppError(code: string) {
  return (error: unknown) =>
    error instanceof AppError && error.code === code;
}

test('detects JPEG, PNG, and WebP image signatures', () => {
  assert.equal(validateImageBuffer(JPEG, 'image/jpeg').extension, 'jpg');
  assert.equal(validateImageBuffer(JPEG, 'image/jpg').mime, 'image/jpeg');
  assert.equal(validateImageBuffer(PNG, 'image/png').extension, 'png');
  assert.equal(validateImageBuffer(WEBP, 'image/webp').extension, 'webp');
});

test('rejects unsupported declared content types', () => {
  assert.throws(
    () => validateImageBuffer(PNG, 'image/gif'),
    isAppError('INVALID_IMAGE_TYPE'),
  );
  assert.throws(
    () => validateImageBuffer(PNG, undefined),
    isAppError('INVALID_IMAGE_TYPE'),
  );
});

test('rejects content that does not match the declared image type', () => {
  assert.throws(
    () => validateImageBuffer(PNG, 'image/jpeg'),
    isAppError('INVALID_IMAGE_TYPE'),
  );
  assert.throws(
    () => validateImageBuffer(Buffer.from('not an image'), 'image/png'),
    isAppError('INVALID_IMAGE_TYPE'),
  );
  assert.throws(
    () => validateImageBuffer(Buffer.alloc(0), 'image/png'),
    isAppError('INVALID_IMAGE_TYPE'),
  );
});

test('rejects buffers larger than the configured limit', () => {
  const oversized = Buffer.alloc(env.PRODUCT_IMAGE_MAX_BYTES + 1, 0xff);
  assert.throws(
    () => validateImageBuffer(oversized, 'image/jpeg'),
    isAppError('IMAGE_TOO_LARGE'),
  );
});
