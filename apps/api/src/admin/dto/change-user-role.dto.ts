import { IsIn } from 'class-validator';

export const MANAGEABLE_ROLE_CODES = ['MEMBER', 'MODERATOR', 'ADMINISTRATOR'] as const;
export type ManageableRoleCode = (typeof MANAGEABLE_ROLE_CODES)[number];

export class ChangeUserRoleDto {
  @IsIn(MANAGEABLE_ROLE_CODES)
  roleCode!: ManageableRoleCode;
}
