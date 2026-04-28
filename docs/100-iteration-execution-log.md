# 100 次迭代执行台账

本台账用于记录 `docs/100-iteration-optimization-roadmap.md` 的实际执行进度。规则：

- `完成`：已有代码/文档改动，并且完成对应验证。
- `进行中`：已经开始改动，但还缺最终验证或仍有遗留项。
- `待执行`：尚未开始。
- 每 10 次迭代构成一个阶段，阶段完成前必须执行构建验证。

## 当前运行批次

运行日期：2026-04-28

任务看板：`docs/100-iteration-agent-task-board.md` 已一次性创建 100 个子代理任务，后续按看板派发和验收。

| 迭代 | 阶段 | 状态 | 本轮结果 |
| --- | --- | --- | --- |
| 001 | 运行稳定性与基础可信度 | 完成 | 已新增并执行 10 次冷启动截图验收，截图归档到 `.hvigor/outputs/cold-start-01.png` 至 `cold-start-10.png` |
| 002 | 运行稳定性与基础可信度 | 完成 | 首屏默认状态先渲染，真实网络快照改为 `setTimeout(..., 0)` 后台读取，失败时写入受限快照和诊断日志 |
| 003 | 运行稳定性与基础可信度 | 完成 | 首页体检状态已统一为 `idle/running/success/error/limited/defaultNetwork` 常量 |
| 004 | 运行稳定性与基础可信度 | 完成 | `SectionHeader` 已改为 `@Prop`，设备列表改为 `@State` 驱动 |
| 005 | 运行稳定性与基础可信度 | 完成 | 已移除首页设备列表硬编码假设备 |
| 006 | 运行稳定性与基础可信度 | 完成 | 首页和 12 个工具页已统一权限、模拟器、系统能力受限提示 |
| 007 | 运行稳定性与基础可信度 | 完成 | 工具失败提示和下一步建议已统一到 `ToolLimitMessages`，失败仍保持失败状态，不包装成成功 |
| 008 | 运行稳定性与基础可信度 | 完成 | 首页诊断摘要新增最近诊断日志，记录启动诊断和测速阶段结果 |
| 009 | 运行稳定性与基础可信度 | 完成 | 新增并验证 `scripts/verify-build.sh` 和 `npm run verify:build` |
| 010 | 运行稳定性与基础可信度 | 完成 | 已完成构建、安装、冷启动、截图冒烟入口；待后续补 10 次连续冷启动记录 |
| 011-020 | 真实网络信息读取 | 进行中 | 011 已收口默认网络优先读取，012 已落地权限拒绝降级默认网络，013 已收口系统路由表网关优先，014 已展示系统 DNS 列表并移除虚构 DNS 回退，015 已分开展示 IPv4/IPv6 DNS 与 IPv6 地址受限说明，016 已按 bearerTypes 区分 WiFi/蜂窝/以太网/VPN/模拟器 NAT，017 已落地网络变化监听与自动刷新，018 已增加 RSSI 可懂信号文案，019 已统一网络快照时间戳展示；020 待执行 |
| 021-030 | 真实上传/下载测速 | 进行中 | 021 已落地节点策略和 `latencyUrl` 模型字段，022 已收口下载真实 HTTP 字节统计，023 已收口上传真实 POST 字节统计，024 已落地严格分阶段流转，025 已改为记录真实实测耗时，026 已增加测速取消能力，027 已增加弱网守护超时与部分完成报告，028 已增加实时速度平滑展示；029-030 待执行 |
| 031-040 | 设备管理与真实局域网扫描 | 进行中 | 031 已收口设备页只展示真实证据设备，033 已按系统私有 IPv4/网关生成候选地址，034 已为 TCP 探测增加端口分组/快捷配置；032、035-040 待执行 |
| 041-050 | 网络工具真实能力强化 | 完成 | 041 已明确 Ping 是应用层 TCP 探测，042 已校准 TCP 尝试丢包率和 min/avg/max，043 已展示 A/AAAA/CNAME 能力边界，044 已增强 TCP 自定义端口，045 已明确 UDP 发送限制，046 已增强 HTTP 状态码/响应头/体积/耗时展示，047 已整合连接测试四层，048 已改为路径分段诊断，049 已改为摄像头检测仅基于端口证据，050 已改为 NetBIOS/SMB 仅展示真实发送/连接证据 |
| 051-060 | 专业 UI 与信息架构 | 进行中 | 057 已落地工具入口两列紧凑卡片和 12 项完整入口；051-056、058-060 待执行 |
| 061-070 | 权限、隐私与用户信任 | 待执行 | 待进入第七阶段 |
| 071-080 | 性能与资源控制 | 进行中 | 080 已落地性能基准记录；071-079 待执行 |
| 081-090 | 测试与质量保障 | 完成 | 081-090 已全部落地并完成构建或静态验证 |
| 091-100 | 发布质量与产品完成度 | 进行中 | 091 已统一应用名称/标题，097 已落地真机测试矩阵；092-096、098-100 待执行 |

