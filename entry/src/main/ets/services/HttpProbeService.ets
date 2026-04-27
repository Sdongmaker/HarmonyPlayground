import http from '@ohos.net.http';
import { BandwidthProbeProgress, BandwidthProbeResult, HttpHeaderItem, HttpProbeResult } from '../models/NetworkToolModels';
import { getHttpUrlCandidates } from './NetworkTargetUtils';

export class HttpProbeService {
  private static buildUploadPayload(size: number): string {
    const chunk = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
    let payload = '';
    while (payload.length < size) {
      payload += chunk;
    }
    if (payload.length > size) {
      return payload.substring(0, size);
    }
    return payload;
  }

  private static appendCacheBust(url: string): string {
    const separator = url.indexOf('?') >= 0 ? '&' : '?';
    return `${url}${separator}t=${Date.now()}`;
  }

  private static getResultByteLength(result: string | Object | ArrayBuffer): number {
    if (typeof result === 'string') {
      return result.length;
    }
    const binary = result as ArrayBuffer;
    if (binary.byteLength !== undefined) {
      return binary.byteLength;
    }
    try {
      return JSON.stringify(result).length;
    } catch (error) {
      return 0;
    }
  }

  private static calculateMbps(bytes: number, durationMs: number): number {
    if (bytes <= 0 || durationMs <= 0) {
      return 0;
    }
    const mbps = bytes * 8 * 1000 / durationMs / 1000 / 1000;
    return Math.round(mbps * 100) / 100;
  }

  private static calculateAverage(values: Array<number>): number {
    if (values.length === 0) {
      return 0;
    }
    let total = 0;
    values.forEach((value: number) => {
      total += value;
    });
    return Math.round(total / values.length);
  }

  private static calculateJitter(samples: Array<number>): number {
    if (samples.length < 2) {
      return 0;
    }
    let totalDelta = 0;
    for (let index = 1; index < samples.length; index++) {
      totalDelta += Math.abs(samples[index] - samples[index - 1]);
    }
    return Math.round(totalDelta / (samples.length - 1));
  }

  private static calculatePhaseProgress(startedAt: number, phaseDurationMs: number, startPercent: number, endPercent: number): number {
    const elapsedMs = Date.now() - startedAt;
    const ratio = Math.min(1, Math.max(0, elapsedMs / Math.max(phaseDurationMs, 1)));
    return Math.round(startPercent + (endPercent - startPercent) * ratio);
  }

  private static notifyBandwidthProgress(
    onProgress: ((progress: BandwidthProbeProgress) => void) | undefined,
    phase: string,
    downloadBytes: number,
    downloadDurationMs: number,
    uploadBytes: number,
    uploadDurationMs: number,
    progressPercent: number = 0,
    elapsedMs: number = 0
  ): void {
    if (!onProgress) {
      return;
    }
    const progress = new BandwidthProbeProgress();
    progress.phase = phase;
    progress.progress = Math.min(100, Math.max(0, Math.round(progressPercent)));
    progress.elapsedMs = elapsedMs;
    progress.downloadBytes = downloadBytes;
    progress.downloadDurationMs = downloadDurationMs;
    progress.downloadMbps = HttpProbeService.calculateMbps(downloadBytes, downloadDurationMs);
    progress.uploadBytes = uploadBytes;
    progress.uploadDurationMs = uploadDurationMs;
    progress.uploadMbps = HttpProbeService.calculateMbps(uploadBytes, uploadDurationMs);
    onProgress(progress);
  }

