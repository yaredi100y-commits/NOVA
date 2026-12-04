import { IsDateString, IsOptional, IsString, MaxLength, MinLength } from 'class-validator';

export class UpdatePersonalDetailsDto {
  @IsOptional()
  @IsString()
  @MinLength(2)
  @MaxLength(160)
  legalName?: string;

  @IsOptional()
  @IsDateString()
  dateOfBirth?: string;

  @IsOptional()
  @IsString()
  @MaxLength(100)
  countryRegion?: string;
}
