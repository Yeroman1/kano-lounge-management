import crypto from 'node:crypto';

import { env } from '../../config/env';
import { getSupabaseAdminClient } from '../../config/supabase';
import { AppError } from '../../utils/appError';

export const PRODUCT_IMAGE_MIME_TYPES = [
  'image/jpeg',
  'image/png',
  'image/webp',
] as const;

export type ProductImageMimeType = (typeof PRODUCT_IMAGE_MIME_TYPES)[number];

export interface UploadedProductImage {
  path: string;
  publicUrl: string;
}

interface DetectedImage {
  mime: ProductImageMimeType;
  extension: 'jpg' | 'png' | 'webp';
}

function normalizeContentType(contentType: string | undefined): string {
  return (contentType ?? '').split(';')[0].trim().toLowerCase();
}

function detectImage(buffer: Buffer): DetectedImage | null {
  if (
    buffer.length >= 8 &&
    buffer[0] === 0x89 &&
    buffer[1] === 0x50 &&
    buffer[2] === 0x4e &&
    buffer[3] === 0x47 &&
    buffer[4] === 0x0d &&
    buffer[5] === 0x0a &&
    buffer[6] === 0x1a &&
    buffer[7] === 0x0a
  ) {
    return { mime: 'image/png', extension: 'png' };
  }

  if (buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) {
    return { mime: 'image/jpeg', extension: 'jpg' };
  }

  if (
    buffer.length >= 12 &&
    buffer.toString('ascii', 0, 4) === 'RIFF' &&
    buffer.toString('ascii', 8, 12) === 'WEBP'
  ) {
    return { mime: 'image/webp', extension: 'webp' };
  }

  return null;
}

export function validateImageBuffer(
  buffer: unknown,
  contentType: string | undefined,
): DetectedImage {
  if (!Buffer.isBuffer(buffer) || buffer.length === 0) {
    throw new AppError(
      400,
      'INVALID_IMAGE_TYPE',
      'Upload a JPEG, PNG, or WebP image as the raw request body.',
    );
  }

  if (buffer.length > env.PRODUCT_IMAGE_MAX_BYTES) {
    throw new AppError(
      413,
      'IMAGE_TOO_LARGE',
      `Product images must be ${env.PRODUCT_IMAGE_MAX_BYTES} bytes or smaller.`,
    );
  }

  const declared = normalizeContentType(contentType);
  const normalizedDeclared = declared === 'image/jpg' ? 'image/jpeg' : declared;

  if (!(PRODUCT_IMAGE_MIME_TYPES as readonly string[]).includes(normalizedDeclared)) {
    throw new AppError(
      400,
      'INVALID_IMAGE_TYPE',
      'Only JPEG, PNG, and WebP images are supported.',
    );
  }

  const detected = detectImage(buffer);
  if (!detected || detected.mime !== normalizedDeclared) {
    throw new AppError(
      400,
      'INVALID_IMAGE_TYPE',
      'The image content does not match a supported image type.',
    );
  }

  return detected;
}

export async function uploadProductImageObject(
  productId: string,
  buffer: Buffer,
  image: DetectedImage,
): Promise<UploadedProductImage> {
  const client = getSupabaseAdminClient();
  const objectPath = `products/${productId}/${crypto.randomUUID()}.${image.extension}`;

  const { error } = await client.storage
    .from(env.PRODUCT_IMAGE_BUCKET)
    .upload(objectPath, buffer, {
      contentType: image.mime,
      cacheControl: '31536000',
      upsert: false,
    });

  if (error) {
    throw new AppError(
      500,
      'IMAGE_UPLOAD_FAILED',
      'Unable to upload the product image.',
    );
  }

  const { data } = client.storage
    .from(env.PRODUCT_IMAGE_BUCKET)
    .getPublicUrl(objectPath);

  return { path: objectPath, publicUrl: data.publicUrl };
}

/** Best-effort cleanup; a missing object must never block the API response. */
export async function deleteProductImageObject(objectPath: string): Promise<void> {
  try {
    const client = getSupabaseAdminClient();
    const { error } = await client.storage
      .from(env.PRODUCT_IMAGE_BUCKET)
      .remove([objectPath]);

    if (error) {
      console.error(`Failed to remove product image "${objectPath}": ${error.message}`);
    }
  } catch (error) {
    console.error(
      `Failed to remove product image "${objectPath}":`,
      error instanceof Error ? error.message : error,
    );
  }
}
