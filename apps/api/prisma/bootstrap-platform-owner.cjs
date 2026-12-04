'use strict';

const { PrismaClient } = require('@prisma/client');

const prisma = new PrismaClient();

async function main() {
  const userId = process.env.WINNA_BOOTSTRAP_OWNER_USER_ID;
  const confirmation = process.env.WINNA_BOOTSTRAP_CONFIRM;

  if (!userId || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)) {
    throw new Error('Set WINNA_BOOTSTRAP_OWNER_USER_ID to the verified account UUID.');
  }
  if (confirmation !== 'GRANT_PLATFORM_OWNER') {
    throw new Error('Explicit confirmation missing. Set WINNA_BOOTSTRAP_CONFIRM=GRANT_PLATFORM_OWNER.');
  }

  await prisma.$transaction(async (tx) => {
    // Serialize bootstrap attempts so two operators cannot create competing first owners.
    await tx.$queryRaw`SELECT pg_advisory_xact_lock(741928361045)`;

    const ownerRole = await tx.role.findUnique({ where: { code: 'PLATFORM_OWNER' } });
    if (!ownerRole) throw new Error('PLATFORM_OWNER role is missing; apply database migrations first.');

    const existingOwner = await tx.userRole.findFirst({
      where: { roleId: ownerRole.id },
      select: { userId: true },
    });
    if (existingOwner) throw new Error('A PLATFORM_OWNER is already assigned. Bootstrap is one-time and will not run again.');

    const target = await tx.user.findFirst({
      where: { id: userId, status: 'ACTIVE', deletedAt: null, emailVerifiedAt: { not: null } },
      select: { id: true },
    });
    if (!target) throw new Error('Target account must exist, be active, and have a verified email.');

    await tx.userRole.create({
      data: { userId: target.id, roleId: ownerRole.id, assignedBy: null },
    });
    await tx.securityAuditEvent.create({
      data: {
        actorId: null,
        eventType: 'admin.platform_owner.bootstrapped',
        outcome: 'SUCCESS',
        reason: 'controlled_one_time_bootstrap',
        subjectId: target.id,
        metadata: { roleCode: 'PLATFORM_OWNER', method: 'deployment_operator' },
      },
    });
  }, { isolationLevel: 'Serializable', timeout: 15000 });

  process.stdout.write('Platform Owner bootstrap completed. Role assignment and audit event committed.\n');
}

main()
  .catch((error) => {
    process.stderr.write(`Platform Owner bootstrap refused: ${error.message}\n`);
    process.exitCode = 1;
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
