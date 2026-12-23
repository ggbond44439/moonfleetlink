# MoonFleetLink

MoonFleetLink 是面向 MoonBit 的 VDA 5050 3.0.1 车队通信与任务状态核心。
它为 AGV/AMR 与中央车队调度系统提供类型安全的消息、Header、MQTT Topic、
订单与动作状态机，同时保持 sans-I/O，方便运行在 Wasm、Wasm-GC、JavaScript
和 Native 后端。

全部 16 个阶段已完成：协议核心、运行时状态、地图可视化、请求授权、统一
sans-I/O 运行时、多机器人状态影子监控、确定性会话回放、协议一致性审计和
调度端/机器人端闭环模拟。

## 为什么需要 MoonFleetLink

VDA 5050 是移动机器人与车队控制系统之间的开放接口。标准不仅定义 JSON
字段，还约束：

- `headerId` 按 Topic 独立递增；
- 时间戳必须使用 UTC ISO 8601 毫秒格式；
- Topic 中厂商、序列号和协议主版本必须与消息 Header 一致；
- 八类 Topic 具有不同的发布者、订阅者、QoS 和必选状态；
- `order`、`instantActions`、`state` 等 Topic 名称是协议语义的一部分。

MoonFleetLink 把这些容易在联调和现场部署中出错的部分集中到无隐藏 I/O 的
MoonBit API 中。

## 第 1 阶段能力

- VDA 5050 `Major.Minor.Patch` 版本解析和 3.x 兼容检查；
- 严格 Protocol Header 编解码；
- uint32 Header ID 边界校验，包括 `4294967295`；
- 严格 `YYYY-MM-DDTHH:mm:ss.fffZ` UTC 时间戳校验；
- 厂商与序列号 Topic 安全字符校验；
- 8 类 VDA 5050 Topic 的构造、解析和元数据；
- Topic 主版本、厂商、序列号与 Header 一致性检查；
- 按 Topic 独立维护 Header ID 序列；
- Header、Topic 与身份字段的 UTF-8 字节上限；
- CLI、示例、26 项测试和跨后端 CI。

## 第 2 阶段新增能力

- `VdaOrder` 完整 JSON 编解码；
- 节点、边、节点位置、动作、动作参数和 NURBS 轨迹模型；
- 走廊宽度、参考点、释放要求和丢失释放行为；
- 节点/边交替与 `0,2,4...` / `1,3,5...` 序列连续性检查；
- released base 必须先于 horizon，且不能出现 horizon 后重新 released；
- 全订单 `actionId` 唯一性和动作参数键唯一性检查；
- 节点/边动作阻塞类型 `NONE`、`SINGLE`、`SOFT`、`HARD`；
- `base_end_sequence` 用于快速定位已释放基础段的末尾；
- `order` CLI 审计命令和 order graph 示例。

## 第 3 阶段新增能力

- `OrderLifecycle` 状态机：`Idle`、`Active`、`Completed`、`Canceled`；
- 新单必须从 `orderUpdateId = 0` 开始；
- 更新必须从当前决策节点开始，且节点 ID、序列号和完整元数据不得改变；
- 更新号必须严格递增，重复、过期和跳号更新分别拒绝；
- horizon 可在更新中替换，base 可向新决策节点扩展；
- 订单完成和取消操作；
- 取消后保留订单标识并拒绝同订单后续更新；
- 输出稳定 reason code 和可读诊断信息。

## 第 4 阶段新增能力

- `InstantActionsMessage` 类型化编解码；
- 按 VDA 5050 规范强制即时动作 `blockingType = NONE`；
- 24 种预定义即时动作的识别与分类；
- 自定义厂商动作保留，不阻断扩展；
- `initializePosition` 数值、角度与地图字段校验；
- 地图、区域集、休眠时间、取消订单、重试和证书更新参数校验；
- 即时动作 ID 唯一性和空消息拒绝；
- `instant` CLI 审计命令和 instant actions 示例。

## 第 5 阶段新增能力

