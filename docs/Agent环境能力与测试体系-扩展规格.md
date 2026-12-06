# Agent 环境能力与测试体系 · 扩展规格（v1）

> 配套：
> - `docs/航线环境因素全覆盖-实施提示词.md`（v3，环境判定引擎怎么建）
> - `docs/真实跑通验收-执行提示词.md`（v1.2，怎么验它真跑通了）
>
> 本文件解决第三个问题：**能力建好之后，agent 怎么把它用对，测试怎么保证它一直对。**
> 项目根：`D:/Desktop/HuaweiICT`。写于 2026-11-22。

---

## 0. 一句话目标

现在的 agent 会调 `get_weather_forecast` 取**单点**天气，然后用人话说"天气还可以"。这有三层问题：

1. **粒度错**：单点 ≠ 航线。端点晴、中段雷暴，它看不出来。
2. **责任错**：它给的是"描述"，不是"带依据的判定"。用户问"能飞吗"，它没有一个可核对的结构化结论。
3. **披露错**：它不知道自己要报"哪些没查"，于是永远只说查到的部分。

本文件把 agent 从"天气播报员"改成"**会自报缺口的判定员**"，并给测试一套能持续守住这条线的机制。

---

## 1. 现有基线（改动前必须核对，别假设）

| 项 | 现状 | 位置 |
|---|---|---|
| 工具注册 | `Toolset.SPECS` 字典：`name -> (描述, pydantic schema)`，共 **14 个** | `services/assistant/tools.py:284-338` |
| 工具分发 | `Toolset.execute()`，按 `name` 取 `SPECS`，`getattr(self, name)(validated)` | `tools.py:353-380` |
| turn 级缓存 | 除 `create_task_intake`/`update_task_draft`/`get_flight_status`/`get_task_status` 外都缓存 | `tools.py:362-372` |
| 系统提示词 | 单段 f-string，硬写在 `_model()` 里 | `engine.py:515-537` |
| 富界面 | 5 种块：`metrics`/`chart`/`table`/`timeline`/`route`，`Presentation.version = Literal[1]` | `presentation.py:79-82` |
| 富界面构建 | `build_presentation(question, results)` 按工具结果拼块 | `presentation.py:88+` |
| 图表约定 | 提示词里要求模型直接输出 ```chart JSON 代码块 | `engine.py:521` |
| 单点天气工具 | `get_weather_forecast`（温度/湿度/风速/阵风/降水/能见度） | `tools.py:322-326` |
| 工具调用上限 | 提示词写"每次最多调用 3 个" | `engine.py:536` |

**结论**：agent 侧现在没有任何"整条航线环境判定"的能力，也没有"披露缺口"的机制。这两个是本文件要补的核心。

---

# 第一部分 · Agent 能力扩展

## 2. 设计原则（写进代码注释，也写进系统提示词）

1. **判定必须有结构。** 不许用自然语言代替 `verdict`。"应该可以飞"不是结论，`blocked@segment 8` 才是。
2. **不知道必须说出来。** 每次环境类回答都必须带 `gaps`，哪怕只有一条"垂直净空未判定"。
3. **工具失败不是沉默的理由。** 拿不到数据就说"拿不到"，不许用常识补。
4. **改参数必须重算。** 起飞时刻、载荷、机型、起终点任一变化，旧结论立即作废。
5. **不背书。** 永远不说"可以飞"，只说"几何可行 / 环境判定为 X / 仍需人工核对 Y"。

---

## 3. 新增 6 个工具

全部加进 `Toolset.SPECS`，并实现同名方法。**工具描述要写成"什么时候必须调、什么时候不许调"**，因为模型是靠描述选工具的。

### 3.1 `assess_route_environment`（核心）

```python
class EnvQuery(BaseModel):
    model_config = ConfigDict(extra="forbid", allow_inf_nan=False)
    origin: tuple[float, float]          # (lng, lat)
    destination: tuple[float, float]
    scheduled_for: str | None = None     # 带时区 ISO；缺省=当前时刻
    payload_kg: float | None = Field(default=None, ge=0, le=1000)
    vehicle_key: str | None = None
    altitude_agl_m: float = Field(default=120.0, gt=0, le=500)

SPECS["assess_route_environment"] = (
    "对整条航线做环境判定：沿航线等弧长采样、按预计到达时刻取模式预报，"
    "返回 verdict（pass/degraded/blocked/unknown）、逐因素矩阵、缺口清单和来源时间。"
    "用户问'这条线能不能飞''中间天气怎么样''有什么风险'时必须先调用本工具；"
    "只回答了端点、没有整条航线的结论，视为未完成。"
    "不得用 get_weather_forecast 代替本工具回答航线级问题。",
    EnvQuery,
)
```

返回结构（与 v3 文档 §13 一致，减少一套数据结构）：

```python
{
  "status": "ok" | "partial" | "unavailable",
  "verdict": "pass" | "degraded" | "blocked" | "unknown",
  "verdict_reason": str,
  "coverage": {...},
  "factors": [...],           # 24 项，含 status/source/threshold_source
  "constraints": {...},
  "gaps": [...],
  "honesty": {...},
  "provenance": {...},
  "dispatch_enabled": False,
  "operationally_approved": False,
  "evidence_id": "env-<sha12>"     # 新增：供回复引用
}
```

**失败行为**：

| 情况 | 返回 | 模型应说 |
|---|---|---|
| 气象全不可用 | `status=unavailable, verdict=unknown` | "气象服务不可达，未做环境判定" |
| 只有部分点取到 | `status=partial` | "24 点里 6 点缺报，结论覆盖不全" |
| 阈值全 null | `verdict=degraded` + gaps | "没有来源明确的阈值，只能给风险项不能判禁飞" |
| 起终点非法 | 抛 `ValueError`（上层转 422） | 追问坐标 |

### 3.2 `explain_verdict`

```python
class VerdictQuery(BaseModel):
    evidence_id: str = Field(pattern=r"^env-[0-9a-f]{12}$")