## 本轮已落地文件

- `scripts/verify-build.sh`：构建验证入口。
- `scripts/install-start.sh`：模拟器安装并启动入口。
- `scripts/capture-screen.sh`：模拟器截图入口。
- `scripts/cold-start-smoke.sh`：连续冷启动冒烟入口，默认执行 10 次 force-stop、启动、等待和截图保存。
- `package.json`：新增 `verify:build`、`device:start`、`device:capture`、`device:cold-start` 命令。
- `entry/src/main/ets/pages/Index.ets`：设备页真实设备刷新逻辑。
- `entry/src/main/ets/components/SectionHeader.ets`：动态标题副文案刷新。
- `entry/src/main/ets/models/AppModels.ets`：`NetworkSnapshot` 增加 IPv6、DNS 列表、默认网络、网卡、来源、时间戳和受限说明字段。
- `entry/src/main/ets/services/NetworkInfoService.ets`：默认网络读取增强，支持系统 DNS 列表、IPv6、网卡名、模拟器 NAT 标记。
- `entry/src/main/ets/pages/Index.ets`：首页网络卡片、状态常量、诊断日志和真实设备刷新继续增强。
- `scripts/install-start.sh`：安装后强制停止旧进程再启动，避免截图验收复用旧 Ability 状态。
- `entry/src/main/ets/utils/ToolLimitMessages.ets`：工具页能力边界统一文案。
- `entry/src/main/ets/pages/tools/*.ets`：12 个工具页统一受限说明，不把失败包装成成功。
- `docs/device-refresh-test-cases.md`：设备页刷新测试用例。
- `docs/speed-test-test-cases.md`：真实上传/下载测速测试用例。
- `docs/tool-pages-test-cases.md`：12 个工具页测试用例。
- `docs/regression-checklist.md`：核心回归清单，覆盖启动、测速、报告、设备刷新、权限和 12 个工具页。
- `docs/bug-report-template.md`：缺陷记录模板，包含环境、权限、真机/模拟器、真实数据证据和复现材料。
- `docs/performance-baseline.md`：性能基准记录模板，覆盖启动、首页可见、10 秒下载/上传测速、扫描和工具页响应。
- `docs/real-device-test-matrix.md`：真机测试矩阵，覆盖 WiFi、蜂窝、热点、模拟器 NAT、权限、VPN/代理、IPv4/IPv6 和 AP 隔离。
- `entry/src/main/resources/base/element/string.json`：模块和入口描述改为中文真实描述。
- `entry/src/main/ets/services/NetworkChangeService.ets`：新增默认网络变化监听服务，1.5 秒去抖，停止时注销 `NetConnection`。
- `entry/src/main/ets/pages/Index.ets`：接入网络变化自动刷新、旧快照请求保护和命名统一。
- `entry/src/main/ets/services/HttpProbeService.ets`：测速节点、默认字节数、采样数和进度区间常量命名，支持 `latencyUrl`。
- `entry/src/main/ets/models/NetworkToolModels.ets`：`BandwidthProbeResult` 增加 `latencyUrl`。
- `docs/speed-test-node-strategy.md`：下载、上传、延迟节点策略与真实字节统计原则。
- `entry/src/main/ets/pages/tools/PingToolPage.ets`：明确 Ping 页面为应用层 TCP 连通性/延迟采样，不等同 ICMP。
- `AppScope/resources/base/element/string.json`：应用显示名统一为“网络诊断工具”。
- `entry/src/main/ets/services/NetworkInfoService.ets`：默认网络返回字段优先覆盖 WiFi 回退值，模拟器 NAT 只标记不伪造网关。
- `entry/src/main/ets/services/DnsService.ets`：系统 DNS 解析能力边界说明，CNAME 未返回时明确能力受限。
- `entry/src/main/ets/pages/tools/DnsToolPage.ets`：DNS 输出按 A/AAAA/CNAME 展示真实返回或受限原因。
- `entry/src/main/ets/services/NetworkInfoService.ets`：权限拒绝或 WiFi 详情受限时降级默认网络，不把 WiFi 详情缺失当作无网络。
- `entry/src/main/ets/services/HttpProbeService.ets`：上传统计区分请求体大小、HTTP 栈确认发送字节和成功上传字节。
- `entry/src/main/ets/pages/tools/TcpToolPage.ets`：TCP 工具增加目标清理、端口校验、服务提示和真实失败原因。
- `entry/src/main/ets/pages/tools/UdpToolPage.ets`：UDP 工具明确发送成功不等于目标可达或端口开放。
- `entry/src/main/ets/services/NetworkInfoService.ets`：网关优先来自系统默认网络路由表，WiFi 网关只作为系统 API 回退值。
- `entry/src/main/ets/services/HttpProbeService.ets`：带宽测速阶段按 latency/download/upload/done 单调流转，下载和上传指标互不混算。
- `entry/src/main/ets/pages/tools/ConnectionTestToolPage.ets`：连接测试按默认网络、DNS、TCP、HTTP 四步定位失败层。
- `entry/src/main/ets/pages/tools/TracerouteToolPage.ets`：Traceroute 改为路径分段诊断，不冒充 TTL 跳点。
- `entry/src/main/ets/services/NetworkInfoService.ets`：系统 DNS 列表只来自系统 API，未返回时展示受限原因，不再回退到 `8.8.8.8`。
- `entry/src/main/ets/services/HttpProbeService.ets`：测速报告中的耗时改为 `Date.now()` 计算的真实运行耗时，不把目标预算当实测值。
- `entry/src/main/ets/pages/tools/CameraDetectToolPage.ets`：摄像头检测只基于开放端口证据展示风险，不用端口关闭推断“没有摄像头”。
- `entry/src/main/ets/pages/tools/NetBiosToolPage.ets`：NetBIOS/SMB 只展示 UDP 137 发送状态和 TCP 139/445 连接证据，不伪造主机名或共享信息。
- `entry/src/main/ets/models/AppModels.ets`：`NetworkSnapshot` 增加 IPv4/IPv6 DNS 分组字段。
- `entry/src/main/ets/pages/tools/LocalInfoToolPage.ets`：本机信息页分开展示 IPv6、IPv4 DNS、IPv6 DNS，系统未返回时显示受限说明。
- `entry/src/main/ets/pages/tools/HttpGetToolPage.ets`：HTTP GET 页展示状态码、耗时、响应头数量/列表、响应体字节数和预览。
- `entry/src/main/ets/components/ToolCard.ets`：工具入口卡片压缩为两列紧凑样式，减少空白并保持触控区域。
- `entry/src/main/ets/services/NetworkInfoService.ets`：网络类型按系统 bearerTypes 映射 WiFi、蜂窝、以太网、VPN 或系统未返回，并保留模拟器 NAT 说明。
- `entry/src/main/ets/pages/Index.ets`：测速中支持取消，取消后报告区和诊断日志展示“已取消”，不生成成功报告。
- `entry/src/main/ets/services/HttpProbeService.ets`：带宽测速增加取消检查，取消后不继续推进后续阶段或发送完成进度。
- `entry/src/main/ets/pages/tools/TcpToolPage.ets`：TCP 端口快捷分组新增 Web、SSH、DNS、SMB、RTSP 和常用扩展，服务名只作为端口用途提示。
- `entry/src/main/ets/services/NetworkInfoService.ets`：新增 `describeWifiSignalStrength`，RSSI 缺失时不推断信号强度。
- `entry/src/main/ets/services/HttpProbeService.ets`：延迟、下载、上传阶段加入请求级守护超时，超时主动销毁请求并记录部分完成/失败原因。
- `entry/src/main/ets/models/AppModels.ets`：设备项增加 `evidenceSource`，测速报告增加阶段部分完成字段。
- `entry/src/main/ets/pages/Index.ets`：设备页展示本机/网关/扫描结果的真实证据来源，空状态解释防火墙、AP 隔离、权限和模拟器 NAT。
- `entry/src/main/ets/utils/TimeFormat.ets`：新增网络快照更新时间格式化，支持未更新、刚刚、秒前、分钟前和时钟时间。
- `entry/src/main/ets/pages/Index.ets`：实时下载/上传速度使用真实 progress 样本做 UI 平滑，最终报告仍使用真实总字节和真实耗时。
- `entry/src/main/ets/services/LanScanService.ets`：局域网候选地址从系统返回的私有 IPv4/网关推导，无地址或公网地址时返回受限原因。

