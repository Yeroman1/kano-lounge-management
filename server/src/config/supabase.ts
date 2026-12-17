import {
  createClient,
  SupabaseClient,
  type SupabaseClientOptions,
} from '@supabase/supabase-js';
import ws from 'ws';
import { env, isSupabaseConfigured } from './env';
import { AppError } from '../utils/appError';

type RealtimeTransport = NonNullable<
  SupabaseClientOptions<'public'>['realtime']
>['transport'];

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
      // Node.js 20 has no native WebSocket; Realtime needs a transport even
      // though the backend does not use Realtime subscriptions.
      realtime: {
        transport: ws as unknown as RealtimeTransport,
      },
    });
  }

  return adminClient;
}

