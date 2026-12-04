import { IsString, Length } from 'class-validator';

export class AccountDeletionPasswordDto {
  @IsString()
  @Length(6, 72)
  currentPassword!: string;
}
