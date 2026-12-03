export const OBJECT_STORAGE_PROVIDER = Symbol('OBJECT_STORAGE_PROVIDER');

export interface ObjectStorageProvider {
  createUploadUrl(input: {
    bucket: string;
    key: string;
    contentType: string;
    metadata: Record<string, string>;
    expiresIn: number;
  }): Promise<string>;

  headObject(input: { bucket: string; key: string }): Promise<{
    contentLength?: number;
    contentType?: string;
    metadata?: Record<string, string>;
  }>;

  createDownloadUrl(input: {
    bucket: string;
    key: string;
    expiresIn: number;
    responseContentDisposition?: string;
  }): Promise<string>;
}
