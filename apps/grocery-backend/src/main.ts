import { ValidationPipe } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { AppModule } from './app.module';

/**
 * Bootstraps the NestJS HTTP server, configures global prefixes, CORS,
 * DTO validation, Swagger/OpenAPI docs, and starts listening on the configured port.
 */
async function bootstrap() {
  // Create the NestJS application instance from the root AppModule
  const app = await NestFactory.create(AppModule);

  // Prefix all REST routes with /api/v1
  app.setGlobalPrefix('api/v1');
  const rawCors = process.env.CORS_ORIGIN?.trim();
  const isWildcardCors = rawCors === '*';
  const corsOrigins = isWildcardCors
    ? '*'
    : rawCors
      ? rawCors.split(',').map((o) => o.trim()).filter(Boolean)
      : [
          'http://localhost:5000',
          'http://localhost:3000',
          'http://localhost:8080',
          'http://127.0.0.1:5000',
          'http://127.0.0.1:3000',
          'http://127.0.0.1:8080',
        ];
  // Enable Cross-Origin Resource Sharing for Flutter Web; never combine wildcard '*' with credentials.
  app.enableCors({
    origin: corsOrigins,
    credentials: !isWildcardCors,
  });

  // Enforce strict DTO validation and automatic payload transformation globally
  app.useGlobalPipes(
    new ValidationPipe({
      // Strip properties not declared in DTO classes
      whitelist: true,
      // Reject requests containing unknown properties
      forbidNonWhitelisted: true,
      // Automatically convert plain payloads to DTO class instances
      transform: true,
    }),
  );

  // Build OpenAPI 3.0 specification metadata for Swagger UI
  const swaggerConfig = new DocumentBuilder()
    .setTitle('Universal Grocery ERP API')
    .setDescription('Production REST API for Universal Grocery ERP (POS, Inventory, Accounting, Offline Sync)')
    .setVersion('1.0.0')
    .addBearerAuth()
    .build();

  // Generate OpenAPI document from decorated controllers and DTOs
  const document = SwaggerModule.createDocument(app, swaggerConfig);
  // Mount interactive Swagger UI at /api/docs
  SwaggerModule.setup('api/docs', app, document);

  // Resolve listening port from environment or default to 3000
  const port = process.env.PORT || 3100;
  // Start HTTP listener on all IPv4 interfaces for LAN device access
  await app.listen(port, '0.0.0.0');
  // Log startup confirmation
  console.log(`Universal Grocery ERP API running on port ${port}`);
}

// Launch the application bootstrap sequence
bootstrap();
