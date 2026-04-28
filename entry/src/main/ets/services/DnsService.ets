import connection from '@ohos.net.connection';
import { DnsQueryResult, DnsRecord } from '../models/NetworkToolModels';
import { normalizeHostTarget } from './NetworkTargetUtils';

export class DnsService {
  static readonly SYSTEM_RESOLVER_LIMITATION: string = '系统 DNS API 仅返回默认网络解析后的最终 IP；A/AAAA 按返回 IP 分类，CNAME 链和 TTL 未随接口返回时会标注能力受限。';
  static readonly CNAME_UNAVAILABLE_MESSAGE: string = '系统解析未返回 CNAME 链；当前能力受限，未生成模拟 CNAME 记录';

  static async resolveHost(host: string, recordType: string = 'A', serverName: string = '系统默认', serverAddress: string = '--'): Promise<DnsQueryResult> {
    const result = new DnsQueryResult();
    const queryHost = normalizeHostTarget(host);
    result.host = queryHost;
    result.recordType = recordType;
    result.serverName = serverName;
    result.serverAddress = serverAddress;
    const startedAt = Date.now();

    try {
      const addresses = await connection.getAddressesByName(queryHost);
      const uniqueAddresses: Array<string> = [];
      addresses.forEach((item: connection.NetAddress) => {
        if (item.address && uniqueAddresses.indexOf(item.address) < 0) {
          uniqueAddresses.push(item.address);
        }
      });

      uniqueAddresses.forEach((address: string) => {
        const type = address.indexOf(':') >= 0 ? 'AAAA' : 'A';
        if (recordType === '全部' || recordType === 'ANY' || recordType === type) {
          result.records.push(new DnsRecord(type, address));
        }
      });

      result.durationMs = Date.now() - startedAt;
      result.success = result.records.length > 0;
      if (!result.success) {
        result.errorMessage = recordType === 'CNAME' ? DnsService.CNAME_UNAVAILABLE_MESSAGE : '系统解析未返回匹配记录';
      }
    } catch (error) {
      result.durationMs = Date.now() - startedAt;
      result.success = false;
      result.errorMessage = '域名解析失败，请检查网络、DNS 或域名拼写';
    }

    return result;
  }

  static async resolveAddresses(host: string): Promise<Array<string>> {
    const result = await DnsService.resolveHost(host, 'ANY');
    return result.records.map((item: DnsRecord) => item.value);
  }
}