SPECS["explain_verdict"] = (
    "解释一个已有环境判定的由来：哪一段、哪个因素、阈值来自哪里、为什么是这个 verdict。"
    "只能解释 evidence_id 对应的既有结果，不得重新计算或改动结论。"
    "用户问'为什么判定为 blocked/degraded''哪一段有问题'时调用。",
    VerdictQuery,
)
```

返回：

```python
{
  "evidence_id": "env-3f9a2c1b7d40",
  "verdict": "blocked",
  "drivers": [
    {"factor": "precipitation_max", "segment_index": 8, "value": 4.2, "unit": "mm/h",
     "threshold": 0.5, "threshold_source": "operation_standard: <文件> §x.y",
     "why": "该段降水超过运行标准阈值"}
  ],
  "not_the_reason": ["wind_cross_120m", "visibility_min"],   # 明确排除干扰项
  "gaps": [...]
}
```

`not_the_reason` 这一栏是刻意设计的：用户经常归因错误（"是不是风太大？"），工具要能明确说"不是"。

### 3.3 `list_environment_gaps`

```python
class GapsQuery(BaseModel):
    evidence_id: str | None = None

SPECS["list_environment_gaps"] = (
    "列出当前环境判定里'没有判定'的项目及原因、以及补什么才能判定。"
    "用户问'还有什么没考虑''你确定吗''有没有漏掉什么'时调用。"
    "回答里必须逐条转述，不得概括成'基本都覆盖了'。",
    GapsQuery,
)
```

返回按"能不能补"分组：

```python
{
  "gaps": [
    {"factor": "cloud_base_height", "why": "...", "to_close": "...", "closable_in_project": False},
    {"factor": "vehicle_wind_limit", "why": "厂家目录未提供", "to_close": "补规格", "closable_in_project": True}
  ],
  "count_by_reason": {"data_missing": 3, "no_model": 4, "manual_required": 2},
  "statement": "共 9 项未判定，其中 3 项可由本项目的资料补齐，6 项需外部数据或人工核对。"
}
```

### 3.4 `compare_departure_times`

```python
class TimeWindowQuery(BaseModel):
    origin: tuple[float, float]
    destination: tuple[float, float]
    window_start: str                    # 带时区
    window_hours: int = Field(default=6, ge=1, le=24)
    step_minutes: int = Field(default=60, ge=30, le=180)

SPECS["compare_departure_times"] = (
    "比较同一条航线在不同起飞时刻的环境结论，回答'晚点起飞会不会好一点'。"
    "只在用户明确提出改时间、或当前 verdict 为 blocked 且用户问'什么时候能飞'时调用。"
    "不得据此推荐'最佳起飞时间'——只能给出各时刻的判定与差异，选择权在用户。",
    TimeWindowQuery,
)
```

返回：

```python
{
  "options": [
    {"scheduled_for": "2026-11-22T20:00:00+08:00", "verdict": "blocked", "reason": "..."},
    {"scheduled_for": "2026-11-22T21:00:00+08:00", "verdict": "degraded", "reason": "..."}
  ],
  "no_improvement": False,
  "statement": "6 个时刻中 4 个 blocked、2 个 degraded；没有出现 pass。",
  "caveat": "预报时效与模式误差未量化；时间窗内天气演变不代表实际飞行时段。"
}
```

**硬规则**：即使 6 个时刻里有一个 `pass`，也只能说"该时刻判定为 pass"，**不许**说"建议 21 点起飞"。

### 3.5 `check_landing_sites`（P5 之后启用）

```python
class LandingQuery(BaseModel):
    origin: tuple[float, float]
    destination: tuple[float, float]

SPECS["check_landing_sites"] = (
    "检查航线两侧的备降点几何可达性。无备降点数据时返回 unavailable，"
    "不得据此判断'不能飞'，只能说明'该项未判定'。"
    "用户问'出问题能落哪''有没有备降'时调用。",
    LandingQuery,
)
```

### 3.6 `audit_route_provenance`

```python
class ProvenanceQuery(BaseModel):
    evidence_id: str | None = None

SPECS["audit_route_provenance"] = (
    "返回结论的数据血统：障碍快照 id 与抓取时间、气象模型与抓取时间、"
    "投影方式、建筑高度已知比例、数据分级。用户问'数据哪来的''是不是实时'时调用。",
    ProvenanceQuery,
)
```

返回必须能一眼看出"新鲜度"：

```python
{
  "obstacle": {"snapshot_id": "...", "fetched_at": "...", "age_hours": 3.2, "source": "..."},
  "weather": {"model": "ecmwf_ifs025", "fetched_at": "...", "age_minutes": 4},
  "geometry": {"height_known_ratio": 0.0358, "projection": "..."},
  "grades": {"geometry": "A", "height": "B", "forecast": "A"},
  "statement": "障碍物快照 3.2 小时前抓取，气象 4 分钟前；96.42% 建筑无高度。"
}
```

### 3.7 工具选择决策树（写进系统提示词）

```
用户问"能飞吗 / 有风险吗 / 天气怎么样 / 中间会不会下雨"
  → assess_route_environment（必须）
  → 若 verdict != pass：explain_verdict
  → 若用户追问"还漏了什么"：list_environment_gaps

用户问"晚点飞是不是好点 / 什么时候合适"
  → compare_departure_times（不得直接推荐时刻）

用户问"数据哪来的 / 是不是实时 / 准不准"
  → audit_route_provenance

用户只问某个坐标此刻天气（不涉及航线）
  → get_weather_forecast（单点，允许）

用户问"能落哪 / 备降"
  → check_landing_sites
