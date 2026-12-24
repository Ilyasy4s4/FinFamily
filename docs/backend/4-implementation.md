# 4. Implementasi Kode Inti (Reference Implementation)

## 4.1 TransactionsService dengan DataSource.transaction()

### Pola dari OrdersService (E-Commerce)
- Gunakan `DataSource.transaction()` untuk operasi atomik
- Simpan Transaction + ReceiptItem dalam 1 transaction
- Trigger cek limit ANAK & buat notification otomatis

```typescript
// src/modules/transactions/transactions.service.ts
import { Injectable, BadRequestException, NotFoundException } from '@nestjs/common';
import { DataSource, Repository } from 'typeorm';
import { Transaction } from './entities/transaction.entity';
import { ReceiptItem } from './entities/receipt-item.entity';
import { CreateTransactionDto } from './dto/create-transaction.dto';
import { FamilySpace } from '../spaces/entities/family-space.entity';
import { User } from '../users/entities/user.entity';
import { SpaceMember } from '../spaces/entities/space-member.entity';
import { AppNotification } from '../notifications/entities/app-notification.entity';
import { NotificationType } from '../notifications/entities/app-notification.entity';
import { DecimalTransformer } from '../../common/transformers/decimal.transformer';
import { CategoryLimit } from '../finance-setup/entities/category-limit.entity';
import { DefinedOnly } from '../../common/utils/defined-only';

@Injectable()
export class TransactionsService {
  constructor(
    private readonly dataSource: DataSource,
    private readonly transactionRepo: Repository<Transaction>,
    private readonly receiptItemRepo: Repository<ReceiptItem>,
    private readonly spaceMemberRepo: Repository<SpaceMember>,
    private readonly categoryLimitRepo: Repository<CategoryLimit>,
    private readonly notificationRepo: Repository<AppNotification>,
  ) {}

  async createTransaction(
    spaceId: string,
    userId: string,
    dto: CreateTransactionDto,
  ): Promise<Transaction> {
    return await this.dataSource.transaction(async (manager) => {
      // 1. Cek apakah user adalah ANAK di space tersebut
      const member = await manager.findOne(SpaceMember, {
        where: { spaceId, userId },
      });

      if (!member) {
        throw new BadRequestException('User bukan anggota ruang ini');
      }

      // 2. Cek limit untuk ANAK
      let limitAmount = Infinity;
      if (member.role === 'ANAK') {
        const categoryLimit = await manager.findOne(CategoryLimit, {
          where: { spaceId, categoryId: dto.category, categoryType: 'SEKUNDER' },
        });
        if (categoryLimit) {
          limitAmount = categoryLimit.limitAmount;
        }
      }

      // 3. Hitung total pengeluaran saat ini untuk kategori tersebut
      const now = new Date(dto.date);
      const startOfMonth = new Date(now.getFullYear(), now.getMonth(), 1);
      const endOfMonth = new Date(now.getFullYear(), now.getMonth() + 1, 0);

      const spentResult = await manager
        .createQueryBuilder(Transaction, 't')
        .select('SUM(t.amount)', 'total')
        .where('t.spaceId = :spaceId', { spaceId })
        .andWhere('t.category = :category', { category: dto.category })
        .andWhere('t.date >= :start', { start: startOfMonth })
        .andWhere('t.date <= :end', { end: endOfMonth })
        .getRawOne();

      const currentSpent = Number(spentResult.total) || 0;
      const projectedSpent = currentSpent + dto.amount;

      // 4. Cek apakah melebihi limit
      if (projectedSpent > limitAmount && member.role === 'ANAK') {
        throw new BadRequestException(
          `Pengeluaran melebihi batas kategori ${dto.category}: ${limitAmount}`,
        );
      }

      // 5. Simpan Transaction & ReceiptItem
      const transaction = this.transactionRepo.create({
        spaceId,
        userId,
        amount: dto.amount,
        description: dto.description,
        category: dto.category,
        date: dto.date,
        isPersonal: member.role === 'ANAK' && dto.isPersonal,
      });

      const savedTransaction = await manager.save(transaction);

      if (dto.receiptItems && dto.receiptItems.length > 0) {
        const receiptItems = dto.receiptItems.map((item) =>
          this.receiptItemRepo.create({
            transactionId: savedTransaction.id,
            name: item.name,
            unitPrice: item.unitPrice,
            quantity: item.quantity,
            subtotal: item.unitPrice * item.quantity,
          }),
        );
        await manager.save(receiptItems);
      }

      // 6. Trigger notifikasi jika limit > 90%
      if (projectedSpent > limitAmount * 0.9 && member.role === 'ANAK') {
        await this.createLimitNotification(
          manager,
          spaceId,
          member.userId,
          dto.category,
          projectedSpent,
          limitAmount,
        );
      }

      return savedTransaction;
    });
  }

  async createLimitNotification(
    manager: any,
    spaceId: string,
    userId: string,
    category: string,
    spent: number,
    limit: number,
  ): Promise<void> {
    const notification = this.notificationRepo.create({
      spaceId,
      recipientId: userId,
      title: 'Limit Anggaran Terlampaui',
      message: `Pengeluaran kategori ${category} mencapai ${((spent / limit) * 100).toFixed(1)}%`,
      type: 'LIMIT_WARNING',
      referenceId: category,
      isRead: false,
    });
    await manager.save(notification);
  }

  async findOne(id: string, spaceId: string): Promise<Transaction> {
    const transaction = await this.transactionRepo.findOne({
      where: { id, spaceId },
      relations: ['receiptItems'],
    });
    if (!transaction) {
      throw new NotFoundException('Transaksi tidak ditemukan');
    }
    return transaction;
  }

  async update(
    id: string,
    spaceId: string,
    userId: string,
    dto: Partial<CreateTransactionDto>,
  ): Promise<Transaction> {
    const transaction = await this.findOne(id, spaceId);

    // Cek ownership untuk ANAK
    const member = await this.spaceMemberRepo.findOne({
      where: { spaceId, userId },
    });
    if (member?.role === 'ANAK' && transaction.userId !== userId) {
      throw new BadRequestException('Hanya pemilik transaksi yang bisa mengubah');
    }

    const updated = this.transactionRepo.create({
      ...transaction,
      ...DefinedOnly(dto),
    });

    return await this.transactionRepo.save(updated);
  }

  async remove(id: string, spaceId: string, userId: string): Promise<void> {
    const transaction = await this.findOne(id, spaceId);

    const member = await this.spaceMemberRepo.findOne({
      where: { spaceId, userId },
    });
    if (member?.role === 'ANAK' && transaction.userId !== userId) {
      throw new BadRequestException('Hanya pemilik transaksi yang bisa menghapus');
    }

    await this.transactionRepo.delete(id);
  }

  async findMany(
    spaceId: string,
    query: FindTransactionsQueryDto,
  ): Promise<{ items: Transaction[]; total: number }> {
    const qb = this.transactionRepo
      .createQueryBuilder('t')
      .where('t.spaceId = :spaceId', { spaceId })
      .leftJoinAndSelect('t.receiptItems', 'ri');

    if (query.startDate) {
      qb.andWhere('t.date >= :startDate', { startDate: query.startDate });
    }
    if (query.endDate) {
      qb.andWhere('t.date <= :endDate', { endDate: query.endDate });
    }
    if (query.category) {
      qb.andWhere('t.category = :category', { category: query.category });
    }
    if (query.userId) {
      qb.andWhere('t.userId = :userId', { userId: query.userId });
    }
    if (query.isPersonal !== undefined) {
      qb.andWhere('t.isPersonal = :isPersonal', { isPersonal: query.isPersonal });
    }

    const [items, total] = await qb
      .orderBy('t.date', 'DESC')
      .skip((query.page - 1) * query.limit)
      .take(query.limit)
      .getManyAndCount();

    return { items, total };
  }
}
```

