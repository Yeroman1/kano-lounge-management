import { env } from '../src/config/env';
import { getSupabaseAdminClient } from '../src/config/supabase';

const ALLOWED_IMAGE_TYPES = ['image/jpeg', 'image/png', 'image/webp'];

async function main(): Promise<void> {
  const client = getSupabaseAdminClient();
  const bucket = env.PRODUCT_IMAGE_BUCKET;

  const { data: buckets, error: listError } = await client.storage.listBuckets();
  if (listError) {
    throw new Error(`Unable to list storage buckets: ${listError.message}`);
  }

  const existing = (buckets ?? []).find((item) => item.name === bucket);
  const options = {
    public: true,
    fileSizeLimit: env.PRODUCT_IMAGE_MAX_BYTES,
    allowedMimeTypes: ALLOWED_IMAGE_TYPES,
  };

  if (!existing) {
    const { error } = await client.storage.createBucket(bucket, options);
    if (error) {
      throw new Error(`Unable to create bucket "${bucket}": ${error.message}`);
    }
    console.log(`Created public bucket "${bucket}".`);
  } else {
    const { error } = await client.storage.updateBucket(bucket, options);
    if (error) {
      throw new Error(`Unable to update bucket "${bucket}": ${error.message}`);
    }
    console.log(`Updated public bucket "${bucket}".`);
  }

  console.log(
    `Bucket "${bucket}" is public-read, ${env.PRODUCT_IMAGE_MAX_BYTES} byte limit, types: ${ALLOWED_IMAGE_TYPES.join(', ')}.`,
  );
  console.log('Writes remain service-role only through the Express API.');
}

main().catch((error: unknown) => {
  console.error(
    'Storage bucket setup failed:',
    error instanceof Error ? error.message : error,
  );
  process.exitCode = 1;
});
