# 3. Kontrak REST API Lengkap

## Auth & Users

### POST /api/v1/auth/register
Body: RegisterDto (email, password, fullName)
Role: Public
Response: UserDto (id, email, fullName, profileImageUrl, activeSpaceId)
```
{
  "status": "success",
  "message": "User registered successfully",
  "data": {
    "id": "uuid",
    "email": "user@example.com",
    "fullName": "John Doe",
    "profileImageUrl": null,
    "activeSpaceId": null
  }
}
```

### POST /api/v1/auth/login
Body: LoginDto (email, password)
Role: Public
Response: AuthDto (accessToken, user)
```
{
  "status": "success",
  "message": "Login successful",
  "data": {
    "accessToken": "jwt_token_here",
    "user": {
      "id": "uuid",
      "email": "user@example.com",
      "fullName": "John Doe"
    }
  }
}
```

### POST /api/v1/auth/google-signin
Body: GoogleSigninDto (idToken)
Role: Public
Response: AuthDto
```
{
  "status": "success",
  "message": "Google sign-in successful",
  "data": {
    "accessToken": "jwt_token_here",
    "user": {
      "id": "uuid",
      "email": "user@gmail.com",
      "fullName": "John Doe"
    }
  }
}
```

### GET /api/v1/users
Guard: JwtAuthGuard
Role: Any
Query: FindUsersQueryDto (spaceId, role, page, limit)
Response: Paginated<UserDto>
```
{
  "status": "success",
  "message": "Users retrieved successfully",
  "data": {
    "items": [...],
    "total": 10,
    "page": 1,
    "limit": 10
  }
}
```

### PATCH /api/v1/users/profile
Guard: JwtAuthGuard
Body: UpdateUserDto (fullName, profileImageUrl)
Response: UserDto
```
{
  "status": "success",
  "message": "Profile updated successfully",
  "data": { ... }
}
```

### PATCH /api/v1/users/active-space
Guard: JwtAuthGuard
Body: { activeSpaceId: string }
Response: UserDto
```
{
  "status": "success",
  "message": "Active space changed successfully",
  "data": { ... }
}
```

---

## Spaces (Ruang Keluarga & RBAC)

### POST /api/v1/spaces
Guard: JwtAuthGuard
Body: CreateSpaceDto (name)
Role: KEPALA only
Response: FamilySpaceDto (id, name, inviteCode, ownerId)
```
{
  "status": "success",
  "message": "Space created successfully",
  "data": {
    "id": "uuid",
    "name": "Family Ilyas",
    "inviteCode": "SMART-12345",
    "ownerId": "uuid"
  }
}
```

### GET /api/v1/spaces
Guard: JwtAuthGuard
Role: Any (filter by activeSpaceId or owned spaces)
Response: FamilySpaceDto[]
```
{
  "status": "success",
  "message": "Spaces retrieved successfully",
  "data": [ ... ]
}
```

### GET /api/v1/spaces/:id
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Response: FamilySpaceDto with members
```
{
  "status": "success",
  "message": "Space retrieved successfully",
  "data": {
    "id": "uuid",
    "name": "Family Ilyas",
    "members": [
      {
        "id": "uuid",
        "userId": "uuid",
        "fullName": "John Doe",
        "role": "KEPALA",
        "monthlyAllowance": 1000000
      }
    ]
  }
}
```

### POST /api/v1/spaces/:id/members
Guard: JwtAuthGuard, SpaceMemberGuard
Body: JoinSpaceDto (inviteCode)
Role: Any (self-join via code)
Response: SpaceMemberDto
```
{
  "status": "success",
  "message": "Member added successfully",
  "data": {
    "id": "uuid",
    "userId": "uuid",
    "spaceId": "uuid",
    "role": "ANAK",
    "monthlyAllowance": 1000000
  }
}
```

### PATCH /api/v1/spaces/:id/members/:memberId
Guard: JwtAuthGuard, SpaceMemberGuard
Body: UpdateSpaceMemberDto (role, monthlyAllowance)
Role: KEPALA only (self or others), PASANGAN only self
Response: SpaceMemberDto
```
{
  "status": "success",
  "message": "Member updated successfully",
  "data": { ... }
}
```

### DELETE /api/v1/spaces/:id/members/:memberId
Guard: JwtAuthGuard, SpaceMemberGuard
Role: KEPALA only (self or others), PASANGAN only self
Response: Success
```
{
  "status": "success",
  "message": "Member removed successfully",
  "data": null
}
```

---

