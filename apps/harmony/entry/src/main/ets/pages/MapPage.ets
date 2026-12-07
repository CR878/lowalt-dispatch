import { router } from '@kit.ArkUI';
import { AlertStore } from '../client/AlertStore';
import { AssistantClient } from '../client/AssistantClient';
import { DrillSession } from '../client/DrillSession';
import { MapBridge, MapFocus } from '../client/MapBridge';
import { readRawText } from '../client/RawFile';
import { Repository } from '../client/Repository';
import { SettingsStore } from '../client/SettingsStore';
import type { InsightRead, InsightRequest, PreviewRoute, RouteInsight, RoutePointFocus, WaypointTime } from '../model/assistant_types';
import {
  bindInsight,
  drillPause,
  drillReset,
  drillScrub,
  drillSetRate,
  drillSetSpeed,
  drillTick,
  drillToggle,
  elapsedLabel,
  FOCUS_CHANGED_NOTICE,
  insightRequestForEnu,
  matchMockInsight,
  previewInsightRequest,
  rehearsalClock,
  RouteEvidenceSketch,
  routeEnuWaypoints,
  sampleDrill
} from '../model/drill_preview';
import { ApiError } from '../model/errors';
import { unwrapPayload } from '../model/json_read';
import { collectBounds, MapBounds, polygonContains, zoneAt } from '../model/map_math';
import { showNumber, showText } from '../model/show';
import {
  GeoPolygon,
  LandingSite,
  Position,
  RiskEvent,
  RiskSnapshot,
  RouteRecord,
  SceneDocument,
  Task
} from '../model/types';
import { TopBar } from '../view/TopBar';
import { Drone3DBackground } from '../view/Drone3DBackground';

interface MapParams {
  taskId?: string;
  routeId?: string;
  pickTarget?: string;
}

@Entry
@Component
struct MapPage {
  @State errorText: string = '';
  @State summary: string = '正在读取场景…';
  @State detailText: string = '点击限制区、备降点或下方条目查看详情。所有几何均为场景数据，不代表法定空域。';
  @State selectedZoneId: string = '';
  @State selectedSiteId: string = '';
  @State selectedRouteId: string = '';
  @State routes: RouteRecord[] = [];
  @State showObstacles: boolean = true;
  @State showZones: boolean = true;
  @State showSites: boolean = true;
  @State showRoutes: boolean = true;
  @State showLabels: boolean = true;
  @State pickTarget: string = '';
  @State pickedX: number = 0;
  @State pickedY: number = 0;
  @State hasPick: boolean = false;
  @State drillProfile: RouteInsight | null = null;
  @State drillSeconds: number = 0;
  @State drillPlaying: boolean = false;
  @State drillRate: number = 10;
  @State drillMessage: string = '';
  @State drillNotice: string = '';
  @State drillHttp: boolean = false;
  @State speedDraft: string = '';
  @State drillEvidence: RouteEvidenceSketch | null = null;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private viewW: number = 1;
  private viewH: number = 1;
  private mapScale: number = 0.08;
  private camX: number = 1600;
  private camY: number = 1600;
  private panCamX: number = 1600;
  private panCamY: number = 1600;
  private pinchBase: number = 0.08;
  private ready: boolean = false;
  private taskId: string = '';
  private requestedRouteId: string = '';
  private sceneDoc: SceneDocument | null = null;
  private taskDoc: Task | null = null;
  private routeDoc: RouteRecord | null = null;
  private snapshotDoc: RiskSnapshot | null = null;
  private previewDoc: PreviewRoute | null = null;
  private focusDoc: MapFocus | null = null;
  private focusApplied: boolean = false;
  private insightToken: number = 0;
  private drillTimer: number = -1;
  private drillTickAt: number = 0;
  private activeZoneIds: string[] = [];
  private fitBounds: MapBounds = { minX: 0, maxX: 3000, minY: 0, maxY: 3000 };

  aboutToAppear(): void {
    const raw = router.getParams() as MapParams;
    if (raw !== undefined && raw !== null) {
      if (raw.taskId !== undefined) {
        this.taskId = raw.taskId;
      }
      if (raw.routeId !== undefined) {
        this.requestedRouteId = raw.routeId;
      }
      if (raw.pickTarget !== undefined) {
        this.pickTarget = raw.pickTarget;
      }
    }
    this.previewDoc = MapBridge.getPreview();
    const bridged = MapBridge.consumeFocus();
    if (this.taskId.length === 0 && DrillSession.getTaskId().length > 0) {
      this.taskId = DrillSession.getTaskId();
      if (this.requestedRouteId.length === 0) {
        this.requestedRouteId = DrillSession.getRouteId();
      }
    }
    this.adoptSession(true);
    if (this.drillEvidence === null && bridged !== null) {
      this.focusDoc = bridged;
      this.detailText = bridged.label + ' · E ' + String(bridged.point[0]) + ' m / N ' +
        String(bridged.point[1]) + ' m。位置来自所选工具结果或演示地形，不代表实测。';
    }
    this.load();
  }

  aboutToDisappear(): void {
    this.stopDrillTimer();
    DrillSession.setClock(drillPause(DrillSession.getClock()));
    this.drillPlaying = false;
  }

