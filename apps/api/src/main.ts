import { ValidationPipe, VersioningType } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import { HttpMetricsService } from './health/http-metrics.service';
import type { NextFunction, Request, Response } from 'express';

async function bootstrap() {
  const app = await NestFactory.create(AppModule, { rawBody: true });

  const httpMetrics = app.get(HttpMetricsService);
  app.use((request: Request, response: Response, next: NextFunction) => {
    const startedAt = process.hrtime.bigint();
    response.on('finish', () => {
      if (request.path === '/api/v1/health/metrics') return;
      const routePath = request.route?.path;
      const route = typeof routePath === 'string'
        ? `${request.baseUrl ?? ''}${routePath}`
        : 'unmatched';
      const durationSeconds = Number(process.hrtime.bigint() - startedAt) / 1_000_000_000;
      httpMetrics.record(request.method, route, response.statusCode, durationSeconds);
    });
    next();
  });

  app.setGlobalPrefix('api');
  app.enableVersioning({
    type: VersioningType.URI,
    defaultVersion: '1',
  });
  app.enableCors({
    origin: process.env.CORS_ORIGIN?.split(',') ?? [],
    credentials: true,
  });
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
    }),
  );

  // Only trust the explicitly configured reverse-proxy hop count. The API is
  // not published directly by Compose; Nginx is the single ingress proxy.
  const proxyHops = Number(process.env.TRUST_PROXY_HOPS ?? 0);
  if (Number.isInteger(proxyHops) && proxyHops > 0) {
    app.getHttpAdapter().getInstance().set('trust proxy', proxyHops);
  }

  const port = Number(process.env.PORT ?? 3000);
  await app.listen(port, '0.0.0.0');
}

void bootstrap();