## 本轮验证记录

- `node -e "JSON.parse(...)"`：`package.json ok`。
- `npm run verify:build`：`BUILD SUCCESSFUL`。
- `npm run device:start`：HAP 安装成功，`start ability successfully`。
- `npm run device:capture -- iteration-batch-01`：截图保存到 `.hvigor/outputs/iteration-batch-01.png`。
- `npm run verify:build`：`BUILD SUCCESSFUL in 4 s 489 ms`。
- `npm run device:start`：HAP 安装成功，已在启动前执行 `aa force-stop`。
- `npm run device:capture -- iteration-batch-02-ip-fallback`：截图保存到 `.hvigor/outputs/iteration-batch-02-ip-fallback.png`。
- `bash -n scripts/cold-start-smoke.sh`：通过。
- `node -e "JSON.parse(require('fs').readFileSync('package.json','utf8')); console.log('package.json ok')"`：`package.json ok`。
- `npm run verify:build`：`BUILD SUCCESSFUL in 825 ms`。
- `npm run device:cold-start`：连续 10 次 `start ability successfully`，截图保存到 `.hvigor/outputs/cold-start-01.png` 至 `.hvigor/outputs/cold-start-10.png`。
- `npm run verify:build`：第二批主线程验收通过，`BUILD SUCCESSFUL in 871 ms`。
- `npm run device:start`：第二批主线程验收通过，HAP 安装并启动成功。
- `npm run device:capture -- iteration-batch-03`：截图保存到 `.hvigor/outputs/iteration-batch-03.png`，画面显示系统位置权限弹窗，属于真实权限流程。
- `Agent-087` 非增量构建检查：当前 SDK 下 `this.getUIContext().getRouter().pushUrl/back` 未再出现 `pushUrl/back` 废弃警告。
- `Agent-088` 资源静态检查：资源 JSON、`$string/$media/$color/$profile/$float` 引用、`main_pages` 页面文件、相对 import、`ToolLimitMessages` 成员引用通过。
- `npm run verify:build`：第三批主线程验收通过，`BUILD SUCCESSFUL in 1 s 720 ms`。
- `npm run verify:build`：第四批主线程验收通过，`BUILD SUCCESSFUL in 886 ms`。
- `npm run device:start`：第四批主线程验收通过，HAP 安装成功，`start ability successfully`。
- `npm run device:capture -- iteration-batch-04-network-listener`：截图保存到 `.hvigor/outputs/iteration-batch-04-network-listener.png`，画面显示真实位置权限弹窗，底部状态可见网络变化自动刷新文案。
- `npm run verify:build`：第五批主线程验收通过，`BUILD SUCCESSFUL in 918 ms`。
- `npm run device:start`：第五批主线程验收返回 `start ability successfully`；首次快速截图落在桌面，随后使用同一 bundle 重新启动并延迟截图。
- `npm run device:capture -- iteration-batch-05-restart-check`：截图保存到 `.hvigor/outputs/iteration-batch-05-restart-check.png`，画面显示应用首页和系统位置权限弹窗。
- `npm run verify:build`：第六批主线程验收通过，`BUILD SUCCESSFUL in 1 s 279 ms`。
- `npm run device:start`：第六批主线程验收通过，HAP 安装成功，`start ability successfully`。
- `npm run device:capture -- iteration-batch-06-permission-upload-tcp-udp`：截图保存到 `.hvigor/outputs/iteration-batch-06-permission-upload-tcp-udp.png`，画面显示应用首页、系统位置权限弹窗和可见测速入口。
- `npm run verify:build`：第七批主线程验收通过，`BUILD SUCCESSFUL in 1 s 117 ms`。
- `npm run device:start`：第七批主线程验收返回 `start ability successfully`；首次快速截图落在桌面，随后重新拉起并延迟截图。
- `npm run device:capture -- iteration-batch-07-restart-check`：截图保存到 `.hvigor/outputs/iteration-batch-07-restart-check.png`，画面显示应用首页、系统位置权限弹窗和 10 秒分阶段测速提示。
- `npm run verify:build`：第八批主线程验收通过，`BUILD SUCCESSFUL in 1 s 462 ms`。
- `npm run device:start`：第八批主线程验收通过，HAP 安装成功，`start ability successfully`。
- `npm run device:capture -- iteration-batch-08-dns-duration-camera-netbios`：截图保存到 `.hvigor/outputs/iteration-batch-08-dns-duration-camera-netbios.png`，画面显示应用首页和系统位置权限弹窗，属于真实权限流程。
- `npm run verify:build`：第九批主线程验收通过，`BUILD SUCCESSFUL in 1 s 49 ms`。
- `npm run device:start`：第九批主线程验收通过，HAP 安装成功，`start ability successfully`。
- `npm run device:capture -- iteration-batch-09-ipv6-http-tools-grid`：截图保存到 `.hvigor/outputs/iteration-batch-09-ipv6-http-tools-grid.png`，初次画面仍显示系统位置权限弹窗，属于真实权限流程。
- `hdc shell uitest uiInput click ...`：点击系统权限与底部导航成功，用于进入网络工具页验收。
- `npm run device:capture -- iteration-batch-09-tools-grid-visible`：截图保存到 `.hvigor/outputs/iteration-batch-09-tools-grid-visible.png`，画面显示网络工具页、12 项计数和两列工具卡片。
- `npm run device:capture -- iteration-batch-09-tools-grid-bottom`：截图保存到 `.hvigor/outputs/iteration-batch-09-tools-grid-bottom.png`，画面显示底部“延迟测试/本机信息”两项完整可见。
- `git diff --check -- entry/src/main/ets/pages/Index.ets ... ToolLimitMessages.ets`：第十批主线程空白检查通过。
- `npm run verify:build`：第十批主线程验收通过，`BUILD SUCCESSFUL in 1 s 137 ms`。
- `npm run device:start`：第十批主线程验收通过，HAP 安装成功，`start ability successfully`。
- `npm run device:capture -- iteration-batch-10-cancel-bearer-tcp`：截图保存到 `.hvigor/outputs/iteration-batch-10-cancel-bearer-tcp.png`，画面显示“疑似模拟器 NAT/宿主机网络”网络类型和 10 秒分阶段测速卡片。
- `git diff --check -- entry/src/main/ets/services/NetworkInfoService.ets ... NetworkToolModels.ets`：第十一批主线程空白检查通过。
- `npm run verify:build`：第十一批主线程验收通过，`BUILD SUCCESSFUL in 793 ms`。
- `npm run device:start`：第十一批主线程验收通过，HAP 安装成功，`start ability successfully`。
- `npm run device:capture -- iteration-batch-11-signal-timeout-devices`：截图保存到 `.hvigor/outputs/iteration-batch-11-signal-timeout-devices.png`，画面显示 RSSI 未返回时“信号强度不做推断”和 10 秒目标预算测速说明。
- `npm run device:capture -- iteration-batch-11-device-real-evidence`：截图保存到 `.hvigor/outputs/iteration-batch-11-device-real-evidence.png`，画面显示设备页本机/默认网关均带真实证据来源与模拟器 NAT 限制说明。
- `git diff --check -- entry/src/main/ets/pages/Index.ets ... LocalUnit.test.ets`：第十二批主线程空白检查通过。
- `npm run verify:build`：第十二批主线程验收通过，`BUILD SUCCESSFUL in 5 s 378 ms`。
- `npm run device:start`：第十二批主线程验收通过，HAP 安装成功，`start ability successfully`。
- `npm run device:capture -- iteration-batch-12-time-smoothing-lan-candidates`：截图保存到 `.hvigor/outputs/iteration-batch-12-time-smoothing-lan-candidates.png`，画面显示首页仍正常运行，测速卡保持等待采样状态。

