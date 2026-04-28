# HarmonyPlayground

一个基于 HarmonyOS / ArkTS 的网络诊断工具实验项目。

> 说明：这是一个半成品项目，不是成熟商业产品。项目目前仍处在持续迭代、验证和重构阶段，功能、界面、准确性和兼容性都还没有完全收口。开源它的目的，是希望其中已经做出来的一些实现、踩坑记录和设计思路，能被其他 HarmonyOS 开发者参考、复用或继续完善。

## 项目定位

本项目尝试把常见网络诊断能力做成一个移动端工具集合，包括：

- 当前网络信息读取
- 默认网络、网关、DNS、IPv6、网络类型展示
- 真实下载 / 上传带宽测速
- 延迟、抖动、分阶段测速报告
- DNS、TCP、UDP、HTTP、连接测试等工具页
- 局域网候选设备发现与开放端口证据展示
- 模拟器 NAT、权限受限、系统未返回字段等能力边界提示

项目的核心原则是：**能从系统 API、真实请求或真实探测得到的数据才展示为结果；不能得到的数据要明确说明受限，不能用假设备、假测速、假状态填充。**

## 当前状态

这是一个半成品，适合学习、研究和继续开发，不建议直接作为生产级工具使用。

已经具备的部分能力：

- 应用可以构建、安装和启动。
- 首页有网络概览、测速卡片、设备页、工具页入口。
- 带宽测速使用真实 HTTP 下载/上传字节统计，并区分下载、上传、延迟阶段。
- 测速支持取消、弱网超时保护、实时速度平滑和报告展示。
- 网络信息尽量使用 HarmonyOS 系统 API 读取，系统未返回时显示受限原因。
- 设备页只展示本机、默认网关或 TCP 探测到的真实证据，不再展示模拟设备。
- 12 个网络工具入口已整理为两列卡片，并能进入独立工具页。
- 仓库中包含迭代路线图、测试用例、回归清单、真机测试矩阵等文档。

仍未完成或需要继续验证的部分：

- 仍需要更多真机、不同网络环境、不同权限状态下的验证。
- 局域网设备发现能力受移动系统权限、网络隔离、防火墙和模拟器 NAT 影响很大。
- 部分工具是应用层替代能力，不等同系统底层命令，例如应用层 Ping 不等同 ICMP Ping。
- UI 仍在持续优化中，部分页面和文案还需要打磨。
- 发布签名、许可证、隐私声明、应用商店合规材料尚未完整整理。
- 当前仓库可能包含大量迭代中的未提交改动，开源前建议再做一次清理。

## 能力边界

请特别注意：

- 本项目只应在你自己的设备、网络或已获授权的环境中使用。
- 模拟器网络结果不能代表真机 WiFi 或真实局域网结果。
- “系统未返回”“权限受限”“模拟器 NAT”是正常边界，不应当被包装成成功结果。
- TCP 端口开放只能说明连接建立成功，不代表已经识别出真实设备类型或服务身份。
- UDP 发送成功不代表目标可达，也不代表对方服务可用。
- 上传测速会真实发送测试数据，请根据网络环境和流量成本自行判断是否运行。

## 运行方式

需要安装 DevEco Studio 和 HarmonyOS SDK。项目当前使用 hvigor 构建。

常用命令：

```bash
npm run verify:build
npm run device:start
npm run device:capture -- screenshot-name
npm run device:cold-start
```

脚本说明：

- `npm run verify:build`：执行 HAP 构建验证。
- `npm run device:start`：安装并启动应用。
- `npm run device:capture -- <name>`：从设备或模拟器截图并保存到 `.hvigor/outputs/`。
- `npm run device:cold-start`：执行连续冷启动冒烟测试。

## 目录说明

```text
entry/src/main/ets/pages/Index.ets              首页、测速、设备页、工具入口
entry/src/main/ets/pages/tools/                独立网络工具页
entry/src/main/ets/services/                   网络信息、测速、扫描、监听等服务
entry/src/main/ets/models/                     页面和工具模型
entry/src/main/ets/components/                 通用 UI 组件
entry/src/main/ets/utils/                      工具函数和统一文案
docs/                                          设计、测试、迭代和质量文档
scripts/                                       构建、安装、截图、冷启动脚本
```

## 文档入口

建议先阅读：

- `docs/100-iteration-optimization-roadmap.md`
- `docs/100-iteration-execution-log.md`
- `docs/network-tool-design-summary.md`
- `docs/regression-checklist.md`
- `docs/real-device-test-matrix.md`
- `docs/speed-test-test-cases.md`
- `docs/tool-pages-test-cases.md`

这些文档记录了项目为什么这样改、哪些能力必须保持真实、哪些地方仍需要继续验证。

## 欢迎继续完善

如果你也在做 HarmonyOS 网络工具、测速工具、局域网诊断、ArkTS 网络 API 实验，欢迎把这个项目当成参考材料。

可以继续推进的方向：

- 完善真机测试和不同网络环境覆盖。
- 把测速报告对象进一步结构化，支持导出和本地历史。
- 优化局域网设备发现的取消、进度、并发和结果解释。
- 补齐隐私说明、权限说明和开源许可证。
- 继续打磨 UI，让它更接近专业测速工具和网络诊断工具。
- 拆分服务层和 UI 层，降低 `Index.ets` 的复杂度。

这个项目还有很多粗糙的地方，但也已经留下了一些可复用的实现和验证路径。希望它能帮到后来的人，哪怕只是少踩一个坑。

## 许可证

当前仓库尚未添加正式开源许可证。正式开源前，请根据你的发布意图选择并添加 `LICENSE` 文件，例如 MIT、Apache-2.0 或其他许可证。