  private load(): void {
    const source = Repository.get();
    source.getScene('v0').then((scene: SceneDocument) => {
      this.sceneDoc = scene;
      this.summary = '障碍 ' + String(scene.counts.obstacles) + ' · 限制区 ' +
        String(scene.counts.restriction_zones) + ' · 备降点 ' + String(scene.counts.landing_sites);
      this.fit();
      this.redraw();
    }).catch((err: Object) => {
      this.errorText = AlertStore.recordFromError('地图场景', err);
    });
    if (this.taskId.length === 0) {
      if (this.previewDoc !== null) {
        this.summary = 'Agent 几何预览 · ' + String(this.previewDoc.waypoint_count) + ' 航点 · 未下发';
        this.loadInsight();
      } else if (DrillSession.current().profile === null) {
        this.loadInsight();
      }
      return;
    }
    source.getTask(this.taskId).then((task: Task) => {
      this.taskDoc = task;
      this.redraw();
    }).catch((err: Object) => {
      this.errorText = AlertStore.recordFromError('地图任务', err);
    });
    source.getLatestSnapshot(this.taskId).then((snapshot: RiskSnapshot) => {
      this.snapshotDoc = snapshot;
      const ids: string[] = [];
      for (let i = 0; i < snapshot.events.length; i++) {
        const zoneId = snapshot.events[i].zone_id;
        if (zoneId !== null) {
          ids.push(zoneId);
        }
      }
      this.activeZoneIds = ids;
      this.redraw();
    }).catch((err: Object) => {
      if (!(err instanceof ApiError && err.status === 404)) {
        this.errorText = AlertStore.recordFromError('地图快照', err);
      }
    });
    source.listRoutes(this.taskId).then((routes: RouteRecord[]) => {
      this.routes = routes;
      let selected: RouteRecord | null = null;
      for (let i = 0; i < routes.length; i++) {
        if (routes[i].route_id === this.requestedRouteId) {
          selected = routes[i];
        }
      }
      if (selected === null && routes.length > 0) {
        selected = routes[routes.length - 1];
      }
      this.routeDoc = selected;
      this.selectedRouteId = selected === null ? '' : selected.route_id;
      this.fit();
      this.redraw();
      this.loadInsight();
    }).catch((err: Object) => {
      this.errorText = AlertStore.recordFromError('地图航线', err);
    });
  }

  private fit(): void {
    if (this.viewW <= 1 || this.viewH <= 1) {
      return;
    }
    if (this.focusDoc !== null && !this.focusApplied) {
      this.camX = this.focusDoc.point[0];
      this.camY = this.focusDoc.point[1];
      this.mapScale = Math.max(0.08, Math.min(this.viewW, this.viewH) / 500);
      this.focusApplied = true;
      return;
    }
    const preview: number[][] = this.previewDoc === null ? [] : this.previewDoc.waypoints;
    this.fitBounds = collectBounds(this.sceneDoc, this.taskDoc, this.routeDoc, preview);
    this.camX = (this.fitBounds.minX + this.fitBounds.maxX) / 2;
    this.camY = (this.fitBounds.minY + this.fitBounds.maxY) / 2;
    const width = Math.max(1, this.fitBounds.maxX - this.fitBounds.minX);
    const height = Math.max(1, this.fitBounds.maxY - this.fitBounds.minY);
    this.mapScale = Math.min(this.viewW / width, this.viewH / height);
  }

  private sx(x: number): number {
    return this.viewW / 2 + (x - this.camX) * this.mapScale;
  }

  private sy(y: number): number {
    return this.viewH / 2 - (y - this.camY) * this.mapScale;
  }

  private redraw(): void {
    if (!this.ready) {
      return;
    }
    const ctx = this.context;
    ctx.clearRect(0, 0, this.viewW, this.viewH);
    ctx.fillStyle = '#E7EEEA';
    ctx.fillRect(0, 0, this.viewW, this.viewH);
    this.paintGrid();
    if (this.sceneDoc !== null) {
      if (this.showObstacles) {
        for (let i = 0; i < this.sceneDoc.obstacles.length; i++) {
          this.paintPolygon(this.sceneDoc.obstacles[i], 'rgba(120, 132, 140, 0.85)', '#5E6A72', 1.5);
        }
      }
      if (this.showZones) {
        for (let i = 0; i < this.sceneDoc.restriction_zones.length; i++) {
          const zone = this.sceneDoc.restriction_zones[i];
          const active = this.isActive(zone.id);
          this.paintPolygon(zone, active ? 'rgba(196, 62, 62, 0.35)' : 'rgba(196, 62, 62, 0.08)', '#C43E3E',
            this.selectedZoneId === zone.id ? 4 : 1.5);
          if (this.showLabels) {
            this.label(zone.id + (active ? ' · 生效' : ''), zone.rings);
          }
        }
      }
      if (this.showSites) {
        for (let i = 0; i < this.sceneDoc.landing_sites.length; i++) {
          this.paintSite(this.sceneDoc.landing_sites[i]);
        }
      }
    }
    if (this.showRoutes) {
      this.paintRoute();
      this.paintPreview();
      this.paintRehearsal();
    }
    this.paintEndpoint(this.taskDoc === null ? null : this.taskDoc.origin, '起');
    this.paintEndpoint(this.taskDoc === null ? null : this.taskDoc.destination, '终');
    if (this.focusDoc !== null) {
      const x = this.sx(this.focusDoc.point[0]);
      const y = this.sy(this.focusDoc.point[1]);
      ctx.beginPath();
      ctx.arc(x, y, 12, 0, Math.PI * 2);
      ctx.strokeStyle = '#7C3AED';
      ctx.lineWidth = 3;
      ctx.stroke();
      ctx.fillStyle = '#4C1D95';
      ctx.font = '12px sans-serif';
      ctx.fillText(this.focusDoc.label, x + 15, y - 8);
    }
    if (this.hasPick) {
      this.paintPick();
    }
    ctx.fillStyle = '#1C2B26';
    ctx.font = '12px sans-serif';
    ctx.fillText('北 +Y · ENU 米', 12, 18);
  }

