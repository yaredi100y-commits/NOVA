import { IsBoolean, IsOptional } from 'class-validator';

export class UpdateNotificationPreferencesDto {
  @IsOptional()
  @IsBoolean()
  pushSocial?: boolean;

  @IsOptional()
  @IsBoolean()
  pushMessages?: boolean;

  @IsOptional()
  @IsBoolean()
  pushSystem?: boolean;
}