- `ActionRuntime` 与动作容量、唯一 ID 管理；
- `NONE`、`SINGLE`、`SOFT`、`HARD` 阻塞策略；
- 未释放节点/边动作保持 `WAITING`，不会进入 `ready_actions`，也不能被启动；
- 订单更新释放 horizon 动作、同步释放状态并移除已撤销的未释放动作；
- `NONE` 与 `SOFT` 可并行，`SINGLE` 与 `HARD` 必须等待所有活动动作结束；
- `NONE` 动作运行期间拒绝启动 `SINGLE`/`HARD` 动作；
- 同一节点或边的 `actions` 数组严格按声明顺序调度：`NONE`/`SOFT` 可组成并行组，遇到 `SINGLE`/`HARD` 后形成顺序屏障，屏障完成或失败前，其后的动作不会进入 `ready_actions` 也不允许启动；
- `SINGLE`/`HARD` 动作必须等待同组所有前置动作到达 `FINISHED`/`FAILED`，因此 `[HARD, NONE]` 中的 `NONE` 不会提前执行；
- 订单更新会同步保留动作的节点/边组与数组位置，保证 horizon 调整后顺序约束仍然一致；
- 驾驶、动作互斥和仅包含当前合法动作的可启动计划；
- `WAITING`、`INITIALIZING`、`RUNNING`、`PAUSED`、`FINISHED`、
  `FAILED`、`RETRIABLE` 全状态流；
- 暂停、恢复、完成、失败、重试和跳过重试；
- `retriable` 标记与失败诊断码保留；
- 订单取消时的动作批量失败和终态清理；
- `blocking-types` CLI 参考命令和 action runtime 示例。

## 第 6 阶段新增能力

- `RobotStateMessage` 类型化 JSON 编解码；
- 节点/边行进状态、位置、速度、负载和距离；
- 电量、电压、电流、健康度、充电状态和续航；
- 订单动作状态与即时动作状态；
- 错误等级、错误引用、描述和提示；
- 急停、保护区域触发与安全停机检查；
- `driving` 与暂停/急停/保护区域冲突的 fail-closed 校验；
- 定位评分、朝向、电池范围和动作 ID 唯一性检查；
- `state` CLI 审计命令和 robot state 示例。

## 第 7 阶段新增能力

- Connection 保留消息 `ONLINE`、`OFFLINE`、`HIBERNATING`、
  `CONNECTION_BROKEN`；
- ConnectionSupervisor 与 MQTT Last Will 动作计划；
- 断线观察、指数退避和重连状态机；
- 优雅断开时发布 OFFLINE 并暂停状态消息；
- 休眠时暂停状态发送，唤醒后恢复；
- 休眠状态禁止直接关闭，必须先唤醒；
- 七种 OperatingMode 和接单能力判断；
- `connection`、`operating-modes` CLI 与 connection lifecycle 示例。

## 第 8 阶段新增能力

- `FactsheetMessage` 类型化编解码；
- 机器人型号、运动学、导航、定位、区域和最大载重；
- 速度、加速度、尺寸和高度物理参数；
- 消息/数组长度、数值 ID 约束和状态周期；
- 可选协议参数支持声明；
- 动作作用域、参数类型、阻塞类型、暂停和取消能力；
- 负载位置与负载集合；
- `CapabilityRequirements` 派单能力匹配；
- 按订单和即时动作检查动作、参数、阻塞及 ID 约束；
- `factsheet` CLI 和能力匹配示例。

## 第 9 阶段新增能力

- `ZoneSetMessage` 和地图/区域集标识；
- 10 类区域：阻挡、引导、释放、重规划、限速、动作、优先级、惩罚、
  定向和双向；
- 多边形顶点与面积校验；
- SPEED_LIMIT 最大速度、PRIORITY/PENALTY 系数和方向限制；
- 区域进入、经过和离开动作；
- `ZoneRuntime` 安装、替换、激活和移除区域集；
- 按地图进行多边形命中查询；
- 命中区域的 entry/during/exit 动作计划；
- `zone` CLI 与 zone runtime 示例。

## 第 10 阶段新增能力

- `VisualizationMessage` 与 `referenceStateHeaderId`；
- NURBS `plannedPath` 及已遍历节点列表；
- 传感器感知的 `intermediatePath`、朝向和单调 ETA；
- 可视化位置、速度和状态回退；
- `VisualizationTracker` 对缺失状态、陈旧引用和跨机器人身份拒绝；
- `visualization` CLI 和共享路径示例。

## 第 11 阶段新增能力

- `ResponsesMessage` 和 `GRANTED`、`QUEUED`、`REVOKED`、`REJECTED`；
- 请求 ID 唯一性与 grant-only lease 约束；
- `RequestTracker` 的 Requested/Queued/Granted/Revoked/Expired 状态；
- 首次授权、排队、lease 续期、撤销、拒绝和过期清理；
- 批量响应关联、请求完成移除和非法状态转移诊断；
- `responses` CLI 与 request response 示例。

