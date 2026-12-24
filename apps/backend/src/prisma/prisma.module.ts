import { Global, Module } from '@nestjs/common';
import { PrismaService } from './prisma.service';

/**
 * Global NestJS module exposing PrismaService to every feature module
 * without requiring repeated imports.
 */
@Global()
@Module({
  // Register PrismaService as an injectable singleton provider
  providers: [PrismaService],
  // Export PrismaService globally across the application
  exports: [PrismaService],
})
export class PrismaModule {}