## 4.2 SpaceRolesGuard

### Guard untuk membatasi akses berdasarkan role

```typescript
// src/common/guards/space-roles.guard.ts
import { Injectable, CanActivate, ExecutionContext, ForbiddenException } from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { FamilyRole } from '../constants';

export const ROLES_KEY = 'roles';
export const SpaceRoles = (...roles: FamilyRole[]) => Reflector.createDecorator<FamilyRole[]>(roles);

@Injectable()
export class SpaceRolesGuard implements CanActivate {
  constructor(private reflector: Reflector) {}

  canActivate(context: ExecutionContext): boolean {
    const requiredRoles = this.reflector.get<FamilyRole[]>(ROLES_KEY, context.getHandler());
    if (!requiredRoles) {
      return true;
    }

    const req = context.switchToHttp().getRequest();
    const user = req.user;
    const spaceId = req.params.spaceId || req.body.spaceId || req.query.spaceId;

    if (!user || !spaceId) {
      throw new ForbiddenException('Unauthorized');
    }

    // Ambil role user di space tersebut
    // (Diasumsikan sudah di-load oleh middleware SpaceMemberMiddleware)
    const userSpaceRole = req.userSpaceRole;

    if (!userSpaceRole) {
      throw new ForbiddenException('Anda bukan anggota ruang ini');
    }

    const hasRole = requiredRoles.includes(userSpaceRole.role);
    if (!hasRole) {
      throw new ForbiddenException(
        `Akses ditolak. Dibutuhkan role: ${requiredRoles.join(', ')}`,
      );
    }

    return true;
  }
}
```

