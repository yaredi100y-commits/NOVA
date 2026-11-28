import { IsEnum, IsOptional, IsString, MaxLength, MinLength, IsUUID } from 'class-validator';
import { ModerationReportReason, ModerationTargetType } from '@prisma/client';

export class CreateReportDto {
  @IsEnum(ModerationTargetType)
  targetType: ModerationTargetType;

  @IsString()
  @MinLength(1)
  @MaxLength(128)
  targetId: string;

  @IsOptional()
  @IsUUID()
  targetUserId?: string;

  @IsEnum(ModerationReportReason)
  reason: ModerationReportReason;

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  description?: string;
}
