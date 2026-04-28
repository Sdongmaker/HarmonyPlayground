import { LanDeviceResult, PortDefinition, TCP_PORTS, getPortName } from '../models/NetworkToolModels';
import { NetworkInfoService, parseIPv4 } from './NetworkInfoService';
import { TcpProbeService } from './TcpProbeService';

const LAN_SCAN_MISSING_PRIVATE_IPV4_REASON: string = '系统未返回/受限：未获取到可用于局域网候选生成的私有 IPv4 地址或默认网关，未生成候选地址。';
const LAN_SCAN_NON_PRIVATE_IPV4_REASON: string = '系统返回的地址不属于私有 IPv4，未生成候选地址，避免公网或非本机局域网探测。';
const LAN_SCAN_EMULATOR_NAT_NOTICE: string = '疑似模拟器 NAT/宿主机网络，候选地址不能代表真机局域网。';
const COMMON_LAN_SUFFIXES: Array<number> = [1, 2, 10, 20, 50, 100, 101, 102, 150, 200, 254];

export class ScanProgress {
  scanned: number = 0;
  total: number = 0;
  progress: number = 0;
  currentHost: string = '';
}

export class LanCandidateResult {
  candidates: Array<string> = [];
  reason: string = '';
  notice: string = '';
  prefix: string = '';
  source: string = 'none';
  limited: boolean = false;
}

function normalizeAddress(value: string): string {
  if (!value || value.length === 0) {
    return '--';
  }
  return value.trim();
}

function isPrivateIPv4(parts: Array<number>): boolean {
  if (parts.length !== 4) {
    return false;
  }
  if (parts[0] === 10) {
    return true;
  }
  if (parts[0] === 172 && parts[1] >= 16 && parts[1] <= 31) {
    return true;
  }
  return parts[0] === 192 && parts[1] === 168;
}

function parsePrivateIPv4(value: string): Array<number> {
  const parts = parseIPv4(normalizeAddress(value));
  return isPrivateIPv4(parts) ? parts : [];
}

function buildPrivatePrefix(parts: Array<number>): string {
  if (parts.length !== 4) {
    return '';
  }
  return `${parts[0]}.${parts[1]}.${parts[2]}`;
}

function isSamePrefix(parts: Array<number>, prefix: string): boolean {
  return parts.length === 4 && buildPrivatePrefix(parts) === prefix;
}

function appendCandidate(candidates: Array<string>, ip: string, localIp: string): void {
  if (ip === localIp || candidates.indexOf(ip) >= 0) {
    return;
  }
  candidates.push(ip);
}

function prependCandidate(candidates: Array<string>, ip: string, localIp: string): void {
  if (ip === localIp) {
    return;
  }
  const existingIndex = candidates.indexOf(ip);
  if (existingIndex >= 0) {
    candidates.splice(existingIndex, 1);
  }
  candidates.unshift(ip);
}

export class LanScanService {
  static getSubnetCandidates(baseIp: string, includeFullSubnet: boolean = false): Array<string> {
    return LanScanService.buildLanCandidateResult(baseIp, '--', includeFullSubnet, false).candidates;
  }

