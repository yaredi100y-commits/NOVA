export const RATE_LIMIT_METADATA = 'winna:rate-limit';
export const SKIP_RATE_LIMIT_METADATA = 'winna:skip-rate-limit';

export interface RateLimitPolicy {
  limit: number;
  windowSeconds: number;
}
