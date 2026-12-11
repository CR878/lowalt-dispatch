import { readdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

function assert(condition: boolean, message: string): void {
  if (!condition) {
    throw new Error(message);
  }
}

const root = dirname(fileURLToPath(import.meta.url));
const ets = join(root, '../entry/src/main/ets');

function text(rel: string): string {
  return readFileSync(join(ets, rel), 'utf8');
}

const tokens = text('theme/DesignTokens.ets');
const requiredTokens = [
  '#F3F6FA', '#FFFFFF', '#E7EBF1', '#0B0F14', '#5B6573', '#E6FF3B', '#D3F11F', '#34C759'
];
for (let i = 0; i < requiredTokens.length; i++) {
  assert(tokens.includes(requiredTokens[i]), 'missing token ' + requiredTokens[i]);
}
assert(tokens.includes('touchMin: number = 44'), 'touch target 44');
assert(tokens.includes('typeCaption: number = 11'), 'caption 11');

const mapPage = text('pages/MapPage.ets');
assert(!mapPage.includes('Drone3DBackground'), 'map page does not mount the decorative 3d background');
assert(!mapPage.includes('#E7EEEA'), 'map page does not use the gray ENU canvas as the main view');
assert(!mapPage.includes('显示锚点叠加 · 非测绘配准'), 'anchor jargon removed from the map page');
assert(!mapPage.includes('离线底图 · 演示用'), 'offline demo tag removed from the map page');
assert(!mapPage.includes('规划演练 · 未下发'), 'rehearsal banner removed from the map page');
assert(!mapPage.includes('不是实时遥测，也不会下发。'), 'rehearsal honesty sentence removed');
assert(mapPage.includes('drillDetailOpen: boolean = false'), 'drill details start collapsed');
assert(mapPage.includes('.height(160)'), 'expanded waypoint list uses a fixed viewport');
assert(!mapPage.includes('padding({ bottom: 96 })'), 'waypoint list does not pad an already full viewport');
assert(mapPage.includes('障碍 '), 'map summary keeps an obstacle label');
assert(mapPage.includes('禁飞区 '), 'map summary keeps a zone label');
assert(mapPage.includes('备降点 '), 'map summary keeps a landing-site label');
assert(mapPage.includes("'T-20261109-001'"), 'map opens the local example route');
assert(!mapPage.includes('暂无可演练的航线'), 'missing route does not show a broken prompt');
assert(!mapPage.includes('几何类型：'), 'zone detail does not show the raw kind');
assert(mapPage.includes('当前没有生效'), 'zone detail uses plain status');
assert(!mapPage.includes('未点名生效'), 'zone detail drops the snapshot jargon');
assert(!mapPage.includes("place = 'E '"), 'timeline drops east/north coordinates');
assert(mapPage.includes('当前为离线底图，请到示意页选点'), 'unregistered pick fallback copy');
assert(mapPage.includes('© OpenStreetMap contributors'), 'street credit remains');
assert(mapPage.includes('© EOX'), 'satellite credit remains');
assert(mapPage.includes('pages/EnuSketchPage'), 'sketch entry');
assert(mapPage.includes('GeoMapView'), 'P0 map view');
assert(mapPage.includes('WebGeoMap'), 'P1 web map');
assert(mapPage.includes('EnuSketchCanvas'), 'P2 offline canvas');
assert(mapPage.includes('height(touchMin)'), 'drill controls use the 44vp hit area');
assert(!mapPage.includes('dispatch_enabled: true'), 'map page does not enable dispatch');
assert(!mapPage.includes('operationally_approved: true'), 'map page does not approve operations');

const sketch = text('pages/EnuSketchPage.ets');
assert(!sketch.includes('局部 ENU 示意 · 非地理底图'), 'sketch page drops the ENU honesty label');
assert(sketch.includes('示意画布，不是街道地图。'), 'sketch page keeps a plain note');
assert(sketch.includes('showBasemap: false'), 'sketch page is the secondary canvas');
assert(sketch.includes('北 +Y · ENU 米') === false, 'north label lives in the canvas, not duplicated as a page title');

const canvas = text('view/EnuSketchCanvas.ets');
assert(canvas.includes("fillText('北'"), 'sketch canvas keeps a north label');
assert(!canvas.includes('ENU 米'), 'sketch canvas drops the ENU axis caption');
assert(canvas.includes('geomap/street.png'), 'offline street image');
assert(canvas.includes('geomap/satellite.jpg'), 'offline satellite image');
assert(canvas.includes("showBasemap ? '#00000000' : mapCanvas"), 'gray fill only in sketch mode');

const geo = text('view/GeoMapView.ets');
const kitImport = '@kit.' + 'MapKit';
assert(geo.includes(kitImport), 'P0 imports the system map kit');
assert(geo.includes('convertCoordinateSync'), 'P0 converts WGS84 and GCJ-02');
assert(geo.includes("emitTier('p0-fail')"), 'P0 can fail closed');
assert(geo.includes('5000'), 'P0 blank timeout');

const web = text('view/WebGeoMap.ets');
assert(web.includes("emitTier('p1-fail')"), 'P1 can fail closed');
assert(web.includes('geomap/map.html'), 'P1 loads the local map page');
assert(!web.includes('Drone3DBackground'), 'web map is not the drone background');

const enu = text('common/EnuGeo.ets');
assert(enu.includes('121.4737') && enu.includes('31.2304'), 'shared anchor constants');
assert(!enu.includes('113.9') && !enu.includes('22.5'), 'anchor is not rewritten to shenzhen bay');

const index = text('pages/Index.ets');
assert(index.includes('borderRadius(24)'), 'home entries are rounded cards');
assert(!index.includes('borderRadius(36)'), 'home entries are no longer the old pill radius');
assert(index.includes('街道与卫星'), 'home map entry uses plain copy');
assert(index.includes('仿真演示'), 'home keeps the single demo label');
assert(index.includes('pages/MapPage'), 'map entry opens the scene map');
assert(index.includes('pages/ShenzhenPage'), 'shenzhen entry opens its page');
assert(index.includes("url: 'pages/AgentPage'"), 'home opens the dispatch assistant');
assert(index.includes('调度助手'), 'home names the dispatch assistant');
assert(index.includes("art: 'agent'"), 'assistant entry uses the home card');
assert(index.includes("kind: 'agent'"), 'assistant entry uses a line icon');
assert(index.includes("backgroundColor('#F3F6FA')"), 'assistant entry art sits on a light gray panel');
assert(!index.includes('不可用'), 'home has no unavailable badge');
assert(!index.includes('FlySafe'), 'home drops the flysafe entry');
assert(!index.includes('一期 · 鸿蒙'), 'home drops the phase badge');
assert(!index.includes('fontSize(9)') && !index.includes('fontSize(10)'), 'home page drops 9/10 vp type');

const settings = text('pages/SettingsPage.ets');
assert(settings.includes('sourceChanged'), 'saving settings can keep the current local tasks');
assert(settings.includes('previous.mode !== settings.mode'), 'task source reloads only when the mode changes');
assert(settings.includes('previous.apiBase !== settings.apiBase'), 'task source reloads when the API address changes');

const detail = text('pages/TaskDetailPage.ets');
assert(detail.includes("url: 'pages/MapPage'"), '在地图看 still opens MapPage');
assert(detail.includes(".height(44)"), 'detail actions use a 44vp hit area');
assert(detail.includes('#E7EBF1'), '在地图看 uses the hairline card border');

const agent = text('pages/AgentPage.ets');
assert(agent.includes("url: 'pages/MapPage'"), 'assistant preview still opens MapPage');
assert(agent.includes('工具执行记录'), 'assistant shows tool activity');
assert(agent.includes('航线规划过程'), 'assistant shows planning progress when an intake returns');
assert(agent.includes('没有保存阶段记录'), 'missing planning stages stay explicit');
assert(agent.includes('在地图看这条航线'), 'intake route can open the map');
assert(!agent.includes('这里不把经纬度画上去'), 'intake route is no longer described as undrawable');
assert(!agent.includes('JSON.stringify({ arguments'), 'assistant does not dump raw tool JSON');
assert(!agent.includes('尚无 WGS84') && !agent.includes('不进入 M3') && !agent.includes('turn_id') && !agent.includes('REV '),
  'assistant hides internal field names');
assert(!agent.includes('#355C7D') && !agent.includes('#0B6E4F') && !agent.includes('#82908A') &&
  !agent.includes('#B54708') && !agent.includes('#FFF8E8') && !agent.includes('#F0F7F3'),
  'assistant drops the old button colors');
assert(!agent.includes('dispatch_enabled=false'), 'assistant does not show the dispatch field name');
assert(!agent.includes('助手服务未连接'), 'assistant does not show a failed-connection banner');
assert(!agent.includes('助手没连上'), 'assistant does not keep the offline failure sentence');
assert(!agent.includes('能力清单加载中'), 'assistant does not stay on a loading list');
assert(!agent.includes('尚未接入'), 'assistant does not list missing capabilities');
assert(!agent.includes('fontSize(9)') && !agent.includes('fontSize(10)'), 'assistant drops 9/10 vp type');

const topBar = text('view/TopBar.ets');
assert(!topBar.includes('Banner('), 'top bar does not mount the mock banner');
assert(!topBar.includes('ENU示意'), 'sketch entry is not labeled ENU');
assert(topBar.includes('示意'), 'sketch entry remains');

function walkEts(dir, found) {
  for (const name of readdirSync(dir)) {
    const full = join(dir, name);
    let nested = [];
    try {
      nested = readdirSync(full);
    } catch (_err) {
      if (name.endsWith('.ets')) {
        found.push(full);
      }
      continue;
    }
    if (nested.length >= 0) {
      walkEts(full, found);
    }
  }
}

const etsFiles = [];
walkEts(ets, etsFiles);
let demoLabels = 0;
for (let i = 0; i < etsFiles.length; i++) {
  const body = readFileSync(etsFiles[i], 'utf8');
  const hits = body.split('仿真演示').length - 1;
  demoLabels += hits;
  assert(!body.includes('MOCK'), 'no MOCK label in ' + etsFiles[i]);
}
assert(demoLabels === 1, 'the app keeps one 仿真演示 label');

const pages = readFileSync(join(root, '../entry/src/main/resources/base/profile/main_pages.json'), 'utf8');
assert(pages.includes('pages/EnuSketchPage'), 'ENU page is registered');

console.log('map visual tests passed');
