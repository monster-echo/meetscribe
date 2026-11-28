import { DocTemplateMeta, IapPlan } from './Types';

/** 全局常量。放这里的都是跨层共享、且产品口径固定的值。 */
export class AppConstants {
  static readonly APP_NAME: string = '密记';
  static readonly APP_EN_NAME: string = 'MeetScribe';
  static readonly BUNDLE_NAME: string = 'tech.zhongbei.meetscribe';
  static readonly VERSION_NAME: string = '1.0.0';
  static readonly VERSION_CODE: string = '100';
  static readonly ICP: string = '粤ICP备2026058800号-1A';

  static readonly DB_NAME: string = 'meetscribe.db';
  static readonly PREFS_NAME: string = 'meetscribe_prefs';
  static readonly VAULT_DIR: string = 'vault';
  static readonly EXPORT_DIR: string = 'exports';
  static readonly CARD_SNAPSHOT_KEY: string = 'card_snapshot';
  static readonly SETTINGS_KEY: string = 'settings_json';
  static readonly PENDING_LAUNCH_KEY: string = 'pending_launch';

  static readonly SAMPLE_RATE: number = 16000;
  static readonly CHANNEL: number = 1;
  static readonly BIT_DEPTH: number = 16;
  static readonly CHUNK_MS: number = 10000;
  static readonly CHUNK_BYTES: number = 32000 * 10;
  static readonly ASR_FRAME_BYTES: number = 1280;
  static readonly MAX_SPEAKERS_FREE: number = 4;
  static readonly MAX_SPEAKERS_PRO: number = 8;
  static readonly FREE_MONTHLY_MINUTES: number = 120;
  static readonly FREE_HOTWORDS: number = 20;
  static readonly PRO_HOTWORDS: number = 500;
  static readonly WAVE_BARS: number = 42;

  static readonly IAP_MONTHLY: string = 'meetscribe_pro_monthly';
  static readonly IAP_YEARLY: string = 'meetscribe_pro_yearly';

  static readonly IAP_PLANS: IapPlan[] = [
    {
      productId: AppConstants.IAP_YEARLY,
      tier: 'yearly',
      title: '年度订阅',
      period: '365 天',
      priceText: '¥128',
      originalPriceText: '¥198',
      badge: '主推 · 折合 0.35 元/天',
      description: '无限时长、全套公文模板、无水印 Word/PDF、8 人说话人、500 条热词'
    },
    {
      productId: AppConstants.IAP_MONTHLY,
      tier: 'monthly',
      title: '月度订阅',
      period: '30 天',
      priceText: '¥18',
      originalPriceText: '',
      badge: '灵活试用',
      description: '同享 Pro 全部能力，到期不自动续费可选择关闭，历史数据永久保留'
    }
  ];

  static readonly TEMPLATES: DocTemplateMeta[] = [
    {
      id: 'minutes', name: '会议纪要', shortName: '会议纪要', category: '党政公文',
      proOnly: false, description: 'GB/T 9704 版式，议定事项 + 督办事项，适合内部会议'
    },
    {
      id: 'notice', name: '红头通知', shortName: '红头通知', category: '党政公文',
      proOnly: true, description: '含发文字号、主送机关、红色版头分隔线与落款'
    },
    {
      id: 'outline', name: '讲话提纲', shortName: '讲话提纲', category: '党政公文',
      proOnly: true, description: '核心结论 / 资源保障 / 督导问效三段式提纲'
    },
    {
      id: 'visit', name: '拜访纪要', shortName: '拜访纪要', category: '商务模板',
      proOnly: false, description: '客户诉求、商务结论与后续动作，适合销售复盘'
    },
    {
      id: 'record', name: '谈话笔录', shortName: '谈话笔录', category: '法律模板',
      proOnly: true, description: '时间地点、谈话双方、要点摘录与签字区，适合律师面谈'
    },
    {
      id: 'weekly', name: '周报汇总', shortName: '周报', category: '商务模板',
      proOnly: true, description: '按会议结论与待办汇总成本周进展和下周计划'
    },
    {
      id: 'report', name: '专题报告', shortName: '报告', category: '党政公文',
      proOnly: true, description: '背景、主要情况、存在问题、下一步建议四段式报告'
    }
  ];

  static readonly HOTWORD_PACKS: string[][] = [
    ['安全隐患', '风险点位', '专项整治', '督办事项', '预算执行', '应急储备金'],
    ['当事人', '违约金', '合同总额', '保密义务', '证据清单', '诉讼时效'],
    ['客户拜访', '续约', '报价单', '商务条款', '回款周期', '交付验收']
  ];

  static readonly FREE_TEMPLATES: string[] = ['minutes', 'visit'];

  static templateMeta(id: string): DocTemplateMeta {
    for (let i = 0; i < AppConstants.TEMPLATES.length; i++) {
      if (AppConstants.TEMPLATES[i].id === id) {
        return AppConstants.TEMPLATES[i];
      }
    }
    return AppConstants.TEMPLATES[0];
  }

  static isFreeTemplate(id: string): boolean {
    return AppConstants.FREE_TEMPLATES.indexOf(id) >= 0;
  }
}
