const SNAPSHOT_JUST_NOW_MS: number = 10 * 1000;
const SNAPSHOT_ONE_MINUTE_MS: number = 60 * 1000;
const SNAPSHOT_ONE_HOUR_MS: number = 60 * SNAPSHOT_ONE_MINUTE_MS;

export function formatSnapshotUpdatedAt(updatedAt: number, now: number = Date.now()): string {
  if (updatedAt <= 0) {
    return '未更新';
  }

  const diffMs: number = now - updatedAt;
  if (diffMs >= 0 && diffMs < SNAPSHOT_JUST_NOW_MS) {
    return '刚刚';
  }
  if (diffMs >= SNAPSHOT_JUST_NOW_MS && diffMs < SNAPSHOT_ONE_MINUTE_MS) {
    return `${Math.floor(diffMs / 1000)} 秒前`;
  }
  if (diffMs >= SNAPSHOT_ONE_MINUTE_MS && diffMs < SNAPSHOT_ONE_HOUR_MS) {
    return `${Math.floor(diffMs / SNAPSHOT_ONE_MINUTE_MS)} 分钟前`;
  }

  return formatClockTime(updatedAt);
}

function formatClockTime(value: number): string {
  const date: Date = new Date(value);
  return `${padTimePart(date.getHours())}:${padTimePart(date.getMinutes())}:${padTimePart(date.getSeconds())}`;
}

function padTimePart(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}
