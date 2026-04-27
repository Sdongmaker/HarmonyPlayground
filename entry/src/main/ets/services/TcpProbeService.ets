import socket from '@ohos.net.socket';
import { TcpProbeResult, getPortName } from '../models/NetworkToolModels';
import { parseIPv4 } from './NetworkInfoService';
import { DnsService } from './DnsService';
import { normalizeHostTarget } from './NetworkTargetUtils';

export class TcpProbeService {
  static async probe(host: string, port: number, timeout: number = 3000): Promise<TcpProbeResult> {
    const result = new TcpProbeResult();
    const targetHost = normalizeHostTarget(host);
    result.host = targetHost;
    result.port = port;
    result.serviceName = getPortName(port, 'TCP');
    const startedAt = Date.now();
    const tcp = socket.constructTCPSocketInstance();

    try {
      const resolved = parseIPv4(targetHost).length === 4 || targetHost.indexOf(':') >= 0 ? [targetHost] : await DnsService.resolveAddresses(targetHost);
      const target = resolved.length > 0 ? resolved[0] : targetHost;
      result.resolvedAddress = target;
      await tcp.connect({ address: { address: target, port: port }, timeout: timeout });
      result.durationMs = Date.now() - startedAt;
      result.status = 'open';
      try {
        await tcp.close();
      } catch (closeError) {
      }
    } catch (error) {
      result.durationMs = Date.now() - startedAt;
      result.status = 'closed';
      result.errorMessage = '连接失败或超时';
      try {
        await tcp.close();
      } catch (closeError) {
      }
    }

    return result;
  }

  static async probeLatency(host: string, port: number, timeout: number = 3000): Promise<number> {
    const result = await TcpProbeService.probe(host, port, timeout);
    return result.status === 'open' ? result.durationMs : 0;
  }

  static async probePorts(host: string, ports: Array<number>, timeout: number = 1000): Promise<Array<TcpProbeResult>> {
    const results: Array<TcpProbeResult> = [];
    for (let index = 0; index < ports.length; index++) {
      results.push(await TcpProbeService.probe(host, ports[index], timeout));
    }
    return results;
  }
}
