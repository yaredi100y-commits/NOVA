export const RATE_LIMIT_METADATA = 'nova:rate-limit';
export const SKIP_RATE_LIMIT_METADATA = 'nova:skip-rate-limit';

export interface RateLimitPolicy {
  limit: number;
  windowSeconds: number;
}
