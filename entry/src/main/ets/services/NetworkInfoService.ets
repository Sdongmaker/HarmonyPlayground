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

function isUsableIPv4(value: string): boolean {
  const parts = parseIPv4(value);
  if (parts.length !== 4) {
    return false;
  }
  return value !== '0.0.0.0' && !value.startsWith('127.') && !value.startsWith('169.254.');
}

function isUsableIPv6(value: string): boolean {
  return value.indexOf(':') >= 0 &&
    value !== '::' &&
    value !== '::1' &&
    !value.toLowerCase().startsWith('fe80:');
}

export class DnsAddressGroups {
  all: Array<string> = [];
  ipv4: Array<string> = [];
  ipv6: Array<string> = [];
}

export class NetworkTypeDescription {
  label: string = '系统未返回/受限';
  source: string = 'NetCapabilities.bearerTypes 未返回/受限';
  hasSystemType: boolean = false;

  constructor(label: string, source: string, hasSystemType: boolean) {
    this.label = label;
    this.source = source;
    this.hasSystemType = hasSystemType;
  }
}

const WIFI_SIGNAL_VERY_STRONG_MIN_DBM: number = -50;
const WIFI_SIGNAL_GOOD_MIN_DBM: number = -60;
const WIFI_SIGNAL_FAIR_MIN_DBM: number = -70;

export class WifiSignalDescription {
  label: string = '系统未返回/受限';
  detail: string = '系统未返回 RSSI/权限受限，未猜测信号强度';
  hasRssi: boolean = false;
  rssiText: string = '';

  constructor(label: string, detail: string, hasRssi: boolean, rssiText: string) {
    this.label = label;
    this.detail = detail;
    this.hasRssi = hasRssi;
    this.rssiText = rssiText;
  }
}

export function describeWifiSignalStrength(rssi: number): WifiSignalDescription {
  if (rssi === 0) {
    return new WifiSignalDescription('系统未返回/受限', '系统未返回 RSSI/权限受限，未猜测信号强度', false, '');
  }

  const rssiText = `${rssi} dBm`;
  if (rssi > 0) {
    return new WifiSignalDescription('未知', `系统返回 ${rssiText}，超出常见 Wi-Fi RSSI 范围`, true, rssiText);
  }
  if (rssi >= WIFI_SIGNAL_VERY_STRONG_MIN_DBM) {
    return new WifiSignalDescription('很强', 'RSSI ≥ -50 dBm', true, rssiText);
  }
  if (rssi >= WIFI_SIGNAL_GOOD_MIN_DBM) {
    return new WifiSignalDescription('良好', '-60 dBm ≤ RSSI < -50 dBm', true, rssiText);
  }
  if (rssi >= WIFI_SIGNAL_FAIR_MIN_DBM) {
    return new WifiSignalDescription('一般', '-70 dBm ≤ RSSI < -60 dBm', true, rssiText);
  }
  return new WifiSignalDescription('较弱', 'RSSI < -70 dBm', true, rssiText);
}

function appendUniqueAddress(values: Array<string>, address: string): void {
  if (values.indexOf(address) < 0) {
    values.push(address);
  }
}

function appendUniqueText(values: Array<string>, value: string): void {
  if (values.indexOf(value) < 0) {
    values.push(value);
  }
}

function bearerTypeToLabel(type: number): string {
  switch (type) {
    case connection.NetBearType.BEARER_CELLULAR:
      return '蜂窝';
    case connection.NetBearType.BEARER_WIFI:
      return 'WiFi';
    case connection.NetBearType.BEARER_BLUETOOTH:
      return '蓝牙';
    case connection.NetBearType.BEARER_ETHERNET:
      return '以太网';
    case connection.NetBearType.BEARER_VPN:
      return 'VPN';
    default:
      return '未知网络';
  }
}

