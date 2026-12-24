# 2. Desain Database & Entitas TypeORM

## Diagram ERD (Mermaid)

```
erDiagram

    USER ||--o{ SPACE_MEMBER : "has"
    FAMILY_SPACE ||--o{ SPACE_MEMBER : "contains"
    FAMILY_SPACE ||--o{ FINANCE_SETUP : "has"
    FAMILY_SPACE ||--o{ INCOME_ENTRY : "has"
    FAMILY_SPACE ||--o{ TRANSACTION : "has"
    FAMILY_SPACE ||--o{ PLAN : "has"
    FAMILY_SPACE ||--o{ APP_NOTIFICATION : "has"
    FAMILY_SPACE ||--o{ FEEDBACK : "has"

    TRANSACTION ||--o{ RECEIPT_ITEM : "includes"
    USER ||--o{ INCOME_ENTRY : "recorded_by"
    USER ||--o{ TRANSACTION : "recorded_by"
    USER ||--o{ PLAN : "created_by"
    USER ||--o{ APP_NOTIFICATION : "recipient"
    USER ||--o{ FEEDBACK : "sender"

    USER {
        string id PK
        string email UK
        string password
        string fullName
        string profileImageUrl
        string activeSpaceId FK
        timestamp createdAt
        timestamp updatedAt
    }

    FAMILY_SPACE {
        string id PK
        string inviteCode UK
        string name
        string ownerId FK
        timestamp createdAt
        timestamp updatedAt
    }

    SPACE_MEMBER {
        string id PK
        string userId FK
        string spaceId FK
        enum role FK "KEPALA|PASANGAN|ANAK"
        decimal monthlyAllowance
        timestamp joinedAt
        timestamp createdAt
        timestamp updatedAt
    }

    FINANCE_SETUP {
        string id PK
        string spaceId FK
        decimal salary
        decimal needsAllocation
        decimal installments
        decimal savings
        decimal otherBills
        decimal extraIncomeAllocation
        timestamp createdAt
        timestamp updatedAt
    }

    CATEGORY_LIMIT {
        string id PK
        string spaceId FK
        string categoryId
        decimal limitAmount
        string categoryType "PRIMAR|SEKUNDER|TERSIER"
        timestamp createdAt
        timestamp updatedAt
    }

    INCOME_ENTRY {
        string id PK
        string spaceId FK
        string userId FK
        decimal amount
        string description
        date date
        timestamp createdAt
    }

    TRANSACTION {
        string id PK
        string spaceId FK
        string userId FK
        decimal amount
        string description
        string category
        date date
        boolean isPersonal
        timestamp createdAt
        index (spaceId, date)
    }

    RECEIPT_ITEM {
        string id PK
        string transactionId FK
        string name
        decimal unitPrice
        integer quantity
        decimal subtotal
    }

    PLAN {
        string id PK
        string spaceId FK
        string userId FK
        string name
        decimal targetAmount
        decimal currentAmount
        date targetDate
        enum priority "LOW|MEDIUM|HIGH"
        string category
        timestamp createdAt
        timestamp updatedAt
    }

    APP_NOTIFICATION {
        string id PK
        string spaceId FK
        string recipientId FK
        string title
        string message
        enum type "LIMIT_WARNING|TRANSACTION_ALERT|PLAN_PROGRESS|PLAN_COMPLETE"
        string referenceId
        boolean isRead
        timestamp createdAt
        index (spaceId, recipientId, isRead)
    }

    FEEDBACK {
        string id PK
        string spaceId FK
        string userId FK
        string content
        string sentiment "POSITIF|NETRAL|NEGATIF"
        timestamp createdAt
    }
```

## Relasi & Index Wajib
- `@ManyToOne` untuk foreign key
- `@OneToMany` untuk relasi dengan `cascade: true` pada Transaction→ReceiptItem
- Index komposit `(spaceId, date)` pada Transaction, `(spaceId, recipientId, isRead)` pada AppNotification
- `@Index({ unique: true })` pada `inviteCode` FamilySpace

## Enum & Constants
```typescript
export enum FamilyRole {
  KEPALA = 'KEPALA',
  PASANGAN = 'PASANGAN',
  ANAK = 'ANAK',
}

export enum PlanPriority {
  LOW = 'LOW',
  MEDIUM = 'MEDIUM',
  HIGH = 'HIGH',
}

export enum NotificationType {
  LIMIT_WARNING = 'LIMIT_WARNING',
  TRANSACTION_ALERT = 'TRANSACTION_ALERT',
  PLAN_PROGRESS = 'PLAN_PROGRESS',
  PLAN_COMPLETE = 'PLAN_COMPLETE',
}

export enum Sentiment {
  POSITIF = 'POSITIF',
  NETRAL = 'NETRAL',
  NEGATIF = 'NEGATIF',
}

export enum CategoryType {
  PRIMAR = 'PRIMAR',
  SEKUNDER = 'SEKUNDER',
  TERSIER = 'TERSIER',
}
```

