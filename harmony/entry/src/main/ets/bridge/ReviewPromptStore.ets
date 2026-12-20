import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

const STORE_NAME: string = 'review_prompt';
const KEY_USAGE_MS: string = 'usage_ms';
const KEY_REMINDED: string = 'reminded';

/** 本机累计前台使用时长（毫秒）和“已提醒过评价”的一次性标记。 */
export class ReviewPromptStore {
  private store: preferences.Preferences | null = null;
  private loaded: boolean = false;
  private usageMilliseconds: number = 0;
  private reminded: boolean = false;

  async load(context: common.Context): Promise<void> {
    if (this.loaded) {
      return;
    }
    this.loaded = true;
    try {
      const store = await preferences.getPreferences(context, STORE_NAME);
      this.store = store;
      const rawUsage = store.getSync(KEY_USAGE_MS, 0);
      this.usageMilliseconds = typeof rawUsage === 'number' && rawUsage > 0 ? rawUsage : 0;
      this.reminded = store.getSync(KEY_REMINDED, false) === true;
    } catch (err) {
      this.store = null;
    }
  }

  usageMs(): number {
    return this.usageMilliseconds;
  }

  isReminded(): boolean {
    return this.reminded;
  }

  addUsage(milliseconds: number): void {
    if (!(milliseconds > 0)) {
      return;
    }
    this.usageMilliseconds += milliseconds;
    this.write(KEY_USAGE_MS, this.usageMilliseconds);
  }

  markReminded(): void {
    if (this.reminded) {
      return;
    }
    this.reminded = true;
    this.write(KEY_REMINDED, true);
  }

  private write(key: string, value: number | boolean): void {
    const store = this.store;
    if (store === null) {
      return;
    }
    try {
      store.putSync(key, value);
      store.flush().catch(() => {});
    } catch (err) {
      // 写入失败不影响当前会话；下次启动可能重新计时或再次提醒。
    }
  }
}
