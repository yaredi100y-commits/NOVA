import { Injectable, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as nodemailer from 'nodemailer';

@Injectable()
export class EmailDeliveryService {
  constructor(private readonly config: ConfigService) {}

  async sendCode(email: string, purpose: 'EMAIL_VERIFICATION' | 'PASSWORD_RESET', code: string): Promise<void> {
    const host = this.config.get<string>('SMTP_HOST');
    const from = this.config.get<string>('SMTP_FROM');
    if (!host || !from) {
      throw new ServiceUnavailableException('Email delivery is not configured');
    }
    const port = Number(this.config.get<string>('SMTP_PORT') ?? 587);
    const transporter = nodemailer.createTransport({
      host,
      port,
      secure: this.config.get<string>('SMTP_SECURE') === 'true',
      auth: this.config.get<string>('SMTP_USER')
        ? { user: this.config.get<string>('SMTP_USER'), pass: this.config.get<string>('SMTP_PASSWORD') }
        : undefined,
    });
    const subject = purpose === 'EMAIL_VERIFICATION' ? 'Verify your NOVA email' : 'Reset your NOVA password';
    await transporter.sendMail({
      from,
      to: email,
      subject,
      text: `Your NOVA security code is ${code}. It expires in 10 minutes. If you did not request this, ignore this email.`,
    });
  }
}