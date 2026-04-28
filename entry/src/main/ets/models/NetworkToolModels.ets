export enum NetworkToolType {
  Ping = 'ping',
  Traceroute = 'traceroute',
  Dns = 'dns',
  Tcp = 'tcp',
  Udp = 'udp',
  LanScan = 'lanScan',
  CameraDetect = 'cameraDetect',
  NetBios = 'netBios',
  HttpGet = 'httpGet',
  ConnectionTest = 'connectionTest',
  LatencyTest = 'latencyTest',
  LocalInfo = 'localInfo'
}

export enum ToolRunStatus {
  Idle = 'idle',
  Running = 'running',
  Stopping = 'stopping',
  Completed = 'completed',
  Failed = 'failed',
  Cancelled = 'cancelled',
  Limited = 'limited'
}

export class BaseToolState {
  status: ToolRunStatus = ToolRunStatus.Idle;
  progress: number = 0;
  startedAt: number = 0;
  endedAt: number = 0;
  logs: Array<string> = [];
  errorMessage: string = '';
  cancelled: boolean = false;
}

export class DnsRecord {
  type: string = '';
  value: string = '';
  ttl: string = '--';
  recordClass: string = 'IN';

  constructor(type: string, value: string, ttl: string = '--', recordClass: string = 'IN') {
    this.type = type;
    this.value = value;
    this.ttl = ttl;
    this.recordClass = recordClass;
  }
}

export class DnsQueryResult {
  host: string = '';
  recordType: string = 'A';
  serverName: string = '系统默认';
  serverAddress: string = '--';
  durationMs: number = 0;
  records: Array<DnsRecord> = [];
  success: boolean = false;
  errorMessage: string = '';
}

export class TcpProbeResult {
  host: string = '';
  port: number = 0;
  resolvedAddress: string = '';
  serviceName: string = '';
  durationMs: number = 0;
  status: string = 'unknown';
  errorMessage: string = '';
}

export class UdpProbeResult {
  host: string = '';
  port: number = 0;
  payloadLabel: string = '';
  sent: boolean = false;
  durationMs: number = 0;
  status: string = 'unknown';
  message: string = '';
}

export class HttpHeaderItem {
  key: string = '';
  value: string = '';

  constructor(key: string, value: string) {
    this.key = key;
    this.value = value;
  }
}

export class HttpProbeResult {
  url: string = '';
  method: string = 'GET';
  statusCode: number = 0;
  durationMs: number = 0;
  headers: Array<HttpHeaderItem> = [];
  bodySize: number = 0;
  bodyPreview: string = '';
  success: boolean = false;
  errorMessage: string = '';
}

export class BandwidthProbeResult {
  nodeName: string = '';
  downloadUrl: string = '';
  uploadUrl: string = '';
  latencyUrl: string = '';
  latencyMs: number = 0;
  jitterMs: number = 0;
  latencySamples: Array<number> = [];
  latencySuccess: boolean = false;
  latencyPartial: boolean = false;
  latencyErrorMessage: string = '';
  downloadBytes: number = 0;
  downloadDurationMs: number = 0;
  downloadMbps: number = 0;
  downloadPartial: boolean = false;
  downloadErrorMessage: string = '';
  uploadBytes: number = 0;
  uploadRequestBodyBytes: number = 0;
  uploadConfirmedBytes: number = 0;
  uploadDurationMs: number = 0;
  uploadMbps: number = 0;
  uploadPartial: boolean = false;
  uploadErrorMessage: string = '';
  testDurationMs: number = 0;
  testedAt: number = 0;
  downloadSuccess: boolean = false;
  uploadSuccess: boolean = false;
  errorMessage: string = '';
}

export class BandwidthProbeProgress {
  phase: string = 'idle';
  progress: number = 0;
  elapsedMs: number = 0;
  downloadBytes: number = 0;
  downloadDurationMs: number = 0;
  downloadMbps: number = 0;
  uploadBytes: number = 0;
  uploadRequestBodyBytes: number = 0;
  uploadConfirmedBytes: number = 0;
  uploadDurationMs: number = 0;
  uploadMbps: number = 0;
}

export class PingProbeResult {
  sequence: number = 0;
  target: string = '';
  resolvedAddress: string = '';
  durationMs: number = 0;
  success: boolean = false;
  errorMessage: string = '';
}