  private paintGrid(): void {
    const ctx = this.context;
    ctx.strokeStyle = '#D5E0DA';
    ctx.lineWidth = 1;
    const step = 500;
    const startX = Math.floor(this.fitBounds.minX / step) * step;
    const startY = Math.floor(this.fitBounds.minY / step) * step;
    for (let x = startX; x <= this.fitBounds.maxX; x += step) {
      ctx.beginPath();
      ctx.moveTo(this.sx(x), this.sy(this.fitBounds.minY));
      ctx.lineTo(this.sx(x), this.sy(this.fitBounds.maxY));
      ctx.stroke();
    }
    for (let y = startY; y <= this.fitBounds.maxY; y += step) {
      ctx.beginPath();
      ctx.moveTo(this.sx(this.fitBounds.minX), this.sy(y));
      ctx.lineTo(this.sx(this.fitBounds.maxX), this.sy(y));
      ctx.stroke();
    }
  }

  private isActive(zoneId: string): boolean {
    for (let i = 0; i < this.activeZoneIds.length; i++) {
      if (this.activeZoneIds[i] === zoneId) {
        return true;
      }
    }
    return false;
  }

  private paintPolygon(polygon: GeoPolygon, fill: string, stroke: string, width: number): void {
    if (polygon.rings.length === 0 || polygon.rings[0].length === 0) {
      return;
    }
    const ring = polygon.rings[0];
    const ctx = this.context;
    ctx.beginPath();
    ctx.moveTo(this.sx(ring[0][0]), this.sy(ring[0][1]));
    for (let i = 1; i < ring.length; i++) {
      ctx.lineTo(this.sx(ring[i][0]), this.sy(ring[i][1]));
    }
    ctx.closePath();
    ctx.fillStyle = fill;
    ctx.fill();
    ctx.strokeStyle = stroke;
    ctx.lineWidth = width;
    ctx.stroke();
  }

  private label(text: string, rings: number[][][]): void {
    if (rings.length === 0 || rings[0].length === 0) {
      return;
    }
    this.context.fillStyle = '#7A1F1F';
    this.context.font = '12px sans-serif';
    this.context.fillText(text, this.sx(rings[0][0][0]) + 4, this.sy(rings[0][0][1]) - 4);
  }

  private paintSite(site: LandingSite): void {
    if (site.position.x_m === null || site.position.y_m === null) {
      return;
    }
    const ctx = this.context;
    const radius = Math.max(5, site.radius_m * this.mapScale);
    ctx.beginPath();
    ctx.arc(this.sx(site.position.x_m), this.sy(site.position.y_m), radius, 0, Math.PI * 2);
    ctx.fillStyle = site.occupied ? 'rgba(224, 122, 61, 0.85)' : 'rgba(31, 138, 112, 0.85)';
    ctx.fill();
    if (this.selectedSiteId === site.site_id) {
      ctx.strokeStyle = '#10231E';
      ctx.lineWidth = 3;
      ctx.stroke();
    }
    if (this.showLabels) {
      ctx.fillStyle = '#14312A';
      ctx.font = '12px sans-serif';
      ctx.fillText(site.site_id, this.sx(site.position.x_m) + radius + 2, this.sy(site.position.y_m));
    }
  }

  private paintRoute(): void {
    const route = this.routeDoc;
    if (route === null || route.waypoints.length < 2) {
      return;
    }
    const points: number[][] = [];
    for (let i = 0; i < route.waypoints.length; i++) {
      const point = route.waypoints[i];
      if (point.x_m !== null && point.y_m !== null) {
        points.push([point.x_m, point.y_m]);
      }
    }
    this.paintPolyline(points, '#0B6E4F', 3);
    if (points.length <= 60) {
      for (let i = 0; i < points.length; i++) {
        this.dot(points[i][0], points[i][1], '#0B6E4F');
      }
    }
  }

  private paintPreview(): void {
    if (this.previewDoc !== null) {
      this.paintPolyline(this.previewDoc.waypoints, '#7C3AED', 4);
      for (let i = 0; i < this.previewDoc.waypoints.length; i += Math.max(1,
        Math.floor(this.previewDoc.waypoints.length / 30))) {
        const point = this.previewDoc.waypoints[i];
        this.dot(point[0], point[1], '#7C3AED');
      }
    }
  }

  private paintPolyline(points: number[][], color: string, width: number): void {
    if (points.length < 2) {
      return;
    }
    const ctx = this.context;
    ctx.beginPath();
    ctx.moveTo(this.sx(points[0][0]), this.sy(points[0][1]));
    for (let i = 1; i < points.length; i++) {
      ctx.lineTo(this.sx(points[i][0]), this.sy(points[i][1]));
    }
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.stroke();
  }

  private dot(x: number, y: number, color: string): void {
    const ctx = this.context;
    ctx.beginPath();
    ctx.arc(this.sx(x), this.sy(y), 3, 0, Math.PI * 2);
    ctx.fillStyle = color;
    ctx.fill();
  }

  private paintEndpoint(point: Position | null, title: string): void {
    if (point === null || point.x_m === null || point.y_m === null) {
      return;
    }
    const ctx = this.context;
    const x = this.sx(point.x_m);
    const y = this.sy(point.y_m);
    ctx.fillStyle = title === '起' ? '#1D4E89' : '#7A2E0E';
    ctx.fillRect(x - 5, y - 5, 10, 10);
    ctx.font = '12px sans-serif';
    ctx.fillText(title, x + 8, y - 6);
  }

