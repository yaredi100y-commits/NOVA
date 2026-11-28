import { IsEnum, IsOptional, IsString, IsUrl, MaxLength } from 'class-validator';
import { AdPlacement } from '@prisma/client';

export class CreateCreativeDto {
  @IsString()
  @MaxLength(160)
  name!: string;

  @IsEnum(AdPlacement)
  placement!: AdPlacement;

  @IsString()
  @MaxLength(120)
  headline!: string;

  @IsOptional()
  @IsString()
  @MaxLength(500)
  body?: string;

  @IsOptional()
  @IsUrl({ protocols: ['https'], require_protocol: true })
  @MaxLength(2048)
  destinationUrl?: string;

  @IsOptional()
  @IsString()
  @MaxLength(512)
  mediaObjectKey?: string;
}
