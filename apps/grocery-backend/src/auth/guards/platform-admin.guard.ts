import { CanActivate, ExecutionContext, ForbiddenException, Injectable } from '@nestjs/common';
import { AccountStatus } from '@prisma/client';
import { PrismaService } from '../../prisma/prisma.service';

/**
 * Guards private `/platform-admin/*` routes so only live-verified platform administrators
 * (`User.isPlatformAdmin === true`) can access SaaS governance APIs.
 * Customer tenant users (even tenant SUPER_ADMINs) are strictly rejected.
 */
@Injectable()
export class PlatformAdminGuard implements CanActivate {
  constructor(private readonly prisma: PrismaService) {}

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const req = context.switchToHttp().getRequest();
    const userId = req.user?.userId;
    if (!userId || req.user?.isPlatformAdmin !== true) {
      throw new ForbiddenException({
        errorCode: 'PLATFORM_ADMIN_REQUIRED',
        message: 'Platform administrator privileges are required',
      });
    }

    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { isPlatformAdmin: true, isActive: true, status: true },
    });

    if (!user || !user.isPlatformAdmin || !user.isActive || user.status === AccountStatus.SUSPENDED) {
      throw new ForbiddenException({
        errorCode: 'PLATFORM_ADMIN_REQUIRED',
        message: 'Platform administrator privileges are required',
      });
    }

    return true;
  }
}