  private paintRehearsal(): void {
    const evidence = this.drillEvidence;
    if (evidence !== null && evidence.drawOnEnu) {
      this.paintPolyline(evidence.path, '#1D4E89', 4);
      if (evidence.shortcut !== null) {
        this.paintDashed(evidence.shortcut, '#B54708');
      }
    }
    const profile = this.drillProfile;
    if (profile === null || profile.frame !== 'ENU') {
      return;
    }
    const sample = sampleDrill(profile, this.drillSeconds);
    if (sample.point === null) {
      return;
    }
    const x = this.sx(sample.point[0]);
    const y = this.sy(sample.point[1]);
    const ctx = this.context;
    ctx.beginPath();
    ctx.arc(x, y, 6, 0, Math.PI * 2);
    ctx.fillStyle = '#1D4E89';
    ctx.fill();
    ctx.strokeStyle = '#F7F8F7';
    ctx.lineWidth = 2;
    ctx.stroke();
    ctx.fillStyle = '#10231E';
    ctx.font = '12px sans-serif';
    ctx.fillText('演练', x + 8, y - 8);
  }

  private paintDashed(points: number[][], color: string): void {
    if (points.length < 2) {
      return;
    }
    const ctx = this.context;
    ctx.strokeStyle = color;
    ctx.lineWidth = 2;
    for (let i = 1; i < points.length; i++) {
      const x0 = this.sx(points[i - 1][0]);
      const y0 = this.sy(points[i - 1][1]);
      const x1 = this.sx(points[i][0]);
      const y1 = this.sy(points[i][1]);
      const dx = x1 - x0;
      const dy = y1 - y0;
      const length = Math.sqrt(dx * dx + dy * dy);
      if (length < 1) {
        continue;
      }
      const ux = dx / length;
      const uy = dy / length;
      let cursor = 0;
      let draw = true;
      while (cursor < length) {
        const next = Math.min(length, cursor + (draw ? 8 : 6));
        if (draw) {
          ctx.beginPath();
          ctx.moveTo(x0 + ux * cursor, y0 + uy * cursor);
          ctx.lineTo(x0 + ux * next, y0 + uy * next);
          ctx.stroke();
        }
        cursor = next;
        draw = !draw;
      }
    }
  }

  private paintPick(): void {
    const x = this.sx(this.pickedX);
    const y = this.sy(this.pickedY);
    const ctx = this.context;
    ctx.strokeStyle = '#7C3AED';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(x - 12, y);
    ctx.lineTo(x + 12, y);
    ctx.moveTo(x, y - 12);
    ctx.lineTo(x, y + 12);
    ctx.stroke();
  }

  private zoom(factor: number): void {
    const next = this.mapScale * factor;
    if (next < 0.005 || next > 8) {
      return;
    }
    this.mapScale = next;
    this.redraw();
  }

  private selectZone(zone: GeoPolygon): void {
    this.selectedZoneId = zone.id;
    this.selectedSiteId = '';
    const active = this.isActive(zone.id);
    let text = zone.id + ' · ' + (active ? '当前快照已生效' : '当前快照未点名生效') + '\n高度：' +
      showNumber(zone.alt_min_m) + '–' + showNumber(zone.alt_max_m) + ' m\n几何类型：' + zone.kind;
    const event = this.findZoneEvent(zone.id);
    if (event !== null) {
      text += '\n生效：' + event.effective_from + '\n失效：' + showText(event.effective_until) +
        '\n来源：' + event.provenance.source + ' / ' + event.provenance.version +
        '\n' + (event.provenance.is_simulated ? '仿真数据，不是官方空域发布。' : '数据未标仿真，仍需核对原始来源。');
    } else {
      text += '\n没有对应生效事件；隐藏图层不会改变规划器或真实限制。';
    }
    this.detailText = text;
    this.redraw();
  }

  private findZoneEvent(zoneId: string): RiskEvent | null {
    if (this.snapshotDoc === null) {
      return null;
    }
    for (let i = 0; i < this.snapshotDoc.events.length; i++) {
      if (this.snapshotDoc.events[i].zone_id === zoneId) {
        return this.snapshotDoc.events[i];
      }
    }
    return null;
  }

  private selectSite(site: LandingSite): void {
    this.selectedZoneId = '';
    this.selectedSiteId = site.site_id;
    this.detailText = site.site_id + ' · ' + (site.occupied ? '占用' : '空闲') + '\n半径：' + String(site.radius_m) +
      ' m\n可用：' + showText(site.available_from) + ' 至 ' + showText(site.available_until) +
      '\n来源：' + site.provenance.source + '\n几何与占用状态来自场景／快照，不代表真实备降批准。';
    this.redraw();
  }

  private handleTap(event: GestureEvent): void {
    if (event.fingerList.length === 0) {
      return;
    }
    const x = this.camX + (event.fingerList[0].localX - this.viewW / 2) / this.mapScale;
    const y = this.camY - (event.fingerList[0].localY - this.viewH / 2) / this.mapScale;
    if (this.pickTarget.length > 0) {
      this.pickedX = Math.round(x * 10) / 10;
      this.pickedY = Math.round(y * 10) / 10;
      this.hasPick = true;
      this.detailText = (this.pickTarget === 'origin' ? '起点' : '终点') + '选点：E ' + String(this.pickedX) +
        ' m / N ' + String(this.pickedY) + ' m。确认后仅回填任务表单。';
      this.redraw();
      return;
    }
    const zone = zoneAt(this.sceneDoc, x, y);
    if (zone !== null) {
      this.selectZone(zone);
      return;
    }
    if (this.sceneDoc !== null) {
      for (let i = 0; i < this.sceneDoc.landing_sites.length; i++) {
        const site = this.sceneDoc.landing_sites[i];
        if (site.position.x_m !== null && site.position.y_m !== null) {
          const dx = x - site.position.x_m;
          const dy = y - site.position.y_m;
          if (Math.sqrt(dx * dx + dy * dy) <= Math.max(site.radius_m, 16 / this.mapScale)) {
            this.selectSite(site);
            return;
          }
        }
      }
    }
  }

