import { ContentType, ContentVisibility } from '@prisma/client';
import { IsBoolean, IsEnum, IsInt, IsOptional, IsString, MaxLength, Min, MinLength } from 'class-validator';

export class CreateContentDto {
  @IsEnum(ContentType)
  type: ContentType;

  @IsOptional()
  @IsEnum(ContentVisibility)
  visibility?: ContentVisibility;

  @IsOptional()
  @IsString()
  @MaxLength(200)
  title?: string;

  @IsOptional()
  @IsString()
  @MinLength(1)
  @MaxLength(50000)
  body?: string;

  @IsOptional()
  @IsString()
  @MinLength(1)
  @MaxLength(512)
  mediaObjectKey?: string;

  @IsOptional()
  @IsString()
  @MaxLength(512)
  thumbnailObjectKey?: string;

  @IsOptional()
  @IsInt()
  @Min(1)
  durationSeconds?: number;

  @IsOptional()
  @IsBoolean()
  allowComments?: boolean;

  @IsOptional()
  @IsBoolean()
  allowDownloads?: boolean;

  @IsOptional()
  @IsBoolean()
  publish?: boolean;
}
