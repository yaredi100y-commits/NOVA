import { Injectable } from '@nestjs/common';

type RequestMetric = {
  method: string;
  route: string;
  statusCode: number;
  count: number;
  durationSum: number;
  buckets: number[];
};

@Injectable()
export class HttpMetricsService {
  private readonly boundaries = [0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1, 2.5, 5, 10];
  private readonly requests = new Map<string, RequestMetric>();
  private readonly securityEvents = new Map<string, number>();

  recordSecurityEvent(eventType: 'auth_login_failure' | 'rate_limit_block', reason: 'unknown_account' | 'invalid_password' | 'inactive_account' | 'ip_bucket' | 'account_bucket'): void {
    const key = `${eventType}:${reason}`;
    this.securityEvents.set(key, (this.securityEvents.get(key) ?? 0) + 1);
  }

  record(method: string, route: string, statusCode: number, durationSeconds: number): void {
    const safeMethod = method.toUpperCase().replace(/[^A-Z_]/g, '_');
    const safeRoute = route.startsWith('/') ? route : 'unmatched';
    const key = JSON.stringify([safeMethod, safeRoute, Math.floor(statusCode / 100)]);
    let metric = this.requests.get(key);
    if (!metric) {
      metric = {
        method: safeMethod,
        route: safeRoute,
        statusCode: Math.floor(statusCode / 100) * 100,
        count: 0,
        durationSum: 0,
        buckets: this.boundaries.map(() => 0),
      };
      this.requests.set(key, metric);
    }

    metric.count += 1;
    metric.durationSum += Math.max(0, durationSeconds);
    this.boundaries.forEach((boundary, index) => {
      if (durationSeconds <= boundary) metric!.buckets[index] += 1;
    });
  }

  render(): string {
    const lines = [
      '# HELP winna_http_requests_total Total HTTP requests grouped by method, route and status class',
      '# TYPE winna_http_requests_total counter',
      '# HELP winna_http_request_duration_seconds HTTP request duration in seconds',
      '# TYPE winna_http_request_duration_seconds histogram',
    ];

    lines.push('# HELP winna_security_events_total Aggregated security events by bounded event and reason labels');
    lines.push('# TYPE winna_security_events_total counter');
    for (const [key, count] of this.securityEvents.entries()) {
      const [eventType, reason] = key.split(':');
      lines.push(`winna_security_events_total{event_type=\"${eventType}\",reason=\"${reason}\"} ${count}`);
    }

    for (const metric of this.requests.values()) {
      const labels = `method="${this.escapeLabel(metric.method)}",route="${this.escapeLabel(metric.route)}",status_class="${metric.statusCode}"`;
      lines.push(`winna_http_requests_total{${labels}} ${metric.count}`);
      this.boundaries.forEach((boundary, index) => {
        lines.push(`winna_http_request_duration_seconds_bucket{${labels},le="${boundary}"} ${metric.buckets[index]}`);
      });
      lines.push(`winna_http_request_duration_seconds_bucket{${labels},le="+Inf"} ${metric.count}`);
      lines.push(`winna_http_request_duration_seconds_sum{${labels}} ${metric.durationSum}`);
      lines.push(`winna_http_request_duration_seconds_count{${labels}} ${metric.count}`);
    }

    return lines.join(String.fromCharCode(10)) + String.fromCharCode(10);
  }

  private escapeLabel(value: string): string {
    return value.replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n');
  }
}
