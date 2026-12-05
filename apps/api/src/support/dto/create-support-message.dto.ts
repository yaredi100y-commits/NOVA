import { IsString, Matches, MaxLength, MinLength } from 'class-validator';

export class CreateSupportMessageDto {
  @IsString()
  @Matches(/\\S/)
  @MinLength(2)
  @MaxLength(4000)
  message!: string;
}