### Registration Middleware untuk load SpaceMember

```typescript
// src/middleware/space-member.middleware.ts
import { Injectable, NestMiddleware, NotFoundException, ForbiddenException } from '@nestjs/common';
import { Request, Response, NextFunction } from 'express';
import { SpaceMember } from '../modules/spaces/entities/space-member.entity';
import { SpaceMemberRepository } from '../modules/spaces/spaces.service';

@Injectable()
export class SpaceMemberMiddleware implements NestMiddleware {
  constructor(private readonly spaceMemberRepo: SpaceMemberRepository) {}

  async use(req: Request, res: Response, next: NextFunction) {
    const spaceId = req.params.spaceId || req.body.spaceId || req.query.spaceId;

    if (!spaceId) {
      return next();
    }

    const userId = req.user?.id;

    if (!userId) {
      return next();
    }

    const member = await this.spaceMemberRepo.findOne({
      where: { spaceId, userId },
      relations: ['user'],
    });

    if (!member) {
      throw new ForbiddenException('Anda bukan anggota ruang ini');
    }

    req.userSpaceRole = member;
    next();
  }
}
```

### Usage di Controller

```typescript
// src/modules/transactions/transactions.controller.ts
import { Controller, Post, Get, Patch, Delete, Body, Param, UseGuards, Req } from '@nestjs/common';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { SpaceRoles, SpaceRolesGuard } from '../../common/guards/space-roles.guard';
import { FamilyRole } from '../../common/constants';
import { TransactionsService } from './transactions.service';
import { CreateTransactionDto } from './dto/create-transaction.dto';
import { FindTransactionsQueryDto } from './dto/find-transactions-query.dto';

@UseGuards(JwtAuthGuard, SpaceRolesGuard)
@Controller('api/v1/transactions')
export class TransactionsController {
  constructor(private readonly transactionsService: TransactionsService) {}

  @Post()
  @SpaceRoles(FamilyRole.KEPALA, FamilyRole.PASANGAN, FamilyRole.ANAK)
  create(
    @Req() req,
    @Body() dto: CreateTransactionDto,
  ) {
    return this.transactionsService.createTransaction(req.user.id, dto);
  }

  @Get()
  @SpaceRoles(FamilyRole.KEPALA, FamilyRole.PASANGAN, FamilyRole.ANAK)
  findMany(@Req() req, @Query() query: FindTransactionsQueryDto) {
    return this.transactionsService.findMany(req.user.id, query);
  }

  @Get(':id')
  @SpaceRoles(FamilyRole.KEPALA, FamilyRole.PASANGAN, FamilyRole.ANAK)
  findOne(@Req() req, @Param('id') id: string) {
    return this.transactionsService.findOne(id, req.params.spaceId);
  }

  @Patch(':id')
  @SpaceRoles(FamilyRole.KEPALA, FamilyRole.PASANGAN, FamilyRole.ANAK)
  update(@Req() req, @Param('id') id: string, @Body() dto: Partial<CreateTransactionDto>) {
    return this.transactionsService.update(id, req.params.spaceId, req.user.id, dto);
  }

  @Delete(':id')
  @SpaceRoles(FamilyRole.KEPALA, FamilyRole.PASANGAN, FamilyRole.ANAK)
  remove(@Req() req, @Param('id') id: string) {
    return this.transactionsService.remove(id, req.params.spaceId, req.user.id);
  }
}
```

