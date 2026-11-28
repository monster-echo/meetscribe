import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { iap } from '@kit.IAPKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppConstants } from '../common/Constants';
import { IapCatalog, IapPlan, IapResult, ProTier } from '../common/Types';

const LOG_TAG: string = 'MeetScribeIap';
const UNSUPPORTED: string = '当前设备不支持应用内购买，请在华为应用市场安装后重试';

interface RawOrderData {
  jwsPurchaseOrder?: string;
  productId?: string;
  purchaseToken?: string;
  orderId?: string;
  purchaseState?: number;
}

interface PurchaseOrderPayload {
  productId?: string;
  purchaseToken?: string;
  purchaseOrderId?: string;
  purchaseOrderRevocationReasonCode?: string;
  expirationDate?: string;
  purchaseTime?: number;
}

interface OrderView {
  productId: string;
  purchaseToken: string;
  orderId: string;
  paid: boolean;
  expireAt: number;
}

/** 会员订阅：IAP Kit 自动续期商品，客户端只做展示与本地权益缓存，正式上线建议接服务端验签。 */
export class IapService {
  static isSupported(): boolean {
    try {
      return canIUse('SystemCapability.Payment.IAP') && iap.ProductType.AUTORENEWABLE !== undefined;
    } catch (_e) {
      return false;
    }
  }

