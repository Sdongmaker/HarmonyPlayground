export function normalizeHostTarget(value: string): string {
  let target = value.trim();
  const schemeIndex = target.indexOf('://');
  if (schemeIndex >= 0) {
    target = target.substring(schemeIndex + 3);
  }

  const pathIndex = target.indexOf('/');
  if (pathIndex >= 0) {
    target = target.substring(0, pathIndex);
  }

  const queryIndex = target.indexOf('?');
  if (queryIndex >= 0) {
    target = target.substring(0, queryIndex);
  }

  if (target.startsWith('[')) {
    const bracketEnd = target.indexOf(']');
    if (bracketEnd > 0) {
      return target.substring(1, bracketEnd);
    }
  }

  const colonIndex = target.indexOf(':');
  if (colonIndex > 0 && target.indexOf(':', colonIndex + 1) < 0) {
    target = target.substring(0, colonIndex);
  }

  return target;
}

export function getHttpUrlCandidates(value: string): Array<string> {
  const target = value.trim();
  if (target.startsWith('http://')) {
    return [target];
  }
  if (target.startsWith('https://')) {
    const fallback = `http://${target.substring('https://'.length)}`;
    return [target, fallback];
  }
  return [`https://${target}`, `http://${target}`];
}
