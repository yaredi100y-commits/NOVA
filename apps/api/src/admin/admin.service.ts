import {
  ConflictException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { Prisma } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { ManageableRoleCode } from './dto/change-user-role.dto';

@Injectable()
export class AdminService {
  constructor(private readonly prisma: PrismaService) {}

  listRoles() {
    return this.prisma.role.findMany({
      where: { code: { in: ['MEMBER', 'MODERATOR', 'ADMINISTRATOR', 'PLATFORM_OWNER'] } },
      orderBy: { code: 'asc' },
      select: { code: true, name: true, description: true },
    });
  }

  async getUserRoles(userId: string) {
    const user = await this.prisma.user.findFirst({
      where: { id: userId, status: 'ACTIVE', deletedAt: null },
      select: {
        id: true,
        profile: { select: { displayName: true, username: true } },
        roles: { select: { role: { select: { code: true, name: true } }, assignedAt: true } },
      },
    });
    if (!user) throw new NotFoundException('Active account not found');
    return user;
  }

  async assignRole(actorId: string, userId: string, roleCode: ManageableRoleCode) {
    this.assertNotSelf(actorId, userId);
    return this.prisma.$transaction(async (tx) => {
      const target = await tx.user.findFirst({
        where: { id: userId, status: 'ACTIVE', deletedAt: null },
        select: { id: true },
      });
      if (!target) throw new NotFoundException('Active account not found');

      const role = await tx.role.findUnique({ where: { code: roleCode }, select: { id: true, code: true } });
      if (!role) throw new NotFoundException('Role definition not found');

      const existing = await tx.userRole.findUnique({
        where: { userId_roleId: { userId, roleId: role.id } },
        select: { userId: true },
      });
      if (existing) throw new ConflictException('Account already has this role');

      await tx.userRole.create({ data: { userId, roleId: role.id, assignedBy: actorId } });
      await tx.securityAuditEvent.create({
        data: {
          actorId,
          eventType: 'admin.role.assigned',
          outcome: 'SUCCESS',
          reason: 'platform_owner_role_management',
          subjectId: userId,
          metadata: { roleCode: role.code, operation: 'assign' },
        },
      });
      return { userId, roleCode: role.code, assigned: true };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
  }

  async revokeRole(actorId: string, userId: string, roleCode: ManageableRoleCode) {
    this.assertNotSelf(actorId, userId);
    return this.prisma.$transaction(async (tx) => {
      const target = await tx.user.findFirst({
        where: { id: userId, status: 'ACTIVE', deletedAt: null },
        select: { id: true },
      });
      if (!target) throw new NotFoundException('Active account not found');

      const role = await tx.role.findUnique({ where: { code: roleCode }, select: { id: true, code: true } });
      if (!role) throw new NotFoundException('Role definition not found');

      const removed = await tx.userRole.deleteMany({ where: { userId, roleId: role.id } });
      if (removed.count !== 1) throw new NotFoundException('Role assignment not found');

      await tx.securityAuditEvent.create({
        data: {
          actorId,
          eventType: 'admin.role.revoked',
          outcome: 'SUCCESS',
          reason: 'platform_owner_role_management',
          subjectId: userId,
          metadata: { roleCode: role.code, operation: 'revoke' },
        },
      });
      return { userId, roleCode: role.code, revoked: true };
    }, { isolationLevel: Prisma.TransactionIsolationLevel.Serializable });
  }

  private assertNotSelf(actorId: string, userId: string): void {
    if (actorId === userId) throw new ConflictException('Administrators cannot change their own roles');
  }
}
