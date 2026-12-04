import type { AssistantContext, EventItem, Telemetry } from './assistant_types';
import type { LocalAlert } from './types';

/** 与控制台相同的明确演示上下文；不是手机传感器或 PX4 实测遥测。 */
export function createDemoContext(alerts: LocalAlert[]): AssistantContext {
  const telemetry: Telemetry = {
    battery: 83.4,
    voltage: 24.4,
    current: 8.6,
    energyWh: 212.8,
    altitude: 123.6,
    speed: 12.4,
    climb: 0.3,
    heading: 42,
    pitch: -2.4,
    roll: 0.7,
    rssi: -68,
    satellites: 17,
    hdop: 0.8,
    rtt: 42,
    rotors: [6869, 6558, 6672, 6659],
    motorTemp: 61,
    coverage: 65,
    scanned: 19,
    totalCells: 29,
    distanceToTarget: 1240,
    obstacleDistance: 32.8
  };
  const events: EventItem[] = [];
  const limit = Math.min(100, alerts.length);
  for (let i = 0; i < limit; i++) {
    events.push({
      id: alerts[i].id.slice(0, 100),
      time: alerts[i].at.slice(0, 40),
      type: 'warning',
      title: alerts[i].title.slice(0, 200),
      detail: (alerts[i].scope + '：' + alerts[i].detail).slice(0, 1000)
    });
  }
  return {
    is_simulated: true,
    sampled_at: new Date().toISOString(),
    task_id: 'T-S1-01',
    selected_task_id: null,
    route_id: 'S1-01-baseline',
    progress: 0.43,
    telemetry_mode: 'demo',
    telemetry: telemetry,
    live_telemetry: null,
    terrain: null,
    events: events
  };
}
