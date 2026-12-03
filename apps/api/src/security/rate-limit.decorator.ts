import { SetMetadata } from '@nestjs/common';
import {
  RATE_LIMIT_METADATA,
  SKIP_RATE_LIMIT_METADATA,
  RateLimitPolicy,
} from './rate-limit.constants';

export const RateLimit = (policy: RateLimitPolicy) =>
  SetMetadata(RATE_LIMIT_METADATA, policy);

export const SkipRateLimit = () => SetMetadata(SKIP_RATE_LIMIT_METADATA, true);
