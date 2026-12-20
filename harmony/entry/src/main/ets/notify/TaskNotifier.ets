import { notificationManager } from '@kit.NotificationKit';
import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import Want from '@ohos.app.ability.Want';

const PROGRESS_ID: number = 1001;
const DONE_ID: number = 1002;

/**
 * 鸿蒙端的任务通知 + 后台保持。
 *
 * 和 Android 对齐的两条通知：
 * - 进度通知：运行中更新，常驻、不可滑动删除（文案说明原因）；
 * - 完成通知：任务结束时的提醒。
 *
 * 有未完成任务时申请 DATA_TRANSFER 长时任务，保持 WebSocket、进度和
 * 结果同步；没有活动任务或自动提交已停止时立即释放。
 */
export class TaskNotifier {
  private context: common.UIAbilityContext | null = null;
  private agent: WantAgent | null = null;
  private lastSignature: string = '';
  private lastAtMs: number = 0;
  private continuousRunning: boolean = false;
  private continuousStarting: Promise<boolean> | null = null;

  init(context: common.UIAbilityContext): void {
    this.context = context;
  }

  /** 打开应用时调用：没开通知就直接请求系统授权。 */
  async ensurePermission(): Promise<void> {
    const context = this.context;
    if (context === null) {
      return;
    }
    try {
      const enabled: boolean = await notificationManager.isNotificationEnabled();
      if (!enabled) {
        await notificationManager.requestEnableNotification(context);
      }
    } catch (err) {
      // 用户拒绝授权不影响主流程，只是看不到通知
    }
  }

  private async agentOrNull(): Promise<WantAgent | null> {
    if (this.agent !== null) {
      return this.agent;
    }
    if (this.context === null) {
      return null;
    }
    try {
      const target: Want = {
        bundleName: 'com.fly.comfypilot',
        abilityName: 'EntryAbility',
      };
      const info: wantAgent.WantAgentInfo = {
        wants: [target],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG],
      };
      this.agent = await wantAgent.getWantAgent(info);
      return this.agent;
    } catch (err) {
      return null;
    }
  }

  isContinuousRunning(): boolean {
    return this.continuousRunning;
  }

  isContinuousTaskActive(): boolean {
    return this.continuousRunning || this.continuousStarting !== null;
  }

  /** 有未完成任务或瀑布流自动提交时申请；重复调用复用同一个启动请求。 */
  async ensureContinuousTask(): Promise<boolean> {
    if (this.continuousRunning) {
      return true;
    }
    if (this.continuousStarting !== null) {
      return this.continuousStarting;
    }
    const pending = this.startContinuousTask();
    this.continuousStarting = pending;
    try {
      return await pending;
    } finally {
      this.continuousStarting = null;
    }
  }

  private async startContinuousTask(): Promise<boolean> {
    const context = this.context;
    if (context === null) {
      return false;
    }
    const agent = await this.agentOrNull();
    if (agent === null) {
      return false;
    }
    try {
      await backgroundTaskManager.startBackgroundRunning(
        context,
        backgroundTaskManager.BackgroundMode.DATA_TRANSFER,
        agent,
      );
      this.continuousRunning = true;
      return true;
    } catch (err) {
      this.continuousRunning = false;
      console.error(`CPBG start continuous task failed: ${JSON.stringify(err)}`);
      return false;
    }
  }

  /** 所有任务结束 / 自动提交停止后调用，释放系统常驻通知。 */
  async stopContinuousTask(): Promise<void> {
    if (this.continuousStarting !== null) {
      try {
        await this.continuousStarting;
      } catch (err) {
        // 启动失败时下面直接返回；确保不会留下半启动状态
      }
    }
    if (!this.continuousRunning || this.context === null) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
    } catch (err) {
      console.error(`CPBG stop continuous task failed: ${JSON.stringify(err)}`);
    } finally {
      this.continuousRunning = false;
    }
  }

  /** 运行中通知：节流 900ms，内容不变就不重发。 */
  async notifyProgress(title: string, text: string): Promise<void> {
    const signature: string = `${title}|${text}`;
    const now: number = Date.now();
    if (signature === this.lastSignature && now - this.lastAtMs < 900) {
      return;
    }
    this.lastSignature = signature;
    this.lastAtMs = now;
    const agent: object | null = await this.agentOrNull();
    const request: notificationManager.NotificationRequest = {
      id: PROGRESS_ID,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: title,
          text: text,
          additionalText: '运行期间请勿删除此通知',
        },
      },
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      wantAgent: agent === null ? undefined : agent,
      // 常驻：这条在后台代表"任务还在跑"，被划掉会让人误以为任务结束
      isUnremovable: true,
    };
    try {
      await notificationManager.publish(request);
    } catch (err) {
      // 没有授权时 publish 会失败，忽略即可
    }
  }

  async cancelProgress(): Promise<void> {
    try {
      await notificationManager.cancel(PROGRESS_ID);
    } catch (err) {
      // ignore
    }
    this.lastSignature = '';
  }

  /** 完成/失败：单独一条提醒。 */
  async notifyFinished(title: string, text: string): Promise<void> {
    const agent: object | null = await this.agentOrNull();
    const request: notificationManager.NotificationRequest = {
      id: DONE_ID,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: title,
          text: text,
        },
      },
      notificationSlotType: notificationManager.SlotType.OTHER_TYPES,
      wantAgent: agent === null ? undefined : agent,
    };
    try {
      await notificationManager.publish(request);
    } catch (err) {
      // ignore
    }
  }

  async cancelFinished(): Promise<void> {
    try {
      await notificationManager.cancel(DONE_ID);
    } catch (err) {
      // ignore
    }
  }

  /** 回到应用：任务相关通知全部撤掉（连续任务通知由系统管理）。 */
  async cancelTaskNotifications(): Promise<void> {
    await this.cancelProgress();
    await this.cancelFinished();
  }
}
