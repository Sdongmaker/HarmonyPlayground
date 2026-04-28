# 100 次迭代子代理任务看板

目标：一次性创建 100 个可派发任务。每个迭代任务都绑定一个子代理编号，执行时由主线程按依赖关系分批启动，子代理只改自己负责的文件范围，主线程负责合并、构建、安装、截图和台账更新。

状态说明：

- `待派发`：任务已创建，尚未启动子代理。
- `执行中`：子代理正在处理。
- `待验收`：子代理已返回，等待主线程构建/实机/截图验证。
- `完成`：代码或文档已落地，并通过对应验证。
- `阻塞`：需要用户、权限、真机或外部环境。

派发规则：

- 不允许伪造在线设备、测速、网络扫描、DNS、TCP、HTTP 或权限结果。
- 子代理必须声明写入文件，不得回退或覆盖其他代理改动。
- 同一时间不并发写 `Index.ets` 的多个任务，避免冲突。
- 每 10 个迭代至少执行一次 `npm run verify:build`。
- 涉及模拟器/真机能力的任务必须记录环境，不把模拟器结果当真机结论。

| 迭代 | 子代理 | 阶段 | 状态 | 任务 | 主要写入范围 | 验收 |
| --- | --- | --- | --- | --- | --- | --- |
| 001 | Agent-001 | 运行稳定性 | 完成 | 冷启动稳定性验证，连续启动 10 次无黑屏 | `scripts/cold-start-smoke.sh`, `package.json`, 台账 | 10 张冷启动截图 |
| 002 | Agent-002 | 运行稳定性 | 完成 | 拆分首屏异步加载，避免慢网络阻塞首页 | `Index.ets` | 无网 2 秒内首屏可见 |
| 003 | Agent-003 | 运行稳定性 | 完成 | 统一全局状态命名 | `Index.ets` | 状态常量已落地 |
| 004 | Agent-004 | 运行稳定性 | 完成 | 修复刷新后 UI 不更新 | `SectionHeader.ets`, `Index.ets` | 设备刷新 UI 更新 |
| 005 | Agent-005 | 运行稳定性 | 完成 | 删除硬编码模拟设备和假结果 | `Index.ets` | 代码无假设备 |
| 006 | Agent-006 | 运行稳定性 | 完成 | 全局网络能力受限提示统一 | `components/tools/*`, `pages/tools/*` | 受限时明确原因 |
| 007 | Agent-007 | 运行稳定性 | 完成 | 统一错误提示和下一步建议 | `services/*`, `pages/tools/*` | 每个失败有排查建议 |
| 008 | Agent-008 | 运行稳定性 | 完成 | 本地诊断日志入口 | `Index.ets` | 最近诊断日志可见 |
| 009 | Agent-009 | 运行稳定性 | 完成 | 构建配置和验证脚本 | `scripts/verify-build.sh`, `package.json` | `npm run verify:build` 成功 |
| 010 | Agent-010 | 运行稳定性 | 完成 | 基础冒烟测试清单 | `docs/*`, `scripts/*` | 启动/截图/安装入口可用 |
| 011 | Agent-011 | 网络信息 | 完成 | 默认网络读取优先使用 `connection.getDefaultNet` | `NetworkInfoService.ets` | 模拟器/真机显示默认网卡 |
| 012 | Agent-012 | 网络信息 | 完成 | WiFi 信息权限不足时降级默认网络 | `NetworkInfoService.ets`, `Index.ets` | 拒绝权限仍可测速 |
| 013 | Agent-013 | 网络信息 | 完成 | 网关读取改为系统路由表优先 | `NetworkInfoService.ets` | 网关来源可解释 |
| 014 | Agent-014 | 网络信息 | 完成 | DNS 显示系统 DNS 列表 | `NetworkInfoService.ets`, 工具页 | 多 DNS 展示 |
| 015 | Agent-015 | 网络信息 | 完成 | 补充 IPv6 地址和 IPv6 DNS | `NetworkInfoService.ets`, 本机信息页 | IPv6 可显示或受限 |
| 016 | Agent-016 | 网络信息 | 完成 | 区分 WiFi、蜂窝、以太网、模拟器 NAT | `NetworkInfoService.ets`, `Index.ets` | 网络类型不笼统 |
| 017 | Agent-017 | 网络信息 | 完成 | 增加网络变化监听并自动刷新 | 新服务或 `Index.ets` | 切网 3 秒内更新 |
| 018 | Agent-018 | 网络信息 | 完成 | 信号强度解释改成可懂文案 | `Index.ets`, 本机信息页 | 弱/中/强阈值清晰 |
| 019 | Agent-019 | 网络信息 | 完成 | 网络快照时间戳展示统一 | `Index.ets`, 工具页 | 用户看到刷新时间 |
| 020 | Agent-020 | 网络信息 | 待派发 | 系统未返回字段统一展示 | 共享组件或工具页 | 不误导为真实值 |
| 021 | Agent-021 | 真实测速 | 完成 | 明确下载、上传、延迟节点策略 | `HttpProbeService.ets`, 配置文档 | 节点可解释 |
| 022 | Agent-022 | 真实测速 | 完成 | 下载真实 HTTP 字节统计 | `HttpProbeService.ets` | 以接收字节计算 |
| 023 | Agent-023 | 真实测速 | 完成 | 上传真实 POST 字节统计 | `HttpProbeService.ets` | 以发送字节计算 |
| 024 | Agent-024 | 真实测速 | 完成 | 上传与下载严格分阶段执行 | `HttpProbeService.ets`, `Index.ets` | 阶段互不混淆 |
| 025 | Agent-025 | 真实测速 | 完成 | 测速持续约 10 秒并报告实测耗时 | `HttpProbeService.ets`, `Index.ets` | 报告含耗时 |
| 026 | Agent-026 | 真实测速 | 完成 | 增加测速取消能力 | `HttpProbeService.ets`, `Index.ets` | 测试中可取消 |
| 027 | Agent-027 | 真实测速 | 完成 | 弱网超时保护 | `HttpProbeService.ets` | 慢网不长期卡死 |
| 028 | Agent-028 | 真实测速 | 完成 | 多次采样平滑实时速度 | `HttpProbeService.ets`, `Index.ets` | 实时值不剧烈跳 |
| 029 | Agent-029 | 真实测速 | 待派发 | 结构化测速报告对象 | `models/*`, `Index.ets` | 报告字段完整 |
| 030 | Agent-030 | 真实测速 | 待派发 | 测速节点失败降级 | `HttpProbeService.ets` | 主节点失败尝试备用 |
| 031 | Agent-031 | 设备扫描 | 完成 | 设备页只显示真实设备 | `Index.ets`, `LanScanService.ets` | 无假设备 |
| 032 | Agent-032 | 设备扫描 | 待派发 | 刷新按钮运行态和防重复点击 | `Index.ets` | 刷新中禁用 |
| 033 | Agent-033 | 设备扫描 | 完成 | 根据当前网段生成候选 IP | `LanScanService.ets` | 不固定网段 |
| 034 | Agent-034 | 设备扫描 | 完成 | TCP 探测端口列表可配置 | `NetworkToolModels.ets`, 工具页 | 端口分组清晰 |
| 035 | Agent-035 | 设备扫描 | 待派发 | 扫描结果显示开放端口证据 | `Index.ets`, `LanScanToolPage.ets` | 每台设备有证据 |
| 036 | Agent-036 | 设备扫描 | 待派发 | 网关识别必须来自系统路由表 | `NetworkInfoService.ets`, `LanScanService.ets` | 不猜 `.1` |
| 037 | Agent-037 | 设备扫描 | 待派发 | 扫描取消能力 | `LanScanService.ets`, `LanScanToolPage.ets` | 可停止扫描 |
| 038 | Agent-038 | 设备扫描 | 待派发 | 扫描进度展示当前 IP | `LanScanToolPage.ets`, `Index.ets` | 用户知道扫到哪里 |
| 039 | Agent-039 | 设备扫描 | 待派发 | 基于端口证据推断设备名 | `LanScanService.ets`, `Index.ets` | 名称有依据 |
| 040 | Agent-040 | 设备扫描 | 待派发 | 增加扫不到设备的解释 | `LanScanToolPage.ets`, 空状态组件 | 解释防火墙/隔离 |
| 041 | Agent-041 | 网络工具 | 完成 | Ping 工具说明应用层 Ping 与 ICMP 差异 | `PingToolPage.ets` | 不误导 ICMP |
| 042 | Agent-042 | 网络工具 | 完成 | Ping 增加丢包率和 min/avg/max | `PingToolPage.ets`, 服务模型 | 5 次采样汇总 |
| 043 | Agent-043 | 网络工具 | 完成 | DNS 支持 A/AAAA/CNAME 展示 | `DnsToolPage.ets`, DNS 服务 | 记录类型区分 |
| 044 | Agent-044 | 网络工具 | 完成 | TCP 支持自定义端口和服务提示 | `TcpToolPage.ets` | 输入端口可测 |
| 045 | Agent-045 | 网络工具 | 完成 | UDP 明确系统限制并展示发送结果 | `UdpToolPage.ets` | 不把发送当可达 |
| 046 | Agent-046 | 网络工具 | 完成 | HTTP 展示状态码、头、体积、耗时 | `HttpGetToolPage.ets`, `HttpProbeService.ets` | 结果可排查接口 |
| 047 | Agent-047 | 网络工具 | 完成 | 连接测试整合 DNS/TCP/HTTP 三层 | `ConnectionTestToolPage.ets` | 定位失败层 |
| 048 | Agent-048 | 网络工具 | 完成 | Traceroute 改为路径分段诊断说明 | `TracerouteToolPage.ets` | 不冒充 TTL |
| 049 | Agent-049 | 网络工具 | 完成 | 摄像头检测仅基于端口证据 | `CameraDetectToolPage.ets` | 风险标签有端口 |
| 050 | Agent-050 | 网络工具 | 完成 | NetBIOS/SMB 显示 139/445 证据 | `NetBiosToolPage.ets` | 不伪造主机名 |
| 051 | Agent-051 | 专业 UI | 待派发 | 首页对齐概览、测速、报告、工具入口 | `Index.ets` | 首屏层级清晰 |
| 052 | Agent-052 | 专业 UI | 待派发 | 设备页专业资产列表 | `Index.ets`, 设备组件 | 展示证据来源 |
| 053 | Agent-053 | 专业 UI | 待派发 | 测速页突出下载/上传主指标 | `Index.ets` | 一眼看到核心 |
| 054 | Agent-054 | 专业 UI | 待派发 | 统一卡片圆角、阴影、边框 | `theme/*`, 组件 | 视觉一致 |
| 055 | Agent-055 | 专业 UI | 待派发 | 压缩过大空白区域 | `Index.ets`, 组件 | 小屏核心可见 |
| 056 | Agent-056 | 专业 UI | 待派发 | 底部导航减少视觉噪音 | `Index.ets` | 当前 Tab 明确 |
| 057 | Agent-057 | 专业 UI | 完成 | 工具页两列卡片触控区域优化 | `ToolCard.ets`, `Index.ets` | 12 工具两列可点 |
| 058 | Agent-058 | 专业 UI | 待派发 | 统一图标语言 | 工具卡/导航组件 | 图标风格一致 |
| 059 | Agent-059 | 专业 UI | 待派发 | 空/加载/失败三态组件 | `components/*`, 工具页 | 列表工具有三态 |
| 060 | Agent-060 | 专业 UI | 待派发 | 小屏和大屏适配 | `Index.ets`, 工具页 | 无重叠截断 |
| 061 | Agent-061 | 权限隐私 | 待派发 | 权限申请前说明用途 | `Index.ets`, 权限相关页 | 用途清晰 |
| 062 | Agent-062 | 权限隐私 | 待派发 | 权限拒绝后提供降级能力 | `NetworkInfoService.ets`, `Index.ets` | 拒绝仍可测速 |
| 063 | Agent-063 | 权限隐私 | 待派发 | 我的页增加隐私说明 | `Index.ets` 或 Profile 组件 | 本机保存说明 |
| 064 | Agent-064 | 权限隐私 | 待派发 | 检测报告标明数据来源 | 报告组件 | API/HTTP/TCP 来源可见 |
| 065 | Agent-065 | 权限隐私 | 待派发 | 敏感字段脱敏策略 | 模型/展示组件 | MAC/BSSID 可隐藏 |
| 066 | Agent-066 | 权限隐私 | 待派发 | 本地历史清除功能 | `Index.ets` | 可清空历史 |
| 067 | Agent-067 | 权限隐私 | 待派发 | 模拟器结果不当真机结论 | 全局说明/报告 | 模拟器明确标记 |
| 068 | Agent-068 | 权限隐私 | 待派发 | 风险提示避免恐吓式判断 | 文案组件/工具页 | 基于证据表达 |
| 069 | Agent-069 | 权限隐私 | 待派发 | 上传测速说明真实上传测试数据 | `Index.ets` | 开始前或报告可见 |
| 070 | Agent-070 | 权限隐私 | 待派发 | 网络开销提示 | `Index.ets`, 报告 | 数据量和时长明确 |
| 071 | Agent-071 | 性能资源 | 待派发 | 限制并发 TCP 扫描数量 | `LanScanService.ets` | UI 不卡 |
| 072 | Agent-072 | 性能资源 | 待派发 | 测速请求释放资源 | `HttpProbeService.ets` | 连续测速不泄漏 |
| 073 | Agent-073 | 性能资源 | 待派发 | 避免切页后异步回写旧状态 | `Index.ets`, 工具页 | 旧任务不覆盖 |
| 074 | Agent-074 | 性能资源 | 待派发 | 工具页任务取消标记 | 工具页通用组件 | 退出可停止 |
| 075 | Agent-075 | 性能资源 | 待派发 | 减少重复读取网络快照 | `NetworkInfoService.ets`, 状态缓存 | 按需刷新 |
| 076 | Agent-076 | 性能资源 | 待派发 | 扫描大列表分页/懒加载 | `LanScanToolPage.ets` | 全网段不卡 |
| 077 | Agent-077 | 性能资源 | 待派发 | 测速实时进度节流 | `HttpProbeService.ets`, `Index.ets` | 高频回调不卡 |
| 078 | Agent-078 | 性能资源 | 待派发 | 错误日志限制长度 | 历史/日志组件 | 不无限增长 |
| 079 | Agent-079 | 性能资源 | 待派发 | 启动首屏骨架优化 | `Index.ets` | 先显示骨架 |
| 080 | Agent-080 | 性能资源 | 完成 | 性能基准记录 | `docs/*`, scripts | 启动/测速/扫描有记录 |
| 081 | Agent-081 | 测试质量 | 完成 | 构建验证脚本 | `scripts/verify-build.sh` | 一条命令构建 |
| 082 | Agent-082 | 测试质量 | 完成 | 模拟器安装启动脚本 | `scripts/install-start.sh` | 自动安装启动 |
| 083 | Agent-083 | 测试质量 | 完成 | 设备页刷新测试用例 | `docs/*` | 三种环境覆盖 |
| 084 | Agent-084 | 测试质量 | 完成 | 测速测试用例 | `docs/*` | 成功/失败/超时覆盖 |
| 085 | Agent-085 | 测试质量 | 完成 | 工具页测试用例 | `docs/*` | 12 工具有用例 |
| 086 | Agent-086 | 测试质量 | 完成 | 截图验收流程 | `scripts/capture-screen.sh` | 截图可归档 |
| 087 | Agent-087 | 测试质量 | 完成 | 检查 ArkTS 废弃 API | `Index.ets`, `ToolPageShell.ets` | 无废弃警告 |
| 088 | Agent-088 | 测试质量 | 完成 | 检查资源和字符串完整性 | `resources/*`, 文案 | 无缺失资源 |
| 089 | Agent-089 | 测试质量 | 完成 | 增加回归清单 | `docs/*` | 核心功能清单 |
| 090 | Agent-090 | 测试质量 | 完成 | bug 记录模板 | `docs/*` | 模板含复现环境 |
| 091 | Agent-091 | 发布质量 | 完成 | 统一应用名称、图标和标题 | 配置/资源/页面 | 命名一致 |
| 092 | Agent-092 | 发布质量 | 待派发 | 完善设置页 | `Index.ets` 或设置组件 | 节点/范围/超时可配置 |
| 093 | Agent-093 | 发布质量 | 待派发 | 历史报告详情页 | 页面/模型 | 历史可点开 |
| 094 | Agent-094 | 发布质量 | 待派发 | 分享诊断报告 | 报告服务/页面 | 纯文本无敏感字段 |
| 095 | Agent-095 | 发布质量 | 待派发 | 导出报告能力 | 报告服务/页面 | 可保存或复制 |
| 096 | Agent-096 | 发布质量 | 待派发 | 关于页和能力边界说明 | Profile/About | 限制成文 |
| 097 | Agent-097 | 发布质量 | 完成 | 真机测试矩阵 | `docs/*` | WiFi/蜂窝/热点/模拟器 |
| 098 | Agent-098 | 发布质量 | 待派发 | 发布前 UI 走查 | `docs/*`, UI 修复 | 无重叠截断 |
| 099 | Agent-099 | 发布质量 | 待派发 | 发布前功能走查 | `docs/*`, 小修复 | 核心功能可运行或受限 |
| 100 | Agent-100 | 发布质量 | 待派发 | 发布候选版本 | `docs/*`, 配置 | 构建成功且限制成文 |

## 当前派发建议

下一批优先派发不互相冲突的任务：

1. `Agent-017`：网络变化监听，优先新增服务或小范围接入，避免大段改 `Index.ets`。
2. `Agent-011`、`Agent-012`、`Agent-020`：收口默认网络读取、权限拒绝降级和系统未返回字段展示。
3. `Agent-021`：开始测速节点策略专项，只做策略和说明，不与后续真实传输实现混写。

暂缓并串行执行的任务：

- 涉及 `Index.ets` 的 UI 重构任务必须排队。
- 涉及 `HttpProbeService.ets` 的测速任务必须按 021-030 顺序执行。
- 涉及 `LanScanService.ets` 的扫描任务必须按 033-040 和 071 顺序执行。
