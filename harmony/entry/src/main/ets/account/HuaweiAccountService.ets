import auth from '@hw-agconnect/auth';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

const STORE_NAME: string = 'huawei_account';
const KEY_ACTIVE: string = 'active';
const KEY_OPEN_ID: string = 'open_id';
const KEY_NICKNAME: string = 'nickname';
const KEY_AVATAR: string = 'avatar';

export interface HuaweiProfile {
  openId: string;
  unionId: string;
  nickname: string;
  avatarUrl: string;
}

export interface HuaweiLoginResult {
  ok: boolean;
  canceled: boolean;
  message: string;
  profile: HuaweiProfile | null;
}

/**
 * AGC 认证服务的华为账号登录。
 *
 * 按官方文档使用 @hw-agconnect/auth 的 hwid 登录；签名、Client ID 和
 * agconnect-services.json 必须与应用市场后台配置一致。
 */
export class HuaweiAccountService {
  private store: preferences.Preferences | null = null;

  private async openStore(context: common.Context): Promise<preferences.Preferences | null> {
    if (this.store !== null) {
      return this.store;
    }
    try {
      this.store = await preferences.getPreferences(context, STORE_NAME);
      return this.store;
    } catch (err) {
      this.store = null;
      return null;
    }
  }

  async load(context: common.Context): Promise<HuaweiProfile | null> {
    const store = await this.openStore(context);
    if (store === null) {
      return null;
    }
    try {
      const active = store.getSync(KEY_ACTIVE, false) as boolean;
      if (!active) {
        return null;
      }
      const openId = store.getSync(KEY_OPEN_ID, '') as string;
      if (openId.length === 0) {
        return null;
      }
      return {
        openId: openId,
        unionId: '',
        nickname: store.getSync(KEY_NICKNAME, '') as string,
        avatarUrl: store.getSync(KEY_AVATAR, '') as string,
      };
    } catch (err) {
      return null;
    }
  }

  async login(context: common.UIAbilityContext): Promise<HuaweiLoginResult> {
    try {
      const result = await auth.signIn({
        autoCreateUser: true,
        credentialInfo: { kind: 'hwid' },
      });
      const user = result.getUser();
      const uid = user.getUid();
      if (uid.length === 0) {
        return { ok: false, canceled: false, message: '华为账号登录未返回用户标识', profile: null };
      }
      const profile: HuaweiProfile = {
        openId: uid,
        unionId: '',
        nickname: (user.getDisplayName() ?? '').trim(),
        avatarUrl: (user.getPhotoUrl() ?? '').trim(),
      };
      await this.save(context, profile);
      return { ok: true, canceled: false, message: '', profile: profile };
    } catch (err) {
      const error = err as BusinessError;
      const canceled = error.code === 1001502012 || error.code === 203818036;
      return {
        ok: false,
        canceled: canceled,
        message: canceled ? '已取消华为账号登录' : `华为账号登录失败（${error.code}）`,
        profile: null,
      };
    }
  }

  private async save(context: common.Context, profile: HuaweiProfile): Promise<void> {
    const store = await this.openStore(context);
    if (store === null) {
      return;
    }
    try {
      await store.put(KEY_ACTIVE, true);
      await store.put(KEY_OPEN_ID, profile.openId);
      await store.put(KEY_NICKNAME, profile.nickname);
      await store.put(KEY_AVATAR, profile.avatarUrl);
      await store.flush();
    } catch (err) {
      // 本次会话仍可用；只是重启后需要重新登录。
    }
  }

  async clear(context: common.Context): Promise<void> {
    try {
      await auth.signOut();
    } catch (err) {
      // 未登录或网络异常时继续清理本机记录。
    }
    const store = await this.openStore(context);
    if (store === null) {
      return;
    }
    try {
      await store.put(KEY_ACTIVE, false);
      await store.put(KEY_OPEN_ID, '');
      await store.put(KEY_NICKNAME, '');
      await store.put(KEY_AVATAR, '');
      await store.flush();
    } catch (err) {
      // 清理失败不阻断界面退出登录。
    }
  }
}