export class PingSummary {
  sent: number = 0;
  received: number = 0;
  lost: number = 0;
  lossRate: number = 0;
  minMs: number = 0;
  avgMs: number = 0;
  maxMs: number = 0;
}

export class TraceHop {
  index: number = 0;
  name: string = '';
  address: string = '';
  durationMs: number = 0;
  status: string = '';
  description: string = '';
}

export class ConnectionTestResult {
  host: string = '';
  port: number = 443;
  hasDefaultNet: boolean = false;
  dnsResult: DnsQueryResult = new DnsQueryResult();
  ipv4Tcp: TcpProbeResult = new TcpProbeResult();
  ipv6Tcp: TcpProbeResult = new TcpProbeResult();
  accessPolicy: string = '';
  summary: string = '';
}

export class LatencyTarget {
  category: string = '';
  name: string = '';
  host: string = '';

  constructor(category: string, name: string, host: string) {
    this.category = category;
    this.name = name;
    this.host = host;
  }
}

export class LatencyResult {
  target: LatencyTarget = new LatencyTarget('', '', '');
  durationMs: number = 0;
  status: string = 'idle';
  errorMessage: string = '';
}

export class PortDefinition {
  port: number = 0;
  protocol: string = 'TCP';
  name: string = '';

  constructor(port: number, protocol: string, name: string) {
    this.port = port;
    this.protocol = protocol;
    this.name = name;
  }
}

export class TcpPortGroup {
  name: string = '';
  description: string = '';
  ports: Array<PortDefinition> = [];

  constructor(name: string, description: string, ports: Array<PortDefinition>) {
    this.name = name;
    this.description = description;
    this.ports = ports;
  }
}

export class LanDeviceResult {
  name: string = '';
  ip: string = '';
  mac: string = '--';
  tags: Array<string> = [];
  openPorts: Array<PortDefinition> = [];
  latencyMs: number = 0;
  online: boolean = false;
  source: string = 'TCP';
}

export class CameraDetectResult {
  ip: string = '';
  openPorts: Array<PortDefinition> = [];
  riskLevel: string = 'low';
  evidence: Array<string> = [];
}

export class NetBiosResult {
  target: string = '';
  mode: string = 'broadcast';
  udpSent: boolean = false;
  smbOpen: boolean = false;
  names: Array<string> = [];
  message: string = '';
}

export class DnsServerOption {
  name: string = '';
  address: string = '';
  custom: boolean = false;

  constructor(name: string, address: string, custom: boolean = false) {
    this.name = name;
    this.address = address;
    this.custom = custom;
  }
}

export const TCP_PORTS: Array<PortDefinition> = [
  new PortDefinition(20, 'TCP', 'FTP Data'),
  new PortDefinition(21, 'TCP', 'FTP'),
  new PortDefinition(22, 'TCP', 'SSH'),
  new PortDefinition(23, 'TCP', 'Telnet'),
  new PortDefinition(25, 'TCP', 'SMTP'),
  new PortDefinition(53, 'TCP', 'DNS'),
  new PortDefinition(80, 'TCP', 'HTTP'),
  new PortDefinition(110, 'TCP', 'POP3'),
  new PortDefinition(139, 'TCP', 'NetBIOS'),
  new PortDefinition(143, 'TCP', 'IMAP'),
  new PortDefinition(389, 'TCP', 'LDAP'),
  new PortDefinition(443, 'TCP', 'HTTPS'),
  new PortDefinition(445, 'TCP', 'SMB'),
  new PortDefinition(465, 'TCP', 'SMTPS'),
  new PortDefinition(554, 'TCP', 'RTSP'),
  new PortDefinition(587, 'TCP', 'SMTP Submission'),
  new PortDefinition(993, 'TCP', 'IMAPS'),
  new PortDefinition(995, 'TCP', 'POP3S'),
  new PortDefinition(1433, 'TCP', 'SQL Server'),
  new PortDefinition(1521, 'TCP', 'Oracle'),
  new PortDefinition(3306, 'TCP', 'MySQL'),
  new PortDefinition(3389, 'TCP', 'RDP'),
  new PortDefinition(5432, 'TCP', 'PostgreSQL'),
  new PortDefinition(5900, 'TCP', 'VNC'),
  new PortDefinition(6379, 'TCP', 'Redis'),
  new PortDefinition(8000, 'TCP', 'HTTP Alt'),
  new PortDefinition(8080, 'TCP', 'HTTP Proxy'),
  new PortDefinition(8443, 'TCP', 'HTTPS Alt'),
  new PortDefinition(8899, 'TCP', 'ONVIF/Camera'),
  new PortDefinition(9200, 'TCP', 'Elasticsearch'),
  new PortDefinition(27017, 'TCP', 'MongoDB')
];