## 4.3 AnalyticsService dengan Role Check

```typescript
// src/modules/analytics/analytics.service.ts
import { Injectable, ForbiddenException } from '@nestjs/common';
import { DataSource } from 'typeorm';
import { SpaceMember } from '../spaces/entities/space-member.entity';
import { Transaction } from '../transactions/entities/transaction.entity';
import { IncomeEntry } from '../incomes/entities/income-entry.entity';
import { Plan } from '../plans/entities/plan.entity';
import { FamilyRole } from '../../common/constants';

@Injectable()
export class AnalyticsService {
  constructor(private readonly dataSource: DataSource) {}

  async getFinancialCondition(spaceId: string, userId: string) {
    // Cek role
    const member = await this.dataSource.getRepository(SpaceMember).findOne({
      where: { spaceId, userId },
    });

    if (!member || !['KEPALA', 'PASANGAN'].includes(member.role)) {
      throw new ForbiddenException('Akses ditolak. Fitur ini untuk KEPALA dan PASANGAN saja.');
    }

    // Ambil data transaksi & income
    const [totalIncome, totalExpense] = await Promise.all([
      this.dataSource
        .getRepository(IncomeEntry)
        .createQueryBuilder('ie')
        .select('SUM(ie.amount)', 'total')
        .where('ie.spaceId = :spaceId', { spaceId })
        .getRawOne()
        .then((r) => Number(r.total) || 0),

      this.dataSource
        .createQueryBuilder(Transaction, 't')
        .select('SUM(t.amount)', 'total')
        .where('t.spaceId = :spaceId', { spaceId })
        .andWhere('t.isPersonal = :isPersonal', { isPersonal: false })
        .getRawOne()
        .then((r) => Number(r.total) || 0),
    ]);

    const net = totalIncome - totalExpense;

    // Klasifikasi kondisi
    let condition: 'AMAN' | 'CUKUP' | 'KRITIS' | 'OVERLEVERAGED' = 'AMAN';
    let reason = 'Pengeluaran dalam batas wajar';

    if (net < 0) {
      condition = 'OVERLEVERAGED';
      reason = 'Pengeluaran melebihi pemasukan';
    } else if (net < totalIncome * 0.2) {
      condition = 'KRITIS';
      reason = 'Sisa dana sangat tipis';
    } else if (net < totalIncome * 0.5) {
      condition = 'CUKUP';
      reason = 'Pengeluaran mendekati batas aman';
    }

    return {
      condition,
      reason,
      score: (net / totalIncome) * 100,
    };
  }
}
```

## 4.4 ML Integrations Seab

```typescript
// src/ml-integrations/interfaces/classifier.interface.ts
export interface FinancialClassifier {
  classify(description: string): Promise<string>; // Returns category (PRIMAR/SEKUNDER/TERSIER)
}

// src/ml-integrations/financial.classifier.ts
import { Injectable } from '@nestjs/common';
import { FinancialClassifier } from './interfaces/classifier.interface';

@Injectable()
export class RuleBasedClassifier implements FinancialClassifier {
  async classify(description: string): Promise<string> {
    const lower = description.toLowerCase();

    if (lower.includes('beras') || lower.includes('sabun') || lower.includes('listrik')) {
      return 'PRIMAR';
    }
    if (lower.includes('pakaian') || lower.includes('transport') || lower.includes('belanja')) {
      return 'SEKUNDER';
    }
    return 'TERSIER';
  }
}
```

## 4.5 Defined-Only Helper

```typescript
// src/common/utils/defined-only.ts
export function DefinedOnly<T>(obj: T): Partial<T> {
  const result: Partial<T> = {};
  for (const key in obj) {
    if (obj[key] !== undefined) {
      result[key] = obj[key];
    }
  }
  return result;
}
```