## 本批遗留观察

- 模拟器首次干净安装会弹系统位置权限弹窗，这是读取附近 WiFi/当前 WiFi 信息的真实权限要求；用户拒绝时必须继续通过默认网络完成测速。
- 当前模拟器可通过默认网络拿到 `10.0.2.15`，但部分 WiFi/IP 详情仍可能被系统权限或模拟器网络栈限制，页面必须展示“系统未返回”而不是伪造值。
- 10 次冷启动截图中可见系统启动页和位置权限弹窗；这属于真实系统权限流程，不是黑屏，但后续需要完善权限前置说明与授权后的复测记录。
- 当前构建链未复现 `pushUrl/back` 废弃 API 警告；若其他 IDE/SDK 版本仍误报，需要记录 SDK 版本后再定位。
- 构建仍提示未配置 `signingConfigs`，这是签名配置提示，不影响当前调试构建，但发布前需要处理。

## 下一批执行目标

1. 派发迭代 020：系统未返回字段统一展示。
2. 派发迭代 029：结构化测速报告对象。
3. 派发迭代 032：设备刷新按钮运行态和防重复点击。
4. 派发迭代 051：首页概览、测速、报告与工具入口信息架构继续专业化。
4. 每批完成后运行 `npm run verify:build`、必要时安装启动并截图，然后更新本台账。