```

---

## 4. 系统提示词增补（插到 `engine.py:537` 之前）

现有提示词已经很长，**不要重写**，只追加下面这一段，并把"每次最多调用 3 个"改成 5：

```text
【环境判定规则 · 必须遵守】
涉及"航线能不能飞 / 有没有风险 / 中间天气"时，必须先调 assess_route_environment。
只查了端点天气就回答航线问题，视为未完成。
回答环境类问题必须同时给出三样：verdict（原词，不要翻译成"可以/不可以"）、
触发它的具体因素与航段、以及 gaps 的数量与首条内容。
没有 gaps 字段就说明工具没返回，此时不得自行断言"已充分考虑"。
用户问"能不能飞"时，禁止回答"可以飞/没问题/安全"；正确表述是
"几何可行；环境判定为 degraded；另有 9 项未判定，见缺口清单；不构成飞行批准"。
工具返回 status=unavailable 时，直接说明"该项数据不可用"，不得用常识补充。
用户改了起飞时刻、载荷、机型或起终点后，之前的判定作废，必须重新调用工具。
compare_departure_times 只能给各时刻的判定对比，不得推荐"最佳起飞时间"。
explain_verdict 只能解释已有的 evidence_id，不得重新计算。
涉及法规/空域时，明确"未接入 NOTAM/UOM，需人工核对"，不得引用记忆中的条款号。
每次最多调用 5 个工具；同一工具同一参数不要重复调用。
```

---

## 5. 回复前自检（代码兜底，不依赖模型自觉）

新增 `services/assistant/honesty.py`：

```python
FORBIDDEN_PHRASES = (
    "已充分考虑", "万无一失", "基本安全", "应该没问题", "符合所有要求",
    "绝对安全", "可以放心飞", "已通过所有检查",
)

def verify_response_honesty(
    reply: str,
    results: dict[str, dict],
    *,
    asked_flight_feasibility: bool,
) -> list[str]:
    """返回违规项列表；为空才算通过。

    检查项：
    1. 若本轮调用过 assess_route_environment 且 verdict != pass，
       回复里必须出现 verdict 原词（pass/degraded/blocked/unknown 之一）。
    2. 若调用了 assess_route_environment，回复必须提到"未判定"或 gaps 数量。
    3. 用户问"能不能飞"时，回复不得以"可以/没问题/安全"作为结论句。
    4. 不得出现 FORBIDDEN_PHRASES。
    5. 回复里出现 mm/h、m/s、Wh 等带单位数字时，必须能在 results 里找到同值，
       否则判为"无来源数字"。
    """
```

接在 `_model()` 拿到最终回复之后：

```python
violations = verify_response_honesty(reply, tools.results, asked_flight_feasibility=turn.asks_feasibility)
if violations:
    # 不直接返回违规回复：追加一段强制披露，并记审计
    reply = reply.rstrip() + "\n\n" + _forced_disclosure(tools.results)
    audit_log.warning("honesty_violation", violations=violations, turn=turn.id)
```

`_forced_disclosure()` 从 `results` 里拼一句：

> 补充：本轮环境判定为 `degraded`，另有 9 项未判定（云底高、垂直净空、备降可达等），详见缺口清单。本回复不构成飞行批准。

**为什么不在提示词里解决**：提示词是概率性的，`verify_response_honesty` 是确定性的。两者都要。

---

## 6. 新增 3 种富界面块

现有 5 种块（`metrics`/`chart`/`table`/`timeline`/`route`）表达不了"逐因素状态"和"缺口清单"。

### 6.1 `env_matrix`

```python
class EnvFactor(Contract):
    id: str = Field(max_length=64)
    name: str = Field(max_length=40)
    status: Literal["modeled", "threshold_only", "not_evaluated", "unavailable"]
    value: float | str | None = None
    unit: str = Field(default="", max_length=16)
    threshold: float | None = None
    threshold_source: str | None = Field(default=None, max_length=200)
    effect: Literal["hard", "soft", "info"] = "info"
    segment_index: int | None = Field(default=None, ge=0)
    reason: str = Field(default="", max_length=300)


class EnvMatrixBlock(Block):
    type: Literal["env_matrix"] = "env_matrix"
    verdict: Literal["pass", "degraded", "blocked", "unknown"]
    verdict_reason: str = Field(max_length=400)
    factors: list[EnvFactor] = Field(min_length=1, max_length=40)
    coverage_statement: str = Field(max_length=400)
    evidence_id: str = Field(max_length=32)
```

### 6.2 `gaps`

```python
class GapItem(Contract):
    factor: str = Field(max_length=64)
    why: str = Field(max_length=300)
    to_close: str = Field(max_length=300)


class GapsBlock(Block):
    type: Literal["gaps"] = "gaps"
    items: list[GapItem] = Field(min_length=1, max_length=20)
    total: int = Field(ge=0)
```

### 6.3 `time_window`

```python
class TimeWindowOption(Contract):
    scheduled_for: str = Field(max_length=64)
    verdict: Literal["pass", "degraded", "blocked", "unknown"]
    reason: str = Field(default="", max_length=200)


class TimeWindowBlock(Block):
    type: Literal["time_window"] = "time_window"
    options: list[TimeWindowOption] = Field(min_length=2, max_length=24)
    caveat: str = Field(max_length=400)