function bearerTypeToSourceName(type: number): string {
  switch (type) {
    case connection.NetBearType.BEARER_CELLULAR:
      return 'BEARER_CELLULAR';
    case connection.NetBearType.BEARER_WIFI:
      return 'BEARER_WIFI';
    case connection.NetBearType.BEARER_BLUETOOTH:
      return 'BEARER_BLUETOOTH';
    case connection.NetBearType.BEARER_ETHERNET:
      return 'BEARER_ETHERNET';
    case connection.NetBearType.BEARER_VPN:
      return 'BEARER_VPN';
    default:
      return `UNKNOWN_${type}`;
  }
}

export function describeBearerTypes(bearerTypes: Array<number> | undefined): NetworkTypeDescription {
  if (!bearerTypes || bearerTypes.length === 0) {
    return new NetworkTypeDescription('系统未返回/受限', 'NetCapabilities.bearerTypes 未返回/受限', false);
  }

  const labels: Array<string> = [];
  const sources: Array<string> = [];
  for (let index = 0; index < bearerTypes.length; index++) {
    appendUniqueText(labels, bearerTypeToLabel(bearerTypes[index]));
    appendUniqueText(sources, bearerTypeToSourceName(bearerTypes[index]));
  }

  return new NetworkTypeDescription(labels.join(' + '), `NetCapabilities.bearerTypes: ${sources.join(', ')}`, true);
}

function describeInterfaceNameNetworkType(interfaceName: string): NetworkTypeDescription {
  if (interfaceName === '--' || interfaceName.length === 0) {
    return new NetworkTypeDescription('系统未返回/受限', 'NetCapabilities.bearerTypes 与 ConnectionProperties.interfaceName 未返回/受限', false);
  }

  const lowerName = interfaceName.toLowerCase();
  if (lowerName.startsWith('wlan') || lowerName.startsWith('wifi')) {
    return new NetworkTypeDescription('WiFi', `ConnectionProperties.interfaceName: ${interfaceName}`, true);
  }
  if (lowerName.startsWith('rmnet') || lowerName.startsWith('ccmni') || lowerName.startsWith('pdp') ||
    lowerName.startsWith('wwan') || lowerName.startsWith('cell')) {
    return new NetworkTypeDescription('蜂窝', `ConnectionProperties.interfaceName: ${interfaceName}`, true);
  }
  if (lowerName.startsWith('eth')) {
    return new NetworkTypeDescription('以太网', `ConnectionProperties.interfaceName: ${interfaceName}`, true);
  }
  if (lowerName.startsWith('tun') || lowerName.startsWith('ppp') || lowerName.indexOf('vpn') >= 0) {
    return new NetworkTypeDescription('VPN', `ConnectionProperties.interfaceName: ${interfaceName}`, true);
  }

  return new NetworkTypeDescription('未知网络', `ConnectionProperties.interfaceName: ${interfaceName}（未匹配已知类型）`, true);
}

function describeFallbackNetworkType(result: NetworkSnapshot): NetworkTypeDescription {
  const interfaceDescription = describeInterfaceNameNetworkType(result.interfaceName);
  if (interfaceDescription.hasSystemType) {
    return interfaceDescription;
  }
  if (result.isWifiActive && hasWifiDetail(result)) {
    return new NetworkTypeDescription('WiFi', 'wifiManager.isWifiActive/getLinkedInfo（默认网络 bearerTypes 未返回）', true);
  }
  return interfaceDescription;
}

function composeNetworkTypeLabel(description: NetworkTypeDescription, isEmulatorNetwork: boolean): string {
  if (!isEmulatorNetwork) {
    return description.label;
  }
  if (description.label === '系统未返回/受限') {
    return '疑似模拟器 NAT/宿主机网络（系统未返回/受限）';
  }
  return `疑似模拟器 NAT/宿主机网络（系统返回 ${description.label}）`;
}

