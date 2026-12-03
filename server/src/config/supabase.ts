import { createClient, SupabaseClient } from '@supabase/supabase-js';
import { env, isSupabaseConfigured } from './env';
import { AppError } from '../utils/appError';

let adminClient: SupabaseClient | null = null;

/**
 * Returns a privileged Supabase client using the service_role key.
 * Strictly for backend use (never expose this key to the Flutter client).
 */
export function getSupabaseAdminClient(): SupabaseClient {
  if (!isSupabaseConfigured()) {
    throw new AppError(
      503,
      'SUPABASE_NOT_CONFIGURED',
      'Supabase server credentials are not configured yet. Update server/.env.',
    );
  }

  if (!adminClient) {
    adminClient = createClient(env.SUPABASE_URL!, env.SUPABASE_SERVICE_ROLE_KEY, {
      auth: {
        autoRefreshToken: false,
        persistSession: false,
      },
    });
  }

  return adminClient;
}