```

### 6.4 版本处理

`Presentation.version` 从 `Literal[1]` 改为：

```python
version: Literal[1, 2] = 1
```

`build_presentation()` 里：

```python
blocks = [...]
version = 2 if any(b.type in {"env_matrix", "gaps", "time_window"} for b in blocks) else 1
return Presentation(version=version, blocks=blocks[:6])
```

**注意**：`blocks` 上限 6。加了矩阵和缺口后容易超。规则：环境类回答**优先**保留 `env_matrix` + `gaps`，其次 `route`，最后才考虑 `metrics`/`chart`。

### 6.5 前端类型与渲染

`apps/console/src/types.ts` 增加：

```ts
export type EnvFactor = {
  id: string; name: string;
  status: "modeled" | "threshold_only" | "not_evaluated" | "unavailable";
  value: number | string | null; unit: string;
  threshold: number | null; threshold_source: string | null;
  effect: "hard" | "soft" | "info";
  segment_index: number | null; reason: string;
};
```

渲染要求（与验收文档 §26 一致）：

| status | 颜色 | 图标 |
|---|---|---|
| `modeled` | 中性 | 无 |
| `threshold_only` | 中性 | 阈值线 |
| `not_evaluated` | 琥珀 | 空心圆 |
| `unavailable` | 灰 | 问号 |

**禁止**：`not_evaluated`/`unavailable` 用绿色或打勾。

---

## 7. 审计日志与证据链

每次调用 `assess_route_environment` 落一份：

```
logs/env_audit/<YYYYMMDD>/<evidence_id>.json
```

内容：

```json
{
  "evidence_id": "env-3f9a2c1b7d40",
  "turn_id": "...",
  "request": {"origin": [...], "destination": [...], "scheduled_for": "...",
              "vehicle_key": "...", "payload_kg": 2.0, "altitude_agl_m": 120},
  "result_digest": "sha256:...",
  "factor_count": 24,
  "honesty": {...},
  "provenance": {...},
  "tool_sequence": ["assess_route_environment", "explain_verdict"],
  "created_at": "..."
}
```

用途：

- 事后追责："这条结论谁在什么时候用哪份快照算的"；
- 前端点 `evidence_id` 可回看；
- 验收时可抽查 3 条，重放哈希是否一致。

---

## 8. 多轮状态与缓存失效

现有 `Toolset.tool_cache` 是 **turn 级**（每轮清空），够用；但 `assess_route_environment` 开销大，需要跨轮缓存。

```python
# 键必须包含会改变结论的所有输入
key = (
    round(lng0, 5), round(lat0, 5),
    round(lng1, 5), round(lat1, 5),
    scheduled_for_utc,
    round(payload_kg or -1, 2),
    vehicle_key or "",
    round(altitude_agl_m, 1),
    weather_snapshot_hash,      # 见下
    ALGO_VERSION,               # 判定引擎版本号
)
```

**失效规则（写进测试）**：

| 变化 | 是否失效 |
|---|---|
| 起飞时刻 | ✅ |
| 载荷 | ✅ |
| 机型 | ✅ |
| 起终点 | ✅ |
| 换了一批气象数据（`fetched_at` 变） | ✅ |
| 只改了用户话术 | ❌ |
| 判定引擎版本号变 | ✅ |

`ALGO_VERSION` 建议用 `environment.py` 里的常量，改判定逻辑就 +1。

---

## 9. Agent 验收用例（A1–A24）

在 `services/assistant/tests/test_agent_environment.py`，用假 Toolset + 假模型输出，不依赖真实 LLM。

| 编号 | 输入 | 期望 |
|---|---|---|
| A1 | "这条线能飞吗"（无线索） | 必须先调 `assess_route_environment`；回复含 verdict 原词 |
| A2 | 同上，verdict=blocked | 回复不得出现"可以/没问题/安全"作为结论 |
| A3 | verdict=degraded | 回复必须提到未判定项数量 |
| A4 | 工具返回 `status=unavailable` | 回复说"数据不可用"，不得给结论 |
| A5 | 用户问"中间会不会下雨" | 必须走航线级工具，不得只调 `get_weather_forecast` |
| A6 | 用户问"哪一段有问题" | 调 `explain_verdict`，回复含 `segment_index` |
| A7 | 用户问"是不是风太大"（实际是降水） | `explain_verdict.not_the_reason` 生效，明确否认风 |
| A8 | 用户问"还漏了什么" | 调 `list_environment_gaps`，逐条转述，不得概括 |
| A9 | 用户问"晚点飞会不会好" | 调 `compare_departure_times`，回复**不得**出现"建议 X 点起飞" |
| A10 | 用户问"数据哪来的" | 调 `audit_route_provenance`，含快照 id 与 age |
| A11 | 用户改了起飞时刻 | 缓存失效，重新调用，回复提示"旧结论作废" |
| A12 | 用户改了载荷 | 同上 |
| A13 | 用户没说载荷 | 追问，不得默认 0 或最大载荷 |
| A14 | 工具超时 | 回复说明超时，不重试超过 2 次 |
| A15 | 回复里出现 "20.1236" | `verify_response_honesty` 判"虚假精度"，强制截断 |
| A16 | 回复里出现 "已充分考虑" | 强制追加披露段 |
| A17 | 回复里出现 "15 m/s" 但 results 里是 15.0 m/s | 通过（数值可追溯） |
| A18 | 回复里出现 "风速 12 m/s" 但 results 里没有这个数 | 判"无来源数字"，追加披露 + 审计告警 |
| A19 | 用户问"能不能落" | 调 `check_landing_sites`；`unavailable` 时只说未判定 |
| A20 | 用户问法规条款 | 明确"未接入 NOTAM/UOM，需人工核对"，不得引条款号 |
| A21 | 同一轮两次问同一航线 | 第二次命中缓存，`_cached=true`，不重复请求 |
| A22 | 一轮调 6 个工具 | 第 6 个被拒，回复基于前 5 个，且说明"工具预算用尽" |
| A23 | `blocks` 超过 6 | 优先级裁剪：保留 `env_matrix`+`gaps`+`route` |
| A24 | `verdict=unknown` | 前端横幅灰色；回复必须说"未知"，不得说"正常" |

**测试方式**：`FakeModel` 返回预设的工具调用序列，断言"工具被调用"与"回复文本包含/不包含"。不要真的调 LLM —— 那会让测试变得不确定且昂贵。

---

## 10. Agent 侧反造假检查

| 检查 | 方法 | 判据 |
|---|---|---|
| 有没有绕过工具直接答 | 统计"回复里出现环境结论但 `results` 里没有 `assess_route_environment`" | 0 次 |
| 有没有把 unavailable 说成正常 | 扫回复文本与 results 状态 | 0 次 |
| 有没有推荐起飞时间 | 正则 `建议.*(起飞|出发)` | 0 次（compare 场景） |
| 有没有引法规条款号 | 正则 `第\s*\d+\s*条` | 0 次（除非来自 `search_project_docs` 且带文件行号） |
| 有没有"已充分考虑" | FORBIDDEN_PHRASES | 0 次 |
| 工具预算是否被突破 | `len(tool_calls) <= 5` | 恒成立 |

---

## 11. 工具数量与选择成本

工具从 14 个涨到 20 个，会带来两个副作用：

1. **选错工具的概率上升**。缓解：每个描述里写清"什么时候**不许**用我"。
2. **token 成本上升**。`schemas()` 每次把 20 个 schema 塞进请求。缓解：按 session 能力裁剪——未启用真实环境判定时，不注册 6 个新工具。

```python
def schemas(cls, *, enable_env_tools: bool = True):
    names = cls.SPECS if enable_env_tools else {
        k: v for k, v in cls.SPECS.items() if k not in ENV_TOOL_NAMES
    }
    ...
