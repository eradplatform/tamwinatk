import { BadRequestException, Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import { TenantsService } from '../tenants/tenants.service';
import {
  CreateBranchDto,
  CreateWarehouseDto,
  UpdateBranchDto,
  UpdateWarehouseDto,
} from './dto/organization.dto';

/**
 * Service managing multi-company, multi-branch, and multi-warehouse organizational hierarchy
 * with SaaS tenant scoping and plan quota enforcement.
 */
@Injectable()
export class OrganizationService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly tenantsService: TenantsService,
  ) {}

  /**
   * Returns the active company profile along with its active branches and warehouses.
   */
  async getCurrentCompany(companyId: string) {
    const company = await this.prisma.company.findUnique({
      where: { id: companyId },
      include: {
        branches: {
          where: { isActive: true },
          include: { warehouses: { where: { isActive: true }, orderBy: { name: 'asc' } } },
          orderBy: [{ isMain: 'desc' }, { name: 'asc' }],
        },
      },
    });
    if (!company) {
      throw new NotFoundException('Company not found');
    }
    return company;
  }

  /**
   * Lists all active branches for the authenticated company.
   */
  listBranches(companyId: string) {
    return this.prisma.branch.findMany({
      where: { companyId, isActive: true },
      include: { warehouses: { where: { isActive: true } } },
      orderBy: [{ isMain: 'desc' }, { name: 'asc' }],
    });
  }

  /**
   * Creates a new branch under the authenticated company after enforcing subscription quota.
   */
  async createBranch(companyId: string, dto: CreateBranchDto, tenantId?: string | null) {
    const company = await this.prisma.company.findUnique({ where: { id: companyId } });
    if (!company) {
      throw new NotFoundException('Company not found');
    }
    const resolvedTenantId = tenantId ?? company.tenantId;
    await this.tenantsService.assertQuota(resolvedTenantId, 'branches');

    return this.prisma.branch.create({
      data: {
        companyId,
        tenantId: resolvedTenantId,
        ...dto,
      },
    });
  }

  /**
   * Updates an existing company branch.
   */
  async updateBranch(companyId: string, id: string, dto: UpdateBranchDto) {
    const existing = await this.prisma.branch.findFirst({
      where: { id, companyId, isActive: true },
    });
    if (!existing) {
      throw new NotFoundException('Branch not found');
    }
    if (dto.isMain === true) {
      await this.prisma.branch.updateMany({
        where: { companyId, isMain: true, id: { not: id } },
        data: { isMain: false },
      });
    }
    return this.prisma.branch.update({
      where: { id },
      data: dto,
    });
  }

  /**
   * Soft-deletes a non-main branch (keeping historical invoices/movements).
   */
  async deleteBranch(companyId: string, id: string) {
    const existing = await this.prisma.branch.findFirst({
      where: { id, companyId, isActive: true },
    });
    if (!existing) {
      throw new NotFoundException('Branch not found');
    }
    if (existing.isMain) {
      throw new BadRequestException('Cannot delete the main branch');
    }
    return this.prisma.branch.update({
      where: { id },
      data: { isActive: false },
    });
  }

  /**
   * Lists active warehouses for the company, optionally filtered to a single branchId.
   */
  listWarehouses(companyId: string, branchId?: string) {
    return this.prisma.warehouse.findMany({
      where: {
        isActive: true,
        branch: { companyId },
        ...(branchId ? { branchId } : {}),
      },
      include: { branch: true },
      orderBy: [{ isDefault: 'desc' }, { name: 'asc' }],
    });
  }

  /**
   * Creates a new warehouse under an existing company branch after enforcing subscription quota.
   */
  async createWarehouse(companyId: string, dto: CreateWarehouseDto, tenantId?: string | null) {
    const branch = await this.prisma.branch.findFirst({
      where: { id: dto.branchId, companyId },
    });
    if (!branch) {
      throw new NotFoundException('Branch not found for company');
    }
    const resolvedTenantId = tenantId ?? branch.tenantId;
    await this.tenantsService.assertQuota(resolvedTenantId, 'warehouses');

    return this.prisma.warehouse.create({
      data: {
        ...dto,
        tenantId: resolvedTenantId,
      },
    });
  }

  /**
   * Renames an active warehouse of the company or changes its default flag.
   */
  async updateWarehouse(companyId: string, id: string, dto: UpdateWarehouseDto) {
    const warehouse = await this.prisma.warehouse.findFirst({
      where: { id, isActive: true, branch: { companyId } },
    });
    if (!warehouse) {
      throw new NotFoundException('Warehouse not found for company');
    }
    return this.prisma.warehouse.update({
      where: { id },
      data: { ...dto },
    });
  }

  /**
   * Soft-deletes a warehouse so stock movements and invoices keep their history.
   */
  async deleteWarehouse(companyId: string, id: string) {
    const warehouse = await this.prisma.warehouse.findFirst({
      where: { id, isActive: true, branch: { companyId } },
    });
    if (!warehouse) {
      throw new NotFoundException('Warehouse not found for company');
    }
    return this.prisma.warehouse.update({
      where: { id },
      data: { isActive: false, isDefault: false },
    });
  }
}
