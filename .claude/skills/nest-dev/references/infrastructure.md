# Guards, Interceptors, Caching & Config Patterns

## Table of Contents
- [Guard Template](#guard-template)
- [Interceptor Template](#interceptor-template)
- [Pipe Template](#pipe-template)
- [Decorator Template](#decorator-template)
- [Cache Service API](#cache-service-api)
- [Cache Interceptor](#cache-interceptor)
- [Rate Limiting](#rate-limiting)
- [Config Factories](#config-factories)
- [Global Setup (main.ts)](#global-setup-maints)
- [Testing Patterns](#testing-patterns)

## Guard Template

```typescript
import { Injectable, CanActivate, ExecutionContext } from '@nestjs/common';
import { Reflector } from '@nestjs/core';

@Injectable()
export class FeatureGuard implements CanActivate {
  constructor(private reflector: Reflector) {}

  canActivate(context: ExecutionContext): boolean {
    const request = context.switchToHttp().getRequest();
    // Guard logic here
    return true;
  }
}
```

Existing guards:
- `AuthGuard` — global JWT validation, skip with `@Public()`
- `RefreshTokenGuard` — validates refresh tokens
- `ThrottlerGuard` — rate limiting by user ID or IP

## Interceptor Template

```typescript
import {
  Injectable,
  NestInterceptor,
  ExecutionContext,
  CallHandler,
} from '@nestjs/common';
import { Observable, tap } from 'rxjs';

@Injectable()
export class FeatureInterceptor implements NestInterceptor {
  intercept(context: ExecutionContext, next: CallHandler): Observable<unknown> {
    const now = Date.now();
    return next.handle().pipe(
      tap(() => {
        const ms = Date.now() - now;
        console.log(`Request took ${ms}ms`);
      }),
    );
  }
}
```

Existing interceptors:
- `LoggingInterceptor` — logs HTTP method, URL, status, and response time
- `HttpCacheInterceptor` — caches GET responses (skips authenticated by default)

## Pipe Template

```typescript
import { PipeTransform, Injectable, BadRequestException } from '@nestjs/common';

@Injectable()
export class ParseObjectIdPipe implements PipeTransform<string> {
  transform(value: string): string {
    if (!Types.ObjectId.isValid(value)) {
      throw new BadRequestException('Invalid ID format');
    }
    return value;
  }
}
```

Existing pipes:
- `CustomValidationPipe` — global validation with `whitelist`, `forbidNonWhitelisted`, `transform`

## Decorator Template

```typescript
import { SetMetadata } from '@nestjs/common';

export const IS_PUBLIC_KEY = 'isPublic';
export const Public = () => SetMetadata(IS_PUBLIC_KEY, true);
```

Parameter decorator:
```typescript
import { createParamDecorator, ExecutionContext } from '@nestjs/common';

export const CurrentUser = createParamDecorator(
  (data: string | undefined, ctx: ExecutionContext) => {
    const request = ctx.switchToHttp().getRequest();
    const user = request.user;
    return data ? user?.[data] : user;
  },
);
```

Existing decorators:
- `@Public()` — skip auth
- `@CurrentUser()` / `@CurrentUser('sub')` — inject JWT payload
- `@CacheKey('key')` — custom cache key
- `@CacheTTL(ms)` — custom cache TTL
- `@NoCache()` — skip caching
- `@SkipThrottle()` — skip rate limiting

## Cache Service API

`CacheService` from `#shared/index.js` — Redis with in-memory fallback:

```typescript
import { CacheService } from '#shared/index.js';

@Injectable()
export class FeatureService {
  constructor(private readonly cacheService: CacheService) {}

  async findById(id: string) {
    // Read-through cache
    return this.cacheService.getOrSet(
      `feature:${id}`,
      () => this.featureModel.findById(id).exec(),
      300_000, // 5 min TTL
    );
  }

  async update(id: string, data: UpdateDto) {
    const result = await this.featureModel.findByIdAndUpdate(id, data, { new: true });
    // Invalidate cache
    await this.cacheService.del(`feature:${id}`);
    return result;
  }
}
```

Full API:
```typescript
get<T>(key: string): Promise<T | undefined>
set<T>(key: string, value: T, ttl?: number): Promise<void>
del(key: string): Promise<void>
getOrSet<T>(key: string, factory: () => Promise<T>, ttl?: number): Promise<T>
mget<T>(...keys: string[]): Promise<(T | undefined)[]>
mset<T>(entries: Array<{ key: string; value: T; ttl?: number }>): Promise<void>
clear(): Promise<void>
```

Default TTL: 300,000ms (5 minutes).

## Cache Interceptor

The `HttpCacheInterceptor` auto-caches GET responses:

```typescript
// Custom cache key and TTL on a route
@Get('popular')
@CacheKey('popular-features')
@CacheTTL(600_000) // 10 min
findPopular() { ... }

// Skip caching
@Get('me')
@NoCache()
findMine() { ... }
```

Rules:
- Only caches GET requests
- Skips authenticated requests by default
- `@Public()` routes are cached
- Override with `@CacheKey()` and `@CacheTTL()`

## Rate Limiting

Three tiers configured globally:

| Tier   | Limit    | Window |
|--------|----------|--------|
| short  | 10 req   | 1 sec  |
| medium | 100 req  | 1 min  |
| long   | 1000 req | 1 hour |

```typescript
// Skip rate limiting on a route
@SkipThrottle()
@Get('health')
check() { ... }

// Custom per-route throttle (auth endpoints)
@Throttle({ short: { limit: 10, ttl: 60000 } })
@Post('sign-in')
signIn() { ... }
```

ThrottlerGuard tracks by user ID (authenticated) or IP (anonymous).

## Config Factories

All in `src/config/`:

```typescript
// database.config.ts
export const databaseConfig = (): MongooseModuleFactoryOptions => ({
  uri: process.env.MONGO_URI,
  minPoolSize: 10,
  maxPoolSize: 50,
});

// jwt.config.ts
export const jwtConfig = (): JwtModuleOptions => ({
  secret: process.env.JWT_SECRET,
  signOptions: { expiresIn: '15m' },
});

// redis.config.ts — Redis connection for CacheService
// throttler.config.ts — Rate limit tiers
```

Environment variables:
```
MONGO_URI, JWT_SECRET, JWT_REFRESH_SECRET,
REDIS_HOST, REDIS_PORT, REDIS_PASSWORD,
GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET,
MAILJET_API_KEY, MAILJET_SECRET_KEY,
EMAIL_FROM, APP_URL, CORS_ORIGIN, NODE_ENV
```

## Global Setup (main.ts)

```typescript
// Middleware order in main.ts:
app.use(helmet());
app.use(compression({ threshold: 1024 }));
app.enableCors({ origin: process.env.CORS_ORIGIN || '*' });

// Global pipes
app.useGlobalPipes(new CustomValidationPipe());

// Global filters
app.useGlobalFilters(new GlobalExceptionFilter());

// Global interceptors
app.useGlobalInterceptors(new LoggingInterceptor());

// Global guards (registered in AppModule via APP_GUARD):
// - AuthGuard (JWT)
// - ThrottlerGuard

// Swagger
const config = new DocumentBuilder()
  .setTitle('Project API')
  .addBearerAuth({ type: 'http', scheme: 'bearer' }, 'JWT-auth')
  .build();
SwaggerModule.setup('api', app, document);

await app.listen(3000);
```

## Testing Patterns

Unit tests alongside source: `feature.service.spec.ts`

```typescript
import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { FeatureService } from './feature.service';
import { Feature } from './feature.schema';

describe('FeatureService', () => {
  let service: FeatureService;
  let model: Model<FeatureDocument>;

  beforeEach(async () => {
    const module: TestingModule = await Test.createTestingModule({
      providers: [
        FeatureService,
        {
          provide: getModelToken(Feature.name),
          useValue: {
            find: jest.fn(),
            findById: jest.fn(),
            create: jest.fn(),
            findByIdAndUpdate: jest.fn(),
            findByIdAndDelete: jest.fn(),
          },
        },
        {
          provide: CacheService,
          useValue: {
            get: jest.fn(),
            set: jest.fn(),
            del: jest.fn(),
            getOrSet: jest.fn(),
          },
        },
      ],
    }).compile();

    service = module.get<FeatureService>(FeatureService);
    model = module.get(getModelToken(Feature.name));
  });

  it('should throw NotFoundException when feature not found', async () => {
    jest.spyOn(model, 'findById').mockReturnValue({
      populate: jest.fn().mockResolvedValue(null),
    } as never);

    await expect(service.findById('id', 'userId')).rejects.toThrow(
      NotFoundException,
    );
  });
});
```

E2E tests in `test/`:
```typescript
import { Test } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import * as request from 'supertest';
import { AppModule } from '../src/app.module';

describe('Features (e2e)', () => {
  let app: INestApplication;

  beforeAll(async () => {
    const module = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    app = module.createNestApplication();
    await app.init();
  });

  it('/features (GET)', () => {
    return request(app.getHttpServer())
      .get('/features')
      .set('Authorization', `Bearer ${token}`)
      .expect(200);
  });

  afterAll(() => app.close());
});
```

Commands:
```bash
pnpm test                # Unit tests
pnpm test:watch          # Watch mode
pnpm test:cov            # Coverage
pnpm test:e2e            # E2E tests
```
