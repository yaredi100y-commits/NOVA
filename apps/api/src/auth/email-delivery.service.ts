import {
  Injectable,
  OnModuleDestroy,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectQueue, Processor, WorkerHost } from '@nestjs/bullmq';
import { Job, Queue } from 'bullmq';
import * as nodemailer from 'nodemailer';

type TransactionalEmailJob = {
  email: string;
  purpose: 'EMAIL_VERIFICATION' | 'PASSWORD_RESET';
  code: string;
};

@Processor('transactional-email', { concurrency: 10 })
@Injectable()
export class EmailDeliveryService extends WorkerHost implements OnModuleDestroy {
  private transporter?: nodemailer.Transporter;

  constructor(
    private readonly config: ConfigService,
    @InjectQueue('transactional-email')
    private readonly emailQueue: Queue<TransactionalEmailJob>,
  ) {
    super();
  }

  async sendCode(
    email: string,
    purpose: 'EMAIL_VERIFICATION' | 'PASSWORD_RESET',
    code: string,
  ): Promise<void> {
    const host = this.config.get<string>('SMTP_HOST');
    const from = this.config.get<string>('SMTP_FROM');
    if (!host || !from) {
      throw new ServiceUnavailableException('Email delivery is not configured');
    }

    await this.emailQueue.add(
      purpose === 'EMAIL_VERIFICATION' ? 'verify-email' : 'reset-password',
      { email, purpose, code },
      {
        attempts: 8,
        backoff: { type: 'exponential', delay: 2000 },
        removeOnComplete: 1000,
        removeOnFail: 5000,
      },
    );
  }

  async process(job: Job<TransactionalEmailJob>): Promise<void> {
    const { email, purpose, code } = job.data;
    const host = this.config.get<string>('SMTP_HOST');
    const from = this.config.get<string>('SMTP_FROM');
    if (!host || !from) {
      throw new Error('Transactional email SMTP configuration is missing');
    }

    if (!this.transporter) {
      const port = Number(this.config.get<string>('SMTP_PORT') ?? 587);
      this.transporter = nodemailer.createTransport({
        host,
        port,
        secure: this.config.get<string>('SMTP_SECURE') === 'true',
        auth: this.config.get<string>('SMTP_USER')
          ? {
              user: this.config.get<string>('SMTP_USER'),
              pass: this.config.get<string>('SMTP_PASSWORD'),
            }
          : undefined,
      });
    }

    const subject =
      purpose === 'EMAIL_VERIFICATION'
        ? 'Verify your NOVA email'
        : 'Reset your NOVA password';
    await this.transporter.sendMail({
      from,
      to: email,
      subject,
      text: `Your NOVA security code is ${code}. It expires in 10 minutes. If you did not request this, ignore this email.`,
    });
  }

  async onModuleDestroy(): Promise<void> {
    this.transporter?.close();
  }
}