  private adoptSession(recenter: boolean): void {
    const snapshot = DrillSession.current();
    this.drillProfile = snapshot.profile;
    this.drillSeconds = snapshot.clock.seconds;
    this.drillPlaying = snapshot.clock.playing;
    this.drillRate = snapshot.clock.rate;
    this.drillMessage = snapshot.message;
    this.drillEvidence = snapshot.evidence;
    this.drillHttp = SettingsStore.load().mode === 'http';
    if (snapshot.evidence === null && this.focusDoc !== null && this.focusDoc.label.indexOf('规划演练') >= 0) {
      this.focusDoc = null;
    }
    if (snapshot.evidence !== null) {
      this.drillNotice = '';
      if (snapshot.evidence.drawOnEnu) {
        this.focusDoc = {
          point: [snapshot.evidence.point[0], snapshot.evidence.point[1]],
          label: '航点 ' + String(snapshot.evidence.waypoint) + ' · 规划演练'
        };
        if (recenter) {
          this.focusApplied = false;
          this.fit();
        }
        this.detailText = '规划演练 · 未下发\n航点 ' + String(snapshot.evidence.waypoint) + '\n' +
          snapshot.evidence.reason + '\n' + snapshot.evidence.basis;
      } else {
        this.detailText = '规划演练 · 未下发\n航点 ' + String(snapshot.evidence.waypoint) +
          '\n坐标不在局部 ENU 草图内，本期不落图。\n' + snapshot.evidence.reason + '\n' + snapshot.evidence.basis;
      }
    }
    if (this.drillPlaying) {
      this.startDrillTimer();
    } else {
      this.stopDrillTimer();
    }
    this.redraw();
  }

  private loadInsight(): void {
    const speed = DrillSession.getClock().speed;
    let request: InsightRequest | null = null;
    let routeId = '';
    let taskId = '';
    if (this.routeDoc !== null && this.routeDoc.found) {
      const source = this.routeDoc.planner_entry.length > 0 ? this.routeDoc.planner_entry : this.routeDoc.algorithm;
      request = insightRequestForEnu(this.routeDoc.route_id, this.routeDoc.task_id, source,
        routeEnuWaypoints(this.routeDoc), speed);
      routeId = this.routeDoc.route_id;
      taskId = this.routeDoc.task_id;
    }
    if (request === null && this.previewDoc !== null) {
      request = previewInsightRequest(this.previewDoc, speed);
      if (request !== null) {
        routeId = request.route_id;
      }
    }
    const token = this.insightToken + 1;
    this.insightToken = token;
    if (request === null) {
      this.failInsight(token, routeId, taskId, '没有可演练的局部 ENU 航线。');
      return;
    }
    const body = request;
    const settings = SettingsStore.load();
    this.drillHttp = settings.mode === 'http';
    if (settings.mode !== 'http') {
      this.applyLocalInsight(token, routeId, taskId, body);
      return;
    }
    this.drillMessage = '正在读取规划演练…';
    let client: AssistantClient;
    try {
      client = new AssistantClient(settings.assistantBase);
    } catch (err) {
      const caught: Object = err as Object;
      const message = caught instanceof Error ? caught.message : '助手地址不可用';
      this.failInsight(token, routeId, taskId, message);
      return;
    }
    client.navigationInsight(body).then((read: InsightRead) => {
      if (token !== this.insightToken) {
        return;
      }
      DrillSession.replace(routeId, taskId, bindInsight(read, body));
      this.adoptSession(DrillSession.getEvidence() !== null);
    }).catch((err: Object) => {
      if (token !== this.insightToken) {
        return;
      }
      const message = err instanceof Error ? err.message : '航线时序不可用';
      this.failInsight(token, routeId, taskId, message);
    });
  }

  private applyLocalInsight(token: number, routeId: string, taskId: string, request: InsightRequest): void {
    try {
      const read = matchMockInsight(unwrapPayload(readRawText('mock/insight_v1.json')), request);
      if (token !== this.insightToken) {
        return;
      }
      DrillSession.replace(routeId, taskId, read);
      this.adoptSession(DrillSession.getEvidence() !== null);
    } catch (err) {
      const caught: Object = err as Object;
      const message = caught instanceof Error ? caught.message : '示例演练样例无法解析';
      this.failInsight(token, routeId, taskId, message);
    }
  }

  private failInsight(token: number, routeId: string, taskId: string, message: string): void {
    if (token !== this.insightToken) {
      return;
    }
    const failed: InsightRead = {
      playable: false,
      status: 'unavailable',
      reason: message,
      profile: null
    };
    DrillSession.replace(routeId, taskId, failed);
    this.adoptSession(false);
  }

  private locateWaypoint(waypoint: number): void {
    const profile = this.drillProfile;
    if (profile === null) {
      return;
    }
    const target: RoutePointFocus = {
      route_id: profile.route_id,
      inspection_digest: profile.inspection_digest,
      waypoint: waypoint
    };
    if (!DrillSession.focusWaypoint(target)) {
      this.drillNotice = FOCUS_CHANGED_NOTICE;
      return;
    }
    this.drillNotice = '';
    this.adoptSession(true);
  }

