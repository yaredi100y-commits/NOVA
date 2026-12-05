import { ArrayUnique, IsArray, IsUUID } from 'class-validator';

export class ReorderPlaylistItemsDto {
  @IsArray()
  @ArrayUnique()
  @IsUUID('4', { each: true })
  contentIds: string[];
}