## 第 12 阶段新增能力

- 统一 `VdaRuntime`，以 sans-I/O 方式托管连接、订单、动作、请求、区域集、
  可视化与机器人状态；
- 对所有机器人域入站消息执行 Header 身份一致性检查；
- 订单容量预检、Factsheet 兼容门禁、重复动作识别与 ready action 规划；
- 订单、即时动作、响应、lease 过期、区域集、状态与可视化的统一入口；
- 订单取消和完成时的跨组件状态协调；
- `runtime_plan` 综合示例。

## 第 13 阶段新增能力

- `FleetMonitor` 多机器人状态影子，按厂商与序列号管理最新状态和连接；
- 状态/连接时间戳与 `headerId` 单调性保护，拒绝回退和重复更新；
- 可配置的状态陈旧阈值和低电量阈值；
- Offline、Hibernating、Stale、EmergencyStop、SafetyStop、Error、Charging、
  Busy、Idle 健康分级；
- 在线率、活动订单、行驶、充电、错误、动作、低电量、平均/最低电量聚合；
- 车队监控 JSON 输出以及 VDA 时间戳到 Unix 毫秒的确定性转换；
- `fleet_monitor` 示例。

## 第 14 阶段新增能力

- `SessionJournal` 双向会话日志：面向机器人/来自机器人两个方向；
- 全 8 类 VDA 消息的 Topic 标记封套和 JSON 往返；
- 日志容量、方向一致性和连续序号校验；
- Order、Action、Request、Zone、Visualization 和 Fleet 状态快照；
- `SessionJournal::replay(...)` 将日志确定性重建为 `VdaRuntime` 与
  `FleetMonitor`；
- 快照差异报告，定位协议状态与车队聚合变化；
- `VdaRuntime::set_factsheet` 和 `session_replay` 示例。

## 第 15 阶段新增能力

- 统一 `audit_protocol_message`：解析、校验、规范化并往返比较八类消息；
- `protocol_coverage()` 覆盖矩阵：方向、发布者、订阅者、QoS、必选性、必填字段；
- `canonicalize_protocol_message` 输出紧凑 Canonical JSON 供联调比对；
- CLI 新增 `audit`、`canonical`、`coverage`、`integration`；
- `integration <manufacturer> <serial>` 一次生成八类 Topic 联调清单；
- 八类消息全量一致性测试和 `conformance_audit` 示例。

## 第 16 阶段新增能力

- `TwoSidedSimulator` 双端闭环：机器人运行时、车队影子、Header 序列与双向日志；
- 连接、订单、即时动作、响应、区域集、状态和可视化模拟操作；
- 日志容量预检，避免在日志溢出时提前修改运行时状态；
- `reference_delivery_scenario()` 端到端交付场景，覆盖全部协议闭环；
- 场景结束后自动执行两次日志回放并验证快照完全一致；
- 337 项 MoonBit 测试（后续调度回归扩展至 345 项），覆盖公共 Header、必填字段、领域约束、规范化、
  Topic、时间戳、Header ID 和枚举边界；
- 发布、迁移和厂商互操作文档；
- `two_sided_simulator` 示例。

## Topic 模型

默认 Topic 格式：

```text
<interface>/v<major>/<manufacturer>/<serialNumber>/<topic>
```

例如：

```text
vda5050/v3/KIT/0001/order
vda5050/v3/KIT/0001/state
```

| Topic | 发布者 | 订阅者 | QoS | 必选 |
| --- | --- | --- | --- | --- |
| `order` | 车队控制 | 移动机器人 | 0 | 是 |
| `instantActions` | 车队控制 | 移动机器人 | 0 | 是 |
| `state` | 移动机器人 | 车队控制 | 0 | 是 |
| `visualization` | 移动机器人 | 可视化系统 | 0 | 否 |
| `connection` | Broker 或移动机器人 | 车队控制 | 1 | 是 |
| `factsheet` | 移动机器人 | 车队控制 | 0 | 是 |
| `zoneSet` | 车队控制 | 移动机器人 | 0 | 否 |
| `responses` | 车队控制 | 移动机器人 | 0 | 否 |

## 快速开始