## Finance Setup (Anggaran & Limit)

### POST /api/v1/finance-setup
Guard: JwtAuthGuard, SpaceMemberGuard
Body: CreateFinanceSetupDto (salary, needsAllocation, installments, savings, otherBills, extraIncomeAllocation)
Role: KEPALA, PASANGAN
Response: FinanceSetupDto
```
{
  "status": "success",
  "message": "Finance setup created successfully",
  "data": {
    "id": "uuid",
    "spaceId": "uuid",
    "salary": 10000000,
    "needsAllocation": 5000000,
    "installments": 2000000,
    "savings": 1000000,
    "otherBills": 500000,
    "extraIncomeAllocation": 500000,
    "sisa": 1500000
  }
}
```

### GET /api/v1/finance-setup/:spaceId
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Response: FinanceSetupDto
```
{
  "status": "success",
  "message": "Finance setup retrieved successfully",
  "data": { ... }
}
```

### PATCH /api/v1/finance-setup/:spaceId
Guard: JwtAuthGuard, SpaceMemberGuard
Body: UpdateFinanceSetupDto (partial)
Role: KEPALA, PASANGAN
Response: FinanceSetupDto
```
{
  "status": "success",
  "message": "Finance setup updated successfully",
  "data": { ... }
}
```

### GET /api/v1/finance-setup/:spaceId/usage-status
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Query: { date: string (YYYY-MM-DD) }
Response: UsageStatusDto (used, remaining, percentage, categoryBreakdown)
```
{
  "status": "success",
  "message": "Usage status retrieved successfully",
  "data": {
    "used": 8500000,
    "remaining": 1500000,
    "percentage": 85.0,
    "categoryBreakdown": [
      { "category": "PRIMAR", "used": 5000000, "limit": 5000000, "percentage": 100 },
      { "category": "SEKUNDER", "used": 2500000, "limit": 3000000, "percentage": 83.33 },
      { "category": "TERSIER", "used": 1000000, "limit": 1000000, "percentage": 100 }
    ]
  }
}
```

---

## Incomes (Pemasukan)

### POST /api/v1/incomes
Guard: JwtAuthGuard, SpaceMemberGuard
Body: CreateIncomeDto (spaceId, amount, description, date)
Role: KEPALA, PASANGAN
Response: IncomeEntryDto
```
{
  "status": "success",
  "message": "Income recorded successfully",
  "data": {
    "id": "uuid",
    "spaceId": "uuid",
    "userId": "uuid",
    "amount": 500000,
    "description": "Bonus kerja",
    "date": "2026-12-09"
  }
}
```

### GET /api/v1/incomes
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Query: FindIncomesQueryDto (spaceId, startDate, endDate, page, limit)
Response: Paginated<IncomeEntryDto>
```
{
  "status": "success",
  "message": "Incomes retrieved successfully",
  "data": {
    "items": [...],
    "total": 1,
    "page": 1,
    "limit": 10
  }
}
```

### PATCH /api/v1/incomes/:id
Guard: JwtAuthGuard, SpaceMemberGuard
Body: UpdateIncomeDto (partial)
Role: KEPALA, PASANGAN
Response: IncomeEntryDto
```
{
  "status": "success",
  "message": "Income updated successfully",
  "data": { ... }
}
```

### DELETE /api/v1/incomes/:id
Guard: JwtAuthGuard, SpaceMemberGuard
Role: KEPALA, PASANGAN
Response: Success
```
{
  "status": "success",
  "message": "Income deleted successfully",
  "data": null
}
```

---

## Transactions (Pengeluaran & Item Struk)

### POST /api/v1/transactions
Guard: JwtAuthGuard, SpaceMemberGuard
Body: CreateTransactionDto (spaceId, amount, description, category, date, receiptItems: ReceiptItemDto[])
Role: KEPALA, PASANGAN, ANAK
Response: TransactionDto
```
{
  "status": "success",
  "message": "Transaction recorded successfully",
  "data": {
    "id": "uuid",
    "spaceId": "uuid",
    "userId": "uuid",
    "amount": 250000,
    "description": "Beli bahan makanan",
    "category": "PRIMAR",
    "date": "2026-12-09",
    "isPersonal": false,
    "receiptItems": [
      { "name": "Beras 5kg", "unitPrice": 75000, "quantity": 1, "subtotal": 75000 },
      { "name": "Minyak goreng", "unitPrice": 25000, "quantity": 2, "subtotal": 50000 }
    ]
  }
}
```

