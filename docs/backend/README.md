# Dokumen Rancangan Teknis Backend FinFamily

## Ringkasan

Backend NestJS multi-tenant untuk aplikasi FinFamily (Flutter). Mengadopsi arsitektur dari `e-commerce-management-system` dengan teknologi TypeORM + PostgreSQL.

---

## 1. Struktur Direktori

```
src/
├── common/
│   ├── decorators/ (current-user.decorator.ts)
│   ├── guards/ (space-roles.guard.ts)
│   ├── interceptors/ (transform-response.interceptor.ts)
│   ├── middleware/ (log-middleware.middleware.ts, space-member.middleware.ts)
│   ├── pipes/ (parse-enum.pipe.ts)
│   ├── transformers/ (decimal.transformer.ts)
│   ├── utils/ (defined-only.ts)
│   └── constants.ts (enum roles)
├── config/ (typeorm.config.ts)
├── modules/
│   ├── auth/ (login, register, Google Sign-In)
│   ├── users/ (profile, activeSpaceId)
│   ├── spaces/ (FamilySpace, SpaceMember, RBAC)
│   ├── finance-setup/ (anggaran, limit, usage calculation)
│   ├── incomes/ (IncomeEntry)
│   ├── transactions/ (Transaction + ReceiptItem, cascade)
│   ├── plans/ (Plan, saving suggestions)
│   ├── analytics/ (financial insight, condition classification)
│   ├── notifications/ (limit warning, transaction alerts)
│   ├── feedback/ (sentiment classification)
│   └── ml-integrations/ (OCR, classifier, recommendation, sentiment)
├── app.module.ts
└── main.ts
```

---

## 2. Database Design

### Entitas Utama
- **User**: email, password, activeSpaceId
- **FamilySpace**: inviteCode (unique), ownerId
- **SpaceMember**: userId, spaceId, role (KEPALA/PASANGAN/ANAK), monthlyAllowance
- **FinanceSetup**: salary, needsAllocation, installments, savings, otherBills, extraIncomeAllocation
- **CategoryLimit**: spaceId, categoryId, limitAmount, categoryType (PRIMAR/SEKUNDER/TERSIER)
- **IncomeEntry**: spaceId, userId, amount, description, date
- **Transaction**: spaceId, userId, amount, description, category, date, isPersonal
- **ReceiptItem**: transactionId, name, unitPrice, quantity, subtotal (cascade)
- **Plan**: spaceId, userId, name, targetAmount, currentAmount, targetDate, priority
- **AppNotification**: spaceId, recipientId, title, message, type, referenceId, isRead
- **Feedback**: spaceId, userId, content, sentiment

### Index & Relasi
- `@Index(['spaceId', 'date'])` pada Transaction
- `@Index(['spaceId', 'recipientId', 'isRead'])` pada AppNotification
- `@Index({ unique: true })` pada FamilySpace.inviteCode
- Cascade delete Transaction→ReceiptItem
- `@ManyToOne` foreign keys

### Enum
```typescript
export enum FamilyRole { KEPALA, PASANGAN, ANAK }
export enum CategoryType { PRIMAR, SEKUNDER, TERSIER }
export enum PlanPriority { LOW, MEDIUM, HIGH }
export enum NotificationType { LIMIT_WARNING, TRANSACTION_ALERT, PLAN_PROGRESS, PLAN_COMPLETE }
export enum Sentiment { POSITIF, NETRAL, NEGATIF }
```

---

## 3. REST API Contract

| Method | Endpoint | Role | Deskripsi |
|--------|----------|------|-----------|
| POST | `/api/v1/auth/login` | Public | Email/password login |
| POST | `/api/v1/auth/google-signin` | Public | Google Sign-In |
| GET | `/api/v1/users/profile` | Any | Get profile |
| PATCH | `/api/v1/users/active-space` | Any | Change active space |
| POST | `/api/v1/spaces` | KEPALA | Create family space |
| GET | `/api/v1/spaces/:id` | Any member | Get space dengan members |
| POST | `/api/v1/spaces/:id/members` | Any | Join via invite code |
| PATCH | `/api/v1/spaces/:id/members/:id` | KEPALA/PASANGAN | Update member |
| POST | `/api/v1/finance-setup` | KEPALA/PASANGAN | Create finance setup |
| GET | `/api/v1/finance-setup/:spaceId/usage-status` | Any member | Usage percentage |
| POST | `/api/v1/transactions` | KEPALA/PASANGAN/ANAK | Create transaction + receipt |
| GET | `/api/v1/transactions` | Any member | Filter transactions |
| POST | `/api/v1/plans` | KEPALA/PASANGAN/ANAK | Create plan |
| GET | `/api/v1/plans/:id/saving-suggestions` | Any member | Get save suggestions |
| GET | `/api/v1/analytics/:spaceId/summary` | KEPALA/PASANGAN | Cash flow summary |
| GET | `/api/v1/analytics/:spaceId/condition` | KEPALA/PASANGAN | Financial condition |
| GET | `/api/v1/analytics/children/:userId` | KEPALA/PASANGAN | Child spending |
| GET | `/api/v1/notifications` | Any member | List notifications |
| POST | `/api/v1/feedback` | Any member | Submit feedback |

---

## 4. Reference Implementation

### TransactionsService (dengan DataSource.transaction())
- Operasi atomik: save Transaction + ReceiptItem
- Cek limit ANAK sebelum save
- Auto-create notification jika > 90% limit
- Role check: ANAK hanya bisa update/delete own transactions

### SpaceRolesGuard
- Guard dengan decorator `@SpaceRoles('KEPALA', 'PASANGAN')`
- Load SpaceMember via middleware untuk role check
- Thrown 403 jika role tidak match

### DecimalTransformer
```typescript
export class DecimalTransformer implements Transformer {
  from(value: number | null): number | null { ... }
  to(value: number | null): number | null { ... }
  precision: 2
}
```

---

## 5. E2E Testing Strategy

### Setup
- Vitest + supertest
- PostgreSQL docker-compose
- Seed data (user, space, member)
- Reset DB sebelum setiap test

### Scenarios
- TRX_001: KEPALA create transaction + ReceiptItem
- TRX_002: ANAK create transaction (isPersonal)
- ROL_010: ANAK cannot create for others
- ROL_015: ANAK cannot access analytics
- DEC_001: DecimalTransformer precision (1234567.89)

### Run
```bash
npm run test:e2e
```

---

## File Delivered

1. `1-architecture.md` - Struktur direktori
2. `2-database-design.md` - ERD + TypeORM entities + DecimalTransformer
3. `3-api-contract.md` - REST API endpoints + DTOs
4. `4-implementation.md` - Reference implementation (TransactionsService, Guard, etc.)
5. `5-testing.md` - E2E testing strategy + Vitest config

---

## Next Step

[Switch ke implementation agent] untuk kode implementasi lengkap:

1. Setup project NestJS dengan konfigurasi TypeORM + PostgreSQL
2. Buat semua entity dengan DecimalTransformer
3. Implementasi modul: auth, spaces, users, finance-setup, incomes, transactions, plans, analytics, notifications, feedback
4. Implementasi service seam untuk OCR, classifier, recommendation, sentiment
5. Setup E2E test dengan Vitest
6. Dokumentasi API (Swagger/OpenAPI)
