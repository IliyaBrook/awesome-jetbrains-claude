# Module, Controller & Service Patterns

## Table of Contents
- [Directory Structure](#directory-structure)
- [Module Template](#module-template)
- [Controller Template](#controller-template)
- [Service Template](#service-template)
- [Barrel Export Pattern](#barrel-export-pattern)
- [Auth Decorators](#auth-decorators)
- [Error Handling](#error-handling)

## Directory Structure

```
src/modules/feature-name/
├── feature-name.module.ts
├── feature-name.controller.ts
├── feature-name.service.ts
├── feature-name.schema.ts
├── dto/
│   ├── create-feature.dto.ts
│   ├── update-feature.dto.ts
│   └── index.ts
└── index.ts
```

Larger modules may add:
```
├── guards/
│   ├── feature.guard.ts
│   └── index.ts
├── decorators/
│   ├── feature.decorator.ts
│   └── index.ts
├── strategies/          # Passport strategies (auth module)
│   └── google.strategy.ts
└── feature-sub.service.ts  # Extra service (e.g., pack-generation.service.ts)
```

## Module Template

```typescript
import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { Feature, FeatureSchema } from './feature.schema';
import { FeatureController } from './feature.controller';
import { FeatureService } from './feature.service';

@Module({
  imports: [
    MongooseModule.forFeature([{ name: Feature.name, schema: FeatureSchema }]),
  ],
  controllers: [FeatureController],
  providers: [FeatureService],
  exports: [FeatureService],
})
export class FeatureModule {}
```

Key rules:
- Import `MongooseModule.forFeature` with schema registration
- Export services that other modules may need
- Import other modules when accessing their services (e.g., `RoutesModule`)

## Controller Template

```typescript
// noinspection ES6PreferShortImport

import {
  Controller,
  Get,
  Post,
  Body,
  Patch,
  Param,
  Delete,
  Query,
  HttpCode,
  HttpStatus,
} from '@nestjs/common';
import {
  ApiTags,
  ApiOperation,
  ApiResponse,
  ApiBearerAuth,
} from '@nestjs/swagger';
import { FeatureService } from './feature.service';
import { CreateFeatureDto, UpdateFeatureDto } from './dto';
import { Public, CurrentUser } from '#modules/auth/index.js';
import { PaginationDto } from '#shared/index.js';

@ApiTags('Features')
@Controller('features')
export class FeatureController {
  constructor(private readonly featureService: FeatureService) {}

  @Post()
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Create a new feature' })
  @ApiResponse({ status: 201, description: 'Feature created' })
  create(
    @Body() createDto: CreateFeatureDto,
    @CurrentUser('sub') userId: string,
  ) {
    return this.featureService.create(createDto, userId);
  }

  @Get()
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Get user features with pagination' })
  @ApiResponse({ status: 200, description: 'Returns paginated features' })
  findAll(
    @CurrentUser('sub') userId: string,
    @Query() paginationDto: PaginationDto,
  ) {
    return this.featureService.findAllPaginated(userId, paginationDto);
  }

  @Get(':id')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Get feature by ID' })
  @ApiResponse({ status: 200, description: 'Returns the feature' })
  @ApiResponse({ status: 404, description: 'Feature not found' })
  findOne(@Param('id') id: string, @CurrentUser('sub') userId: string) {
    return this.featureService.findById(id, userId);
  }

  @Patch(':id')
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Update feature' })
  @ApiResponse({ status: 200, description: 'Feature updated' })
  @ApiResponse({ status: 404, description: 'Feature not found' })
  update(
    @Param('id') id: string,
    @Body() updateDto: UpdateFeatureDto,
    @CurrentUser('sub') userId: string,
  ) {
    return this.featureService.update(id, updateDto, userId);
  }

  @Delete(':id')
  @ApiBearerAuth()
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiOperation({ summary: 'Delete feature' })
  @ApiResponse({ status: 204, description: 'Feature deleted' })
  @ApiResponse({ status: 404, description: 'Feature not found' })
  remove(@Param('id') id: string, @CurrentUser('sub') userId: string) {
    return this.featureService.remove(id, userId);
  }
}
```

Key rules:
- `// noinspection ES6PreferShortImport` at top of controller files
- `@ApiTags('FeatureName')` on class — matches Swagger grouping
- `@ApiBearerAuth()` on every authenticated endpoint
- `@Public()` for unauthenticated endpoints
- `@CurrentUser('sub')` extracts userId from JWT payload
- `@HttpCode(HttpStatus.NO_CONTENT)` on DELETE endpoints
- Controllers are thin — no business logic, just delegate to service
- Return service result directly (no manual `res.json()`)

## Service Template

```typescript
import {
  Injectable,
  NotFoundException,
  ForbiddenException,
} from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { Feature, FeatureDocument } from './feature.schema';
import { CreateFeatureDto, UpdateFeatureDto } from './dto';
import {
  CacheService,
  PaginatedResponse,
  PaginationDto,
} from '#shared/index.js';

@Injectable()
export class FeatureService {
  constructor(
    @InjectModel(Feature.name) private featureModel: Model<FeatureDocument>,
    private readonly cacheService: CacheService,
  ) {}

  async create(
    createDto: CreateFeatureDto,
    userId: string,
  ): Promise<FeatureDocument> {
    const feature = new this.featureModel({
      ...createDto,
      userId: new Types.ObjectId(userId),
    });
    return feature.save();
  }

  async findById(id: string, userId?: string): Promise<FeatureDocument> {
    const feature = await this.featureModel.findById(id);

    if (!feature) {
      throw new NotFoundException('Feature not found');
    }

    if (userId && feature.userId.toString() !== userId) {
      throw new ForbiddenException('You can only access your own features');
    }

    return feature;
  }

  async findAllPaginated(
    userId: string,
    paginationDto: PaginationDto,
  ): Promise<PaginatedResponse<FeatureDocument>> {
    const limit = paginationDto.limit || 20;
    const query: Record<string, unknown> = {
      userId: new Types.ObjectId(userId),
    };

    if (paginationDto.cursor) {
      query._id = { $lt: new Types.ObjectId(paginationDto.cursor) };
    }

    const items = await this.featureModel
      .find(query)
      .sort({ _id: -1 })
      .limit(limit + 1)
      .exec();

    const hasMore = items.length > limit;
    const data = hasMore ? items.slice(0, limit) : items;
    const nextCursor = hasMore
      ? data[data.length - 1]._id.toString()
      : null;

    return { data, nextCursor, hasMore };
  }

  async update(
    id: string,
    updateDto: UpdateFeatureDto,
    userId: string,
  ): Promise<FeatureDocument> {
    await this.findById(id, userId); // Check ownership

    const updated = await this.featureModel.findByIdAndUpdate(id, updateDto, {
      new: true,
    });

    return updated!;
  }

  async remove(id: string, userId: string): Promise<void> {
    await this.findById(id, userId); // Check ownership
    await this.featureModel.findByIdAndDelete(id);
  }
}
```

Key rules:
- `@InjectModel(Feature.name)` — inject Mongoose model
- `new Types.ObjectId(userId)` — convert string IDs for queries
- `findByIdAndUpdate(id, data, { new: true })` — return updated document
- Ownership pattern: `findById` checks ownership, reuse in `update`/`remove`
- `NotFoundException` for missing documents, `ForbiddenException` for ownership violations
- Pagination: query `limit + 1`, slice to detect `hasMore`
- Private helpers for calculations (prefix with `private`)

## Barrel Export Pattern

Every module MUST have `index.ts`:

```typescript
// src/modules/feature-name/index.ts
export * from './feature-name.module';
export * from './feature-name.service';
export * from './feature-name.controller';
export * from './feature.schema';
export * from './dto';
```

For sub-directories (guards, decorators):
```typescript
// src/modules/auth/guards/index.ts
export { AuthGuard } from './auth.guard';
export { RefreshTokenGuard } from './refresh-token.guard';
```

Use `export type { X }` for type-only exports:
```typescript
export type { JwtPayload } from './auth.service';
export type { FeatureDocument } from './feature.schema';
```

Root modules barrel:
```typescript
// src/modules/index.ts
export * from './auth';
export * from './packs';
export * from './items';
// ... all modules
```

## Auth Decorators

```typescript
// Skip authentication
@Public()

// Get full JWT payload
@CurrentUser() user: JwtPayload

// Get specific field
@CurrentUser('sub') userId: string
@CurrentUser('email') email: string

// JwtPayload shape:
interface JwtPayload {
  sub: string;      // User ID
  email: string;
  username: string;
}
```

## Error Handling

Use NestJS built-in exceptions — they are caught by `GlobalExceptionFilter`:

```typescript
import {
  NotFoundException,
  ForbiddenException,
  BadRequestException,
  ConflictException,
  UnauthorizedException,
} from '@nestjs/common';

// 404 — resource not found
throw new NotFoundException('Pack not found');

// 403 — wrong user
throw new ForbiddenException('You can only access your own packs');

// 400 — validation/logic error
throw new BadRequestException('End date must be after start date');

// 409 — duplicate
throw new ConflictException('Email already exists');

// 401 — auth failure
throw new UnauthorizedException('Invalid token');
```

Error response format (handled by `GlobalExceptionFilter`):
```json
{
  "statusCode": 400,
  "message": ["error message"],
  "error": "Bad Request",
  "path": "/api/features",
  "timestamp": "2026-02-12T10:30:00.000Z"
}
```
