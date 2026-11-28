import { HttpMetricsService } from './http-metrics.service';

describe('HttpMetricsService', () => {
  it('records request counts and cumulative latency buckets without raw status cardinality', () => {
    const metrics = new HttpMetricsService();
    metrics.record('GET', '/api/v1/profile/:id', 200, 0.02);
    metrics.record('GET', '/api/v1/profile/:id', 201, 0.3);
    metrics.record('POST', '/api/v1/auth/login', 500, 1.2);

    const output = metrics.render();
    expect(output).toContain('nova_http_requests_total{method="GET",route="/api/v1/profile/:id",status_class="200"} 2');
    expect(output).toContain('nova_http_request_duration_seconds_bucket{method="GET",route="/api/v1/profile/:id",status_class="200",le="0.025"} 1');
    expect(output).toContain('nova_http_request_duration_seconds_bucket{method="GET",route="/api/v1/profile/:id",status_class="200",le="+Inf"} 2');
    expect(output).toContain('nova_http_requests_total{method="POST",route="/api/v1/auth/login",status_class="500"} 1');
  });

  it('uses a bounded fallback route for unmatched requests', () => {
    const metrics = new HttpMetricsService();
    metrics.record('GET', 'unmatched', 404, 0.01);
    expect(metrics.render()).toContain('route="unmatched"');
  });
});
