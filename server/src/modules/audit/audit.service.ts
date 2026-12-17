import { getSupabaseAdminClient } from '../../config/supabase';
import { UserRole } from '../auth/auth.service';

export interface AuditEntry {
  actorId: string;
  actorRole: UserRole;
  action: string;
  entityType: string;
  entityId: string;
  metadata?: Record<string, unknown>;
}

/**
 * Appends a privileged-operation audit row.
 *
 * audit_logs is append-only at the database layer. Audit failures are logged
 * server-side but never expose secrets or internal details to the caller.
 */
export async function writeAuditLog(entry: AuditEntry): Promise<void> {
  try {
    const client = getSupabaseAdminClient();

    const { error } = await client.from('audit_logs').insert({
      actor_id: entry.actorId,
      actor_role: entry.actorRole,
      action: entry.action,
      entity_type: entry.entityType,
      entity_id: entry.entityId,
      metadata: entry.metadata ?? {},
    });

    if (error) {
      console.error(`Failed to write audit log "${entry.action}": ${error.message}`);
    }
  } catch (error) {
    console.error(
      `Failed to write audit log "${entry.action}":`,
      error instanceof Error ? error.message : error,
    );
  }
}
