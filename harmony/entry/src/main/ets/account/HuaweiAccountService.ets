import { authentication } from '@kit.AccountKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

const STORE_NAME: string = 'huawei_account';
const KEY_ACTIVE: string = 'active';
const KEY_OPEN_ID: string = 'open_id';
const KEY_UNION_ID: string = 'union_id';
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
 * 华为账号登录与本机会话。
 *
 * 登录使用 Account Kit 的 openid + profile 授权，拿到 OpenID、昵称和头像；
 * 只在本机保存展示信息，不上传服务器。退出登录只清理本机会话。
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
        unionId: store.getSync(KEY_UNION_ID, '') as string,
        nickname: store.getSync(KEY_NICKNAME, '') as string,
        avatarUrl: store.getSync(KEY_AVATAR, '') as string,
      };
    } catch (err) {
      return null;
    }
  }

  async login(context: common.UIAbilityContext): Promise<HuaweiLoginResult> {
    try {
      const provider = new authentication.HuaweiIDProvider();
      const request = provider.createAuthorizationWithHuaweiIDRequest();
      request.scopes = ['openid', 'profile'];
      request.forceAuthorization = true;
      const controller = new authentication.AuthenticationController(context);
      const response =
        await controller.executeRequest(request) as authentication.AuthorizationWithHuaweiIDResponse;
      const credential = response.data;
      const openId = credential?.openID ?? '';
      const unionId = credential?.unionID ?? '';
      if (openId.length === 0 && unionId.length === 0) {
        return { ok: false, canceled: false, message: '华为账号登录未返回用户标识', profile: null };
      }
      const profile: HuaweiProfile = {
        openId: openId,
        unionId: unionId,
        nickname: (credential?.nickName ?? '').trim(),
        avatarUrl: (credential?.avatarUri ?? '').trim(),
      };
      await this.save(context, profile);
      return { ok: true, canceled: false, message: '', profile: profile };
    } catch (err) {
      const error = err as BusinessError;
      const canceled = error.code === 1001502012;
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
      await store.put(KEY_UNION_ID, profile.unionId);
      await store.put(KEY_NICKNAME, profile.nickname);
      await store.put(KEY_AVATAR, profile.avatarUrl);
      await store.flush();
    } catch (err) {
      // 本次会话仍可用；只是重启后需要重新登录。
    }
  }

  async clear(context: common.Context): Promise<void> {
    const store = await this.openStore(context);
    if (store === null) {
      return;
    }
    try {
      await store.put(KEY_ACTIVE, false);
      await store.put(KEY_OPEN_ID, '');
      await store.put(KEY_UNION_ID, '');
      await store.put(KEY_NICKNAME, '');
      await store.put(KEY_AVATAR, '');
      await store.flush();
    } catch (err) {
      // 清理失败不阻断界面退出登录。
    }
  }

  /** 撤销本应用已获得的华为账号授权，下一次登录会重新显示授权页。 */
  async revokeAuthorization(context: common.UIAbilityContext): Promise<void> {
    try {
      const provider = new authentication.HuaweiIDProvider();
      const request = provider.createCancelAuthorizationRequest();
      const controller = new authentication.AuthenticationController(context);
      await controller.executeRequest(request);
    } catch (err) {
      // 未授权或服务不可用时忽略；本地登录态仍会被清理。
    }
  }
}
