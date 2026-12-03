import { IsBoolean, IsDateString, IsEmail, IsString, Length, Matches, MaxLength, IsIn } from 'class-validator';

export class RegisterDto {
  @IsEmail()
  @MaxLength(320)
  email!: string;

  @IsString()
  @Length(12, 72)
  password!: string;

  @IsDateString({ strict: true })
  dateOfBirth!: string;

  @IsBoolean()
  @IsIn([true])
  termsAccepted!: boolean;

  @IsBoolean()
  @IsIn([true])
  privacyAccepted!: boolean;

  @IsString()
  @Length(2, 80)
  displayName!: string;

  @IsString()
  @Length(3, 30)
  @Matches(/^[a-zA-Z0-9_]+$/)
  username!: string;
}