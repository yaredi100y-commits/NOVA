import { IsBoolean, IsEmail, IsString, Length, Matches, MaxLength, IsTrue } from 'class-validator';

export class RegisterDto {
  @IsEmail()
  @MaxLength(320)
  email!: string;

  @IsString()
  @Length(12, 128)
  password!: string;

  @IsBoolean()
  @IsTrue()
  termsAccepted!: boolean;

  @IsBoolean()
  @IsTrue()
  privacyAccepted!: boolean;

  @IsString()
  @Length(2, 80)
  displayName!: string;

  @IsString()
  @Length(3, 30)
  @Matches(/^[a-zA-Z0-9_]+$/)
  username!: string;
}