function applyNetworkTypeDescription(result: NetworkSnapshot, description: NetworkTypeDescription): void {
  result.networkType = composeNetworkTypeLabel(description, result.isEmulatorNetwork);
  result.networkTypeSource = description.source;
  if (!description.hasSystemType) {
    appendLimitationMessage(result, '网络类型系统未返回/权限受限，已显示系统未返回/受限');
  }
}

export function collectSystemDnsGroups(values: Array<string>): DnsAddressGroups {
  const result: DnsAddressGroups = new DnsAddressGroups();
  for (let index = 0; index < values.length; index++) {
    const address = values[index].trim();
    if (isUsableIPv4(address)) {
      appendUniqueAddress(result.all, address);
      appendUniqueAddress(result.ipv4, address);
    } else if (isUsableIPv6(address)) {
      appendUniqueAddress(result.all, address);
      appendUniqueAddress(result.ipv6, address);
    }
  }
  return result;
}

export function collectSystemDnsValues(values: Array<string>): Array<string> {
  return collectSystemDnsGroups(values).all;
}

function firstIPv4FromNetAddresses(addresses: Array<connection.NetAddress>): string {
  for (let index = 0; index < addresses.length; index++) {
    const address = addresses[index].address;
    if (isUsableIPv4(address)) {
      return address;
    }
  }
  return '--';
}

function firstDnsFromNetAddresses(addresses: Array<connection.NetAddress>): string {
  const dnsGroups = collectDnsGroupsFromNetAddresses(addresses);
  return dnsGroups.all.length > 0 ? dnsGroups.all[0] : '--';
}

function collectDnsGroupsFromNetAddresses(addresses: Array<connection.NetAddress>): DnsAddressGroups {
  const values: Array<string> = [];
  for (let index = 0; index < addresses.length; index++) {
    values.push(addresses[index].address);
  }
  return collectSystemDnsGroups(values);
}

function collectDnsGroupsFromIpInfo(primaryDns: number, secondDns: number): DnsAddressGroups {
  const values: Array<string> = [];
  const primary = formatIPv4(primaryDns);
  const secondary = formatIPv4(secondDns);
  if (primary !== '--') {
    values.push(primary);
  }
  if (secondary !== '--') {
    values.push(secondary);
  }
  return collectSystemDnsGroups(values);
}

function firstIPv4FromLinkAddresses(addresses: Array<connection.LinkAddress>): string {
  for (let index = 0; index < addresses.length; index++) {
    const address = addresses[index].address.address;
    if (isUsableIPv4(address)) {
      return address;
    }
  }
  return '--';
}

function firstIPv6FromLinkAddresses(addresses: Array<connection.LinkAddress>): string {
  for (let index = 0; index < addresses.length; index++) {
    const address = addresses[index].address.address;
    if (isUsableIPv6(address)) {
      return address;
    }
  }
  return '--';
}

function defaultGatewayFromRoutes(routes: Array<connection.RouteInfo>): string {
  for (let index = 0; index < routes.length; index++) {
    const route = routes[index];
    const gateway = route.gateway.address;
    if (route.hasGateway && route.isDefaultRoute && isUsableIPv4(gateway)) {
      return gateway;
    }
  }
  for (let index = 0; index < routes.length; index++) {
    const gateway = routes[index].gateway.address;
    if (routes[index].hasGateway && isUsableIPv4(gateway)) {
      return gateway;
    }
  }
  return '--';
}

function appendLimitationMessage(result: NetworkSnapshot, message: string): void {
  if (result.limitationMessage.length === 0) {
    result.limitationMessage = message;
    return;
  }
  if (result.limitationMessage.indexOf(message) < 0) {
    result.limitationMessage = `${result.limitationMessage}；${message}`;
  }
}

function applyDnsGroups(result: NetworkSnapshot, dnsGroups: DnsAddressGroups): void {
  if (dnsGroups.all.length === 0) {
    return;
  }
  result.dns = dnsGroups.all[0];
  result.dnsList = dnsGroups.all;
  result.ipv4DnsList = dnsGroups.ipv4;
  result.ipv6DnsList = dnsGroups.ipv6;
}

