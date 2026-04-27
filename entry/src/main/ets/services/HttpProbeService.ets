import http from '@ohos.net.http';
import { HttpHeaderItem, HttpProbeResult } from '../models/NetworkToolModels';

function normalizeUrl(value: string): string {
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return value;
  }
  return `https://${value}`;
}

export class HttpProbeService {
  static async request(url: string, timeout: number = 10000): Promise<HttpProbeResult> {
    const result = new HttpProbeResult();
    result.url = normalizeUrl(url);
    result.method = 'GET';
    const request = http.createHttp();
    const startedAt = Date.now();

    try {
      const response = await request.request(result.url, {
        method: http.RequestMethod.GET,
        connectTimeout: timeout,
        readTimeout: timeout
      });
      result.durationMs = Date.now() - startedAt;
      result.statusCode = response.responseCode;
      result.success = response.responseCode >= 200 && response.responseCode < 400;

      if (response.header) {
        Object.keys(response.header).forEach((key: string) => {
          result.headers.push(new HttpHeaderItem(key, `${response.header[key]}`));
        });
      }

      if (response.result) {
        const bodyText = `${response.result}`;
        result.bodySize = bodyText.length;
        result.bodyPreview = bodyText.length > 800 ? `${bodyText.substring(0, 800)}...` : bodyText;
      }
      request.destroy();
    } catch (error) {
      result.durationMs = Date.now() - startedAt;
      result.success = false;
      result.errorMessage = 'HTTP 请求失败，请检查 URL、DNS、TCP 或证书状态';
      try {
        request.destroy();
      } catch (destroyError) {
      }
    }

    return result;
  }

  static async measureLatency(url: string, timeout: number = 3000): Promise<number> {
    const request = http.createHttp();
    const target = normalizeUrl(url);
    const startedAt = Date.now();
    try {
      await request.request(target, {
        method: http.RequestMethod.HEAD,
        connectTimeout: timeout,
        readTimeout: timeout
      });
      request.destroy();
      return Date.now() - startedAt;
    } catch (error) {
      try {
        request.destroy();
      } catch (destroyError) {
      }
      return 0;
    }
  }

  static async measureSamples(url: string, count: number, timeout: number = 3000): Promise<Array<number>> {
    const samples: Array<number> = [];
    for (let index = 0; index < count; index++) {
      const latency = await HttpProbeService.measureLatency(url, timeout);
      if (latency > 0) {
        samples.push(latency);
      }
    }
    return samples;
  }

  static formatLatencyStats(samples: Array<number>): string {
    if (samples.length === 0) {
      return '无有效样本';
    }
    let min = samples[0];
    let max = samples[0];
    let total = 0;
    samples.forEach((value: number) => {
      min = value < min ? value : min;
      max = value > max ? value : max;
      total += value;
    });
    return `最小 ${min}ms，平均 ${Math.round(total / samples.length)}ms，最大 ${max}ms`;
  }
}
