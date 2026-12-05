import { BadRequestException, ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { randomBytes } from 'node:crypto';
import { SupportTicketStatus } from '@prisma/client';
import { PrismaService } from '../prisma/prisma.service';
import { CreateSupportTicketDto } from './dto/create-support-ticket.dto';

@Injectable()
export class SupportService {
  constructor(private readonly prisma: PrismaService) {}

  async create(userId: string, input: CreateSupportTicketDto) {
    const ticketNumber = 'WN-' + Date.now().toString(36).toUpperCase() +
      '-' + randomBytes(3).toString('hex').toUpperCase();
    return this.prisma.supportTicket.create({
      data: {
        ticketNumber,
        userId,
        category: input.category,
        subject: input.subject.trim(),
        messages: { create: { senderId: userId, body: input.message.trim() } },
      },
      include: { messages: { orderBy: { createdAt: 'asc' } } },
    });
  }

  listMine(userId: string) {
    return this.prisma.supportTicket.findMany({
      where: { userId },
      orderBy: { updatedAt: 'desc' },
      select: {
        id: true, ticketNumber: true, category: true, subject: true,
        status: true, createdAt: true, updatedAt: true,
        _count: { select: { messages: true } },
      },
    });
  }

  async getMine(userId: string, ticketId: string) {
    const ticket = await this.prisma.supportTicket.findFirst({
      where: { id: ticketId, userId },
      include: {
        messages: {
          orderBy: { createdAt: 'asc' },
          select: { id: true, senderId: true, body: true, createdAt: true },
        },
      },
    });
    if (!ticket) throw new NotFoundException('Support ticket not found');
    return ticket;
  }

  async addCustomerMessage(userId: string, ticketId: string, message: string) {
    const ticket = await this.prisma.supportTicket.findFirst({ where: { id: ticketId, userId } });
    if (!ticket) throw new NotFoundException('Support ticket not found');
    if (ticket.status === SupportTicketStatus.CLOSED) {
      throw new ForbiddenException('This ticket is closed. Create a new support request.');
    }
    await this.prisma.$transaction([
      this.prisma.supportTicketMessage.create({
        data: { ticketId, senderId: userId, body: message.trim() },
      }),
      this.prisma.supportTicket.update({
        where: { id: ticketId },
        data: { status: SupportTicketStatus.OPEN, updatedAt: new Date() },
      }),
    ]);
    return this.getMine(userId, ticketId);
  }

  listForStaff(status?: string) {
    if (status && !Object.values(SupportTicketStatus).includes(status as SupportTicketStatus)) {
      throw new BadRequestException('Invalid support ticket status');
    }
    return this.prisma.supportTicket.findMany({
      where: status ? { status: status as SupportTicketStatus } : {},
      orderBy: { updatedAt: 'asc' },
      include: {
        user: { select: { id: true, email: true, profile: { select: { displayName: true, username: true } } } },
        _count: { select: { messages: true } },
      },
    });
  }

  async staffReply(staffId: string, ticketId: string, message: string) {
    const ticket = await this.prisma.supportTicket.findUnique({ where: { id: ticketId } });
    if (!ticket) throw new NotFoundException('Support ticket not found');
    await this.prisma.$transaction([
      this.prisma.supportTicketMessage.create({
        data: { ticketId, senderId: staffId, body: message.trim() },
      }),
      this.prisma.supportTicket.update({
        where: { id: ticketId },
        data: { status: SupportTicketStatus.WAITING_FOR_USER, updatedAt: new Date() },
      }),
    ]);
    return this.prisma.supportTicket.findUnique({
      where: { id: ticketId },
      include: { messages: { orderBy: { createdAt: 'asc' } } },
    });
  }

  async setStatus(ticketId: string, status: SupportTicketStatus) {
    const ticket = await this.prisma.supportTicket.update({
      where: { id: ticketId },
      data: { status },
    }).catch(() => null);
    if (!ticket) throw new NotFoundException('Support ticket not found');
    return ticket;
  }
}
