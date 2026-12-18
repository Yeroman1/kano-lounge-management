import { Request, Response } from 'express';
import { env, isSupabaseConfigured } from '../../config/env';

export function getHealthStatus(_req: Request, res: Response): void {
  res.status(200).json({
    status: 'ok',
    service: 'kano-lounge-api',
    environment: env.NODE_ENV,
    supabaseConfigured: isSupabaseConfigured(),
    uptimeSeconds: Math.floor(process.uptime()),
    timestamp: new Date().toISOString(),
  });
}

