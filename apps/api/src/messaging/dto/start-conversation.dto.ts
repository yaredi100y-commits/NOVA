import { IsString, Matches, MaxLength } from 'class-validator';

export class StartConversationDto {
  @IsString()
  @MaxLength(30)
  @Matches(/^[a-zA-Z0-9_]{3,30}$/)
  username!: string;
}
