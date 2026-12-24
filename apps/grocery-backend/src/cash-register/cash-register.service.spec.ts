import { BadRequestException } from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { CashRegisterService } from './cash-register.service';

/**
 * Unit test suite for CashRegisterService verifying shift conflict guards and close variance math.
 */
describe('CashRegisterService', () => {
  let service: CashRegisterService;
  let prismaMock: any;

  // Reset Prisma cashShift mocks before each test
  beforeEach(() => {
    prismaMock = {
      cashShift: {
        findFirst: jest.fn(),
        findUnique: jest.fn(),
        create: jest.fn(),
        update: jest.fn(),
      },
    };
    service = new CashRegisterService(prismaMock);
  });

  // Verify opening a second shift fails with BadRequestException
  it('should prevent opening a shift when one is already open', async () => {
    // Simulate existing OPEN shift
    prismaMock.cashShift.findFirst.mockResolvedValue({ id: 'shift-1', status: 'OPEN' });
    // Expect openShift to reject
    await expect(
      service.openShift('user-1', { cashRegisterId: 'reg-1', openingBalance: '100' }),
    ).rejects.toThrow(BadRequestException);
  });

  // Verify expected cash balance excludes CARD payments, deducts CASH returns, and computes variance
  it('should calculate expected balance and variance on shift close', async () => {
    // Mock shift with 100 opening + 50 cash sale + 25 card sale - 10 cash return => 140 expected
    prismaMock.cashShift.findUnique.mockResolvedValue({
      id: 'shift-1',
      status: 'OPEN',
      openingBalance: new Prisma.Decimal('100.0000'),
      salesInvoices: [
        {
          isReturn: false,
          payments: [
            { method: 'CASH', amount: new Prisma.Decimal('50.0000') },
            { method: 'CARD', amount: new Prisma.Decimal('25.0000') },
          ],
        },
        {
          isReturn: true,
          payments: [{ method: 'CASH', amount: new Prisma.Decimal('10.0000') }],
        },
      ],
    });
    // Return updated payload directly from update mock
    prismaMock.cashShift.update.mockImplementation(({ data }) => Promise.resolve(data));

    // Close shift with counted 138.0000 (2 short)
    const closed = await service.closeShift('shift-1', { closingBalance: '138.0000' });

    // Assert exact Decimal expectations and CLOSED status
    expect(closed.expectedBalance?.toString()).toBe('140');
    expect(closed.variance?.toString()).toBe('-2');
    expect(closed.status).toBe('CLOSED');
  });
});