  static buildLanCandidateResult(
    localIp: string,
    gateway: string,
    includeFullSubnet: boolean = false,
    isEmulatorNetwork: boolean = false
  ): LanCandidateResult {
    const result = new LanCandidateResult();
    const normalizedLocalIp = normalizeAddress(localIp);
    const normalizedGateway = normalizeAddress(gateway);
    const localParts = parsePrivateIPv4(normalizedLocalIp);
    const gatewayParts = parsePrivateIPv4(normalizedGateway);
    const hasReturnedIpv4 = parseIPv4(normalizedLocalIp).length === 4 || parseIPv4(normalizedGateway).length === 4;
    let baseParts: Array<number> = [];

    if (localParts.length === 4) {
      baseParts = localParts;
      result.source = 'ip';
    } else if (gatewayParts.length === 4) {
      baseParts = gatewayParts;
      result.source = 'gateway';
    } else {
      result.limited = true;
      result.reason = hasReturnedIpv4 ? LAN_SCAN_NON_PRIVATE_IPV4_REASON : LAN_SCAN_MISSING_PRIVATE_IPV4_REASON;
      return result;
    }

    result.prefix = buildPrivatePrefix(baseParts);
    const suffixes: Array<number> = [];
    if (includeFullSubnet) {
      for (let suffix = 1; suffix <= 254; suffix++) {
        suffixes.push(suffix);
      }
    } else {
      COMMON_LAN_SUFFIXES.forEach((suffix: number) => {
        suffixes.push(suffix);
      });
    }

    suffixes.forEach((suffix: number) => {
      appendCandidate(result.candidates, `${result.prefix}.${suffix}`, normalizedLocalIp);
    });

    if (isSamePrefix(gatewayParts, result.prefix)) {
      prependCandidate(result.candidates, normalizedGateway, normalizedLocalIp);
    }
    if (isEmulatorNetwork) {
      result.notice = LAN_SCAN_EMULATOR_NAT_NOTICE;
    }
    return result;
  }

  static async getLanCandidateResult(includeFullSubnet: boolean = false): Promise<LanCandidateResult> {
    const latestSnapshot = await NetworkInfoService.readNetworkSnapshot();
    return LanScanService.buildLanCandidateResult(
      latestSnapshot.ip,
      latestSnapshot.gateway,
      includeFullSubnet,
      latestSnapshot.isEmulatorNetwork
    );
  }

  static async getLanCandidates(includeFullSubnet: boolean = false): Promise<Array<string>> {
    return (await LanScanService.getLanCandidateResult(includeFullSubnet)).candidates;
  }

  static getPortDefinition(port: number): PortDefinition {
    for (let index = 0; index < TCP_PORTS.length; index++) {
      if (TCP_PORTS[index].port === port) {
        return TCP_PORTS[index];
      }
    }
    return new PortDefinition(port, 'TCP', getPortName(port, 'TCP'));
  }

  static async scanHosts(
    hosts: Array<string>,
    ports: Array<number>,
    timeout: number = 600,
    isCancelled?: () => boolean,
    onProgress?: (progress: ScanProgress) => void
  ): Promise<Array<LanDeviceResult>> {
    const devices: Array<LanDeviceResult> = [];
    const total = hosts.length;

    for (let hostIndex = 0; hostIndex < hosts.length; hostIndex++) {
      if (isCancelled && isCancelled()) {
        break;
      }

      const host = hosts[hostIndex];
      const openPorts: Array<PortDefinition> = [];
      let bestLatency = 0;

      for (let portIndex = 0; portIndex < ports.length; portIndex++) {
        if (isCancelled && isCancelled()) {
          break;
        }
        const port = ports[portIndex];
        const probe = await TcpProbeService.probe(host, port, timeout);
        if (probe.status === 'open') {
          openPorts.push(LanScanService.getPortDefinition(port));
          bestLatency = bestLatency <= 0 || probe.durationMs < bestLatency ? probe.durationMs : bestLatency;
        }
      }

      if (openPorts.length > 0) {
        const device = new LanDeviceResult();
        device.name = host;
        device.ip = host;
        device.tags = openPorts.map((port: PortDefinition) => port.name);
        device.openPorts = openPorts;
        device.latencyMs = bestLatency;
        device.online = true;
        device.source = 'TCP';
        devices.push(device);
      }

      if (onProgress) {
        const progress = new ScanProgress();
        progress.scanned = hostIndex + 1;
        progress.total = total;
        progress.progress = total <= 0 ? 0 : Math.round((hostIndex + 1) * 100 / total);
        progress.currentHost = host;
        onProgress(progress);
      }
    }

    return devices;
  }
}