### POST /api/v1/transactions/scan
Guard: JwtAuthGuard, SpaceMemberGuard
Body: ScanTransactionDto (spaceId, imageBase64)
Role: KEPALA, PASANGAN
Response: PredictedTransactionDto (amount, description, category, items: ReceiptItemDto[])
```
{
  "status": "success",
  "message": "Receipt scanned successfully",
  "data": {
    "amount": 250000,
    "description": "Beli bahan makanan",
    "category": "PRIMAR",
    "items": [
      { "name": "Beras 5kg", "unitPrice": 75000, "quantity": 1, "subtotal": 75000 },
      { "name": "Minyak goreng", "unitPrice": 25000, "quantity": 2, "subtotal": 50000 }
    ]
  }
}
```

### GET /api/v1/transactions
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Query: FindTransactionsQueryDto (spaceId, startDate, endDate, category, userId, isPersonal, page, limit)
Response: Paginated<TransactionDto>
```
{
  "status": "success",
  "message": "Transactions retrieved successfully",
  "data": {
    "items": [...],
    "total": 10,
    "page": 1,
    "limit": 10
  }
}
```

### GET /api/v1/transactions/:id
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Response: TransactionDto with receiptItems
```
{
  "status": "success",
  "message": "Transaction retrieved successfully",
  "data": { ... }
}
```

### PATCH /api/v1/transactions/:id
Guard: JwtAuthGuard, SpaceMemberGuard
Body: UpdateTransactionDto (partial)
Role: KEPALA, PASANGAN (any), ANAK (self only)
Response: TransactionDto
```
{
  "status": "success",
  "message": "Transaction updated successfully",
  "data": { ... }
}
```

### DELETE /api/v1/transactions/:id
Guard: JwtAuthGuard, SpaceMemberGuard
Role: KEPALA, PASANGAN (any), ANAK (self only)
Response: Success
```
{
  "status": "success",
  "message": "Transaction deleted successfully",
  "data": null
}
```

---

## Plans (Target Tabungan)

### POST /api/v1/plans
Guard: JwtAuthGuard, SpaceMemberGuard
Body: CreatePlanDto (spaceId, name, targetAmount, currentAmount, targetDate, priority, category)
Role: KEPALA, PASANGAN, ANAK
Response: PlanDto
```
{
  "status": "success",
  "message": "Plan created successfully",
  "data": {
    "id": "uuid",
    "spaceId": "uuid",
    "userId": "uuid",
    "name": "Tabungan Lebaran",
    "targetAmount": 5000000,
    "currentAmount": 1500000,
    "targetDate": "2027-03-01",
    "priority": "HIGH",
    "category": "TABUNGAN",
    "progress": 30.0
  }
}
```

### GET /api/v1/plans
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Query: FindPlansQueryDto (spaceId, status, priority, page, limit)
Response: Paginated<PlanDto>
```
{
  "status": "success",
  "message": "Plans retrieved successfully",
  "data": {
    "items": [...],
    "total": 5,
    "page": 1,
    "limit": 10
  }
}
```

### GET /api/v1/plans/:id/saving-suggestions
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Response: SavingSuggestionsDto (weekly, monthly, daily)
```
{
  "status": "success",
  "message": "Saving suggestions retrieved successfully",
  "data": {
    "weekly": 250000,
    "monthly": 1000000,
    "daily": 35714
  }
}
```

### PATCH /api/v1/plans/:id
Guard: JwtAuthGuard, SpaceMemberGuard
Body: UpdatePlanDto (partial)
Role: KEPALA, PASANGAN (any), ANAK (self only)
Response: PlanDto
```
{
  "status": "success",
  "message": "Plan updated successfully",
  "data": { ... }
}
```

### DELETE /api/v1/plans/:id
Guard: JwtAuthGuard, SpaceMemberGuard
Role: KEPALA, PASANGAN (any), ANAK (self only)
Response: Success
```
{
  "status": "success",
  "message": "Plan deleted successfully",
  "data": null
}
```

---

## Analytics (Ringkasan & Insight)

### GET /api/v1/analytics/:spaceId/summary
Guard: JwtAuthGuard, SpaceMemberGuard
Role: KEPALA, PASANGAN
Query: { startDate, endDate }
Response: FinancialSummaryDto (totalIncome, totalExpense, net, cashFlowByCategory, spendingByDay)
```
{
  "status": "success",
  "message": "Financial summary retrieved successfully",
  "data": {
    "totalIncome": 10000000,
    "totalExpense": 8500000,
    "net": 1500000,
    "cashFlowByCategory": [
      { "category": "PRIMAR", "total": 5000000 },
      { "category": "SEKUNDER", "total": 2500000 },
      { "category": "TERSIER", "total": 1000000 }
    ],
    "spendingByDay": [ ... ]
  }
}
```

