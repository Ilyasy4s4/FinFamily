# 5. Strategi Pengujian E2E dengan Vitest

## 5.1 Pola dari E-Commerce (ecommerce.e2e-spec.ts)

- Setup: `setupTest` buat DB connection, seed data, create app
- Isolasi test per scenario (auth, transactions, spaces)
- Test RBAC: KEPALA vs ANAK vs PASANGAN
- Test `DecimalTransformer`: presisi nominal
- Cleanup: truncate tables setelah test

## 5.2 File Vitest Config

```typescript
// vitest.config.ts
import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    globals: true,
    environment: 'node',
    include: ['src/**/*.spec.ts'],
    exclude: ['src/**/e2e*.ts'],
    setupFiles: ['./test/setup.ts'],
  },
});
```

```typescript
// vitest.config.e2e.ts
import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    globals: true,
    environment: 'node',
    include: ['test/**/*.e2e-spec.ts'],
    setupFiles: ['./test/setup.e2e.ts'],
  },
});
```

## 5.3 Setup E2E Test

```typescript
// test/setup.e2e.ts
import { beforeAll, afterAll, beforeEach } from 'vitest';
import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import { DataSource } from 'typeorm';
import { AppModule } from '../src/app.module';
import { typeOrmConfig } from '../src/config/typeorm.config';

let app: INestApplication;
let dataSource: DataSource;

beforeAll(async () => {
  const moduleRef = await Test.createTestingModule({
    imports: [AppModule],
  })
    .useMocker((token) => {
      // Mock external services
      if (token === 'RECEIPT_SERVICE') {
        return { scan: () => Promise.resolve({}) };
      }
    })
    .compile();

  app = moduleRef.createNestApplication();
  await app.init();

  dataSource = app.get(DataSource);
});

afterAll(async () => {
  await app.close();
});

beforeEach(async () => {
  // Reset DB before each test
  const entities = dataSource.entityMetadatas;
  for (const entity of entities) {
    const repository = dataSource.getRepository(entity.name);
    await repository.clear();
  }

  // Seed data
  await seedData(dataSource);
});

async function seedData(dataSource: DataSource) {
  // Seed user
  const userRepo = dataSource.getRepository('User');
  await userRepo.save([
    {
      id: 'user-kepala-id',
      email: 'ilyas@gmail.com',
      fullName: 'Ilyas Kepala',
      password: '$2b$10$...', // hashed 'Keluarga123'
      activeSpaceId: null,
    },
    {
      id: 'user-anak-id',
      email: 'gusti@gmail.com',
      fullName: 'Gusti Anak',
      password: '$2b$10$...',
      activeSpaceId: null,
    },
  ]);

  // Seed space
  const spaceRepo = dataSource.getRepository('FamilySpace');
  const space = await spaceRepo.save({
    id: 'space-1',
    name: 'Family Ilyas',
    inviteCode: 'SMART-00001',
    ownerId: 'user-kepala-id',
  });

  // Seed members
  const memberRepo = dataSource.getRepository('SpaceMember');
  await memberRepo.save([
    {
      id: 'member-kepala',
      userId: 'user-kepala-id',
      spaceId: 'space-1',
      role: 'KEPALA',
    },
    {
      id: 'member-anak',
      userId: 'user-anak-id',
      spaceId: 'space-1',
      role: 'ANAK',
      monthlyAllowance: 1000000,
    },
  ]);
}
```

## 5.4 E2E Spec Template (finfamily.e2e-spec.ts)

