# AI 多账号统一网关 + 多出口硬隔离部署包（Ubuntu NUC / QNAP x86_64）

本部署包将 **CLIProxyAPI（v8+）**、**Oh My CPA 控制台**、**sing-box 多出口总控** 和 **Nginx 入口** 封装在同一个 Docker Compose 编排中，不依赖主软路由，直接通过 Docker `internal: true` 纯内网实现 **Fail-Closed（故障即熔断，绝不泄漏宽带真实 IP）**。

## 目录结构

```text
ai-gateway-stack/
├── docker-compose.yml       # 核心编排（含可选 deepseek-web profile）
├── config.yaml.template     # CLIProxyAPI v8 初始配置模板
├── setup.sh                 # 一键初始化与启动脚本
├── check-egress.sh          # 物理断网与 4 出口 IP 一键验收脚本
├── nginx/
│   └── default.conf         # 局域网入口反代（:8317 API / :18080 控制台）
├── sing-box/
│   └── config.json          # 四路独立出口配置（VPS / 链式静态ISP / 旁路路由器）
└── deepseek-web/            # 可选：放入 FreeDeepseekAPI-EN 与 deepseek-auth.json
```

## 快速部署（3 步上线）

### 第 1 步：上传解压并修改出口配置
将本压缩包解压到服务器目录（Ubuntu 建议 `/opt/ai-gateway`，QNAP 建议 `/share/Container/ai-gateway`），打开 `sing-box/config.json` 填入你的实际出口参数：

| 内部端口 | 对应出站标签 | 推荐用途 |
| :--- | :--- | :--- |
| `socks5://sing-box:10801` | `out-vps1` | VPS 1 直出（正规 API Key、低敏账号） |
| `socks5://sing-box:10802` | `out-static-isp` | VPS 1 中转 → 静态住宅/ISP 代理落地（Claude / ChatGPT OAuth） |
| `socks5://sing-box:10803` | `out-router2` | 另一台独立路由器/旁路软路由的 SOCKS5 端口（如 `192.168.1.2:1080`） |
| `socks5://sing-box:10804` | `out-vps2` | VPS 2 独立节点（DeepSeek 网页小号 / 热备 OAuth 号） |

> 如果暂时只用其中 1～2 条出口，保留 `inbounds` 即可，未配置的出口留空或指向 `"block"`，不会影响已配好的出口。

### 第 2 步：一键初始化并启动
```bash
chmod +x setup.sh check-egress.sh
./setup.sh
```
脚本会自动：
1. 生成 `.env`（含 `CPA_MANAGEMENT_KEY`、`OMCPA_MASTER_KEY`、`DS_PROXY_KEY`）——**请立刻异地备份 `.env`**。
2. 生成 `config.yaml` 并自动同步管理密码。
3. 拉起全部容器并检查控制台健康状态。

### 第 3 步：验收隔离效果
```bash
./check-egress.sh
```
确认两件事：
1. `cli-proxy-api` **无法直连公网**（证明 Fail-Closed 生效）。
2. `10801`～`10804` 返回各自对应的独立出口 IP。

## 控制台操作与安全加号流程（防止首次登录串 IP）

浏览器打开 `http://<服务器或NAS内网IP>:18080`，输入 `.env` 中的 `CPA_MANAGEMENT_KEY` 登录：

1. **添加新 OAuth 账号（Claude / ChatGPT / Gemini）**：
   - 先在网络设置里把全局 `proxy-url` 临时改为该账号对应的端口（例如 `socks5://sing-box:10802`）。
   - 在你的防关联浏览器里也挂上**同一个出口 IP**，完成 OAuth 授权。
   - 账号凭证生成后，立刻给该账号凭证单独绑定 `proxy_url: "socks5://sing-box:10802"`。
   - 把全局 `proxy-url` 改回 `socks5://sing-box:10801`。
2. **添加正规 API Key（兜底逃生线）**：
   - 直接在 API 接入里录入 DeepSeek 官方 API、Google AI Studio（Gemini）、OpenRouter 等正规 Key，设为低优先级兜底。
3. **签发客户端密钥**：
   - 为 Codex、Claude Code、OpenCode、Hermes 分别签发独立 Key，便于在控制台单独追踪用量与限额。

## 客户端接入参数（零代理配置）

- **OpenAI 兼容（Codex / OpenCode / Hermes）**：`http://<服务器IP或Tailscale_IP>:8317/v1`
- **Anthropic 兼容（Claude Code）**：`http://<服务器IP或Tailscale_IP>:8317`
- **外出跨网**：在服务端与电脑/iPad 上安装 Tailscale，直接填服务端 Tailscale 内网 IP，无需在公网暴露任何端口。
