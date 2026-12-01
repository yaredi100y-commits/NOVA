import { ArrayMaxSize, ArrayMinSize, IsArray, IsString, Matches, MaxLength } from 'class-validator';

export class CreateGroupConversationDto {
  @IsString()
  @MaxLength(80)
  title!: string;

  @IsArray()
  @ArrayMinSize(2)
  @ArrayMaxSize(30)
  @IsString({ each: true })
  @Matches(/^[a-zA-Z0-9_]{3,30}$/, { each: true })
  usernames!: string[];
}
