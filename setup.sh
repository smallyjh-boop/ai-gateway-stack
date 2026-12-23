#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo "=== AI 统一多出口网关初始化脚本 (Ubuntu NUC / QNAP x86_64) ==="

# 1. 检查依赖命令
for cmd in docker openssl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "[错误] 未找到命令: $cmd，请先安装后再运行。" >&2
    exit 1
  fi
done

if docker compose version >/dev/null 2>&1; then
  COMPOSE_CMD="docker compose"
elif command -v docker-compose >/dev/null 2>&1; then
  COMPOSE_CMD="docker-compose"
else
  echo "[错误] 未检测到 docker compose 插件或 docker-compose。" >&2
  exit 1
fi

# 2. 创建必要持久化目录
mkdir -p auths logs plugins deepseek-web

# 3. 生成 .env（严禁覆盖已有文件，防止丢失 OMCPA_MASTER_KEY）
if [ ! -f .env ]; then
  (
    umask 077
    cat > .env <<EOF
# 宿主机对外端口（控制台默认 18080，避开 QNAP QTS 8080）
API_PORT=8317
CONSOLE_PORT=18080
TZ=Asia/Bangkok

# CLIProxyAPI 管理密码（也是 Oh My CPA 控制台登录密码）
CPA_MANAGEMENT_KEY=$(openssl rand -hex 24)

# Oh My CPA 数据库加密主密钥（极其重要：请立刻异地备份，丢失后历史数据无法解密）
OMCPA_MASTER_KEY=$(openssl rand -hex 32)

# 可选：FreeDeepseekAPI-EN 内部鉴权密钥
DS_PROXY_KEY=$(openssl rand -hex 24)
EOF
  )
  echo "[已生成] .env 密钥文件（权限 600）。请务必立即备份 .env！"
else
  echo "[保留] 检测到已有 .env，跳过生成以保护 OMCPA_MASTER_KEY。"
fi

# 读取 .env 变量
set -a
# shellcheck disable=SC1091
source .env
set +a

# 4. 生成 config.yaml（仅在不存在时从模板生成）
if [ ! -f config.yaml ]; then
  sed "s/__CPA_MANAGEMENT_KEY__/${CPA_MANAGEMENT_KEY}/g" config.yaml.template > config.yaml
  chmod 600 config.yaml
  echo "[已生成] config.yaml（已自动同步 CPA_MANAGEMENT_KEY）。"
else
  echo "[保留] 检测到已有 config.yaml，跳过覆盖。"
fi

# 5. 检查 sing-box 配置是否已替换占位符
if grep -q "YOUR_VPS1_IP_OR_DOMAIN" sing-box/config.json; then
  echo ""
  echo "[提醒] 检测到 sing-box/config.json 中仍包含默认占位符（YOUR_VPS1_IP_OR_DOMAIN 等）。"
  echo "       请先按你的实际 VPS / 旁路路由器参数修改 sing-box/config.json，然后再重新执行本脚本或运行:"
  echo "       $COMPOSE_CMD up -d"
  echo ""
  read -r -p "是否仍要现在直接启动容器以测试本地架构？[y/N] " ans
  case "${ans:-N}" in
    y|Y) ;;
    *) echo "已暂停启动，改完 sing-box/config.json 后再运行 ./setup.sh 即可。"; exit 0 ;;
  esac
fi

# 6. 启动核心服务栈
echo "[启动中] $COMPOSE_CMD up -d ..."
$COMPOSE_CMD up -d

echo ""
echo "[检查中] 等待控制台健康检查通过..."
for i in $(seq 1 15); do
  if curl -fsS "http://127.0.0.1:${CONSOLE_PORT:-18080}/api/healthz" >/dev/null 2>&1; then
    echo "[成功] 控制台已就绪并连上 CLIProxyAPI！"
    break
  fi
  sleep 2
done

echo ""
echo "============================================================"
echo " 部署完成！"
echo " 控制台地址 : http://<本机或NAS内网IP>:${CONSOLE_PORT:-18080}/"
echo " 登录密码   : 查看当前目录下 .env 中的 CPA_MANAGEMENT_KEY"
echo " Agent API  : http://<本机或NAS内网IP>:${API_PORT:-8317}/v1"
echo " Anthropic  : http://<本机或NAS内网IP>:${API_PORT:-8317}"
echo "============================================================"
echo "提示：如需同时启用 DeepSeek 免费网页代理，请先参考 README.md"
echo "     准备好 deepseek-web/ 目录后执行："
echo "     $COMPOSE_CMD --profile deepseek-web up -d --build"
