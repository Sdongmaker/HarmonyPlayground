import { BusinessError } from '@ohos.base';
import http from '@ohos.net.http';
import { BandwidthProbeProgress, BandwidthProbeResult, HttpHeaderItem, HttpProbeResult } from '../models/NetworkToolModels';
import { getHttpUrlCandidates } from './NetworkTargetUtils';
import { ToolLimitMessages } from '../utils/ToolLimitMessages';

const DEFAULT_BANDWIDTH_DOWNLOAD_BYTES = 4 * 1024 * 1024;
const DEFAULT_BANDWIDTH_UPLOAD_BYTES = 1024 * 1024;
const DEFAULT_BANDWIDTH_TIMEOUT_MS = 20000;
const DEFAULT_BANDWIDTH_DURATION_MS = 10000;
const DEFAULT_LATENCY_SAMPLE_COUNT = 3;
const LATENCY_SAMPLE_TIMEOUT_CAP_MS = 1800;
const MIN_PHASE_DURATION_MS = 2000;
const MIN_STAGE_ATTEMPT_TIMEOUT_MS = 800;
const LATENCY_PHASE_RATIO = 0.3;
const MIN_LATENCY_PHASE_BUDGET_MS = 1200;
const LATENCY_PROGRESS_PERCENT = 4;
const DOWNLOAD_START_PROGRESS_PERCENT = 12;
const DOWNLOAD_END_PROGRESS_PERCENT = 56;
const UPLOAD_START_PROGRESS_PERCENT = 58;
const UPLOAD_END_PROGRESS_PERCENT = 100;
const BANDWIDTH_PHASE_LATENCY = 'latency';
const BANDWIDTH_PHASE_DOWNLOAD = 'download';
const BANDWIDTH_PHASE_UPLOAD = 'upload';
const BANDWIDTH_PHASE_DONE = 'done';
const WEAK_NETWORK_TIMEOUT_ERROR_NAME = 'HarmonyPlaygroundWeakNetworkTimeout';
const BANDWIDTH_CANCELLED_ERROR_NAME = 'HarmonyPlaygroundBandwidthCancelled';
const REQUEST_CANCEL_POLL_INTERVAL_MS = 120;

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

  private static getPositiveByteCount(value: number): number {
    if (value <= 0) {
      return 0;
    }
    return Math.floor(value);
  }

  private static getStringByteLength(value: string): number {
    let bytes = 0;
    for (let index = 0; index < value.length; index++) {
      const code = value.charCodeAt(index);
      if (code <= 0x7F) {
        bytes += 1;
      } else if (code <= 0x7FF) {
        bytes += 2;
      } else if (code >= 0xD800 && code <= 0xDBFF && index + 1 < value.length) {
        const nextCode = value.charCodeAt(index + 1);
        if (nextCode >= 0xDC00 && nextCode <= 0xDFFF) {
          bytes += 4;
          index += 1;
        } else {
          bytes += 3;
        }
      } else {
        bytes += 3;
      }
    }
    return bytes;
  }

  private static getResultByteLength(result: string | Object | ArrayBuffer | undefined): number {
    if (!result) {
      return 0;
    }
    if (typeof result === 'string') {
      return HttpProbeService.getStringByteLength(result);
    }
    const binary = result as ArrayBuffer;
    if (binary.byteLength !== undefined) {
      return binary.byteLength;
    }
    try {
      const jsonText = JSON.stringify(result);
      return jsonText ? HttpProbeService.getStringByteLength(jsonText) : 0;
    } catch (error) {
      return 0;
    }
  }

  private static getResultPreview(result: string | Object | ArrayBuffer | undefined, maxLength: number = 800): string {
    if (!result) {
      return '';
    }
    if (typeof result === 'string') {
      return result.length > maxLength ? `${result.substring(0, maxLength)}...` : result;
    }
    const binary = result as ArrayBuffer;
    if (binary.byteLength !== undefined) {
      return binary.byteLength > 0 ? `[binary body omitted: ${binary.byteLength} bytes]` : '';
    }
    try {
      const jsonText = JSON.stringify(result);
      if (!jsonText) {
        return '';
      }
      return jsonText.length > maxLength ? `${jsonText.substring(0, maxLength)}...` : jsonText;
    } catch (error) {
      return '';
    }
  }

  private static getConfirmedResponseBytes(progressBytes: number, responseBytes: number): number {
    return Math.max(
      HttpProbeService.getPositiveByteCount(progressBytes),
      HttpProbeService.getPositiveByteCount(responseBytes)
    );
  }

  private static formatDurationMs(value: number): string {
    const durationMs = Math.max(0, Math.round(value));
    if (durationMs >= 1000) {
      const seconds = durationMs / 1000;
      return `${seconds >= 10 ? seconds.toFixed(0) : seconds.toFixed(1)}秒`;
    }
    return `${durationMs}ms`;
  }

  private static formatByteCount(bytes: number): string {
    const value = HttpProbeService.getPositiveByteCount(bytes);
    if (value >= 1024 * 1024) {
      const mb = value / 1024 / 1024;
      return `${mb >= 10 ? mb.toFixed(0) : mb.toFixed(1)} MB`;
    }
    if (value >= 1024) {
      const kb = value / 1024;
      return `${kb >= 10 ? kb.toFixed(0) : kb.toFixed(1)} KB`;
    }
    return `${value} B`;
  }

  private static createNamedError(name: string, message: string): Error {
    const error = new Error(message);
    error.name = name;
    return error;
  }

  private static createWeakNetworkTimeoutError(stageName: string, timeoutMs: number): Error {
    return HttpProbeService.createNamedError(
      WEAK_NETWORK_TIMEOUT_ERROR_NAME,
      `${stageName}请求超过${HttpProbeService.formatDurationMs(timeoutMs)}仍未完成`
    );
  }

  private static createCancelledError(stageName: string): Error {
    return HttpProbeService.createNamedError(BANDWIDTH_CANCELLED_ERROR_NAME, `${stageName}已取消`);
  }

  private static destroyHttpRequest(request: http.HttpRequest): void {
    try {
      request.destroy();
    } catch (destroyError) {
    }
  }

  private static isWeakNetworkTimeoutError(error: Object): boolean {
    if (error instanceof Error) {
      const message = error.message ? error.message : '';
      if (error.name === WEAK_NETWORK_TIMEOUT_ERROR_NAME ||
        message.indexOf('timeout') >= 0 ||
        message.indexOf('Timeout') >= 0 ||
        message.indexOf('Operation timeout') >= 0 ||
        message.indexOf('超时') >= 0) {
        return true;
      }
    }
    const businessError = error as BusinessError;
    return businessError !== undefined && businessError.code === 2300028;
  }

  private static getBusinessErrorMessage(error: Object): string {
    const businessError = error as BusinessError;
    if (businessError !== undefined && businessError.code) {
      const message = businessError.message && businessError.message.length > 0 ? businessError.message : '系统未返回错误信息';
      return `系统错误码 ${businessError.code}，${message}`;
    }
    if (error instanceof Error && error.message.length > 0) {
      return error.message;
    }
    return 'HTTP 请求未完成';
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

  private static getRemainingMs(deadlineAt: number): number {
    if (deadlineAt <= 0) {
      return 0;
    }
    return Math.max(0, deadlineAt - Date.now());
  }

  private static getLatencyBudgetMs(testDurationMs: number): number {
    if (testDurationMs <= 0) {
      return DEFAULT_LATENCY_SAMPLE_COUNT * LATENCY_SAMPLE_TIMEOUT_CAP_MS;
    }
    return Math.min(
      DEFAULT_LATENCY_SAMPLE_COUNT * LATENCY_SAMPLE_TIMEOUT_CAP_MS,
      Math.max(MIN_LATENCY_PHASE_BUDGET_MS, Math.round(testDurationMs * LATENCY_PHASE_RATIO))
    );
  }

  private static getTransferPhaseBudgetMs(remainingMs: number, remainingPhaseCount: number): number {
    if (remainingMs <= 0) {
      return MIN_STAGE_ATTEMPT_TIMEOUT_MS;
    }
    return Math.max(
      MIN_STAGE_ATTEMPT_TIMEOUT_MS,
      Math.round(remainingMs / Math.max(remainingPhaseCount, 1))
    );
  }

  private static getBoundedRequestTimeoutMs(timeout: number, remainingMs: number, allowFallbackAttempt: boolean): number {
    const normalizedTimeout = Math.max(1, Math.floor(timeout));
    if (remainingMs > 0) {
      return Math.max(1, Math.min(normalizedTimeout, remainingMs));
    }
    if (allowFallbackAttempt) {
      return Math.min(normalizedTimeout, MIN_STAGE_ATTEMPT_TIMEOUT_MS);
    }
    return 0;
  }

  private static getDeadlineAwareTimeoutMs(timeout: number, deadlineAt: number): number {
    if (deadlineAt <= 0) {
      return Math.max(1, Math.floor(timeout));
    }
    return HttpProbeService.getBoundedRequestTimeoutMs(timeout, HttpProbeService.getRemainingMs(deadlineAt), false);
  }

  private static createFailedBandwidthMeasurement(durationMs: number = 0): BandwidthMeasurement {
    return {
      bytes: 0,
      requestBodyBytes: 0,
      confirmedBytes: 0,
      durationMs: Math.max(0, durationMs),
      mbps: 0,
      success: false,
      partial: false,
      timedOut: false,
      errorMessage: ''
    };
  }

  private static getBandwidthPhaseOrder(phase: string): number {
    if (phase === BANDWIDTH_PHASE_LATENCY) {
      return 1;
    }
    if (phase === BANDWIDTH_PHASE_DOWNLOAD) {
      return 2;
    }
    if (phase === BANDWIDTH_PHASE_UPLOAD) {
      return 3;
    }
    if (phase === BANDWIDTH_PHASE_DONE) {
      return 4;
    }
    return 0;
  }

  private static createOrderedBandwidthProgressReporter(
    onProgress?: (progress: BandwidthProbeProgress) => void,
    isCancelled?: () => boolean
  ): ((progress: BandwidthProbeProgress) => void) | undefined {
    if (!onProgress) {
      return undefined;
    }
    let currentOrder = 0;
    return (progress: BandwidthProbeProgress): void => {
      if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
        return;
      }
      const nextOrder = HttpProbeService.getBandwidthPhaseOrder(progress.phase);
      if (nextOrder <= 0 || nextOrder < currentOrder || nextOrder > currentOrder + 1) {
        return;
      }
      currentOrder = nextOrder;
      onProgress(progress);
    };
  }

  private static isBandwidthProbeCancelled(isCancelled?: () => boolean): boolean {
    if (!isCancelled) {
      return false;
    }
    try {
      return isCancelled();
    } catch (error) {
      return true;
    }
  }

  private static markBandwidthProbeCancelled(result: BandwidthProbeResult, startedAt: number): BandwidthProbeResult {
    result.testedAt = 0;
    result.testDurationMs = Date.now() - startedAt;
    result.errorMessage = '测速已取消，未生成成功报告。';
    return result;
  }

  private static async requestWithWeakNetworkTimeout(
    request: http.HttpRequest,
    url: string,
    options: http.HttpRequestOptions,
    timeoutMs: number,
    stageName: string,
    isCancelled?: () => boolean
  ): Promise<http.HttpResponse> {
    const guardTimeoutMs = Math.max(1, Math.floor(timeoutMs));
    let timeoutTimerId = -1;
    let cancelTimerId = -1;
    let settled = false;
    const guardPromise = new Promise<http.HttpResponse>((_resolve, reject) => {
      timeoutTimerId = setTimeout(() => {
        if (settled) {
          return;
        }
        settled = true;
        HttpProbeService.destroyHttpRequest(request);
        reject(HttpProbeService.createWeakNetworkTimeoutError(stageName, guardTimeoutMs));
      }, guardTimeoutMs);

      if (isCancelled) {
        cancelTimerId = setInterval(() => {
          if (settled || !HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
            return;
          }
          settled = true;
          HttpProbeService.destroyHttpRequest(request);
          reject(HttpProbeService.createCancelledError(stageName));
        }, REQUEST_CANCEL_POLL_INTERVAL_MS);
      }
    });

    try {
      const requestPromise = request.request(url, options);
      const response = await Promise.race([requestPromise, guardPromise]);
      settled = true;
      return response;
    } catch (error) {
      if (error instanceof Error) {
        throw error;
      }
      throw new Error('HTTP 请求启动失败');
    } finally {
      settled = true;
      if (timeoutTimerId >= 0) {
        clearTimeout(timeoutTimerId);
      }
      if (cancelTimerId >= 0) {
        clearInterval(cancelTimerId);
      }
    }
  }

  private static notifyBandwidthProgress(
    onProgress: ((progress: BandwidthProbeProgress) => void) | undefined,
    phase: string,
    downloadBytes: number,
    downloadDurationMs: number,
    uploadBytes: number,
    uploadDurationMs: number,
    progressPercent: number = 0,
    elapsedMs: number = 0,
    uploadRequestBodyBytes: number = 0,
    uploadConfirmedBytes: number = 0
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
    progress.uploadRequestBodyBytes = uploadRequestBodyBytes;
    progress.uploadConfirmedBytes = uploadConfirmedBytes;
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

      if (response.result !== undefined) {
        result.bodySize = HttpProbeService.getResultByteLength(response.result);
        result.bodyPreview = HttpProbeService.getResultPreview(response.result);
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

          if (response.result !== undefined) {
            result.bodySize = HttpProbeService.getResultByteLength(response.result);
            result.bodyPreview = HttpProbeService.getResultPreview(response.result);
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
    downloadBytes: number = DEFAULT_BANDWIDTH_DOWNLOAD_BYTES,
    uploadBytes: number = DEFAULT_BANDWIDTH_UPLOAD_BYTES,
    timeout: number = DEFAULT_BANDWIDTH_TIMEOUT_MS,
    onProgress?: (progress: BandwidthProbeProgress) => void,
    testDurationMs: number = DEFAULT_BANDWIDTH_DURATION_MS,
    latencyUrl: string = '',
    isCancelled?: () => boolean
  ): Promise<BandwidthProbeResult> {
    const result = new BandwidthProbeResult();
    const startedAt = Date.now();
    const effectiveLatencyUrl = latencyUrl.length > 0 ? latencyUrl : downloadUrl;
    const targetDurationMs = Math.max(0, testDurationMs);
    const targetDeadlineAt = targetDurationMs > 0 ? startedAt + targetDurationMs : 0;
    result.nodeName = nodeName;
    result.downloadUrl = downloadUrl;
    result.uploadUrl = uploadUrl;
    result.latencyUrl = effectiveLatencyUrl;
    result.testedAt = startedAt;
    result.testDurationMs = 0;
    const progressReporter = HttpProbeService.createOrderedBandwidthProgressReporter(onProgress, isCancelled);
    if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
      return HttpProbeService.markBandwidthProbeCancelled(result, startedAt);
    }
    HttpProbeService.notifyBandwidthProgress(progressReporter, BANDWIDTH_PHASE_LATENCY, 0, 0, 0, 0, LATENCY_PROGRESS_PERCENT, 0);

    // 节点策略由调用方传入；当前默认策略见 docs/speed-test-node-strategy.md。
    // 本服务只统计实际 HTTP 请求产生的字节和耗时，不在主节点失败时自动拼接备用节点结果。
    const latencyDeadlineAt = targetDeadlineAt > 0 ?
      Math.min(targetDeadlineAt, startedAt + HttpProbeService.getLatencyBudgetMs(targetDurationMs)) : 0;
    const latencyStartedAt = Date.now();
    try {
      result.latencySamples = await HttpProbeService.measureSamples(
        effectiveLatencyUrl,
        DEFAULT_LATENCY_SAMPLE_COUNT,
        Math.min(LATENCY_SAMPLE_TIMEOUT_CAP_MS, timeout),
        latencyDeadlineAt,
        isCancelled
      );
    } catch (error) {
      result.latencySamples = [];
      result.latencyErrorMessage = `延迟阶段失败：${HttpProbeService.getBusinessErrorMessage(error)}，继续下载/上传阶段。`;
    }
    if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
      return HttpProbeService.markBandwidthProbeCancelled(result, startedAt);
    }
    result.latencySuccess = result.latencySamples.length > 0;
    result.latencyPartial = result.latencySamples.length > 0 && result.latencySamples.length < DEFAULT_LATENCY_SAMPLE_COUNT;
    if (result.latencyErrorMessage.length === 0 && result.latencySamples.length === 0) {
      result.latencyErrorMessage = `延迟阶段超时：${HttpProbeService.formatDurationMs(Date.now() - latencyStartedAt)}内未获得有效样本，继续下载/上传阶段。`;
    } else if (result.latencyErrorMessage.length === 0 && result.latencyPartial) {
      result.latencyErrorMessage = `延迟阶段部分完成：获得 ${result.latencySamples.length}/${DEFAULT_LATENCY_SAMPLE_COUNT} 个样本，剩余样本在预算内未返回。`;
    }
    result.latencyMs = HttpProbeService.calculateAverage(result.latencySamples);
    result.jitterMs = HttpProbeService.calculateJitter(result.latencySamples);
    HttpProbeService.notifyBandwidthProgress(progressReporter, BANDWIDTH_PHASE_DOWNLOAD, 0, 0, 0, 0, DOWNLOAD_START_PROGRESS_PERCENT, Date.now() - startedAt);

    const downloadPhaseDurationMs = HttpProbeService.getTransferPhaseBudgetMs(HttpProbeService.getRemainingMs(targetDeadlineAt), 2);
    const downloadStartedAt = Date.now();
    let measuredDownload = HttpProbeService.createFailedBandwidthMeasurement();
    try {
      measuredDownload = await HttpProbeService.measureDownload(
        downloadUrl,
        downloadBytes,
        timeout,
        downloadPhaseDurationMs,
        progressReporter,
        DOWNLOAD_START_PROGRESS_PERCENT,
        DOWNLOAD_END_PROGRESS_PERCENT,
        isCancelled
      );
    } catch (error) {
      measuredDownload = HttpProbeService.createFailedBandwidthMeasurement(Date.now() - downloadStartedAt);
      measuredDownload.timedOut = HttpProbeService.isWeakNetworkTimeoutError(error);
      measuredDownload.errorMessage = measuredDownload.timedOut ?
        `下载阶段超时：${HttpProbeService.formatDurationMs(measuredDownload.durationMs)}内未收到有效下载响应。` :
        `下载阶段失败：${HttpProbeService.getBusinessErrorMessage(error)}。`;
    }
    if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
      return HttpProbeService.markBandwidthProbeCancelled(result, startedAt);
    }
    result.downloadBytes = measuredDownload.bytes;
    result.downloadDurationMs = measuredDownload.durationMs;
    result.downloadMbps = measuredDownload.success ? measuredDownload.mbps : 0;
    result.downloadSuccess = measuredDownload.success && measuredDownload.bytes > 0 && measuredDownload.durationMs > 0;
    result.downloadPartial = !result.downloadSuccess && measuredDownload.partial;
    result.downloadErrorMessage = result.downloadSuccess ? '' : measuredDownload.errorMessage;
    const progressDownloadBytes = result.downloadSuccess ? result.downloadBytes : 0;
    const progressDownloadDurationMs = result.downloadSuccess ? result.downloadDurationMs : 0;
    HttpProbeService.notifyBandwidthProgress(progressReporter, BANDWIDTH_PHASE_UPLOAD, progressDownloadBytes, progressDownloadDurationMs, 0, 0, UPLOAD_START_PROGRESS_PERCENT, Date.now() - startedAt);

    const uploadPhaseDurationMs = HttpProbeService.getTransferPhaseBudgetMs(HttpProbeService.getRemainingMs(targetDeadlineAt), 1);
    const uploadStartedAt = Date.now();
    let measuredUpload = HttpProbeService.createFailedBandwidthMeasurement();
    try {
      measuredUpload = await HttpProbeService.measureUpload(
        uploadUrl,
        uploadBytes,
        timeout,
        uploadPhaseDurationMs,
        progressReporter,
        progressDownloadBytes,
        progressDownloadDurationMs,
        UPLOAD_START_PROGRESS_PERCENT,
        UPLOAD_END_PROGRESS_PERCENT,
        isCancelled
      );
    } catch (error) {
      measuredUpload = HttpProbeService.createFailedBandwidthMeasurement(Date.now() - uploadStartedAt);
      measuredUpload.timedOut = HttpProbeService.isWeakNetworkTimeoutError(error);
      measuredUpload.errorMessage = measuredUpload.timedOut ?
        `上传阶段超时：${HttpProbeService.formatDurationMs(measuredUpload.durationMs)}内未收到测速节点确认。` :
        `上传阶段失败：${HttpProbeService.getBusinessErrorMessage(error)}。`;
    }
    if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
      return HttpProbeService.markBandwidthProbeCancelled(result, startedAt);
    }
    result.uploadBytes = measuredUpload.bytes;
    result.uploadRequestBodyBytes = measuredUpload.requestBodyBytes;
    result.uploadConfirmedBytes = measuredUpload.confirmedBytes;
    result.uploadDurationMs = measuredUpload.durationMs;
    result.uploadMbps = measuredUpload.success ? measuredUpload.mbps : 0;
    result.uploadSuccess = measuredUpload.success && measuredUpload.bytes > 0 && measuredUpload.durationMs > 0;
    result.uploadPartial = !result.uploadSuccess && measuredUpload.partial;
    result.uploadErrorMessage = result.uploadSuccess ? '' : measuredUpload.errorMessage;
    result.testDurationMs = Date.now() - startedAt;
    HttpProbeService.notifyBandwidthProgress(
      progressReporter,
      BANDWIDTH_PHASE_DONE,
      result.downloadSuccess ? result.downloadBytes : 0,
      result.downloadSuccess ? result.downloadDurationMs : 0,
      result.uploadSuccess ? result.uploadBytes : 0,
      result.uploadSuccess ? result.uploadDurationMs : 0,
      100,
      result.testDurationMs,
      result.uploadRequestBodyBytes,
      result.uploadConfirmedBytes
    );

    const stageMessages: Array<string> = [];
    if (result.latencyErrorMessage.length > 0) {
      stageMessages.push(result.latencyErrorMessage);
    }
    if (result.downloadErrorMessage.length > 0) {
      stageMessages.push(result.downloadErrorMessage);
    }
    if (result.uploadErrorMessage.length > 0) {
      stageMessages.push(result.uploadErrorMessage);
    }
    if (stageMessages.length > 0) {
      const actionText = (!result.downloadSuccess || !result.uploadSuccess) ?
        ToolLimitMessages.SPEED_NODE_UNREACHABLE_ACTION : '下一步：可在网络稳定后复测延迟样本。';
      result.errorMessage = `${stageMessages.join(' ')}${actionText}`;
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
    endProgress: number = 50,
    isCancelled?: () => boolean
  ): Promise<BandwidthMeasurement> {
    const startedAt = Date.now();
    let totalBytes = 0;
    let hasSuccessfulResponse = false;
    let fallbackAttemptUsed = false;
    let lastStatusCode = 0;
    let timedOut = false;
    let failureMessage = '';

    while (!HttpProbeService.isBandwidthProbeCancelled(isCancelled) && (Date.now() - startedAt < phaseDurationMs || totalBytes <= 0)) {
      const phaseRemainingMs = Math.max(0, phaseDurationMs - (Date.now() - startedAt));
      const allowFallbackAttempt = totalBytes <= 0 && !fallbackAttemptUsed;
      const requestTimeout = HttpProbeService.getBoundedRequestTimeoutMs(timeout, phaseRemainingMs, allowFallbackAttempt);
      if (requestTimeout <= 0) {
        break;
      }
      if (phaseRemainingMs <= 0 && allowFallbackAttempt) {
        fallbackAttemptUsed = true;
      }

      const request = http.createHttp();
      let progressBytes = 0;
      const progress = (info: http.DataReceiveProgressInfo): void => {
        if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
          try {
            request.destroy();
          } catch (destroyError) {
          }
          return;
        }
        const durationMs = Date.now() - startedAt;
        const receiveSize = HttpProbeService.getPositiveByteCount(info.receiveSize);
        if (receiveSize > 0) {
          progressBytes = receiveSize;
          HttpProbeService.notifyBandwidthProgress(
            onProgress,
            'download',
            totalBytes + progressBytes,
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
        const response = await HttpProbeService.requestWithWeakNetworkTimeout(request, HttpProbeService.appendCacheBust(url), {
          method: http.RequestMethod.GET,
          connectTimeout: requestTimeout,
          readTimeout: requestTimeout,
          expectDataType: http.HttpDataType.ARRAY_BUFFER,
          usingCache: false,
          maxLimit: expectedBytes + 1024 * 1024,
          header: {
            'cache-control': 'no-store'
          }
        }, requestTimeout, '下载阶段', isCancelled);
        if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
          break;
        }
        const durationMs = Date.now() - startedAt;
        const responseBytes = HttpProbeService.getResultByteLength(response.result);
        const confirmedBytes = HttpProbeService.getConfirmedResponseBytes(progressBytes, responseBytes);
        if (confirmedBytes > 0) {
          totalBytes += confirmedBytes;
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
        }
        lastStatusCode = response.responseCode;
        if (response.responseCode >= 200 && response.responseCode < 400) {
          hasSuccessfulResponse = hasSuccessfulResponse || confirmedBytes > 0;
        } else {
          failureMessage = `下载阶段失败：测速节点返回 HTTP ${response.responseCode}，未计为成功下载。`;
          break;
        }
      } catch (error) {
        if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
          break;
        }
        timedOut = timedOut || HttpProbeService.isWeakNetworkTimeoutError(error);
        const durationMs = Date.now() - startedAt;
        const confirmedBytes = HttpProbeService.getConfirmedResponseBytes(progressBytes, 0);
        if (confirmedBytes > 0) {
          totalBytes += confirmedBytes;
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
        }
        failureMessage = timedOut ?
          `下载阶段超时：${HttpProbeService.formatDurationMs(durationMs)}内请求未完整返回。` :
          `下载阶段失败：${HttpProbeService.getBusinessErrorMessage(error)}。`;
        break;
      } finally {
        try {
          request.off('dataReceiveProgress', progress);
        } catch (offError) {
        }
        HttpProbeService.destroyHttpRequest(request);
      }
    }

    const durationMs = Date.now() - startedAt;
    const success = hasSuccessfulResponse && totalBytes > 0 && durationMs > 0;
    const partial = !success && totalBytes > 0;
    const reachedPhaseBudget = durationMs >= phaseDurationMs && !success && lastStatusCode === 0;
    timedOut = timedOut || reachedPhaseBudget;
    if (!success && partial) {
      const reason = timedOut ? '阶段超时' : '请求未完整成功';
      failureMessage = `下载阶段部分完成：已接收 ${HttpProbeService.formatByteCount(totalBytes)}，耗时 ${HttpProbeService.formatDurationMs(durationMs)}，${reason}，未计为成功下载。`;
    } else if (!success && failureMessage.length === 0 && timedOut) {
      failureMessage = `下载阶段超时：${HttpProbeService.formatDurationMs(durationMs)}内未收到有效下载响应。`;
    } else if (!success && failureMessage.length === 0) {
      failureMessage = '下载阶段失败：测速节点未返回有效下载数据。';
    }
    return {
      bytes: totalBytes,
      requestBodyBytes: 0,
      confirmedBytes: totalBytes,
      durationMs: durationMs,
      mbps: success ? HttpProbeService.calculateMbps(totalBytes, durationMs) : 0,
      success: success,
      partial: partial,
      timedOut: timedOut,
      errorMessage: success ? '' : failureMessage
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
    endProgress: number = 100,
    isCancelled?: () => boolean
  ): Promise<BandwidthMeasurement> {
    const payload = HttpProbeService.buildUploadPayload(payloadBytes);
    const requestBodyBytes = HttpProbeService.getStringByteLength(payload);
    const startedAt = Date.now();
    let totalSuccessfulBytes = 0;
    let totalRequestBodyBytes = 0;
    let settledConfirmedBytes = 0;
    let hasSuccessfulResponse = false;
    let fallbackAttemptUsed = false;
    let lastStatusCode = 0;
    let timedOut = false;
    let failureMessage = '';

    while (!HttpProbeService.isBandwidthProbeCancelled(isCancelled) && (Date.now() - startedAt < phaseDurationMs || totalSuccessfulBytes <= 0)) {
      const phaseRemainingMs = Math.max(0, phaseDurationMs - (Date.now() - startedAt));
      const allowFallbackAttempt = totalSuccessfulBytes <= 0 && !fallbackAttemptUsed;
      const requestTimeout = HttpProbeService.getBoundedRequestTimeoutMs(timeout, phaseRemainingMs, allowFallbackAttempt);
      if (requestTimeout <= 0) {
        break;
      }
      if (phaseRemainingMs <= 0 && allowFallbackAttempt) {
        fallbackAttemptUsed = true;
      }

      const request = http.createHttp();
      let requestConfirmedBytes = 0;
      const progress = (info: http.DataSendProgressInfo): void => {
        if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
          try {
            request.destroy();
          } catch (destroyError) {
          }
          return;
        }
        const durationMs = Date.now() - startedAt;
        const sendSize = HttpProbeService.getPositiveByteCount(info.sendSize);
        if (sendSize > 0) {
          requestConfirmedBytes = Math.max(requestConfirmedBytes, Math.min(sendSize, requestBodyBytes));
          HttpProbeService.notifyBandwidthProgress(
            onProgress,
            'upload',
            downloadBytes,
            downloadDurationMs,
            totalSuccessfulBytes + requestConfirmedBytes,
            durationMs,
            HttpProbeService.calculatePhaseProgress(startedAt, phaseDurationMs, startProgress, endProgress),
            durationMs,
            totalRequestBodyBytes,
            settledConfirmedBytes + requestConfirmedBytes
          );
        }
      };

      try {
        request.on('dataSendProgress', progress);
      } catch (progressError) {
      }

      try {
        totalRequestBodyBytes += requestBodyBytes;
        const response = await HttpProbeService.requestWithWeakNetworkTimeout(request, url, {
          method: http.RequestMethod.POST,
          extraData: payload,
          connectTimeout: requestTimeout,
          readTimeout: requestTimeout,
          expectDataType: http.HttpDataType.ARRAY_BUFFER,
          usingCache: false,
          maxLimit: 1024 * 1024,
          header: {
            'content-type': 'application/octet-stream',
            'cache-control': 'no-store'
          }
        }, requestTimeout, '上传阶段', isCancelled);
        if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
          break;
        }
        const durationMs = Date.now() - startedAt;
        lastStatusCode = response.responseCode;
        if (response.responseCode >= 200 && response.responseCode < 400) {
          // dataSendProgress is treated as HTTP-stack-confirmed bytes only.
          // A completed 2xx/3xx POST response is the only fallback that lets us
          // count the entire request body as successful uploaded bytes.
          const successfulBytes = requestBodyBytes;
          requestConfirmedBytes = Math.max(requestConfirmedBytes, successfulBytes);
          settledConfirmedBytes += requestConfirmedBytes;
          totalSuccessfulBytes += successfulBytes;
          hasSuccessfulResponse = true;
          HttpProbeService.notifyBandwidthProgress(
            onProgress,
            'upload',
            downloadBytes,
            downloadDurationMs,
            totalSuccessfulBytes,
            durationMs,
            HttpProbeService.calculatePhaseProgress(startedAt, phaseDurationMs, startProgress, endProgress),
            durationMs,
            totalRequestBodyBytes,
            settledConfirmedBytes
          );
        } else {
          settledConfirmedBytes += requestConfirmedBytes;
          failureMessage = `上传阶段失败：测速节点返回 HTTP ${response.responseCode}，未计为成功上传。`;
          break;
        }
      } catch (error) {
        if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
          break;
        }
        timedOut = timedOut || HttpProbeService.isWeakNetworkTimeoutError(error);
        settledConfirmedBytes += requestConfirmedBytes;
        const durationMs = Date.now() - startedAt;
        failureMessage = timedOut ?
          `上传阶段超时：${HttpProbeService.formatDurationMs(durationMs)}内未收到测速节点确认。` :
          `上传阶段失败：${HttpProbeService.getBusinessErrorMessage(error)}。`;
        break;
      } finally {
        try {
          request.off('dataSendProgress', progress);
        } catch (offError) {
        }
        HttpProbeService.destroyHttpRequest(request);
      }
    }

    const durationMs = Date.now() - startedAt;
    const success = hasSuccessfulResponse && totalSuccessfulBytes > 0 && durationMs > 0;
    const partial = !success && settledConfirmedBytes > 0;
    const reachedPhaseBudget = durationMs >= phaseDurationMs && !success && lastStatusCode === 0;
    timedOut = timedOut || reachedPhaseBudget;
    if (!success && partial) {
      const reason = timedOut ? '阶段超时或服务器未确认' : '服务器未确认';
      failureMessage = `上传阶段部分完成：HTTP 栈确认已发送 ${HttpProbeService.formatByteCount(settledConfirmedBytes)}，耗时 ${HttpProbeService.formatDurationMs(durationMs)}，${reason}，未计为成功上传。`;
    } else if (!success && failureMessage.length === 0 && timedOut) {
      failureMessage = `上传阶段超时：${HttpProbeService.formatDurationMs(durationMs)}内未收到测速节点确认。`;
    } else if (!success && failureMessage.length === 0) {
      failureMessage = '上传阶段失败：测速节点未确认 POST 上传结果。';
    }
    return {
      bytes: success ? totalSuccessfulBytes : 0,
      requestBodyBytes: totalRequestBodyBytes,
      confirmedBytes: settledConfirmedBytes,
      durationMs: durationMs,
      mbps: success ? HttpProbeService.calculateMbps(totalSuccessfulBytes, durationMs) : 0,
      success: success,
      partial: partial,
      timedOut: timedOut,
      errorMessage: success ? '' : failureMessage
    };
  }

  static async measureLatency(url: string, timeout: number = 3000, deadlineAt: number = 0, isCancelled?: () => boolean): Promise<number> {
    const startedAt = Date.now();
    const candidates = getHttpUrlCandidates(url);
    for (let index = 0; index < candidates.length; index++) {
      if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
        return 0;
      }
      const headRequest = http.createHttp();
      try {
        const headTimeout = HttpProbeService.getDeadlineAwareTimeoutMs(timeout, deadlineAt);
        if (headTimeout <= 0) {
          HttpProbeService.destroyHttpRequest(headRequest);
          return 0;
        }
        await HttpProbeService.requestWithWeakNetworkTimeout(headRequest, candidates[index], {
          method: http.RequestMethod.HEAD,
          connectTimeout: headTimeout,
          readTimeout: headTimeout
        }, headTimeout, '延迟阶段', isCancelled);
        if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
          HttpProbeService.destroyHttpRequest(headRequest);
          return 0;
        }
        HttpProbeService.destroyHttpRequest(headRequest);
        return Date.now() - startedAt;
      } catch (headError) {
        HttpProbeService.destroyHttpRequest(headRequest);
        if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
          return 0;
        }
        const getRequest = http.createHttp();
        try {
          const getTimeout = HttpProbeService.getDeadlineAwareTimeoutMs(timeout, deadlineAt);
          if (getTimeout <= 0) {
            HttpProbeService.destroyHttpRequest(getRequest);
            return 0;
          }
          await HttpProbeService.requestWithWeakNetworkTimeout(getRequest, candidates[index], {
            method: http.RequestMethod.GET,
            connectTimeout: getTimeout,
            readTimeout: getTimeout
          }, getTimeout, '延迟阶段', isCancelled);
          if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
            HttpProbeService.destroyHttpRequest(getRequest);
            return 0;
          }
          HttpProbeService.destroyHttpRequest(getRequest);
          return Date.now() - startedAt;
        } catch (getError) {
          HttpProbeService.destroyHttpRequest(getRequest);
        }
      }
    }
    return 0;
  }

  static async measureSamples(url: string, count: number, timeout: number = 3000, deadlineAt: number = 0, isCancelled?: () => boolean): Promise<Array<number>> {
    const samples: Array<number> = [];
    for (let index = 0; index < count; index++) {
      if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
        break;
      }
      const sampleTimeout = HttpProbeService.getDeadlineAwareTimeoutMs(timeout, deadlineAt);
      if (sampleTimeout <= 0) {
        break;
      }
      const latency = await HttpProbeService.measureLatency(url, sampleTimeout, deadlineAt, isCancelled);
      if (HttpProbeService.isBandwidthProbeCancelled(isCancelled)) {
        break;
      }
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
  requestBodyBytes: number;
  confirmedBytes: number;
  durationMs: number;
  mbps: number;
  success: boolean;
  partial: boolean;
  timedOut: boolean;
  errorMessage: string;
}