```moonbit nocheck
let identity = @moonfleetlink.RobotIdentity::new("KIT", "0001").unwrap()
let route = @moonfleetlink.TopicRoute::from_version(
  @moonfleetlink.VdaVersion::current(),
  identity,
  @moonfleetlink.MessageTopic::Order,
).unwrap()

assert_eq(route.to_string(), "vda5050/v3/KIT/0001/order")
```

校验消息 Header：

```moonbit nocheck
let header = @moonfleetlink.ProtocolHeader::from_json(
  @json.parse(
    "{\"headerId\":1,\"timestamp\":\"2026-12-13T01:02:03.004Z\",\"version\":\"3.0.1\",\"manufacturer\":\"KIT\",\"serialNumber\":\"0001\"}",
  ),
).unwrap()

assert_eq(header.validate_for_topic(route), Ok(()))
```

Header ID 按 Topic 独立递增：

```moonbit nocheck
let sequence = @moonfleetlink.HeaderSequence::new()
assert_eq(sequence.next(route), 0U)
assert_eq(sequence.next(route), 1U)
```

解析和验证订单图：

```moonbit nocheck
let order = @moonfleetlink.VdaOrder::from_json(message).unwrap()
assert_eq(order.nodes[0].sequence_id, 0U)
assert_eq(order.base_end_sequence(), Some(0U))
```

## CLI

```text
moon run cmd/main -- topics
moon run cmd/main -- topic vda5050 3 KIT 0001 order
moon run cmd/main -- topic-parse vda5050/v3/KIT/0001/state
moon run cmd/main -- header '<message-json>'
moon run cmd/main -- order '<order-message-json>'
moon run cmd/main -- instant '<instant-actions-json>'
moon run cmd/main -- blocking-types
moon run cmd/main -- state '<robot-state-json>'
moon run cmd/main -- connection '<connection-state-json>'
moon run cmd/main -- operating-modes
moon run cmd/main -- factsheet '<factsheet-json>'
moon run cmd/main -- zone '<zone-set-json>'
moon run cmd/main -- visualization '<visualization-json>'
moon run cmd/main -- responses '<responses-json>'
moon run cmd/main -- audit order '<order-message-json>'
moon run cmd/main -- canonical state '<robot-state-json>'
moon run cmd/main -- coverage
moon run cmd/main -- integration KIT 0001
```

## 示例

```text
moon run examples/topic_routing
moon run examples/order_graph
moon run examples/order_lifecycle
moon run examples/instant_actions
moon run examples/action_runtime
moon run examples/robot_state
moon run examples/connection_lifecycle
moon run examples/factsheet_match
moon run examples/zone_runtime
moon run examples/visualization_shared_path
moon run examples/request_response
moon run examples/runtime_plan
moon run examples/fleet_monitor
moon run examples/session_replay
moon run examples/conformance_audit
moon run examples/two_sided_simulator
```

## 当前阶段边界

当前已实现协议基础、订单、即时动作、动作执行、机器人状态、连接监督、
Factsheet 能力匹配、区域集、可视化共享路径、请求授权机制、统一
sans-I/O 运行时、多机器人车队监控、确定性会话回放、协议一致性审计和
双端闭环模拟。

MoonFleetLink 不实现 MQTT Broker、路径规划、VRP、冲突搜索或机器人运动控制。

## 测试

当前共 345 项 MoonBit 测试，并在 Wasm、Wasm-GC、JavaScript 后端保持一致。

```text
moon fmt --check
moon info
moon check --target all
moon test --target wasm
moon test --target wasm-gc
moon test --target js
moon build
moon run examples/topic_routing
moon run examples/order_graph
moon run examples/order_lifecycle
moon run examples/instant_actions
moon run examples/action_runtime
moon run examples/robot_state
moon run examples/connection_lifecycle
moon run examples/factsheet_match
moon run examples/zone_runtime
moon run examples/visualization_shared_path
moon run examples/request_response
moon run examples/runtime_plan
moon run examples/fleet_monitor
moon run examples/session_replay
moon run examples/conformance_audit
moon run examples/two_sided_simulator
moon package --list
```

更细覆盖见 [docs/coverage.md](docs/coverage.md)，阶段规划见
[docs/roadmap.md](docs/roadmap.md)，发布流程见
[docs/release.md](docs/release.md)，升级说明见
[docs/migration.md](docs/migration.md)，厂商联调见
[docs/interoperability.md](docs/interoperability.md)。

## License

Apache-2.0。

实现参考公开 VDA 5050 3.0.1 规范及官方 JSON Schema，不包含其他实现源代码的
直接复制。
