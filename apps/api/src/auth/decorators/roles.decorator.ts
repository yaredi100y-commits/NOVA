import { SetMetadata } from '@nestjs/common';

export const ROLES_KEY = 'nova_required_roles';
export const Roles = (...roles: string[]) => SetMetadata(ROLES_KEY, roles);