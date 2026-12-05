import { IsIn, IsString, Matches, MaxLength, MinLength } from 'class-validator';

export class CreateSupportTicketDto {
  @IsIn(['ACCOUNT', 'LOGIN', 'PAYMENTS', 'CONTENT', 'SAFETY', 'BUG', 'OTHER'])
  category!: string;

  @IsString()
  @Matches(/\\S/)
  @MinLength(4)
  @MaxLength(120)
  subject!: string;

  @IsString()
  @Matches(/\\S/)
  @MinLength(10)
  @MaxLength(4000)
  message!: string;
}
