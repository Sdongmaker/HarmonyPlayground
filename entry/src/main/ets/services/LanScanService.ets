import { LanDeviceResult, PortDefinition, TCP_PORTS, getPortName } from '../models/NetworkToolModels';
import { NetworkInfoService, parseIPv4 } from './NetworkInfoService';
import { TcpProbeService } from './TcpProbeService';

export class ScanProgress {
  scanned: number = 0;
  total: number = 0;
  progress: number = 0;
  currentHost: string = '';
}

export class LanScanService {
  static getSubnetCandidates(baseIp: string, includeFullSubnet: boolean = false): Array<string> {
    const parts = parseIPv4(baseIp);
    if (parts.length !== 4) {
      return [];
    }
    const prefix = `${parts[0]}.${parts[1]}.${parts[2]}`;
    const candidates: Array<string> = [];
    const suffixes: Array<number> = includeFullSubnet ? [] : [1, 2, 10, 20, 50, 100, 101, 102, 150, 200, 254];
    if (includeFullSubnet) {
      for (let suffix = 1; suffix <= 254; suffix++) {
        suffixes.push(suffix);
      }
    }
    suffixes.forEach((suffix: number) => {
      const ip = `${prefix}.${suffix}`;
      if (ip !== baseIp && candidates.indexOf(ip) < 0) {
        candidates.push(ip);
      }
    });
    return candidates;
  }

  static async getLanCandidates(includeFullSubnet: boolean = false): Promise<Array<string>> {
    const latestSnapshot = await NetworkInfoService.readNetworkSnapshot();
    const baseIp = latestSnapshot.ip !== '--' ? latestSnapshot.ip : latestSnapshot.gateway;
    const candidates = LanScanService.getSubnetCandidates(baseIp, includeFullSubnet);
    if (latestSnapshot.gateway !== '--' && candidates.indexOf(latestSnapshot.gateway) < 0) {
      candidates.unshift(latestSnapshot.gateway);
    }
    return candidates;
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