  private toggleDrill(): void {
    const profile = this.drillProfile;
    if (profile === null) {
      return;
    }
    const next = drillToggle(DrillSession.getClock(), profile.duration_s);
    DrillSession.setClock(next);
    this.drillSeconds = next.seconds;
    this.drillPlaying = next.playing;
    if (next.playing) {
      this.startDrillTimer();
    } else {
      this.stopDrillTimer();
    }
    this.redraw();
  }

  private resetDrill(): void {
    const next = drillReset(DrillSession.getClock());
    DrillSession.setClock(next);
    this.drillSeconds = next.seconds;
    this.drillPlaying = false;
    this.stopDrillTimer();
    this.redraw();
  }

  private scrubDrill(value: number): void {
    const profile = this.drillProfile;
    if (profile === null) {
      return;
    }
    const next = drillScrub(DrillSession.getClock(), value, profile.duration_s);
    DrillSession.setClock(next);
    this.drillSeconds = next.seconds;
    this.drillPlaying = false;
    this.stopDrillTimer();
    this.redraw();
  }

  private setDrillRate(rate: number): void {
    const next = drillSetRate(DrillSession.getClock(), rate);
    DrillSession.setClock(next);
    this.drillRate = next.rate;
  }

  private commitSpeed(text: string): void {
    if (text.length === 0) {
      if (DrillSession.getClock().speed === null) {
        return;
      }
      DrillSession.setClock(drillSetSpeed(DrillSession.getClock(), null));
      this.drillPlaying = false;
      this.stopDrillTimer();
      this.loadInsight();
      return;
    }
    const parsed = Number(text);
    if (!Number.isFinite(parsed) || parsed < 0.5 || parsed > 100) {
      return;
    }
    if (DrillSession.getClock().speed === parsed) {
      return;
    }
    DrillSession.setClock(drillSetSpeed(DrillSession.getClock(), parsed));
    this.drillPlaying = false;
    this.stopDrillTimer();
    this.loadInsight();
  }

  private clearEvidence(): void {
    const current = DrillSession.current();
    DrillSession.apply({
      routeId: current.routeId,
      taskId: current.taskId,
      profile: current.profile,
      clock: current.clock,
      evidence: null,
      message: current.message
    });
    this.drillEvidence = null;
    this.focusDoc = null;
    this.redraw();
  }

  private startDrillTimer(): void {
    this.stopDrillTimer();
    this.drillTickAt = Date.now();
    this.drillTimer = setInterval(() => {
      const now = Date.now();
      const wall = (now - this.drillTickAt) / 1000;
      this.drillTickAt = now;
      const duration = this.drillProfile === null ? 0 : this.drillProfile.duration_s;
      const next = drillTick(DrillSession.getClock(), wall, duration);
      DrillSession.setClock(next);
      this.drillSeconds = next.seconds;
      this.drillPlaying = next.playing;
      if (!next.playing) {
        this.stopDrillTimer();
      }
      this.redraw();
    }, 100);
  }

  private stopDrillTimer(): void {
    if (this.drillTimer >= 0) {
      clearInterval(this.drillTimer);
      this.drillTimer = -1;
    }
  }

  private rehearsalStatus(): string {
    const profile = this.drillProfile;
    if (profile === null) {
      return '';
    }
    const sample = sampleDrill(profile, this.drillSeconds);
    let place = '坐标不在 ENU 草图内';
    if (profile.frame === 'ENU' && sample.point !== null) {
      place = 'E ' + oneDecimal(sample.point[0]) + ' / N ' + oneDecimal(sample.point[1]) + ' m';
    }
    return rehearsalClock(sample.at) + '  +' + elapsedLabel(this.drillSeconds) + '  ·  航段 ' +
      String(sample.index + 1) + '  ·  ' + place + '  ·  ' + oneDecimal(sample.fraction * 100) + '%';
  }

  @Builder
  rateButton(rate: number) {
    Button(String(rate) + '×')
      .height(30)
      .fontSize(12)
      .backgroundColor(this.drillRate === rate ? '#0B6E4F' : '#355C7D')
      .onClick(() => {
        this.setDrillRate(rate);
      })
  }