```typescript
// test/finfamily.e2e-spec.ts
import { describe, it, expect, beforeEach, beforeAll, afterAll } from 'vitest';
import { Request } from 'express';
import { Test } from '@nestjs/testing';
import { AppModule } from '../src/app.module';
import { DataSource } from 'typeorm';
import { JwtService } from '@nestjs/jwt';

let app;
let dataSource: DataSource;
let jwtService: JwtService;

beforeAll(async () => {
  const moduleRef = await Test.createTestingModule({
    imports: [AppModule],
  }).compile();

  app = moduleRef.createNestApplication();
  await app.init();

  dataSource = app.get(DataSource);
  jwtService = app.get(JwtService);
});

afterAll(async () => {
  await app.close();
});

describe('FinFamily E2E', () => {
  let tokenKepala: string;
  let tokenAnak: string;

  beforeEach(async () => {
    // Login
    const login = (email: string, password: string) =>
      app
        .getHttpServer()
        .post('/api/v1/auth/login')
        .send({ email, password })
        .expect(200)
        .then((res) => res.body.data.accessToken);

    tokenKepala = await login('ilyas@gmail.com', 'Keluarga123');
    tokenAnak = await login('gusti@gmail.com', 'Keluarga123');
  });

  it('TRX_001 - KEPALA can create transaction & ReceiptItem', async () => {
    const response = await app
      .getHttpServer()
      .post('/api/v1/transactions')
      .set('Authorization', `Bearer ${tokenKepala}`)
      .send({
        spaceId: 'space-1',
        amount: 250000,
        description: 'Beli bahan makanan',
        category: 'PRIMAR',
        date: '2026-12-09',
        receiptItems: [
          { name: 'Beras 5kg', unitPrice: 75000, quantity: 1 },
          { name: 'Minyak goreng', unitPrice: 25000, quantity: 2 },
        ],
      })
      .expect(201);

    expect(response.body.data.id).toBeDefined();
    expect(response.body.data.amount).toBe(250000);
    expect(response.body.data.receiptItems.length).toBe(2);
  });

  it('TRX_002 - ANAK can create transaction but isPersonal=true', async () => {
    const response = await app
      .getHttpServer()
      .post('/api/v1/transactions')
      .set('Authorization', `Bearer ${tokenAnak}`)
      .send({
        spaceId: 'space-1',
        amount: 50000,
        description: 'Jajan kantin',
        category: 'SEKUNDER',
        date: '2026-12-09',
        isPersonal: true,
      })
      .expect(201);

    expect(response.body.data.isPersonal).toBe(true);
  });

  it('ROL_010 - ANAK cannot create transaction for other members', async () => {
    await app
      .getHttpServer()
      .post('/api/v1/transactions')
      .set('Authorization', `Bearer ${tokenAnak}`)
      .send({
        spaceId: 'space-1',
        amount: 100000,
        description: 'Transaksi orang lain',
        category: 'PRIMAR',
        date: '2026-12-09',
        userId: 'user-kepala-id', // ANAK tidak bisa create untuk user lain
      })
      .expect(403);
  });

  it('FIN_003 - KEPALA can access analytics/condition', async () => {
    await app
      .getHttpServer()
      .get('/api/v1/analytics/space-1/condition')
      .set('Authorization', `Bearer ${tokenKepala}`)
      .expect(200)
      .then((res) => {
        expect(res.body.data.condition).toBe('AMAN');
        expect(res.body.data.score).toBeDefined();
      });
  });

  it('ROL_015 - ANAK cannot access analytics/condition', async () => {
    await app
      .getHttpServer()
      .get('/api/v1/analytics/space-1/condition')
      .set('Authorization', `Bearer ${tokenAnak}`)
      .expect(403);
  });

  it('DEC_001 - DecimalTransformer preserves precision', async () => {
    const response = await app
      .getHttpServer()
      .post('/api/v1/transactions')
      .set('Authorization', `Bearer ${tokenKepala}`)
      .send({
        spaceId: 'space-1',
        amount: 1234567.89,
        description: 'Transaksi presisi',
        category: 'PRIMAR',
        date: '2026-12-09',
      })
      .expect(201);

    // Verify in DB
    const transaction = await dataSource
      .createQueryBuilder()
      .select('t.amount')
      .from('transactions', 't')
      .where('t.id = :id', { id: response.body.data.id })
      .getRawOne();

    expect(transaction.amount).toBe(1234567.89);
  });
});
```

## 5.5 Run Tests

```bash
# Unit tests
npm run test

# E2E tests
npm run test:e2e

# Coverage
npm run test:cov
```

## 5.6 CI/CD (Manual)

```yaml
# .github/workflows/ci.yml (if using GitHub Actions)
name: CI
on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest
    services:
      postgres:
        image: postgres:15-alpine
        env:
          POSTGRES_PASSWORD: postgres
        ports:
          - 5432:5432
        options: --health-cmd pg_isready --health-interval 10s --health-timeout 5s --health-retries 5

    steps:
      - uses: actions/checkout@v4
      - name: Setup Node.js
        uses: actions/setup-node@v4
        with:
          node-version: '20'
          cache: 'npm'
      - name: Install dependencies
        run: npm ci
      - name: Run migrations
        run: npm run typeorm migration:run
      - name: Run tests
        run: npm run test
      - name: Run E2E tests
        run: npm run test:e2e
```

## 5.7 Local Testing Workflow

```bash
# 1. Start PostgreSQL
docker-compose up -d

# 2. Run migrations
npm run typeorm migration:run

# 3. Seed data (optional, automated in test setup)
npm run seed

# 4. Run E2E test
npm run test:e2e

# 5. Run specific test
npx vitest test/finfamily.e2e-spec.ts --ui
```

## 5.8 Test Data Patterns

| Scenario | User | Space | Role | Expected |
|----------|------|-------|------|----------|
| KEPALA create transaction | ilyas@gmail.com | space-1 | KEPALA | 201 |
| ANAK create transaction | gusti@gmail.com | space-1 | ANAK | 201 |
| ANAK create for other | gusti@gmail.com | space-1 | ANAK | 403 |
| ANAK access analytics | gusti@gmail.com | space-1 | ANAK | 403 |
| KEPALA access analytics | ilyas@gmail.com | space-1 | KEPALA | 200 |
| Limit warning notification | gusti@gmail.com | space-1 | ANAK | 201 + notification |
| Decimal precision | ilyas@gmail.com | space-1 | KEPALA | 201 + 1234567.89 |

## 5.9 Mocking External Services

```typescript
// test/setup.e2e.ts
.useMocker((token) => {
  if (token === 'RECEIPT_SERVICE') {
    return {
      scan: (imageBase64: string) =>
        Promise.resolve({
          amount: 250000,
          description: 'Beli bahan makanan',
          category: 'PRIMAR',
          items: [],
        }),
    };
  }
  if (token === 'FINANCIAL_CLASSIFIER') {
    return {
      classify: (description: string) => Promise.resolve('PRIMAR'),
    };
  }
});
```