## Contoh Entity dengan DecimalTransformer

```typescript
// src/modules/spaces/entities/family-space.entity.ts
import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  UpdateDateColumn,
  OneToMany,
  Index,
} from 'typeorm';
import { SpaceMember } from './space-member.entity';
import { FinanceSetup } from '../finance-setup/entities/finance-setup.entity';
import { IncomeEntry } from '../incomes/entities/income-entry.entity';
import { Transaction } from '../transactions/entities/transaction.entity';
import { Plan } from '../plans/entities/plan.entity';
import { AppNotification } from '../notifications/entities/app-notification.entity';
import { Feedback } from '../feedback/entities/feedback.entity';
import { DecimalTransformer } from '../../../common/transformers/decimal.transformer';

@Entity('family_spaces')
export class FamilySpace {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ unique: true })
  @Index({ unique: true })
  inviteCode: string;

  @Column()
  name: string;

  @Column()
  ownerId: string;

  @CreateDateColumn()
  createdAt: Date;

  @UpdateDateColumn()
  updatedAt: Date;

  @OneToMany(() => SpaceMember, (sm) => sm.space)
  members: SpaceMember[];

  @OneToMany(() => FinanceSetup, (fs) => fs.space)
  financeSetups: FinanceSetup[];

  @OneToMany(() => IncomeEntry, (ie) => ie.space)
  incomeEntries: IncomeEntry[];

  @OneToMany(() => Transaction, (t) => t.space)
  transactions: Transaction[];

  @OneToMany(() => Plan, (p) => p.space)
  plans: Plan[];

  @OneToMany(() => AppNotification, (n) => n.space)
  notifications: AppNotification[];

  @OneToMany(() => Feedback, (f) => f.space)
  feedback: Feedback[];
}
```

```typescript
// src/modules/transactions/entities/transaction.entity.ts
import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  ManyToOne,
  Index,
} from 'typeorm';
import { FamilySpace } from '../../spaces/entities/family-space.entity';
import { User } from '../../users/entities/user.entity';
import { ReceiptItem } from './receipt-item.entity';
import { DecimalTransformer } from '../../../common/transformers/decimal.transformer';

@Entity('transactions')
@Index(['spaceId', 'date'])
export class Transaction {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column()
  spaceId: string;

  @Column()
  userId: string;

  @Column({ type: 'decimal', transformer: new DecimalTransformer() })
  amount: number;

  @Column()
  description: string;

  @Column()
  category: string;

  @Column('date')
  date: Date;

  @Column({ default: false })
  isPersonal: boolean;

  @CreateDateColumn()
  createdAt: Date;

  @ManyToOne(() => FamilySpace, { onDelete: 'CASCADE' })
  space: FamilySpace;

  @ManyToOne(() => User, { onDelete: 'CASCADE' })
  user: User;

  @OneToMany(() => ReceiptItem, (ri) => ri.transaction, { cascade: true })
  receiptItems: ReceiptItem[];
}
```

```typescript
// src/common/transformers/decimal.transformer.ts
import { type Transformer } from 'typeorm';

export class DecimalTransformer implements Transformer {
  private readonly precision = 2;

  from(value: number | null): number | null {
    if (value === null) return null;
    return Number(value.toFixed(this.precision));
  }

  to(value: number | null): number | null {
    if (value === null) return null;
    return Number(value.toFixed(this.precision));
  }
}
```

## File Konfigurasi TypeORM

```typescript
// src/config/typeorm.config.ts
import { TypeOrmModuleOptions } from '@nestjs/typeorm';
import { DecimalTransformer } from '../common/transformers/decimal.transformer';

export const typeOrmConfig: TypeOrmModuleOptions = {
  type: 'postgres',
  host: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT) || 5432,
  username: process.env.DB_USERNAME || 'postgres',
  password: process.env.DB_PASSWORD || 'postgres',
  database: process.env.DB_NAME || 'finfamily',
  entities: [__dirname + '/../**/*.entity{.ts,.js}'],
  synchronize: process.env.NODE_ENV !== 'production',
  logging: process.env.NODE_ENV === 'development',
  extra: {
    transformer: DecimalTransformer,
  },
};
```

## Command Docker Compose

```yaml
# docker-compose.yml
version: '3.8'
services:
  postgres:
    image: postgres:15-alpine
    container_name: finfamily-postgres
    environment:
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: postgres
      POSTGRES_DB: finfamily
    ports:
      - '5432:5432'
    volumes:
      - postgres-data:/var/lib/postgresql/data
volumes:
  postgres-data:
```

```bash
docker-compose up -d
```
