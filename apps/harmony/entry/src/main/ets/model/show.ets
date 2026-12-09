import type { Position } from './types';

export function showText(value: string | null): string {
  if (value === null || value.length === 0) {
    return 'null';
  }
  return value;
}

export function showNumber(value: number | null): string {
  if (value === null) {
    return 'null';
  }
  return String(value);
}

export function showBool(value: boolean | null): string {
  if (value === null) {
    return 'null';
  }
  return value ? 'true' : 'false';
}

export function showPosition(position: Position): string {
  if (position.frame === 'enu_m') {
    return '东 ' + String(position.x_m) + ' 米，北 ' + String(position.y_m) + ' 米，高度 ' +
      String(position.alt_m) + ' 米';
  }
  return '经度 ' + String(position.lon_deg) + '，纬度 ' + String(position.lat_deg) + '，高度 ' +
    String(position.alt_m) + ' 米';
}
