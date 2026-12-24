import { Controller, Get } from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';

/**
 * Public unauthenticated controller exposing liveness/readiness health checks
 * for Docker Compose, load balancers, and uptime monitors.
 */
@ApiTags('Health')
@Controller('health')
export class HealthController {
  /**
   * Returns HTTP 200 with service status and current UTC timestamp.
   */
  @Get()
  @ApiOperation({ summary: 'Service liveness & readiness check' })
  check() {
    // Return minimal health payload
    return {
      status: 'ok',
      service: 'universal-grocery-erp-backend',
      timestamp: new Date().toISOString(),
    };
  }
}
