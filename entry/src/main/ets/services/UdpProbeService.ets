import socket from '@ohos.net.socket';
import { UdpProbeResult, getPortName } from '../models/NetworkToolModels';

export function makeDnsQuery(host: string): ArrayBuffer {
  const labels = host.split('.');
  const size = 12 + host.length + 2 + 4;
  const buffer = new ArrayBuffer(size);
  const view = new Uint8Array(buffer);
  view[0] = 0x12;
  view[1] = 0x34;
  view[2] = 0x01;
  view[5] = 0x01;
  let offset = 12;
  labels.forEach((label: string) => {
    view[offset] = label.length;
    offset++;
    for (let index = 0; index < label.length; index++) {
      view[offset] = label.charCodeAt(index);
      offset++;
    }
  });
  view[offset] = 0x00;
  offset++;
  view[offset + 1] = 0x01;
  view[offset + 3] = 0x01;
  return buffer;
}

function makeTextPayload(text: string): ArrayBuffer {
  const buffer = new ArrayBuffer(text.length);
  const view = new Uint8Array(buffer);
  for (let index = 0; index < text.length; index++) {
    view[index] = text.charCodeAt(index);
  }
  return buffer;
}

export class UdpProbeService {
  static async send(host: string, port: number, payload: ArrayBuffer, payloadLabel: string = '自定义数据'): Promise<UdpProbeResult> {
    const result = new UdpProbeResult();
    result.host = host;
    result.port = port;
    result.payloadLabel = payloadLabel;
    const udp = socket.constructUDPSocketInstance();
    const startedAt = Date.now();

    try {
      await udp.bind({ address: '0.0.0.0', port: 0 });
      await udp.send({ data: payload, address: { address: host, port: port } });
      result.sent = true;
      result.status = 'sent';
      result.message = `UDP 数据已发送到 ${host}:${port}，无连接协议无法仅凭发送判断端口开放`;
      result.durationMs = Date.now() - startedAt;
      try {
        await udp.close();
      } catch (closeError) {
      }
    } catch (error) {
      result.sent = false;
      result.status = 'failed';
      result.message = 'UDP 发送失败，请检查地址、端口和系统网络权限';
      result.durationMs = Date.now() - startedAt;
      try {
        await udp.close();
      } catch (closeError) {
      }
    }

    return result;
  }

  static async sendText(host: string, port: number, text: string = 'HarmonyOS network probe'): Promise<UdpProbeResult> {
    return UdpProbeService.send(host, port, makeTextPayload(text), getPortName(port, 'UDP'));
  }

  static async sendDnsProbe(dnsServer: string, host: string): Promise<UdpProbeResult> {
    return UdpProbeService.send(dnsServer, 53, makeDnsQuery(host), 'DNS Query');
  }
}