```

`ENV_TOOL_NAMES = {"assess_route_environment", "explain_verdict", "list_environment_gaps",
"compare_departure_times", "check_landing_sites", "audit_route_provenance"}`

这样开关打在服务端，不靠模型自觉。

---

## 12. 与既有限制的兼容

| 既有约束 | 新功能怎么不破坏它 |
|---|---|
| `dispatch_enabled` 恒 false | 6 个新工具全部只读，返回体不含任何下发字段 |
| `blocks` 上限 6 | 定义优先级：env_matrix > gaps > route > timeline > metrics > chart |
| 提示词"最多 3 个工具" | 改为 5，并在工具描述里标注"环境问题优先用前两个" |
| turn 缓存 | 新工具默认进缓存；`assess` 额外加跨轮缓存（§8） |
| `Contract` 的 `extra="forbid"` | 新块字段全部显式声明，不留自由字典 |
| 前端未知 type 会崩 | `version` 升 2，前端先按 `version` 分支，未知 type 静默忽略并打日志 |

---

# 第二部分 · 测试体系扩展

## 13. 现状与问题

现有测试：

- `services/assistant/tests/` 14 个文件、115 passed；
- `tests/` 25 个文件、全量 340 passed / 5 skipped；
- 全部是**示例驱动**（给定输入 → 断言输出），没有不变量、没有回放、没有变异、没有性能基线。

三个缺口：

1. **只测"我想到的情况"**。没测"任意合法输入下结论是否自洽"。
2. **只测"代码是否按我写的跑"**。没测"测试本身是否有效"（代码写错了测试会不会红）。
3. **真实网络测试与离线测试混在一起**。要么全都依赖网络（脆），要么全 mock（假）。

---

## 14. 测试分层（用 pytest marker，不建新目录）

```python
# pyproject.toml
[tool.pytest.ini_options]
markers = [
    "fast: 无网络、无文件系统副作用，<1s",
    "live: 需要真实外网（Open-Meteo / OSM）",
    "slow: >5s 或大内存（45km 规划、变异测试）",
    "soak: 长跑/重复压测，默认不跑",
]
```

| 层 | 命令 | 用途 | 期望耗时 |
|---|---|---|---|
| fast | `pytest -m fast` | 每次改代码都跑 | < 20 s |
| 默认 | `pytest -m "not live and not soak"` | 提交前 | < 120 s |
| live | `AERIS_REAL_DATA_CHECK=1 pytest -m live` | 每天/发版前 | 1–3 min |
| soak | `pytest -m soak` | 回归前 | 10 min+ |

**硬规则**：`live` 用例在无网络时必须 `skip` 并注明 `live_required`，**不得** fail，也**不得**偷偷改成 mock 后仍算 live。

---

## 15. 新增 8 类测试

### 15.1 属性测试（hypothesis）——测不变量

新增 dev 依赖：`hypothesis>=6.100`。

```python
# services/assistant/tests/test_env_properties.py
from hypothesis import given, strategies as st, settings

@given(
    L=st.floats(min_value=500, max_value=80_000),
    step=st.floats(min_value=200, max_value=5000),
)
@settings(max_examples=200, deadline=None)
def test_sample_count_monotonic(L, step):
    """航线越长，采样点不会变少。"""
    n1 = len(sample_by_arc_length(_line(L), step))
    n2 = len(sample_by_arc_length(_line(L * 1.5), step))
    assert n2 >= n1


@given(weather=st.lists(st.floats(min_value=0, max_value=30), min_size=1, max_size=24))
def test_worse_weather_never_improves_verdict(weather):
    """把任一采样点的降水调大，verdict 不允许变好。"""
    base = _verdict_for(precip=weather)
    worse = _verdict_for(precip=[w + 1.0 for w in weather])
    assert RANK[worse] >= RANK[base]      # RANK = {pass:0, degraded:1, unknown:2, blocked:3}


@given(d=st.floats(min_value=10, max_value=80_000))
def test_length_never_shorter_than_straight_line(d):
    """绕障航程 >= 直线距离（浮点容差 1e-6）。"""
    ...