### GET /api/v1/analytics/:spaceId/condition
Guard: JwtAuthGuard, SpaceMemberGuard
Role: KEPALA, PASANGAN
Response: FinancialConditionDto (condition, reason, score)
```
{
  "status": "success",
  "message": "Financial condition retrieved successfully",
  "data": {
    "condition": "AMAN",
    "reason": "Pengeluaran sejalan dengan anggaran",
    "score": 85
  }
}
```

### GET /api/v1/analytics/children/:userId
Guard: JwtAuthGuard, SpaceMemberGuard
Role: KEPALA, PASANGAN (childId query param required)
Response: ChildrenSpendingDto (totalSpent, jatah, remaining, transactions)
```
{
  "status": "success",
  "message": "Children spending retrieved successfully",
  "data": {
    "totalSpent": 800000,
    "jatah": 1000000,
    "remaining": 200000,
    "transactions": [ ... ]
  }
}
```

---

## Notifications (Peringatan & Alert)

### GET /api/v1/notifications
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Query: FindNotificationsQueryDto (spaceId, isRead, page, limit)
Response: Paginated<AppNotificationDto>
```
{
  "status": "success",
  "message": "Notifications retrieved successfully",
  "data": {
    "items": [
      {
        "id": "uuid",
        "spaceId": "uuid",
        "title": "Limit Anggaran Terlampaui",
        "message": "Pengeluaran kategori PRIMAR mencapai 95%",
        "type": "LIMIT_WARNING",
        "referenceId": "uuid",
        "isRead": false
      }
    ],
    "total": 10,
    "page": 1,
    "limit": 10
  }
}
```

### PATCH /api/v1/notifications/:id/read
Guard: JwtAuthGuard, SpaceMemberGuard
Body: ReadNotificationDto
Role: Any member
Response: AppNotificationDto
```
{
  "status": "success",
  "message": "Notification marked as read",
  "data": { ... }
}
```

### DELETE /api/v1/notifications/:id
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Response: Success
```
{
  "status": "success",
  "message": "Notification deleted successfully",
  "data": null
}
```

---

## Feedback

### POST /api/v1/feedback
Guard: JwtAuthGuard, SpaceMemberGuard
Body: CreateFeedbackDto (spaceId, content)
Role: Any member
Response: FeedbackDto
```
{
  "status": "success",
  "message": "Feedback submitted successfully",
  "data": {
    "id": "uuid",
    "spaceId": "uuid",
    "userId": "uuid",
    "content": "Fitur analytics sangat membantu",
    "sentiment": "POSITIF"
  }
}
```

### GET /api/v1/feedback
Guard: JwtAuthGuard, SpaceMemberGuard
Role: Any member
Query: FindFeedbackQueryDto (spaceId, sentiment, page, limit)
Response: Paginated<FeedbackDto>
```
{
  "status": "success",
  "message": "Feedback retrieved successfully",
  "data": { ... }
}
```

---

## Common DTOs

```typescript
// DTO base pattern
export class FindTransactionsQueryDto {
  @IsOptional()
  @IsUUID()
  spaceId: string;

  @IsOptional()
  @IsDateString()
  startDate: string;

  @IsOptional()
  @IsDateString()
  endDate: string;

  @IsOptional()
  @IsEnum(['PRIMAR', 'SEKUNDER', 'TERSIER'])
  category: string;

  @IsOptional()
  @IsUUID()
  userId: string;

  @IsOptional()
  @IsBoolean()
  isPersonal: boolean;

  @IsOptional()
  @IsNumber()
  @Min(1)
  page: number = 1;

  @IsOptional()
  @IsNumber()
  @Min(1)
  @Max(50)
  limit: number = 10;
}

export class CreateReceiptItemDto {
  @IsString()
  name: string;

  @IsNumber()
  @Min(0)
  unitPrice: number;

  @IsNumber()
  @Min(1)
  quantity: number;
}

export class PaginationResponse<T> {
  items: T[];
  total: number;
  page: number;
  limit: number;
  totalPages: number;
}
```

## Error Response Format

```json
{
  "status": "error",
  "message": "Validation failed",
  "errors": [
    { "field": "email", "message": "email must be a valid email" },
    { "field": "password", "message": "password must be at least 6 characters" }
  ]
}
```
