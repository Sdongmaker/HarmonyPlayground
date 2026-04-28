import { BusinessError } from '@ohos.base';
import connection from '@ohos.net.connection';

export class NetworkChangeEvent {
  reason: string = '';
  occurredAt: number = 0;

  constructor(reason: string) {
    this.reason = reason;
    this.occurredAt = Date.now();
  }
}

export class NetworkChangeService {
  private netConnection: connection.NetConnection | undefined = undefined;
  private active: boolean = false;
  private debounceMs: number = 1500;
  private debounceTimerId: number = -1;
  private pendingReason: string = '';
  private onChange: ((event: NetworkChangeEvent) => void) | undefined = undefined;
  private onLimited: ((message: string) => void) | undefined = undefined;

  private netAvailableCallback: (netHandle: connection.NetHandle) => void = (_netHandle: connection.NetHandle): void => {
    this.scheduleChange('默认网络可用');
  };

  private netCapabilitiesChangeCallback: (info: connection.NetCapabilityInfo) => void = (_info: connection.NetCapabilityInfo): void => {
    this.scheduleChange('网络能力变化');
  };

  private netPropertiesChangeCallback: (info: connection.NetConnectionPropertyInfo) => void = (_info: connection.NetConnectionPropertyInfo): void => {
    this.scheduleChange('连接属性变化');
  };

  private netLostCallback: (netHandle: connection.NetHandle) => void = (_netHandle: connection.NetHandle): void => {
    this.scheduleChange('默认网络断开');
  };

  private netUnavailableCallback: () => void = (): void => {
    this.scheduleChange('默认网络不可用');
  };

  start(
    onChange: (event: NetworkChangeEvent) => void,
    onLimited: (message: string) => void,
    debounceMs: number = 1500
  ): void {
    this.stop();
    this.active = true;
    this.onChange = onChange;
    this.onLimited = onLimited;
    this.debounceMs = debounceMs;

    try {
      this.netConnection = connection.createNetConnection();
      this.netConnection.on('netAvailable', this.netAvailableCallback);
      this.netConnection.on('netCapabilitiesChange', this.netCapabilitiesChangeCallback);
      this.netConnection.on('netConnectionPropertiesChange', this.netPropertiesChangeCallback);
      this.netConnection.on('netLost', this.netLostCallback);
      this.netConnection.on('netUnavailable', this.netUnavailableCallback);
      this.netConnection.register((error: BusinessError): void => {
        if (!this.active) {
          this.unregisterCurrentConnection();
          return;
        }
        if (error && error.code) {
          this.reportLimited(`网络变化监听注册失败：${this.formatBusinessError(error)}`);
          this.stop();
        }
      });
    } catch (error) {
      this.reportLimited(`网络变化监听不可用：${this.formatUnknownError(error)}`);
      this.stop();
    }
  }

  stop(): void {
    this.active = false;
    this.onChange = undefined;
    this.onLimited = undefined;
    this.cancelDebounce();
    this.unregisterCurrentConnection();
  }

  private scheduleChange(reason: string): void {
    if (!this.active) {
      return;
    }
    this.pendingReason = reason;
    this.cancelDebounce();
    this.debounceTimerId = setTimeout(() => {
      this.debounceTimerId = -1;
      if (!this.active || !this.onChange) {
        return;
      }
      this.onChange(new NetworkChangeEvent(this.pendingReason));
    }, this.debounceMs);
  }

  private cancelDebounce(): void {
    if (this.debounceTimerId >= 0) {
      clearTimeout(this.debounceTimerId);
      this.debounceTimerId = -1;
    }
  }

  private unregisterCurrentConnection(): void {
    const currentConnection = this.netConnection;
    this.netConnection = undefined;
    if (!currentConnection) {
      return;
    }

    try {
      currentConnection.unregister((_error: BusinessError): void => {});
    } catch (_error) {
    }
  }

  private reportLimited(message: string): void {
    if (this.onLimited) {
      this.onLimited(message);
    }
  }

  private formatBusinessError(error: BusinessError): string {
    const codeText = error.code ? `错误码 ${error.code}` : '系统未返回错误码';
    const messageText = error.message && error.message.length > 0 ? error.message : '系统未返回错误信息';
    return `${codeText}，${messageText}`;
  }

  private formatUnknownError(error: Object): string {
    if (error instanceof Error && error.message.length > 0) {
      return error.message;
    }
    return '系统 API 受限或当前 SDK 不支持';
  }
}