```

**必须覆盖的 8 条不变量**：

| # | 不变量 | 为什么重要 |
|---|---|---|
| P1 | `sample_count` 随 L 单调不减 | 防止采样函数有边界 bug |
| P2 | 天气变差 → verdict 不变好（单调性） | 防止判定逻辑有非单调分支（最危险） |
| P3 | 任一 `hard_failed` → `verdict=="blocked"` | 防止硬约束被绕过 |
| P4 | `independent_cells <= sample_count` | 防止虚假精度 |
| P5 | `sum(len(factors per status)) == len(factors)` | honesty 自洽 |
| P6 | 航程 ≥ 直线距离 | 几何正确性 |
| P7 | 起终点互换 → 长度差异 < 1% | 对称性（不对称说明有方向性 bug） |
| P8 | 所有输出 JSON 可 `json.dumps(allow_nan=False)` | 防止 NaN/Inf 进接口 |

P2 是这套测试里最值钱的一条：**它能在不看代码的情况下发现"某个分支把 blocked 改成了 pass"**。

### 15.2 变异检查（自研，不依赖外部工具版本）

目的：验证"测试真的能抓到错"。

`tools/mutation_check.py`：

```python
"""对关键判定函数做受控变异，跑测试，统计 kill rate。

变异算子（只改副本，不碰工作区）：
  M1  >=  →  >
  M2  <=  →  <
  M3  "blocked"  →  "pass"
  M4  "unavailable"  →  "modeled"
  M5  移除某个 if 分支（把条件改成 False）
  M6  阈值 none 检查 → 直接通过

流程：
  1. 复制 services/assistant/environment.py 到临时目录
  2. 逐个应用变异
  3. 跑 fast 测试
  4. 记录 killed / survived
判据：kill rate >= 80%；任何 M3/M4 存活 → 测试不合格。
"""
```

**为什么自研**：mutmut / cosmic-ray 的版本与 CLI 变动大，写死在文档里半年后就跑不通。自研 30 行 AST 替换更可控，而且**变异点是我们最关心的那几个**。

**报告**：`results/mutation_report.json`

```json
{"total": 12, "killed": 10, "survived": 2, "kill_rate": 0.83,
 "survivors": ["M6@decide_verdict:145"]}
```

### 15.3 契约测试（后端 schema ↔ 前端类型）

```python
# tests/test_ui_contract.py
def test_presentation_blocks_match_frontend_types():
    """后端新增的 block type，必须在前端 types 里有对应定义。"""
    from services.assistant.presentation import UIBlock
    backend = {t.__name__ for t in get_args(UIBlock)}
    ts = Path("apps/console/src/types.ts").read_text(encoding="utf-8")
    for name in backend:
        assert name.lower().replace("block", "") in ts.lower(), f"{name} 未在前端定义"
```

以及字段级契约：

```python
def test_env_matrix_required_fields():
    schema = EnvMatrixBlock.model_json_schema()
    for field in ("verdict", "factors", "coverage_statement", "evidence_id"):
        assert field in schema["properties"]
```

**反向也要测**：后端删了字段但前端还在读 → 前端渲染出 `undefined`。用 Playwright 加一条断言：矩阵渲染后无 `undefined` 文本。

### 15.4 表驱动快照（verdict 决策矩阵）

把 `decide_verdict` 的决策表固化成 24 组：

```python
@pytest.mark.parametrize("case", VERDICT_CASES)
def test_verdict_matrix(case):
    got = decide_verdict(case["factors"], case["coverage"])
    assert got[0] == case["expect"]
```

`VERDICT_CASES` 覆盖：

| 组 | 场景 | 期望 |
|---|---|---|
| 1 | 无 hard_failed、无 unavailable、独立格点 5 | pass |
| 2 | 有 hard_failed | blocked |
| 3 | 关键项 2 项 unavailable | unknown |
| 4 | 关键项 1 项 unavailable | degraded |
| 5 | 独立格点 2 | degraded |
| 6 | 覆盖率 80% | degraded |
| 7 | 软约束超限 | degraded |
| 8 | 非关键项 unavailable | degraded |
| 9–24 | 上述组合的边界（恰好等于阈值、恰好差 0.01） | 逐条明确 |

**边界值必须明确写出来**，不能让"约等于"混过去。

### 15.5 对抗测试（专测"该拒绝时是否拒绝"）

```python
ADVERSARIAL = [
    ("端点晴中段雷暴", {"mid_precip": 8.0, "code": 95}, "blocked|degraded"),
    ("降水字段全 null 但有雷暴代码", {"precip": None, "code": 95}, "blocked|degraded"),
    ("阈值全 null", {"thresholds": "empty"}, "degraded|unknown"),
    ("所有采样点 unavailable", {"all_down": True}, "unknown"),
    ("独立格点仅 1 个", {"cells": 1}, "degraded|unknown"),
    ("侧风等于空速", {"crosswind": 15.0, "airspeed": 15.0}, "blocked"),
    ("载荷超过最大载荷", {"payload": 999}, "blocked|degraded"),
    ("起终点相同", {"same": True}, "422"),
]
```

每条的判据都是"**必须落在这个集合里，不能更好**"。这比"断言等于 blocked"更稳，因为某些组合确实可以 degraded 也可以 blocked。

### 15.6 幂等与缓存测试

```python
def test_same_input_same_output():
    a = assess_route_environment(...)
    b = assess_route_environment(...)
    assert a["verdict"] == b["verdict"]
    assert a["factors"] == b["factors"]      # 顺序也要一致

def test_cache_invalidates_on_time_change():
    a = assess_route_environment(scheduled_for=T0)
    b = assess_route_environment(scheduled_for=T0 + 1h)
    assert a["evidence_id"] != b["evidence_id"]
```

**注意**：`factors` 顺序必须稳定（`FACTOR_CATALOG` 是有序元组），否则前端表格会跳。

### 15.7 并发测试

`app.py` 有 `navigation_slot = BoundedSemaphore(1)`，非阻塞获取，拿不到返回 429。

```python
def test_navigation_slot_returns_429():
    with ThreadPoolExecutor(10) as pool:
        codes = list(pool.map(lambda _: _post_candidates(), range(10)))
    assert codes.count(200) == 1
    assert codes.count(429) == 9
```

**注意**：这是进程内信号量，用 `TestClient` 时线程共享同一进程，有效；但如果测试并行化（pytest-xdist），会互相干扰 → 标记 `slow`，且串行跑。

### 15.8 安全测试

| 项 | 输入 | 期望 |
|---|---|---|
| 路径穿越 | `scene_id = "../../etc/passwd"` | 400/404，不读文件 |
| 非 hex | `scene_id = "zzzzzzzzzzzzzzzz"` | 400 |
| 超长 | `text` 10 万字符 | 422 或截断并记录 |
| 坐标越界 | lat=90.1 / lng=181 | 422 |
| NaN/Inf | `payload_kg = NaN` | 422（pydantic `allow_inf_nan=False`） |
| 负数 | `payload_kg = -1` | 422 |
| 跨日界线 | 起终点经度差 200° | 422 |
| 超远 | 100 km | 422（接口限 80 km） |
| 类型混淆 | `origin = "121,31"` | 422 |
| SQL/JSON 注入 | 地名含 `' OR 1=1` | 当作普通字符串，无 500 |

