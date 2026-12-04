import { IsString, Length } from 'class-validator';

export class ChangePasswordDto {
  @IsString()
  @Length(6, 72)
  currentPassword!: string;

  @IsString()
  @Length(12, 72)
  newPassword!: string;
}