function appendAddressFamilyLimitations(result: NetworkSnapshot): void {
  if (result.ipv6 === '--') {
    appendLimitationMessage(result, '系统未返回 IPv6 地址/网络或权限受限，已显示系统未返回/受限');
  }

  const missingDnsFamilies: Array<string> = [];
  if (result.ipv4DnsList.length === 0) {
    missingDnsFamilies.push('IPv4 DNS');
  }
  if (result.ipv6DnsList.length === 0) {
    missingDnsFamilies.push('IPv6 DNS');
  }
  if (missingDnsFamilies.length > 0) {
    appendLimitationMessage(result, `系统未返回${missingDnsFamilies.join('、')}/网络或权限受限，已显示系统未返回/受限`);
  }

  if (result.isEmulatorNetwork) {
    appendLimitationMessage(result, '疑似模拟器 NAT/宿主机网络，IPv6 和 DNS 字段可能受限，请以真机同网络复测为准');
  }
}

function hasWifiDetail(result: NetworkSnapshot): boolean {
  return result.ssid !== '--' || result.bssid !== '--' || result.rssi !== 0 || result.band !== 0 || result.linkSpeed !== 0;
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
    let wifiGatewayFallback = '--';
    result.updatedAt = Date.now();
    result.ssid = '--';
    try {
      result.isWifiActive = wifiManager.isWifiActive();
    } catch (error) {
      result.isWifiActive = false;
      appendLimitationMessage(result, 'WiFi 开关状态系统未返回/权限受限，已继续读取默认网络');
    }

    if (result.isWifiActive) {
      try {
        const linkedInfo = await wifiManager.getLinkedInfo();
        result.ssid = normalizeText(linkedInfo.ssid);
        result.bssid = normalizeText(linkedInfo.bssid);
        result.rssi = linkedInfo.rssi ? linkedInfo.rssi : 0;
        result.band = linkedInfo.band ? linkedInfo.band : 0;
        result.linkSpeed = linkedInfo.linkSpeed ? linkedInfo.linkSpeed : 0;
        if (result.rssi !== 0 && result.band > 0) {
          result.signalLevel = wifiManager.getSignalLevel(result.rssi, result.band);
        }
        if (result.rssi === 0) {
          appendLimitationMessage(result, '系统未返回 RSSI/权限受限，信号强度不做推断');
        }
        if (!hasWifiDetail(result)) {
          appendLimitationMessage(result, 'WiFi 详情系统未返回/权限受限，已降级使用默认网络');
        }
      } catch (error) {
        result.ssid = '--';
        result.bssid = '--';
        result.rssi = 0;
        result.band = 0;
        result.linkSpeed = 0;
        result.signalLevel = 0;
        appendLimitationMessage(result, 'WiFi 详情系统未返回/权限受限，已降级使用默认网络');
      }

      try {
        const ipInfo = wifiManager.getIpInfo();
        result.ip = formatIPv4(ipInfo.ipAddress);
        wifiGatewayFallback = formatIPv4(ipInfo.gateway);
        applyDnsGroups(result, collectDnsGroupsFromIpInfo(ipInfo.primaryDns, ipInfo.secondDns));
      } catch (error) {
        result.ip = '--';
        appendLimitationMessage(result, 'WiFi IP 信息系统未返回/权限受限，已尝试读取默认网络');
      }
    }

    try {
      result.networkSource = '默认网络';
      result.hasDefaultNet = await connection.hasDefaultNet();
      if (!result.hasDefaultNet) {
        applyNetworkTypeDescription(result, describeFallbackNetworkType(result));
        result.networkSource = result.ip !== '--' ? 'WiFi 信息/默认网络未确认' : '默认网络状态未返回';
        appendLimitationMessage(result, '系统未返回可用默认网络');
        if (wifiGatewayFallback !== '--') {
          result.gateway = wifiGatewayFallback;
          appendLimitationMessage(result, '默认网络路由表不可用，网关使用 WiFi IP 信息回退值');
        } else {
          result.gateway = '--';
          appendLimitationMessage(result, '系统未返回默认网关，已显示 --');
        }
        appendAddressFamilyLimitations(result);
        return result;
      }

      const netHandle = await connection.getDefaultNet();
      const capabilities = await connection.getNetCapabilities(netHandle);
      const properties = await connection.getConnectionProperties(netHandle);
      const bearerDescription = describeBearerTypes(capabilities.bearerTypes);
      const defaultIp = firstIPv4FromLinkAddresses(properties.linkAddresses);
      const defaultIpv6 = firstIPv6FromLinkAddresses(properties.linkAddresses);
      const defaultDns = firstDnsFromNetAddresses(properties.dnses);
      const defaultDnsGroups = collectDnsGroupsFromNetAddresses(properties.dnses);
      const defaultGateway = defaultGatewayFromRoutes(properties.routes);
      result.interfaceName = properties.interfaceName.length > 0 ? properties.interfaceName : '--';

      if (defaultIp !== '--') {
        result.ip = defaultIp;
      }
      if (defaultIpv6 !== '--') {
        result.ipv6 = defaultIpv6;
      }
      if (defaultDns !== '--') {
        result.dns = defaultDns;
      }
      applyDnsGroups(result, defaultDnsGroups);
      if (defaultGateway !== '--') {
        result.gateway = defaultGateway;
      } else if (wifiGatewayFallback !== '--') {
        result.gateway = wifiGatewayFallback;
        appendLimitationMessage(result, '系统路由表未返回默认网关，已使用 WiFi IP 信息回退值');
      } else {
        result.gateway = '--';
        appendLimitationMessage(result, '系统未返回默认网关，已显示 --');
      }
      if (defaultIp.startsWith('10.0.2.')) {
        result.isEmulatorNetwork = true;
        result.networkSource = '疑似模拟器 NAT/宿主机网络';
      }
      applyNetworkTypeDescription(result, bearerDescription.hasSystemType ? bearerDescription : describeFallbackNetworkType(result));
      if (result.isEmulatorNetwork) {
        result.networkTypeSource = `${result.networkTypeSource}；IPv4 ${defaultIp} 命中 10.0.2.x 模拟器 NAT 常见网段，仅作模拟器提示`;
      }
      if (result.limitationMessage.length === 0 &&
        (defaultIp === '--' || defaultDnsGroups.all.length === 0 || defaultGateway === '--' || result.interfaceName === '--')) {
        appendLimitationMessage(result, '默认网络部分字段系统未返回/权限受限');
      }
      if (result.dnsList.length === 0) {
        appendLimitationMessage(result, '系统未返回 DNS 服务器列表/权限受限，已显示系统未返回');
      }
      appendAddressFamilyLimitations(result);
    } catch (error) {
      if (wifiGatewayFallback !== '--') {
        result.gateway = wifiGatewayFallback;
        appendLimitationMessage(result, '默认网络路由表读取失败，网关使用 WiFi IP 信息回退值');
      } else {
        result.gateway = '--';
        appendLimitationMessage(result, '系统未返回默认网关，已显示 --');
      }
      if (result.hasDefaultNet) {
        result.networkSource = '默认网络';
        applyNetworkTypeDescription(result, describeFallbackNetworkType(result));
        appendLimitationMessage(result, '默认网络可用，但 IP/DNS/网卡等字段系统未返回/权限受限');
      } else {
        applyNetworkTypeDescription(result, describeFallbackNetworkType(result));
        result.networkSource = result.ip !== '--' ? 'WiFi 信息/默认网络未确认' : '默认网络状态未返回';
        appendLimitationMessage(result, '默认网络状态系统未返回/权限受限');
      }
      appendAddressFamilyLimitations(result);
    }

    return result;
  }
}