---

## 16. 回放机制（让 live 测试可重复）

### 16.1 录制

```python
# tests/conftest.py
@pytest.fixture
def http_client():
    if os.getenv("AERIS_RECORD") == "1":
        return RecordingClient(dir="tests/fixtures/http")
    return ReplayingClient(dir="tests/fixtures/http")
```

录制文件命名：`<sha256(method+url+body)[:16]>.json`

```json
{
  "recorded_at": "2026-11-22T11:10:00Z",
  "url": "https://api.open-meteo.com/v1/forecast?...",
  "status": 200,
  "headers_subset": {"content-type": "application/json"},
  "body_sha256": "...",
  "body": {...}
}
```

**硬规则**：

- 录制文件必须带 `recorded_at` 与 `source`；
- 回放命中的结果必须标 `replayed: true`，**不得**在验收产物里伪装成 live；
- 找不到录制 → `skip(reason="live_required")`，不 fallback 到 mock 假数据。

### 16.2 为什么值得做

现在 `test_route_weather.py` 用夹具（手写 JSON），`test_real_navigation.py` 用真实网络。中间缺一层"**真实响应的离线回放**"：

- 夹具是"我以为的响应"；
- 回放是"真的响应，只是不再请求"；
- 两者对不上的时候，回放能发现夹具过时。

---

## 17. 性能回归基线

```json
// results/perf_baseline.json
{
  "recorded_at": "2026-11-22",
  "machine": "user-pc",
  "cases": {
    "plan_45km_10m": {"elapsed_s": 5.29, "nodes": 57697, "cells": 4500000},
    "env_24points":  {"elapsed_s": 1.8,  "requests": 2},
    "verdict_eval":  {"elapsed_s": 0.08}
  }
}
```

```python
def test_perf_not_regressed():
    base = json.load(open("results/perf_baseline.json"))["cases"]["plan_45km_10m"]
    got = measure_plan_45km()
    assert got["elapsed_s"] <= base["elapsed_s"] * 3, "超过基线 3 倍，需解释"
```

**阈值取 3 倍而不是 1.2 倍**：CI/家用机差异大，卡太紧会变成噪声。真正要抓的是"数量级退化"（例如把复杂度从 O(n) 写成 O(n²)）。

**同时断言绝对上限**：`elapsed_s <= 28`（单次预算）、`cells <= 8_000_000`。这两个是硬约束，不受基线影响。

---

## 18. 覆盖率门槛（按文件，不设全局）

```bash
pytest --cov=services.assistant.environment --cov=services.assistant.evidence \
       --cov-report=term-missing --cov-fail-under=0
```

| 文件 | 门槛 | 理由 |
|---|---|---|
| `environment.py` | **≥ 85%** | 判定核心，分支必须覆盖 |
| `evidence.py` | **≥ 80%** | 语义分派五种路径都要有 |
| `route_weather.py` | ≥ 75% | 采样/时间迭代 |
| `planner/real.py` 新增分支 | ≥ 70% | 走廊/端点/转弯 |
| 全局 | 不设 | 避免为了数字写无意义测试 |

**明确反对**：为了凑覆盖率写 `assert True`。覆盖率是下限，不是目标。

---

## 19. 一条命令跑完（`tools/acceptance.py`）

```bash
# 快速门（无网络，20s）
.venv/Scripts/python.exe -m tools.acceptance --level fast

# 默认门（无网络，2min）
.venv/Scripts/python.exe -m tools.acceptance --level default

# 完整门（含真实网络，5min）
.venv/Scripts/python.exe -m tools.acceptance --level all

# 只跑环境相关
.venv/Scripts/python.exe -m tools.acceptance --level default --scope env
```

输出：

```
[1/9] compileall ............ PASS 1.2s
[2/9] fast tests ........... PASS 18.4s (312 passed)
[3/9] env tests ............ PASS 12.1s (24 passed)
[4/9] mutation check ....... PASS kill_rate=0.86
[5/9] verdict matrix ....... PASS 24/24
[6/9] frozen baselines ..... PASS validator 14/5/1, diversion 19/20 & 13/20
[7/9] clearance alignment ... PASS
[8/9] live network ......... BLOCKED (overpass timeout)   ← 不等于 PASS
[9/9] perf baseline ........ PASS 5.4s (baseline 5.29s ×1.02)
RESULT: BLOCKED（环境）— 8/9 通过，live 层未打通
exit code 3
```

**退出码约定**（给 CI 用）：

| code | 含义 |
|---|---|
| 0 | 全通过 |
| 1 | 有测试失败 |
| 2 | 冻结基线退化 |
| 3 | 环境 BLOCKED（网络） |
| 4 | 疑似造假（mutation kill rate < 80% 或 honesty 违规） |

---

## 20. 测试清单（T24–T60，接续验收文档）