export const TCP_PORT_GROUPS: Array<TcpPortGroup> = [
  new TcpPortGroup('Web', 'HTTP / HTTPS', [
    new PortDefinition(80, 'TCP', 'HTTP'),
    new PortDefinition(443, 'TCP', 'HTTPS')
  ]),
  new TcpPortGroup('SSH', '远程登录', [
    new PortDefinition(22, 'TCP', 'SSH')
  ]),
  new TcpPortGroup('DNS', '域名解析', [
    new PortDefinition(53, 'TCP', 'DNS')
  ]),
  new TcpPortGroup('SMB', 'Windows 文件共享', [
    new PortDefinition(139, 'TCP', 'NetBIOS'),
    new PortDefinition(445, 'TCP', 'SMB')
  ]),
  new TcpPortGroup('RTSP', '摄像头 / 视频流', [
    new PortDefinition(554, 'TCP', 'RTSP')
  ]),
  new TcpPortGroup('常用扩展', 'Web 代理 / 备用 HTTPS', [
    new PortDefinition(8080, 'TCP', 'HTTP Proxy'),
    new PortDefinition(8443, 'TCP', 'HTTPS Alt')
  ])
];

export const UDP_PORTS: Array<PortDefinition> = [
  new PortDefinition(53, 'UDP', 'DNS'),
  new PortDefinition(67, 'UDP', 'DHCP Server'),
  new PortDefinition(68, 'UDP', 'DHCP Client'),
  new PortDefinition(69, 'UDP', 'TFTP'),
  new PortDefinition(123, 'UDP', 'NTP'),
  new PortDefinition(137, 'UDP', 'NetBIOS'),
  new PortDefinition(161, 'UDP', 'SNMP'),
  new PortDefinition(500, 'UDP', 'IKE/IPSec'),
  new PortDefinition(514, 'UDP', 'Syslog'),
  new PortDefinition(1194, 'UDP', 'OpenVPN')
];

export const DNS_SERVERS: Array<DnsServerOption> = [
  new DnsServerOption('系统默认', '--'),
  new DnsServerOption('腾讯 DNS', '119.29.29.29'),
  new DnsServerOption('阿里 DNS', '223.5.5.5'),
  new DnsServerOption('114 DNS', '114.114.114.114'),
  new DnsServerOption('Google', '8.8.8.8'),
  new DnsServerOption('Cloudflare', '1.1.1.1'),
  new DnsServerOption('自定义', '', true)
];

export function getPortName(port: number, protocol: string = 'TCP'): string {
  const source = protocol === 'UDP' ? UDP_PORTS : TCP_PORTS;
  for (let index = 0; index < source.length; index++) {
    if (source[index].port === port) {
      return source[index].name;
    }
  }
  return 'Custom';
}

export function getPortServiceHint(port: number, protocol: string = 'TCP'): string {
  const source = protocol === 'UDP' ? UDP_PORTS : TCP_PORTS;
  for (let index = 0; index < source.length; index++) {
    if (source[index].port === port) {
      return `${source[index].name} / ${protocol} ${port}`;
    }
  }
  return `自定义端口 / ${protocol} ${port}`;
}

export function buildPingSummary(results: Array<PingProbeResult>): PingSummary {
  const summary = new PingSummary();
  const successResults = results.filter((item: PingProbeResult) => item.success);
  const samples = successResults.map((item: PingProbeResult) => item.durationMs);
  summary.sent = results.length;
  summary.received = successResults.length;
  summary.lost = Math.max(0, summary.sent - summary.received);
  summary.lossRate = summary.sent <= 0 ? 0 : Math.round(summary.lost * 100 / summary.sent);
  if (samples.length === 0) {
    return summary;
  }
  let min = samples[0];
  let max = samples[0];
  let total = 0;
  samples.forEach((value: number) => {
    min = value < min ? value : min;
    max = value > max ? value : max;
    total += value;
  });
  summary.minMs = min;
  summary.maxMs = max;
  summary.avgMs = Math.round(total / samples.length);
  return summary;
}
