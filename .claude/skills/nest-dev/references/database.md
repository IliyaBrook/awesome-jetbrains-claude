# Schema, DTO & Database Patterns

## Table of Contents
- [Schema Template](#schema-template)
- [Embedded Documents](#embedded-documents)
- [Indexing](#indexing)
- [DTO Template](#dto-template)
- [Update DTO Pattern](#update-dto-pattern)
- [Validation Decorators Reference](#validation-decorators-reference)
- [Swagger Decorators](#swagger-decorators)
- [Cursor-Based Pagination](#cursor-based-pagination)
- [Mongoose Query Patterns](#mongoose-query-patterns)

## Schema Template

```typescript
import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { HydratedDocument, Types } from 'mongoose';

export type FeatureDocument = HydratedDocument<Feature>;

@Schema({ timestamps: true, collection: 'features' })
export class Feature {
  @Prop({ type: Types.ObjectId, ref: 'User', required: true, index: true })
  userId: Types.ObjectId;

  @Prop({ required: true, trim: true, maxlength: 100 })
  name: string;

  @Prop({ trim: true, maxlength: 500 })
  description?: string;

  @Prop({ enum: ['active', 'archived'], default: 'active' })
  status: string;

  @Prop({ default: false })
  isPublic: boolean;

  @Prop({ type: Types.ObjectId, ref: 'Category' })
  categoryId?: Types.ObjectId;
}

export const FeatureSchema = SchemaFactory.createForClass(Feature);

// Compound indexes
FeatureSchema.index({ userId: 1, status: 1 });
FeatureSchema.index({ userId: 1, createdAt: -1 });
```

Key rules:
- Always `{ timestamps: true }` — adds `createdAt`/`updatedAt`
- Specify `collection` name explicitly
- `HydratedDocument<T>` for document type
- Refs: `{ type: Types.ObjectId, ref: 'ModelName' }`
- `select: false` for sensitive fields (e.g., passwords)
- `trim: true` for string fields
- `index: true` on frequently queried fields

### `@Prop()` Options

```typescript
@Prop({ required: true })                    // Not null
@Prop({ unique: true })                      // Unique constraint
@Prop({ default: 'active' })                 // Default value
@Prop({ enum: ['a', 'b', 'c'] })            // Enum validation
@Prop({ select: false })                     // Excluded from queries by default
@Prop({ index: true })                       // Single-field index
@Prop({ sparse: true })                      // Sparse index (skip nulls)
@Prop({ trim: true, maxlength: 100 })        // String sanitization
@Prop({ min: 0, max: 100 })                  // Number range
@Prop({ type: Types.ObjectId, ref: 'User' }) // Reference
@Prop([String])                              // Array of strings
@Prop({ type: [{ type: Types.ObjectId, ref: 'Tag' }] }) // Array of refs
```

## Embedded Documents

For sub-documents (like items in a pack), define an interface and use raw schema:

```typescript
export interface PackItem {
  _id?: Types.ObjectId;
  itemId?: Types.ObjectId;
  categoryId: Types.ObjectId;
  customName?: string;
  isPacked: boolean;
  quantity: number;
  weight: number;
  createdAt: Date;
}

@Schema({ timestamps: true, collection: 'packs' })
export class Pack {
  @Prop({
    type: [
      {
        itemId: { type: Types.ObjectId, ref: 'Item' },
        categoryId: { type: Types.ObjectId, ref: 'Category', required: true },
        customName: String,
        isPacked: { type: Boolean, default: false },
        quantity: { type: Number, default: 1, min: 1 },
        weight: { type: Number, default: 0, min: 0 },
        createdAt: { type: Date, default: Date.now },
      },
    ],
    default: [],
  })
  items: PackItem[];
}
```

## Indexing

```typescript
const schema = SchemaFactory.createForClass(Feature);

// Single field
schema.index({ userId: 1 });

// Compound (query pattern: userId + status)
schema.index({ userId: 1, status: 1 });

// Descending sort
schema.index({ userId: 1, createdAt: -1 });

// Sparse (only index documents that have the field)
schema.index({ shareCode: 1 }, { sparse: true });

// Unique compound
schema.index({ userId: 1, slug: 1 }, { unique: true });
```

## DTO Template

```typescript
import {
  IsString,
  IsNotEmpty,
  MaxLength,
  IsOptional,
  IsNumber,
  Min,
  Max,
  IsMongoId,
  IsDateString,
  IsBoolean,
  IsIn,
  IsArray,
  ValidateNested,
} from 'class-validator';
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';

export class CreateFeatureDto {
  @ApiProperty({ example: 'My Feature', maxLength: 100 })
  @IsString()
  @IsNotEmpty()
  @MaxLength(100)
  name: string;

  @ApiPropertyOptional({ example: 'Description text', maxLength: 500 })
  @IsOptional()
  @IsString()
  @MaxLength(500)
  description?: string;

  @ApiPropertyOptional({ example: '507f1f77bcf86cd799439011' })
  @IsOptional()
  @IsMongoId()
  categoryId?: string;

  @ApiPropertyOptional({ example: 'active', enum: ['active', 'archived'] })
  @IsOptional()
  @IsString()
  @IsIn(['active', 'archived'])
  status?: string;

  @ApiPropertyOptional({ example: 25 })
  @IsOptional()
  @IsNumber()
  @Min(1)
  @Max(100)
  quantity?: number;

  @ApiProperty({ example: '2025-07-09' })
  @IsDateString()
  @IsNotEmpty()
  startDate: string;

  @ApiPropertyOptional({ example: true })
  @IsOptional()
  @IsBoolean()
  isPublic?: boolean;
}
```

Key rules:
- `@ApiProperty` for required fields, `@ApiPropertyOptional` for optional
- Always include `example` in Swagger decorators
- `@IsOptional()` must come before other validators on optional fields
- `@IsNotEmpty()` on required string fields to reject empty strings
- Order: Swagger decorator -> `@IsOptional` (if optional) -> type validators -> constraints

## Update DTO Pattern

```typescript
import { PartialType } from '@nestjs/swagger';
import { CreateFeatureDto } from './create-feature.dto';

export class UpdateFeatureDto extends PartialType(CreateFeatureDto) {}
```

Use `PartialType` from `@nestjs/swagger` (not `@nestjs/mapped-types`) — preserves Swagger metadata.

For DTOs with extra update-only fields:

```typescript
export class UpdateFeatureDto extends PartialType(CreateFeatureDto) {
  @ApiPropertyOptional({ example: 'completed', enum: ['active', 'completed'] })
  @IsOptional()
  @IsIn(['active', 'completed'])
  status?: string;
}
```

## Validation Decorators Reference

```typescript
// Strings
@IsString()
@IsNotEmpty()           // Rejects empty string
@MaxLength(100)
@MinLength(3)
@IsEmail()
@Matches(/^[a-z]+$/)   // Regex

// Numbers
@IsNumber()
@IsInt()
@Min(0)
@Max(100)

// Booleans
@IsBoolean()

// Dates
@IsDateString()         // ISO 8601 string
@IsDate()               // Date object (with transform)

// MongoDB
@IsMongoId()            // Valid ObjectId string

// Enums
@IsIn(['a', 'b', 'c']) // String enum
@IsEnum(MyEnum)         // TypeScript enum

// Arrays
@IsArray()
@ArrayMinSize(1)
@ArrayMaxSize(50)

// Nested objects
@ValidateNested({ each: true })
@Type(() => NestedDto)

// Optional
@IsOptional()           // Field can be undefined/null
```

## Swagger Decorators

```typescript
// Required field
@ApiProperty({ example: 'value', description: 'Field description' })

// Optional field
@ApiPropertyOptional({ example: 'value' })

// Enum
@ApiProperty({ example: 'active', enum: ['active', 'archived'] })

// Array
@ApiProperty({ type: [String], example: ['tag1', 'tag2'] })

// Nested
@ApiProperty({ type: NestedDto })

// Controller-level
@ApiTags('Features')              // Swagger grouping
@ApiBearerAuth()                  // JWT auth marker

// Endpoint-level
@ApiOperation({ summary: 'Create a feature' })
@ApiResponse({ status: 201, description: 'Created', type: FeatureDto })
@ApiResponse({ status: 404, description: 'Not found' })
@ApiQuery({ name: 'status', required: false, enum: ['active', 'archived'] })
```

## Cursor-Based Pagination

### Simple cursor (by `_id`)

```typescript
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
  const nextCursor = hasMore ? data[data.length - 1]._id.toString() : null;

  return { data, nextCursor, hasMore };
}
```

### Compound cursor (by date + `_id`)

Use when sorting by a non-unique field (e.g., `startDate`):

```typescript
if (paginationDto.cursor) {
  const [cursorDateStr, cursorId] = paginationDto.cursor.split('_');
  const cursorDate = new Date(cursorDateStr);

  query.$or = [
    { startDate: { $lt: cursorDate } },
    {
      startDate: cursorDate,
      _id: { $lt: new Types.ObjectId(cursorId) },
    },
  ];
}

const items = await this.model
  .find(query)
  .sort({ startDate: -1, _id: -1 })
  .limit(limit + 1)
  .exec();

// Build compound cursor
const nextCursor = hasMore
  ? `${data[data.length - 1].startDate.toISOString()}_${data[data.length - 1]._id.toString()}`
  : null;
```

### Shared types (from `#shared/index.js`):

```typescript
export class PaginationDto {
  @IsOptional()
  @IsNumber()
  @Min(1)
  @Max(100)
  limit?: number = 20;

  @IsOptional()
  @IsString()
  cursor?: string;
}

export interface PaginatedResponse<T> {
  data: T[];
  nextCursor: string | null;
  hasMore: boolean;
}
```

## Mongoose Query Patterns

```typescript
// Find with populate
await this.model
  .findById(id)
  .populate('routeId')                           // Full populate
  .populate('items.categoryId', 'name slug');    // Select specific fields

// Find with filters
await this.model
  .find({ userId: new Types.ObjectId(userId), status: 'active' })
  .select('-items -todos')                       // Exclude fields
  .sort({ createdAt: -1 })
  .limit(20)
  .exec();

// Nested populate
await this.model.find(query).populate({
  path: 'routeId',
  select: 'name location',
  populate: {
    path: 'groupId',
    select: 'name slug',
  },
});

// Update and return new
await this.model.findByIdAndUpdate(id, updateData, { new: true });

// Delete
await this.model.findByIdAndDelete(id);

// Convert string to ObjectId
new Types.ObjectId(stringId);
```
