import { IsIn, IsOptional, IsString, MaxLength } from 'class-validator';

export class ReviewCampaignDto {
  @IsIn(['APPROVE', 'REJECT'])
  decision!: 'APPROVE' | 'REJECT';

  @IsOptional()
  @IsString()
  @MaxLength(500)
  notes?: string;
}