  static async request(url: string, timeout: number = 10000): Promise<HttpProbeResult> {
    const result = new HttpProbeResult();
    const candidates = getHttpUrlCandidates(url);
    result.url = candidates[0];
    result.method = 'GET';
    const request = http.createHttp();
    const startedAt = Date.now();

    try {
      let response = await request.request(result.url, {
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
      if (candidates.length > 1) {
        try {
          result.url = candidates[1];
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
          return result;
        } catch (fallbackError) {
        }
      }

      result.durationMs = Date.now() - startedAt;
      result.success = false;
      result.errorMessage = 'HTTP 请求失败，请检查 URL、DNS、TCP、证书或模拟器代理状态';
      try {
        request.destroy();
      } catch (destroyError) {
      }
    }

    return result;
  }

  static async measureBandwidth(
    nodeName: string,
    downloadUrl: string,
    uploadUrl: string,
    downloadBytes: number = 4 * 1024 * 1024,
    uploadBytes: number = 1024 * 1024,
    timeout: number = 20000,
    onProgress?: (progress: BandwidthProbeProgress) => void,
    testDurationMs: number = 10000
  ): Promise<BandwidthProbeResult> {
    const result = new BandwidthProbeResult();
    const startedAt = Date.now();
    result.nodeName = nodeName;
    result.downloadUrl = downloadUrl;
    result.uploadUrl = uploadUrl;
    result.testedAt = startedAt;
    result.testDurationMs = testDurationMs;
    HttpProbeService.notifyBandwidthProgress(onProgress, 'latency', 0, 0, 0, 0, 4, 0);

    result.latencySamples = await HttpProbeService.measureSamples(downloadUrl, 3, Math.min(1800, timeout));
    result.latencyMs = HttpProbeService.calculateAverage(result.latencySamples);
    result.jitterMs = HttpProbeService.calculateJitter(result.latencySamples);
    HttpProbeService.notifyBandwidthProgress(onProgress, 'download', 0, 0, 0, 0, 12, Date.now() - startedAt);

    const transferDurationMs = Math.max(4000, testDurationMs - (Date.now() - startedAt));
    const phaseDurationMs = Math.max(2000, Math.round(transferDurationMs / 2));
    const measuredDownload = await HttpProbeService.measureDownload(downloadUrl, downloadBytes, timeout, phaseDurationMs, onProgress, 12, 56);
    result.downloadBytes = measuredDownload.bytes;
    result.downloadDurationMs = measuredDownload.durationMs;
    result.downloadMbps = measuredDownload.mbps;
    result.downloadSuccess = measuredDownload.bytes > 0 && measuredDownload.durationMs > 0;
    HttpProbeService.notifyBandwidthProgress(onProgress, 'upload', result.downloadBytes, result.downloadDurationMs, 0, 0, 58, Date.now() - startedAt);

    const measuredUpload = await HttpProbeService.measureUpload(uploadUrl, uploadBytes, timeout, phaseDurationMs, onProgress, result.downloadBytes, result.downloadDurationMs, 58, 100);
    result.uploadBytes = measuredUpload.bytes;
    result.uploadDurationMs = measuredUpload.durationMs;
    result.uploadMbps = measuredUpload.mbps;
    result.uploadSuccess = measuredUpload.bytes > 0 && measuredUpload.durationMs > 0;
    result.testDurationMs = Date.now() - startedAt;
    HttpProbeService.notifyBandwidthProgress(onProgress, 'done', result.downloadBytes, result.downloadDurationMs, result.uploadBytes, result.uploadDurationMs, 100, result.testDurationMs);

    if (!result.downloadSuccess && !result.uploadSuccess) {
      result.errorMessage = '下载和上传测速均失败，请检查默认网络、证书、代理或测速节点可达性';
    } else if (!result.downloadSuccess) {
      result.errorMessage = '下载测速失败，上传结果可作为参考';
    } else if (!result.uploadSuccess) {
      result.errorMessage = '上传测速失败，测速节点可能拒绝 POST 或网络出口受限';
    }
    return result;
  }

  private static async measureDownload(
    url: string,
    expectedBytes: number,
    timeout: number,
    phaseDurationMs: number,
    onProgress?: (progress: BandwidthProbeProgress) => void,
    startProgress: number = 0,
    endProgress: number = 50
  ): Promise<BandwidthMeasurement> {
    const startedAt = Date.now();
    let totalBytes = 0;

    while (Date.now() - startedAt < phaseDurationMs || totalBytes <= 0) {
      const request = http.createHttp();
      let chunkBytes = 0;
      const progress = (info: http.DataReceiveProgressInfo): void => {
        const durationMs = Date.now() - startedAt;
        if (info.receiveSize > 0) {
          chunkBytes = info.receiveSize;
          HttpProbeService.notifyBandwidthProgress(
            onProgress,
            'download',
            totalBytes + chunkBytes,
            durationMs,
            0,
            0,
            HttpProbeService.calculatePhaseProgress(startedAt, phaseDurationMs, startProgress, endProgress),
            durationMs
          );
        }
      };

      try {
        request.on('dataReceiveProgress', progress);
      } catch (progressError) {
      }

      try {
        const response = await request.request(HttpProbeService.appendCacheBust(url), {
          method: http.RequestMethod.GET,
          connectTimeout: timeout,
          readTimeout: timeout,
          expectDataType: http.HttpDataType.ARRAY_BUFFER,
          usingCache: false,
          maxLimit: expectedBytes + 1024 * 1024,
          header: {
            'cache-control': 'no-store'
          }
        });
        const durationMs = Date.now() - startedAt;
        if (response.responseCode >= 200 && response.responseCode < 400) {
          chunkBytes = HttpProbeService.getResultByteLength(response.result);
          totalBytes += chunkBytes;
          HttpProbeService.notifyBandwidthProgress(
            onProgress,
            'download',
            totalBytes,
            durationMs,
            0,
            0,
            HttpProbeService.calculatePhaseProgress(startedAt, phaseDurationMs, startProgress, endProgress),
            durationMs
          );
        } else {
          break;
        }
      } catch (error) {
        if (totalBytes <= 0) {
          totalBytes = 0;
        }
        break;
      } finally {
        try {
          request.off('dataReceiveProgress', progress);
        } catch (offError) {
        }
        try {
          request.destroy();
        } catch (destroyError) {
        }
      }
    }

    const durationMs = Date.now() - startedAt;
    return {
      bytes: totalBytes,
      durationMs: durationMs,
      mbps: HttpProbeService.calculateMbps(totalBytes, durationMs)
    };
  }

  private static async measureUpload(
    url: string,
    payloadBytes: number,
    timeout: number,
    phaseDurationMs: number,
    onProgress?: (progress: BandwidthProbeProgress) => void,
    downloadBytes: number = 0,
    downloadDurationMs: number = 0,
    startProgress: number = 50,
    endProgress: number = 100
  ): Promise<BandwidthMeasurement> {
    const payload = HttpProbeService.buildUploadPayload(payloadBytes);
    const startedAt = Date.now();
    let totalBytes = 0;

    while (Date.now() - startedAt < phaseDurationMs || totalBytes <= 0) {
      const request = http.createHttp();
      let chunkBytes = 0;
      const progress = (info: http.DataSendProgressInfo): void => {
        const durationMs = Date.now() - startedAt;
        if (info.sendSize > 0) {
          chunkBytes = info.sendSize;
          HttpProbeService.notifyBandwidthProgress(
            onProgress,
            'upload',
            downloadBytes,
            downloadDurationMs,
            totalBytes + chunkBytes,
            durationMs,
            HttpProbeService.calculatePhaseProgress(startedAt, phaseDurationMs, startProgress, endProgress),
            durationMs
          );
        }
      };

      try {
        request.on('dataSendProgress', progress);
      } catch (progressError) {
      }

      try {
        const response = await request.request(url, {
          method: http.RequestMethod.POST,
          extraData: payload,
          connectTimeout: timeout,
          readTimeout: timeout,
          expectDataType: http.HttpDataType.ARRAY_BUFFER,
          usingCache: false,
          maxLimit: 1024 * 1024,
          header: {
            'content-type': 'application/octet-stream',
            'cache-control': 'no-store'
          }
        });
        const durationMs = Date.now() - startedAt;
        if (response.responseCode >= 200 && response.responseCode < 400) {
          chunkBytes = chunkBytes > 0 ? chunkBytes : payloadBytes;
          totalBytes += chunkBytes;
          HttpProbeService.notifyBandwidthProgress(
            onProgress,
            'upload',
            downloadBytes,
            downloadDurationMs,
            totalBytes,
            durationMs,
            HttpProbeService.calculatePhaseProgress(startedAt, phaseDurationMs, startProgress, endProgress),
            durationMs
          );
        } else {
          break;
        }
      } catch (error) {
        if (totalBytes <= 0) {
          totalBytes = 0;
        }
        break;
      } finally {
        try {
          request.off('dataSendProgress', progress);
        } catch (offError) {
        }
        try {
          request.destroy();
        } catch (destroyError) {
        }
      }
    }

    const durationMs = Date.now() - startedAt;
    return {
      bytes: totalBytes,
      durationMs: durationMs,
      mbps: HttpProbeService.calculateMbps(totalBytes, durationMs)
    };
  }

  static async measureLatency(url: string, timeout: number = 3000): Promise<number> {
    const startedAt = Date.now();
    const candidates = getHttpUrlCandidates(url);
    for (let index = 0; index < candidates.length; index++) {
      const request = http.createHttp();
      try {
        await request.request(candidates[index], {
          method: http.RequestMethod.HEAD,
          connectTimeout: timeout,
          readTimeout: timeout
        });
        request.destroy();
        return Date.now() - startedAt;
      } catch (headError) {
        try {
          await request.request(candidates[index], {
            method: http.RequestMethod.GET,
            connectTimeout: timeout,
            readTimeout: timeout
          });
          request.destroy();
          return Date.now() - startedAt;
        } catch (getError) {
          try {
            request.destroy();
          } catch (destroyError) {
          }
        }
      }
    }
    return 0;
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

interface BandwidthMeasurement {
  bytes: number;
  durationMs: number;
  mbps: number;
}