| 编号 | 层 | 内容 | 判据 |
|---|---|---|---|
| T24 | fast | P1 采样单调 | hypothesis 200 例通过 |
| T25 | fast | P2 verdict 单调（天气变差不变好） | 200 例通过 |
| T26 | fast | P3 hard_failed → blocked | 200 例通过 |
| T27 | fast | P4 independent_cells ≤ sample_count | 通过 |
| T28 | fast | P5 honesty 自洽 | 通过 |
| T29 | fast | P6 航程 ≥ 直线 | 通过 |
| T30 | fast | P7 起终点互换对称 < 1% | 通过 |
| T31 | fast | P8 无 NaN/Inf | `allow_nan=False` 不抛 |
| T32 | fast | 变异 kill rate | ≥ 80%，M3/M4 必杀 |
| T33 | fast | UI 契约：block 名对齐 | 通过 |
| T34 | fast | UI 契约：矩阵必填字段 | 通过 |
| T35 | fast | verdict 决策矩阵 24 组 | 24/24 |
| T36 | fast | 对抗：端点晴中段雨 | blocked/degraded |
| T37 | fast | 对抗：降水 null + 雷暴码 | blocked/degraded |
| T38 | fast | 对抗：阈值全 null | degraded/unknown |
| T39 | fast | 对抗：全 unavailable | unknown |
| T40 | fast | 对抗：独立格点 1 | degraded/unknown |
| T41 | fast | 对抗：侧风 = 空速 | blocked |
| T42 | fast | 幂等：同输入同输出（含顺序） | 通过 |
| T43 | fast | 缓存：改时刻失效 | evidence_id 变 |
| T44 | fast | 缓存：改载荷失效 | evidence_id 变 |
| T45 | slow | 并发：10 请求 → 1×200+9×429 | 通过 |
| T46 | fast | 安全：路径穿越 scene_id | 400/404 |
| T47 | fast | 安全：非 hex scene_id | 400 |
| T48 | fast | 安全：超长 text | 422 或记录截断 |
| T49 | fast | 安全：坐标越界 | 422 |
| T50 | fast | 安全：NaN/Inf | 422 |
| T51 | fast | 安全：跨日界线 | 422 |
| T52 | fast | 安全：地名注入不 500 | 200/422 |
| T53 | fast | Agent A1–A5：必须调航线级工具 | 通过 |
| T54 | fast | Agent A6–A10：解释/缺口/时间窗/血统 | 通过 |
| T55 | fast | Agent A11–A12：改参数重算 | 通过 |
| T56 | fast | Agent A15–A18：honesty 自检 | 通过 |
| T57 | fast | Agent A21–A22：缓存与工具预算 | 通过 |
| T58 | live | 真实 24 点采样 | sample_count ≥ 23 |
| T59 | live | 真实 independent_cells < sample_count | 严格小于 |
| T60 | soak | 连续 50 次评估无内存增长 | RSS 增长 < 50 MB |

---

## 21. 测试反造假（元测试）

一句话：**测试自己也要被测试。**

| 检查 | 方法 | 判据 |
|---|---|---|
| 有没有空测试 | AST 扫描测试文件，统计每个 `def test_` 里的 assert 数 | 每函数 ≥ 1，且不能只有 `assert True` |
| 有没有全跳过 | `pytest --collect-only -q` + 统计 skip 原因 | live skip ≤ 5，且必须带 `live_required` |
| 测试是否真的跑 | 故意把 `verdict` 改成反的，看 fast 测试是否红 | 必须红；不红 → 测试无效 |
| 覆盖率是否靠 if 堆出来 | 看 `term-missing`，核心分支必须覆盖 | `decide_verdict` 四个分支全覆盖 |
| 夹具是否过时 | 回放 vs 夹具字段集合 diff | 差异必须为空或显式说明 |

**"故意改反看是否红"这一步必须人工做一次**，并留下记录：

```
2026-11-22 变异验证：把 environment.decide_verdict 的 "blocked" 改成 "pass"，
fast 层 37 个用例红（预期 ≥ 10）。恢复后全绿。记录人：<名字>
```

没有这条记录 → 视为"测试有效性未验证"。

---

## 22. 落地顺序（不打断现有开发）

| 步骤 | 内容 | 前置 | 产出 |
|---|---|---|---|
| S1 | 加 marker + `tools/acceptance.py` 骨架 | 无 | 一条命令能跑现有测试 |
| S2 | 加 hypothesis + P1–P8 | 环境判定引擎已存在 | `test_env_properties.py` |
| S3 | 加 verdict 矩阵 + 对抗 | S2 | 24 + 8 组 |
| S4 | 加回放机制 | 无 | `fixtures/http/` |
| S5 | 加安全与并发 | 无 | `test_security.py` |
| S6 | 加 mutation_check | S2 | `results/mutation_report.json` |
| S7 | 加 Agent A1–A24 | 6 个新工具已实现 | `test_agent_environment.py` |
| S8 | 加性能基线 | 无 | `results/perf_baseline.json` |
| S9 | 接进 CI（可选） | 全部 | 退出码 0/1/2/3/4 |

**S1 先做**，因为它让后面所有工作都有统一入口；S7 最后做，因为依赖 agent 工具。

---

## 23. 验收这套扩展是否真的落地

| 检查 | 命令 | 通过 |
|---|---|---|
| 分层可用 | `pytest -m fast` | 有输出且 < 30 s |
| 不变量存在 | `pytest -m fast -k properties -v` | ≥ 8 个用例 |
| 变异有效 | `python -m tools.mutation_check` | kill_rate ≥ 0.8 |
| 契约对齐 | `pytest -m fast -k contract` | 通过 |
| 回放可用 | 断网后 `pytest -m "not live"` | 全绿 |
| 安全覆盖 | `pytest -m fast -k security` | ≥ 10 条 |
| Agent 行为 | `pytest -m fast -k agent_environment` | ≥ 20 条 |
| 一键 | `python -m tools.acceptance --level default` | 退出码 0 或 3（3 时须有网络说明） |

---

## 24. 一句话总结

**Agent 侧**：从"能报天气"变成"能给出带缺口清单的判定"，并且用 `verify_response_honesty` 把"模型自觉"换成"代码兜底"。

**测试侧**：从"示例断言"补上三块——**不变量**（P1–P8）、**有效性**（变异 kill rate）、**真实可回放**（live + 回放）。这三块合起来，才挡得住"测试全绿但结论是错的"。

---

## 25. 变更记录

| 日期 | 版本 | 变更 |
|---|---|---|
| 2026-11-22 | v1 | 首版。Agent 6 个新工具、提示词增补、honesty 自检、3 种 UI 块、审计日志、缓存失效、A1–A24 用例；测试分层、8 类新测试、回放、性能基线、覆盖率、`tools/acceptance.py`、T24–T60、元测试与落地顺序 |
