import { describe, beforeAll, beforeEach, afterEach, afterAll, it, expect } from '@ohos/hypium';
import {
  collectSystemDnsGroups,
  collectSystemDnsValues,
  describeBearerTypes,
  describeWifiSignalStrength,
  WifiSignalDescription
} from '../main/ets/services/NetworkInfoService';
import { LanCandidateResult, LanScanService } from '../main/ets/services/LanScanService';
import { formatSnapshotUpdatedAt } from '../main/ets/utils/TimeFormat';

export default function localUnitTest() {
  describe('localUnitTest', () => {
    // Defines a test suite. Two parameters are supported: test suite name and test suite function.
    beforeAll(() => {
      // Presets an action, which is performed only once before all test cases of the test suite start.
      // This API supports only one parameter: preset action function.
    });
    beforeEach(() => {
      // Presets an action, which is performed before each unit test case starts.
      // The number of execution times is the same as the number of test cases defined by **it**.
      // This API supports only one parameter: preset action function.
    });
    afterEach(() => {
      // Presets a clear action, which is performed after each unit test case ends.
      // The number of execution times is the same as the number of test cases defined by **it**.
      // This API supports only one parameter: clear action function.
    });
    afterAll(() => {
      // Presets a clear action, which is performed after all test cases of the test suite end.
      // This API supports only one parameter: clear action function.
    });
    it('assertContain', 0, () => {
      // Defines a test case. This API supports three parameters: test case name, filter parameter, and test case function.
      let a = 'abc';
      let b = 'b';
      // Defines a variety of assertion methods, which are used to declare expected boolean conditions.
      expect(a).assertContain(b);
      expect(a).assertEqual(a);
    });

    it('collectSystemDnsValues keeps returned dns list without public fallback', 0, () => {
      const dnsList = collectSystemDnsValues([
        '192.168.1.1',
        '2408:8888::8',
        '192.168.1.1',
        '0.0.0.0',
        '127.0.0.1',
        'fe80::1',
        '--',
        ''
      ]);

      expect(dnsList.length).assertEqual(2);
      expect(dnsList[0]).assertEqual('192.168.1.1');
      expect(dnsList[1]).assertEqual('2408:8888::8');
    });

    it('collectSystemDnsValues returns empty when system gives no usable dns', 0, () => {
      const dnsList = collectSystemDnsValues(['', '--', '0.0.0.0', '::1']);

      expect(dnsList.length).assertEqual(0);
    });

    it('collectSystemDnsGroups separates IPv4 and IPv6 DNS from system list', 0, () => {
      const dnsGroups = collectSystemDnsGroups([
        '192.168.1.1',
        '2408:8888::8',
        '192.168.1.1',
        '2001:4860:4860::8844',
        '0.0.0.0',
        '::1',
        '',
        '--'
      ]);

      expect(dnsGroups.all.length).assertEqual(3);
      expect(dnsGroups.ipv4.length).assertEqual(1);
      expect(dnsGroups.ipv6.length).assertEqual(2);
      expect(dnsGroups.ipv4[0]).assertEqual('192.168.1.1');
      expect(dnsGroups.ipv6[0]).assertEqual('2408:8888::8');
      expect(dnsGroups.ipv6[1]).assertEqual('2001:4860:4860::8844');
    });

    it('describeBearerTypes maps Harmony bearer types to readable network labels', 0, () => {
      const wifi = describeBearerTypes([1]);
      expect(wifi.label).assertEqual('WiFi');
      expect(wifi.source).assertEqual('NetCapabilities.bearerTypes: BEARER_WIFI');
      expect(wifi.hasSystemType).assertEqual(true);

      const mixed = describeBearerTypes([0, 3, 4]);
      expect(mixed.label).assertEqual('蜂窝 + 以太网 + VPN');
      expect(mixed.source).assertEqual('NetCapabilities.bearerTypes: BEARER_CELLULAR, BEARER_ETHERNET, BEARER_VPN');
      expect(mixed.hasSystemType).assertEqual(true);
    });

    it('describeBearerTypes keeps boundary when Harmony returns no bearer type', 0, () => {
      const empty = describeBearerTypes([]);
      expect(empty.label).assertEqual('系统未返回/受限');
      expect(empty.source).assertEqual('NetCapabilities.bearerTypes 未返回/受限');
      expect(empty.hasSystemType).assertEqual(false);

      const unknown = describeBearerTypes([99]);
      expect(unknown.label).assertEqual('未知网络');
      expect(unknown.source).assertEqual('NetCapabilities.bearerTypes: UNKNOWN_99');
      expect(unknown.hasSystemType).assertEqual(true);
    });

    it('describeWifiSignalStrength does not guess when RSSI is missing', 0, () => {
      const missing: WifiSignalDescription = describeWifiSignalStrength(0);

      expect(missing.label).assertEqual('系统未返回/受限');
      expect(missing.detail).assertEqual('系统未返回 RSSI/权限受限，未猜测信号强度');
      expect(missing.hasRssi).assertEqual(false);
      expect(missing.rssiText).assertEqual('');
    });

    it('describeWifiSignalStrength maps RSSI thresholds to readable labels', 0, () => {
      const veryStrong: WifiSignalDescription = describeWifiSignalStrength(-50);
      expect(veryStrong.label).assertEqual('很强');
      expect(veryStrong.detail).assertEqual('RSSI ≥ -50 dBm');
      expect(veryStrong.rssiText).assertEqual('-50 dBm');
      expect(veryStrong.hasRssi).assertEqual(true);

      const good: WifiSignalDescription = describeWifiSignalStrength(-60);
      expect(good.label).assertEqual('良好');
      expect(good.detail).assertEqual('-60 dBm ≤ RSSI < -50 dBm');

      const fair: WifiSignalDescription = describeWifiSignalStrength(-70);
      expect(fair.label).assertEqual('一般');
      expect(fair.detail).assertEqual('-70 dBm ≤ RSSI < -60 dBm');

      const weak: WifiSignalDescription = describeWifiSignalStrength(-80);
      expect(weak.label).assertEqual('较弱');
      expect(weak.detail).assertEqual('RSSI < -70 dBm');
    });

    it('describeWifiSignalStrength marks positive RSSI as unknown but keeps system returned dBm', 0, () => {
      const unknownSignal: WifiSignalDescription = describeWifiSignalStrength(5);

      expect(unknownSignal.label).assertEqual('未知');
      expect(unknownSignal.detail).assertEqual('系统返回 5 dBm，超出常见 Wi-Fi RSSI 范围');
      expect(unknownSignal.hasRssi).assertEqual(true);
      expect(unknownSignal.rssiText).assertEqual('5 dBm');
    });

    it('formatSnapshotUpdatedAt keeps missing snapshot time as not updated', 0, () => {
      const now: number = new Date(2024, 3, 28, 10, 40, 0).getTime();

      expect(formatSnapshotUpdatedAt(0, now)).assertEqual('未更新');
      expect(formatSnapshotUpdatedAt(-1, now)).assertEqual('未更新');
    });

    it('formatSnapshotUpdatedAt describes recent snapshot time without raw milliseconds', 0, () => {
      const now: number = new Date(2024, 3, 28, 10, 40, 0).getTime();

      expect(formatSnapshotUpdatedAt(now, now)).assertEqual('刚刚');
      expect(formatSnapshotUpdatedAt(now - 30 * 1000, now)).assertEqual('30 秒前');
      expect(formatSnapshotUpdatedAt(now - 5 * 60 * 1000, now)).assertEqual('5 分钟前');
    });

    it('formatSnapshotUpdatedAt falls back to clock time for older snapshot time', 0, () => {
      const snapshotTime: number = new Date(2024, 3, 28, 8, 0, 5).getTime();
      const now: number = new Date(2024, 3, 28, 10, 40, 0).getTime();

      expect(formatSnapshotUpdatedAt(snapshotTime, now)).assertEqual('08:00:05');
    });

    it('buildLanCandidateResult derives candidates from private local IPv4 and prioritizes gateway', 0, () => {
      const result: LanCandidateResult = LanScanService.buildLanCandidateResult('192.168.31.25', '192.168.31.1', false, false);

      expect(result.candidates.length).assertEqual(11);
      expect(result.candidates[0]).assertEqual('192.168.31.1');
      expect(result.candidates.indexOf('192.168.31.25')).assertEqual(-1);
      expect(result.candidates.indexOf('192.168.31.10')).assertLarger(-1);
      expect(result.prefix).assertEqual('192.168.31');
      expect(result.limited).assertEqual(false);
    });

    it('buildLanCandidateResult uses private gateway when local IPv4 is unavailable', 0, () => {
      const result: LanCandidateResult = LanScanService.buildLanCandidateResult('--', '172.20.4.1', false, false);

      expect(result.candidates[0]).assertEqual('172.20.4.1');
      expect(result.candidates.indexOf('172.20.4.2')).assertLarger(-1);
      expect(result.candidates.indexOf('172.20.4.254')).assertLarger(-1);
      expect(result.prefix).assertEqual('172.20.4');
      expect(result.source).assertEqual('gateway');
      expect(result.limited).assertEqual(false);
    });

    it('buildLanCandidateResult returns empty candidates with limitation reason when system address is missing', 0, () => {
      const result: LanCandidateResult = LanScanService.buildLanCandidateResult('--', '--', false, false);

      expect(result.candidates.length).assertEqual(0);
      expect(result.limited).assertEqual(true);
      expect(result.reason).assertEqual('系统未返回/受限：未获取到可用于局域网候选生成的私有 IPv4 地址或默认网关，未生成候选地址。');
    });

    it('buildLanCandidateResult refuses public IPv4 prefixes', 0, () => {
      const result: LanCandidateResult = LanScanService.buildLanCandidateResult('8.8.8.8', '1.1.1.1', false, false);

      expect(result.candidates.length).assertEqual(0);
      expect(result.limited).assertEqual(true);
      expect(result.reason).assertEqual('系统返回的地址不属于私有 IPv4，未生成候选地址，避免公网或非本机局域网探测。');
    });

    it('getSubnetCandidates keeps full subnet private and excludes local address', 0, () => {
      const candidates = LanScanService.getSubnetCandidates('10.1.2.5', true);

      expect(candidates.length).assertEqual(253);
      expect(candidates[0]).assertEqual('10.1.2.1');
      expect(candidates.indexOf('10.1.2.5')).assertEqual(-1);
      expect(candidates.indexOf('10.1.2.254')).assertLarger(-1);
    });

    it('buildLanCandidateResult marks emulator NAT as not real-device LAN evidence', 0, () => {
      const result: LanCandidateResult = LanScanService.buildLanCandidateResult('10.0.2.15', '10.0.2.2', false, true);

      expect(result.candidates[0]).assertEqual('10.0.2.2');
      expect(result.notice).assertEqual('疑似模拟器 NAT/宿主机网络，候选地址不能代表真机局域网。');
      expect(result.limited).assertEqual(false);
    });
  });
}
