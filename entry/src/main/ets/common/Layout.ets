import { Breakpoint } from './Types';

/**
 * 断点与内容宽度。
 *
 * sm  手机竖屏
 * md  折叠屏展开 / 平板竖屏 / 手机横屏
 * lg  平板横屏 / PC 窄窗
 * xl  鸿蒙 PC 宽窗
 */
export class Layout {
  static readonly BP_MD: number = 600;
  static readonly BP_LG: number = 840;
  static readonly BP_XL: number = 1440;
  static readonly HYSTERESIS: number = 16;

  static breakpointFor(widthVp: number): Breakpoint {
    if (widthVp >= Layout.BP_XL) return 'xl';
    if (widthVp >= Layout.BP_LG) return 'lg';
    if (widthVp >= Layout.BP_MD) return 'md';
    return 'sm';
  }

  static resolve(widthVp: number, current: Breakpoint): Breakpoint {
    const next: Breakpoint = Layout.breakpointFor(widthVp);
    if (next === current) return current;
    const boundary: number = Math.max(Layout.boundaryOf(current), Layout.boundaryOf(next));
    return Math.abs(widthVp - boundary) < Layout.HYSTERESIS ? current : next;
  }

  private static boundaryOf(bp: Breakpoint): number {
    if (bp === 'xl') return Layout.BP_XL;
    if (bp === 'lg') return Layout.BP_LG;
    if (bp === 'md') return Layout.BP_MD;
    return 0;
  }

  static isWide(bp: Breakpoint): boolean {
    return bp === 'md' || bp === 'lg' || bp === 'xl';
  }

  static useSidebar(bp: Breakpoint): boolean {
    return bp !== 'sm';
  }

  static sidebarWidth(bp: Breakpoint): number {
    if (bp === 'xl') return 240;
    if (bp === 'lg') return 216;
    return 88;
  }

  static gutter(bp: Breakpoint): number {
    if (bp === 'xl') return 40;
    if (bp === 'lg') return 32;
    if (bp === 'md') return 24;
    return 16;
  }

  static contentMax(bp: Breakpoint): number {
    if (bp === 'xl') return 1180;
    if (bp === 'lg') return 1000;
    if (bp === 'md') return 900;
    return 620;
  }

  static readingMax(bp: Breakpoint): number {
    return bp === 'sm' ? 620 : 760;
  }

  static splitGap(bp: Breakpoint): number {
    return bp === 'lg' || bp === 'xl' ? 18 : 14;
  }
}
