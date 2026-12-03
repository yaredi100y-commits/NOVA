import {
  Injectable,
  OnModuleDestroy,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectQueue, Processor, WorkerHost } from '@nestjs/bullmq';
import { Job, Queue } from 'bullmq';
import * as nodemailer from 'nodemailer';
import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';

type TransactionalEmailJob = {
  email: string;
  purpose: 'EMAIL_VERIFICATION' | 'PASSWORD_RESET';
  encryptedCode: string;
  iv: string;
  authTag: string;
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

    const key = this.getEncryptionKey();
    const iv = randomBytes(12);
    const cipher = createCipheriv('aes-256-gcm', key, iv);
    const encryptedCode = Buffer.concat([cipher.update(code, 'utf8'), cipher.final()]);
    const authTag = cipher.getAuthTag();

    await this.emailQueue.add(
      purpose === 'EMAIL_VERIFICATION' ? 'verify-email' : 'reset-password',
      {
        email,
        purpose,
        encryptedCode: encryptedCode.toString('base64'),
        iv: iv.toString('base64'),
        authTag: authTag.toString('base64'),
      },
      {
        attempts: 8,
        backoff: { type: 'exponential', delay: 2000 },
        removeOnComplete: 1000,
        removeOnFail: 5000,
      },
    );
  }

  async process(job: Job<TransactionalEmailJob>): Promise<void> {
    const { email, purpose } = job.data;
    const decipher = createDecipheriv(
      'aes-256-gcm',
      this.getEncryptionKey(),
      Buffer.from(job.data.iv, 'base64'),
    );
    decipher.setAuthTag(Buffer.from(job.data.authTag, 'base64'));
    const code = Buffer.concat([
      decipher.update(Buffer.from(job.data.encryptedCode, 'base64')),
      decipher.final(),
    ]).toString('utf8');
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
        // Require STARTTLS on submission ports; never silently downgrade in production.
        requireTLS:
          this.config.get<string>('NODE_ENV') === 'production' &&
          this.config.get<string>('SMTP_SECURE') !== 'true',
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
        ? 'Verify your WINNA email'
        : 'Reset your WINNA password';
    await this.transporter.sendMail({
      from,
      to: email,
      subject,
      text: `Your WINNA security code is ${code}. It expires in 10 minutes. If you did not request this, ignore this email.`,
    });
  }

  private getEncryptionKey(): Buffer {
    const encoded = this.config.getOrThrow<string>('EMAIL_QUEUE_ENCRYPTION_KEY');
    const key = Buffer.from(encoded, 'base64');
    if (
      key.length !== 32 ||
      key.toString('base64').replace(/=+$/, '') !== encoded.replace(/=+$/, '')
    ) {
      throw new Error('EMAIL_QUEUE_ENCRYPTION_KEY must be a base64-encoded 32-byte key');
    }
    return key;
  }

  async onModuleDestroy(): Promise<void> {
    this.transporter?.close();
  }
}
