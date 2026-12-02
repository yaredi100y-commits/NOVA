import { StoryExpiry } from '@prisma/client';
import { IsEnum, IsOptional, IsString, IsUUID, MaxLength } from 'class-validator';

export class CreateStoryDto {
  @IsUUID()
  mediaAssetId!: string;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  caption?: string;

  @IsOptional()
  @IsEnum(StoryExpiry)
  expiry?: StoryExpiry;
}
