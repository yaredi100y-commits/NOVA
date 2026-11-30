import { IsIn, IsString, Length, MaxLength } from 'class-validator';

export class RegisterPushTokenDto {
  @IsString()
  @Length(20, 4096)
  @MaxLength(4096)
  token!: string;

  @IsString()
  @IsIn(['android', 'ios'])
  platform!: 'android' | 'ios';
}