  static async queryPlans(context: common.UIAbilityContext): Promise<IapCatalog> {
    const plans: IapPlan[] = AppConstants.IAP_PLANS.slice();
    if (!IapService.isSupported()) return { items: plans, fromStore: false };
    try {
      const param: iap.QueryProductsParameter = {
        productType: iap.ProductType.AUTORENEWABLE,
        productIds: [AppConstants.IAP_YEARLY, AppConstants.IAP_MONTHLY]
      };
      const products = await iap.queryProducts(context, param);
      if (!products || products.length === 0) return { items: plans, fromStore: false };
      for (let i = 0; i < plans.length; i++) {
        for (let j = 0; j < products.length; j++) {
          const matched = products[j];
          if (matched.id !== plans[i].productId) continue;
          plans[i].priceText = matched.localPrice || plans[i].priceText;
          if (matched.originalLocalPrice && matched.originalMicroPrice > matched.microPrice) {
            plans[i].originalPriceText = matched.originalLocalPrice;
          }
          break;
        }
      }
      return { items: plans, fromStore: true };
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'query products failed: %{public}s', `${e}`);
      return { items: plans, fromStore: false };
    }
  }

  static async purchase(context: common.UIAbilityContext, plan: IapPlan): Promise<IapResult> {
    if (!IapService.isSupported()) {
      return { success: false, tier: 'free', expireAt: 0, message: UNSUPPORTED };
    }
    try {
      const param: iap.PurchaseParameter = {
        productId: plan.productId,
        productType: iap.ProductType.AUTORENEWABLE
      };
      const result = await iap.createPurchase(context, param);
      const payload: PurchaseOrderPayload | null = IapService.decodeJwsOrder(result.purchaseData);
      if (!payload || !payload.purchaseToken || !payload.purchaseOrderId) {
        return {
          success: false, tier: 'free', expireAt: 0,
          message: '支付结果解析中，请稍后点「恢复购买」同步权益'
        };
      }
      if (payload.purchaseOrderRevocationReasonCode) {
        return { success: false, tier: 'free', expireAt: 0, message: '支付未完成或已撤销' };
      }
      await IapService.finishOrder(context, payload.purchaseToken, payload.purchaseOrderId);
      const tier: ProTier = plan.tier;
      return {
        success: true,
        tier: tier,
        expireAt: IapService.expireAtOf(payload, tier),
        message: `已开通密记 Pro · ${plan.title}`
      };
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'purchase failed: %{public}s', IapService.errText(e));
      return { success: false, tier: 'free', expireAt: 0, message: IapService.friendlyError(e) };
    }
  }

  static async restore(context: common.UIAbilityContext): Promise<IapResult> {
    if (!IapService.isSupported()) {
      return { success: false, tier: 'free', expireAt: 0, message: UNSUPPORTED };
    }
    try {
      let bestTier: ProTier = 'free';
      let bestExpire: number = 0;
      let token: string | undefined = undefined;
      for (let page = 0; page < 5; page++) {
        const param: iap.QueryPurchasesParameter = {
          productType: iap.ProductType.AUTORENEWABLE,
          queryType: iap.PurchaseQueryType.ALL
        };
        if (token) param.continuationToken = token;
        const res = await iap.queryPurchases(context, param);
        const list: string[] = res.purchaseDataList || [];
        for (let i = 0; i < list.length; i++) {
          const order: OrderView | null = IapService.parseOrder(list[i]);
          if (!order || !order.paid) continue;
          if (!order.purchaseToken || !order.orderId) continue;
          if (order.expireAt > 0 && order.expireAt < Date.now()) continue;
          await IapService.finishOrder(context, order.purchaseToken, order.orderId);
          const tier: ProTier = order.productId === AppConstants.IAP_YEARLY ? 'yearly'
            : order.productId === AppConstants.IAP_MONTHLY ? 'monthly' : 'free';
          const effective: number = order.expireAt > 0 ? order.expireAt
            : Date.now() + (tier === 'yearly' ? 366 : 31) * 24 * 60 * 60 * 1000;
          if (tier !== 'free' && effective > bestExpire) {
            bestTier = tier;
            bestExpire = effective;
          }
        }
        token = res.continuationToken;
        if (!token) break;
      }
      if (bestTier === 'free') {
        return { success: false, tier: 'free', expireAt: 0, message: '当前华为账号暂无有效订阅' };
      }
      return {
        success: true, tier: bestTier, expireAt: bestExpire,
        message: `已恢复密记 Pro · ${bestTier === 'yearly' ? '年度订阅' : '月度订阅'}`
      };
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'restore failed: %{public}s', IapService.errText(e));
      return { success: false, tier: 'free', expireAt: 0, message: IapService.friendlyError(e) };
    }
  }

  private static expireAtOf(payload: PurchaseOrderPayload, tier: ProTier): number {
    if (payload.expirationDate) {
      const parsed: number = Date.parse(payload.expirationDate);
      if (!Number.isNaN(parsed) && parsed > Date.now()) return parsed;
    }
    const days: number = tier === 'yearly' ? 366 : 31;
    return Date.now() + days * 24 * 60 * 60 * 1000;
  }

  private static parseOrder(raw: string): OrderView | null {
    try {
      const data: RawOrderData = JSON.parse(raw) as RawOrderData;
      if (!data.jwsPurchaseOrder) return null;
      const payload: PurchaseOrderPayload | null = IapService.decodeJwsPayload(data.jwsPurchaseOrder);
      if (!payload) return null;
      let expireAt: number = 0;
      if (payload.expirationDate) {
        const parsed: number = Date.parse(payload.expirationDate);
        if (!Number.isNaN(parsed)) expireAt = parsed;
      }
      return {
        productId: payload.productId || '',
        purchaseToken: payload.purchaseToken || '',
        orderId: payload.purchaseOrderId || '',
        paid: !payload.purchaseOrderRevocationReasonCode,
        expireAt: expireAt
      };
    } catch (_e) {
      return null;
    }
  }

  private static decodeJwsOrder(purchaseData: string): PurchaseOrderPayload | null {
    try {
      const envelope: RawOrderData = JSON.parse(purchaseData) as RawOrderData;
      if (!envelope.jwsPurchaseOrder) return null;
      return IapService.decodeJwsPayload(envelope.jwsPurchaseOrder);
    } catch (_e) {
      return null;
    }
  }

  private static decodeJwsPayload(jws: string): PurchaseOrderPayload | null {
    try {
      const parts: string[] = jws.split('.');
      if (parts.length < 2) return null;
      let b64: string = parts[1].split('-').join('+').split('_').join('/');
      const pad: number = b64.length % 4;
      if (pad === 2) b64 += '==';
      else if (pad === 3) b64 += '=';
      const bytes: Uint8Array = new util.Base64Helper().decodeSync(b64);
      return JSON.parse(util.TextDecoder.create('utf-8').decodeToString(bytes)) as PurchaseOrderPayload;
    } catch (_e) {
      return null;
    }
  }

  private static async finishOrder(context: common.UIAbilityContext, purchaseToken: string,
    purchaseOrderId: string): Promise<void> {
    try {
      await iap.finishPurchase(context, {
        productType: iap.ProductType.AUTORENEWABLE,
        purchaseToken: purchaseToken,
        purchaseOrderId: purchaseOrderId
      });
    } catch (e) {
      hilog.warn(0x0000, LOG_TAG, 'finish purchase failed: %{public}s', IapService.errText(e));
    }
  }

  private static friendlyError(e: Object): string {
    const code: number | undefined = (e as BusinessError).code;
    if (code === 801) return UNSUPPORTED;
    if (code === 1001860000) return '已取消支付';
    if (code === 1001860002) return '应用未授权，请通过华为应用市场安装后重试';
    if (code === 1001860003) return '商品信息未配置，请稍后重试';
    if (code === 1001860005) return '网络异常，请检查网络后重试';
    if (code === 1001860050) return '请先登录华为账号';
    if (code !== undefined) return `内购服务暂不可用（${code}）`;
    return '内购服务暂不可用，请更新系统后重试';
  }

  private static errText(e: Object): string {
    if (e instanceof Error) return e.message;
    const biz: BusinessError = e as BusinessError;
    return biz && biz.code !== undefined ? `${biz.code}: ${biz.message ?? ''}` : `${e}`;
  }
}
