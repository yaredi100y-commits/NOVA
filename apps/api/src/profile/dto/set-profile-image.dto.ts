import { IsUUID } from 'class-validator';

export class SetProfileImageDto {
  @IsUUID()
  assetId!: string;
}
