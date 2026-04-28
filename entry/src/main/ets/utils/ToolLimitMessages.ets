export class ToolLimitMessages {
  static readonly COMMON_BOUNDARY: string = '结果仅来自 HarmonyOS 应用可访问的系统 API 和应用层网络请求；模拟器、权限、代理、证书或系统能力受限时会显示失败或 --，不会补造网络、设备、测速或端口结果。';
  static readonly VERIFY_ON_DEVICE: string = '模拟器结果不能代表真实局域网或设备能力，涉及 Wi-Fi、UDP、扫描、端口和摄像头识别时请在真机同 Wi-Fi 环境复测。';
  static readonly HTTP_FALLBACK: string = '若结果失败，请先用 HTTP GET、DNS 和 TCP 逐项交叉验证，不把受限或超时包装成成功。';
  static readonly DNS_FAILURE_ACTION: string = '下一步：先用 HTTP GET 验证默认网络，再换公共域名排除域名拼写或解析记录问题；若仅模拟器失败，检查代理/DNS 设置并在真机复测。';
  static readonly TCP_UNREACHABLE_ACTION: string = '下一步：先确认 DNS 与 HTTP GET 是否可用，再检查目标服务是否监听、端口是否被防火墙/代理/运营商策略拦截；局域网目标请换真机同 Wi-Fi 复测。';
  static readonly HTTP_FAILURE_ACTION: string = '下一步：先分别测试 DNS 和 TCP 端口；HTTPS 失败时检查代理、系统证书和目标站点访问限制，也可切换公共 HTTPS 站点交叉验证。';
  static readonly UDP_LIMITED_ACTION: string = '下一步：若是 UDP 53 先用 DNS 查询交叉验证；广播、137/161/500 等局域网探测请在真机同 Wi-Fi 下复测，并确认网络权限。';
  static readonly SCAN_EMPTY_ACTION: string = '下一步：先用本机信息确认 IP/网关，再用 TCP 测试路由器 80/443/445/554 等端口；无结果时检查 Wi-Fi/位置权限并换真机同 Wi-Fi。';
  static readonly PERMISSION_LIMITED_ACTION: string = '下一步：检查网络、Wi-Fi 和位置权限是否已授权；模拟器字段缺失时请在真机连接目标 Wi-Fi 后刷新。';
  static readonly EMULATOR_LIMITED_ACTION: string = '下一步：模拟器受限时不要按成功解读，请换真机同 Wi-Fi 复测，并用 HTTP GET、DNS、TCP 逐项确认链路。';
  static readonly SPEED_NODE_UNREACHABLE_ACTION: string = '下一步：先用 HTTP GET 打开测速下载地址，再检查 DNS、证书、代理和 POST 上传限制；可切换节点或真机网络复测。';

  static readonly PING: string = 'HarmonyOS 应用侧不直接执行系统 ICMP Ping，当前只用 TCP 端口连接耗时替代采样；端口关闭、超时或模拟器策略受限会按失败展示。';
  static readonly DNS: string = '当前使用系统 DNS API，TTL、CNAME 和自定义 DNS 服务器字段可能无法完整获取；解析失败或无记录会按失败/空结果展示，不生成模拟记录。';
  static readonly TCP: string = 'TCP 工具只判断指定主机端口的应用层连接结果；关闭、超时、防火墙或模拟器策略限制都会显示为不可达/失败。服务提示只是端口用途提示，不代表真实服务识别。';
  static readonly UDP: string = 'UDP 发送成功不代表对方收到，也不代表端口开放；无响应不代表目标不存在，广播和局域网能力可能受模拟器限制。';
  static readonly HTTP: string = 'HTTP 工具只展示实际请求返回的状态码、响应头、正文大小和总耗时；DNS/TCP/TLS/TTFB 分段耗时不可用时不会推算或伪造。';
  static readonly CONNECTION: string = '连接测试按默认网络、DNS、TCP 顺序检查；任一环节失败都会保留失败状态，请结合 HTTP GET 和真机结果判断。';
  static readonly LAN_SCAN: string = '仅在用户点击后扫描当前局域网候选地址和常用端口；无开放端口不代表设备不存在，也不会补造设备列表。';
  static readonly CAMERA: string = '仅识别局域网资产的 RTSP/HTTP 等端口特征，不进行弱口令测试、未授权访问或视频流读取；未发现不代表没有摄像设备。';
  static readonly NETBIOS: string = 'NetBIOS 仅发送 UDP 137 探测并辅以 TCP 139/445 判断；未响应不代表目标不存在，不解析或伪造完整名称表。';
  static readonly LOCAL_INFO: string = 'SSID、BSSID、RSSI、链路速率、IP、网关和 DNS 列表取自系统返回值；权限或模拟器受限时显示 -- 或系统未返回，不猜测本机网络信息。';
  static readonly LATENCY: string = '延迟测试使用 HTTP 请求总耗时作为样本；失败目标不计入平均值，成功数量和平均延迟只来自真实返回。';
  static readonly TRACEROUTE: string = '当前不会修改 TTL 获取每跳路由，只展示本机、网关、DNS、TCP 的应用层分段诊断结果；缺失字段会显示 --。';
}
