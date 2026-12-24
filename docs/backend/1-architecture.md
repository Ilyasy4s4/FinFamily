# 1. Struktur Direktori Backend FinFamily

## Pola Lapisan
- **Controller**: HTTP request/respons, validasi DTO, role checking
- **Service**: Business logic, transaction management, interaksi entity
- **Entity**: TypeORM mapping, `DecimalTransformer` untuk nominal
- **DTO**: `create-*.dto.ts`, `update-*.dto.ts`, `find-*-query.dto.ts`

## Pola Wajib Diikuti dari E-Commerce
- `TransformResponseInterceptor` bungkus response sukses
- `LogMiddleware` catat semua request
- `ValidationPipe` global `whitelist: true, transform: true`
- `definedOnly()` untuk partial update (PATCH)
- `DataSource.transaction()` untuk operasi atomik
- Vitest untuk unit & E2E test

## Struktur Modul
- `auth`: JWT + Google Sign-In, guard & decorator
- `users`: CRUD user, profile, activeSpaceId
- `spaces`: FamilySpace, SpaceMember, inviteCode, RBAC
- `finance-setup`: Budget, category limits, usage calculation
- `incomes`: IncomeEntry
- `transactions`: Transaction + ReceiptItem (cascade)
- `plans`: Plan, saving suggestions
- `analytics`: Financial insight, status keuangan
- `notifications`: AppNotification (limit, transaction, plan)
- `feedback`: Feedback + sentiment classification
- `ml-integrations`: Seab untuk OCR, classifier, recommendation, sentiment

## File Konfigurasi
- `orm.config.ts`: TypeORM config, PostgreSQL, `decimal.transformer.ts`
- `vitest.config.ts`: Unit test config
- `vitest.config.e2e.ts`: E2E test config
- `oxlint.json`: Linting rules
- `docker-compose.yml`: PostgreSQL service
