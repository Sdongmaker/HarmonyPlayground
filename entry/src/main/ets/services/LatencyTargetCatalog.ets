import { LatencyTarget } from '../models/NetworkToolModels';

const HEALTH_TARGETS: Array<LatencyTarget> = [
  new LatencyTarget('国内常用', '百度', 'www.baidu.com'),
  new LatencyTarget('国内常用', '腾讯', 'www.qq.com'),
  new LatencyTarget('云服务', '阿里云', 'www.aliyun.com'),
  new LatencyTarget('云服务', '华为云', 'www.huaweicloud.com'),
  new LatencyTarget('搜索门户', '必应中国', 'cn.bing.com'),
  new LatencyTarget('搜索门户', '搜狗', 'www.sogou.com')
];

export function getHealthTargets(): Array<LatencyTarget> {
  return HEALTH_TARGETS;
}

export function getLatencyTargets(): Array<LatencyTarget> {
  return HEALTH_TARGETS;
}

export function getDefaultHealthTarget(): LatencyTarget {
  return HEALTH_TARGETS[0];
}

export function findLatencyTargetByHost(host: string): LatencyTarget | undefined {
  for (let index = 0; index < HEALTH_TARGETS.length; index++) {
    if (HEALTH_TARGETS[index].host === host) {
      return HEALTH_TARGETS[index];
    }
  }
  return undefined;
}

export function formatLatencyTargetLabel(target: LatencyTarget): string {
  return `${target.name} · ${target.host}`;
}