  @Builder
  drillPanel() {
    Column() {
      Row() {
        Text('航线时序')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#10231E')
        Text('规划演练 · 未下发')
          .fontSize(12)
          .fontColor('#7A4E00')
          .margin({ left: 8 })
        Text('仿真')
          .fontSize(12)
          .fontColor('#0B6E4F')
          .margin({ left: 8 })
      }
      .width('100%')
      Text('不是实时遥测，也不会下发。')
        .width('100%')
        .fontSize(11)
        .fontColor('#52655E')
      if (this.drillProfile === null) {
        Text(this.drillMessage.length === 0 ? '正在读取规划演练…' : this.drillMessage)
          .width('100%')
          .fontSize(12)
          .fontColor('#52655E')
          .margin({ top: 6 })
      } else {
        Text(this.drillProfile.timing_source)
          .width('100%')
          .fontSize(11)
          .fontColor('#52655E')
          .margin({ top: 4 })
        Text(this.drillProfile.limitation)
          .width('100%')
          .fontSize(11)
          .fontColor('#52655E')
          .margin({ top: 2 })
        if (this.drillNotice.length > 0) {
          Text(this.drillNotice)
            .width('100%')
            .fontSize(11)
            .fontColor('#7A4E00')
            .margin({ top: 2 })
        }
        Text(this.rehearsalStatus())
          .width('100%')
          .fontSize(12)
          .fontColor('#10231E')
          .margin({ top: 4 })
        Row({ space: 6 }) {
          Button(this.drillPlaying ? '暂停' : '播放')
            .height(30)
            .fontSize(12)
            .backgroundColor('#0B6E4F')
            .onClick(() => {
              this.toggleDrill();
            })
          Button('重置')
            .height(30)
            .fontSize(12)
            .backgroundColor('#355C7D')
            .onClick(() => {
              this.resetDrill();
            })
          this.rateButton(1)
          this.rateButton(10)
          this.rateButton(30)
          this.rateButton(60)
        }
        .width('100%')
        .margin({ top: 6 })
        Slider({
          value: this.drillSeconds,
          min: 0,
          max: this.drillProfile.duration_s,
          step: 0.1,
          style: SliderStyle.OutSet
        })
          .width('100%')
          .margin({ top: 4 })
          .onChange((value: number, _mode: SliderChangeMode) => {
            this.scrubDrill(value);
          })
        Text('起飞 ' + rehearsalClock(this.drillProfile.departure_at) + '  ·  预计到达 ' +
          rehearsalClock(this.drillProfile.arrival_at))
          .width('100%')
          .fontSize(11)
          .fontColor('#31433D')
          .margin({ top: 4 })
        if (this.drillHttp) {
          TextInput({ text: this.speedDraft, placeholder: '演练地速覆盖值 m/s，空则用保存结果' })
            .width('100%')
            .height(36)
            .margin({ top: 6 })
            .onChange((value: string) => {
              this.speedDraft = value;
              this.commitSpeed(value);
            })
        } else {
          Text('示例样例使用文件中的时刻，手机端不重算地速。')
            .width('100%')
            .fontSize(11)
            .fontColor('#52655E')
            .margin({ top: 4 })
        }
        if (this.drillEvidence !== null) {
          Text('航点 ' + String(this.drillEvidence.waypoint) + ' · 直连核对')
            .width('100%')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor('#10231E')
            .margin({ top: 6 })
          Text(this.drillEvidence.reason)
            .width('100%')
            .fontSize(11)
            .fontColor('#31433D')
            .margin({ top: 2 })
          Text(this.drillEvidence.basis)
            .width('100%')
            .fontSize(11)
            .fontColor('#52655E')
            .margin({ top: 2 })
          Text('蓝线：原折线段。虚线：直连假设。本期不画建筑范围。')
            .width('100%')
            .fontSize(11)
            .fontColor('#52655E')
            .margin({ top: 2 })
          Button('清除航点定位')
            .height(30)
            .fontSize(12)
            .margin({ top: 4 })
            .backgroundColor('#59666F')
            .onClick(() => {
              this.clearEvidence();
            })
        }
        Scroll() {
          Column() {
            ForEach(this.drillProfile.waypoint_times, (row: WaypointTime) => {
              Row() {
                Text('航点 ' + String(row.waypoint) + '  +' + elapsedLabel(row.elapsed_s) + '  ' +
                  rehearsalClock(row.at))
                  .layoutWeight(1)
                  .fontSize(11)
                  .fontColor('#31433D')
                Button('定位航点 ' + String(row.waypoint))
                  .height(28)
                  .fontSize(11)
                  .backgroundColor('#355C7D')
                  .onClick(() => {
                    this.locateWaypoint(row.waypoint);
                  })
              }
              .width('100%')
              .margin({ top: 4 })
            }, (row: WaypointTime) => String(row.waypoint))
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .height(96)
        .margin({ top: 6 })
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .padding(10)
    .margin({ left: 12, right: 12, top: 6 })
    .backgroundColor('#F0F7F3')
    .border({ width: 1, color: '#D5E0DA' })
    .borderRadius(10)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  layerButton(title: string, key: string) {
    Button(title)
      .height(32)
      .fontSize(12)
      .fontColor((key === 'obstacles' && this.showObstacles) || (key === 'zones' && this.showZones) ||
        (key === 'sites' && this.showSites) || (key === 'routes' && this.showRoutes) ||
        (key === 'labels' && this.showLabels) ? '#FFFFFF' : '#31433D')
      .backgroundColor((key === 'obstacles' && this.showObstacles) || (key === 'zones' && this.showZones) ||
        (key === 'sites' && this.showSites) || (key === 'routes' && this.showRoutes) ||
        (key === 'labels' && this.showLabels) ? '#355C7D' : '#E6FFFFFF')
      .onClick(() => {
        if (key === 'obstacles') {
          this.showObstacles = !this.showObstacles;
        } else if (key === 'zones') {
          this.showZones = !this.showZones;
        } else if (key === 'sites') {
          this.showSites = !this.showSites;
        } else if (key === 'routes') {
          this.showRoutes = !this.showRoutes;
        } else {
          this.showLabels = !this.showLabels;
        }
        this.redraw();
      })
  }

  build() {
    Stack() {
      Drone3DBackground({ scrimColor: '#5907121C' })
      Column() {
        TopBar({ title: this.pickTarget.length > 0 ? '地图选点' : '空域与航线地图', showBack: true })
        if (this.errorText.length > 0) {
          Text(this.errorText)
            .fontSize(12)
            .fontColor('#B42318')
            .backgroundColor('#E6FFF0F0')
            .padding({ left: 16, right: 16, top: 4, bottom: 4 })
        }
        Text(this.summary + ' · 拖动平移，双指缩放')
          .fontSize(12)
          .fontColor('#E4F2F7')
          .padding({ left: 16, right: 16, top: 6, bottom: 6 })
        Scroll() {
          Row({ space: 6 }) {
            this.layerButton('障碍', 'obstacles')
            this.layerButton('禁飞区', 'zones')
            this.layerButton('备降点', 'sites')
            this.layerButton('航线', 'routes')
            this.layerButton('标注', 'labels')
          }
          .padding({ left: 12, right: 12 })
        }
        .width('100%')
        .height(40)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        Canvas(this.context)
          .width('100%')
          .layoutWeight(1)
          .backgroundColor('#D9E7EEEA')
          .onReady(() => {
            this.ready = true;
            this.fit();
            this.redraw();
          })
          .onAreaChange((_old: Area, area: Area) => {
            this.viewW = lengthPx(area.width);
            this.viewH = lengthPx(area.height);
            this.fit();
            this.redraw();
          })
          .gesture(
            GestureGroup(GestureMode.Parallel,
              TapGesture()
                .onAction((event: GestureEvent) => {
                  this.handleTap(event);
                }),
              PanGesture({ fingers: 1 })
                .onActionStart(() => {
                  this.panCamX = this.camX;
                  this.panCamY = this.camY;
                })
                .onActionUpdate((event: GestureEvent) => {
                  this.camX = this.panCamX - event.offsetX / this.mapScale;
                  this.camY = this.panCamY + event.offsetY / this.mapScale;
                  this.redraw();
                }),
              PinchGesture({ fingers: 2 })
                .onActionStart(() => {
                  this.pinchBase = this.mapScale;
                })
                .onActionUpdate((event: GestureEvent) => {
                  const next = this.pinchBase * event.scale;
                  if (next >= 0.005 && next <= 8) {
                    this.mapScale = next;
                    this.redraw();
                  }
                })
            )
          )
        Scroll() {
          Row({ space: 6 }) {
            if (this.sceneDoc !== null) {
              ForEach(this.sceneDoc.restriction_zones, (zone: GeoPolygon) => {
                Button(zone.id + (this.isActive(zone.id) ? ' · 生效' : ''))
                  .height(30)
                  .fontSize(11)
                  .backgroundColor(this.selectedZoneId === zone.id ? '#B42318' : '#59666F')
                  .onClick(() => {
                    this.selectZone(zone);
                  })
              }, (zone: GeoPolygon) => zone.id)
              ForEach(this.sceneDoc.landing_sites, (site: LandingSite) => {
                Button(site.site_id)
                  .height(30)
                  .fontSize(11)
                  .backgroundColor(this.selectedSiteId === site.site_id ? '#0B6E4F' : '#59666F')
                  .onClick(() => {
                    this.selectSite(site);
                  })
              }, (site: LandingSite) => site.site_id)
            }
            ForEach(this.routes, (route: RouteRecord) => {
              Button(route.plan_version + ' · ' + (route.found ? '有航线' : '无解'))
                .height(30)
                .fontSize(11)
                .backgroundColor(this.selectedRouteId === route.route_id ? '#0B6E4F' : '#59666F')
                .onClick(() => {
                  this.routeDoc = route;
                  this.selectedRouteId = route.route_id;
                  this.detailText = route.route_id + ' · ' + route.algorithm + '\n长度：' + showNumber(route.length_m) +
                    ' m\n快照：' + route.snapshot_id + '\n余量：' + route.margin_status + '；' + route.margin_detail;
                  this.redraw();
                  this.loadInsight();
                })
            }, (route: RouteRecord) => route.route_id)
          }
          .padding({ left: 12, right: 12 })
        }
        .width('100%')
        .height(38)
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        if (this.pickTarget.length === 0) {
          this.drillPanel()
        }
        Text(this.detailText)
          .width('100%')
          .maxLines(4)
          .fontSize(11)
          .lineHeight(16)
          .fontColor('#E4F2F7')
          .backgroundColor('#CC0B1A26')
          .padding({ left: 16, right: 16, top: 6, bottom: 6 })
        Row({ space: 8 }) {
          Button('缩小')
            .height(34)
            .backgroundColor('#355C7D')
            .onClick(() => {
              this.zoom(0.8);
            })
          Button('放大')
            .height(34)
            .backgroundColor('#355C7D')
            .onClick(() => {
              this.zoom(1.25);
            })
          Button('全览')
            .height(34)
            .backgroundColor('#355C7D')
            .onClick(() => {
              this.fit();
              this.redraw();
            })
          if (this.previewDoc !== null) {
            Button('清除预览')
              .height(34)
              .backgroundColor('#6D28D9')
              .onClick(() => {
                this.previewDoc = null;
                MapBridge.setPreview(null);
                this.loadInsight();
                this.redraw();
              })
          }
          if (this.pickTarget.length > 0) {
            Button('确认选点并返回')
              .height(34)
              .backgroundColor('#0B6E4F')
              .enabled(this.hasPick)
              .onClick(() => {
                MapBridge.setPick(this.pickTarget, this.pickedX, this.pickedY);
                router.back();
              })
          }
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 6, bottom: 10 })
        .backgroundColor('#CC0B1A26')
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
  }
}

function oneDecimal(value: number): string {
  const scaled = Math.round(value * 10) / 10;
  const text = String(scaled);
  return text.indexOf('.') < 0 ? text + '.0' : text;
}

function lengthPx(value: Length): number {
  if (typeof value === 'number' && Number.isFinite(value)) {
    return value;
  }
  if (typeof value === 'string') {
    const parsed = Number(value);
    if (Number.isFinite(parsed)) {
      return parsed;
    }
  }
  return 1;
}
