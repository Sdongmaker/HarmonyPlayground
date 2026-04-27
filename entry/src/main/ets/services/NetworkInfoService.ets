import wifiManager from '@ohos.wifiManager';
import connection from '@ohos.net.connection';
import { NetworkSnapshot } from '../models/AppModels';

export function formatIPv4(address: number): string {
  if (address <= 0) {
    return '--';
  }
  return `${address & 0xFF}.${(address >> 8) & 0xFF}.${(address >> 16) & 0xFF}.${(address >> 24) & 0xFF}`;
}

export function normalizeText(value: string | undefined): string {
  if (!value || value.length === 0 || value === '<unknown ssid>') {
    return '--';
  }
  return value.replace(/"/g, '');
}

export function parseIPv4(value: string): Array<number> {
  const parts = value.split('.');
  if (parts.length !== 4) {
    return [];
  }
  const result: Array<number> = [];
  parts.forEach((part: string) => {
    const segment = Number(part);
    if (!Number.isInteger(segment) || segment < 0 || segment > 255) {
      return;
    }
    result.push(segment);
  });
  return result.length === 4 ? result : [];
}

export class NetworkInfoService {
  static async hasDefaultNet(): Promise<boolean> {
    try {
      return await connection.hasDefaultNet();
    } catch (error) {
      return false;
    }
  }

  static async readNetworkSnapshot(): Promise<NetworkSnapshot> {
    const result: NetworkSnapshot = new NetworkSnapshot();
    try {
      result.isWifiActive = wifiManager.isWifiActive();
    } catch (error) {
      result.isWifiActive = false;
    }

    if (result.isWifiActive) {
      try {
        const linkedInfo = await wifiManager.getLinkedInfo();
        result.ssid = normalizeText(linkedInfo.ssid);
        result.bssid = normalizeText(linkedInfo.bssid);
        result.rssi = linkedInfo.rssi ? linkedInfo.rssi : 0;
        result.band = linkedInfo.band ? linkedInfo.band : 0;
        result.linkSpeed = linkedInfo.linkSpeed ? linkedInfo.linkSpeed : 0;
        result.signalLevel = wifiManager.getSignalLevel(result.rssi, result.band);
      } catch (error) {
        result.ssid = 'WiFi 信息受限';
      }

      try {
        const ipInfo = wifiManager.getIpInfo();
        result.ip = formatIPv4(ipInfo.ipAddress);
        result.gateway = formatIPv4(ipInfo.gateway);
        if (ipInfo.primaryDns) {
          result.dns = formatIPv4(ipInfo.primaryDns);
        }
      } catch (error) {
        result.ip = '--';
      }
    }

    try {
      const netHandle = await connection.getDefaultNet();
      const capabilities = await connection.getNetCapabilities(netHandle);
      result.networkType = capabilities.bearerTypes && capabilities.bearerTypes.length > 0 ? '默认网络可用' : '默认网络';
    } catch (error) {
      result.networkType = '网络能力受限';
    }

    return result;
  }
}
