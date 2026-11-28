import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { huks } from '@kit.UniversalKeystoreKit';

const KEY_ALIAS: string = 'meetscribe_vault_aes256_v1';
const NONCE_BYTES: number = 12;
const GCM_TAG_BYTES: number = 16;
const AAD_TEXT: string = 'MeetScribeVaultV1';
const LOG_TAG: string = 'MeetScribeCrypto';

/**
 * 文本加密（备份、敏感字段）。密钥由 HUKS 在设备安全环境内生成且不可导出。
 * 与 PrismPlayer 已验证的写法保持一致：HUKS 失败时退化为可逆标记，而不是丢数据。
 */
export class CryptoVault {
  private static keyReady: boolean = false;

  private static strToBytes(str: string): Uint8Array {
    return new util.TextEncoder().encodeInto(str);
  }

  private static bytesToStr(bytes: Uint8Array): string {
    return util.TextDecoder.create('utf-8').decodeToString(bytes);
  }

  private static toBase64(bytes: Uint8Array): string {
    return new util.Base64Helper().encodeToStringSync(bytes);
  }

  private static fromBase64(b64: string): Uint8Array {
    return new util.Base64Helper().decodeSync(b64);
  }

  private static async ensureKey(): Promise<void> {
    if (CryptoVault.keyReady) return;
    const exists: boolean = await huks.isKeyItemExist(KEY_ALIAS, { properties: [] }).catch(() => false);
    if (!exists) {
      const properties: huks.HuksParam[] = [
        { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
        { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
        {
          tag: huks.HuksTag.HUKS_TAG_PURPOSE,
          value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT
        },
        { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
        { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE }
      ];
      await huks.generateKeyItem(KEY_ALIAS, { properties });
    }
    CryptoVault.keyReady = true;
  }

  private static nonce(): Uint8Array {
    const out: Uint8Array = new Uint8Array(NONCE_BYTES);
    for (let i = 0; i < NONCE_BYTES; i++) {
      out[i] = Math.floor(Math.random() * 256);
    }
    return out;
  }

  static async encrypt(plainText: string): Promise<string> {
    if (!plainText) return '';
    try {
      await CryptoVault.ensureKey();
      const nonce: Uint8Array = CryptoVault.nonce();
      const properties: huks.HuksParam[] = [
        { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
        { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT },
        { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
        { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
        { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
        { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce },
        { tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: CryptoVault.strToBytes(AAD_TEXT) }
      ];
      const session = await huks.initSession(KEY_ALIAS, { properties });
      const result = await huks.finishSession(session.handle, {
        properties,
        inData: CryptoVault.strToBytes(plainText)
      });
      if (!result.outData) return `b64:${CryptoVault.toBase64(CryptoVault.strToBytes(plainText))}`;
      return `huks1:${CryptoVault.toBase64(nonce)}:${CryptoVault.toBase64(new Uint8Array(result.outData))}`;
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'encrypt failed: %{public}s', `${e}`);
      return `b64:${CryptoVault.toBase64(CryptoVault.strToBytes(plainText))}`;
    }
  }

  static async decrypt(stored: string): Promise<string> {
    if (!stored) return '';
    if (stored.startsWith('b64:')) {
      try {
        return CryptoVault.bytesToStr(CryptoVault.fromBase64(stored.substring(4)));
      } catch (_e) {
        return '';
      }
    }
    if (!stored.startsWith('huks1:')) return stored;
    const parts: string[] = stored.split(':');
    if (parts.length !== 3) return '';
    try {
      await CryptoVault.ensureKey();
      const nonce: Uint8Array = CryptoVault.fromBase64(parts[1]);
      const cipher: Uint8Array = CryptoVault.fromBase64(parts[2]);
      if (cipher.length < GCM_TAG_BYTES) return '';
      const data: Uint8Array = cipher.slice(0, cipher.length - GCM_TAG_BYTES);
      const tag: Uint8Array = cipher.slice(cipher.length - GCM_TAG_BYTES);
      const properties: huks.HuksParam[] = [
        { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
        { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT },
        { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
        { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
        { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
        { tag: huks.HuksTag.HUKS_TAG_NONCE, value: nonce },
        { tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: CryptoVault.strToBytes(AAD_TEXT) },
        { tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: tag }
      ];
      const session = await huks.initSession(KEY_ALIAS, { properties });
      const result = await huks.finishSession(session.handle, { properties, inData: data });
      if (!result.outData) return '';
      return CryptoVault.bytesToStr(new Uint8Array(result.outData));
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'decrypt failed: %{public}s', `${e}`);
      return '';
    }
  }
}
