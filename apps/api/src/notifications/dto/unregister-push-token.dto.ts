import { IsString, Length, MaxLength } from 'class-validator';

export class UnregisterPushTokenDto {
  @IsString()
  @Length(20, 4096)
  @MaxLength(4096)
  token!: string;
}
