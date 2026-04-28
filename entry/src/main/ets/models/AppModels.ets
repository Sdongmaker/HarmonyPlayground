export class NavTab {
  title: string = '';
  icon: string = '';

  constructor(title: string, icon: string) {
    this.title = title;
    this.icon = icon;
  }
}

export class NetworkSnapshot {
  ssid: string = '未连接 WiFi';
  bssid: string = '--';
  rssi: number = 0;
  band: number = 0;
  linkSpeed: number = 0;
  ip: string = '--';
  ipv6: string = '--';
  gateway: string = '--';
  dns: string = '--';
  dnsList: Array<string> = [];
  ipv4DnsList: Array<string> = [];
  ipv6DnsList: Array<string> = [];
  isWifiActive: boolean = false;
  hasDefaultNet: boolean = false;
  isEmulatorNetwork: boolean = false;
  networkType: string = '系统未返回/受限';
  networkSource: string = '系统未返回/受限';
  networkTypeSource: string = '系统未返回/受限';
  interfaceName: string = '--';
  updatedAt: number = 0;
  limitationMessage: string = '';
  signalLevel: number = 0;
}

export class HealthScore {
  networkScore: number = -1;
  speedScore: number = -1;
  signalScore: number = -1;
  deviceScore: number = -1;
  summary: string = '点击开始体检，查看当前网络健康状态。';
  suggestions: Array<string> = ['连接 WiFi 后可读取更完整的网络信息。'];
  latencyMs: number = 0;
  jitterMs: number = 0;
  latencySuccess: boolean = false;
  latencyPartial: boolean = false;
  latencyErrorMessage: string = '';
  downloadMbps: number = 0;
  uploadMbps: number = 0;
  downloadBytes: number = 0;
  uploadBytes: number = 0;
  uploadRequestBodyBytes: number = 0;
  uploadConfirmedBytes: number = 0;
  downloadDurationMs: number = 0;
  uploadDurationMs: number = 0;
  testDurationMs: number = 0;
  downloadSuccess: boolean = false;
  downloadPartial: boolean = false;
  downloadErrorMessage: string = '';
  uploadSuccess: boolean = false;
  uploadPartial: boolean = false;
  uploadErrorMessage: string = '';
  testedAt: number = 0;
  speedNodeName: string = '';
  speedErrorMessage: string = '';
}

export class ToolItem {
  title: string = '';
  description: string = '';
  icon: string = '';
  accentColor: string = '';
  available: boolean = true;
  route: string = '';

  constructor(title: string, description: string, icon: string, accentColor: string, available: boolean = true, route: string = '') {
    this.title = title;
    this.description = description;
    this.icon = icon;
    this.accentColor = accentColor;
    this.available = available;
    this.route = route;
  }
}

export class DeviceItem {
  name: string = '';
  ip: string = '';
  mac: string = '';
  vendor: string = '';
  status: string = '';
  lastSeen: string = '';
  isTrusted: boolean = false;
  evidenceSource: string = '';

  constructor(name: string, ip: string, mac: string, vendor: string, status: string, lastSeen: string, isTrusted: boolean, evidenceSource: string = '') {
    this.name = name;
    this.ip = ip;
    this.mac = mac;
    this.vendor = vendor;
    this.status = status;
    this.lastSeen = lastSeen;
    this.isTrusted = isTrusted;
    this.evidenceSource = evidenceSource;
  }
}

export class SettingItem {
  title: string = '';
  value: string = '';
  hasSwitch: boolean = false;
  enabled: boolean = false;

  constructor(title: string, value: string, hasSwitch: boolean = false, enabled: boolean = false) {
    this.title = title;
    this.value = value;
    this.hasSwitch = hasSwitch;
    this.enabled = enabled;
  }
}

export class DrawerItem {
  title: string = '';
  icon: string = '';

  constructor(title: string, icon: string) {
    this.title = title;
    this.icon = icon;
  }
}

export class DiagnosticRecord {
  title: string = '';
  detail: string = '';
  time: string = '';
  status: string = '';

  constructor(title: string, detail: string, time: string, status: string) {
    this.title = title;
    this.detail = detail;
    this.time = time;
    this.status = status;
  }
}
