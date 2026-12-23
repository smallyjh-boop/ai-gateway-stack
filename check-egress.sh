#!/usr/bin/env bash
set -euo pipefail

echo "=== 1. 验证 Fail-Closed（业务容器物理断网测试）==="
echo "尝试从 cli-proxy-api 容器直连外网（预期：失败/超时，证明绝不漏主宽带 IP）..."
if docker exec cli-proxy-api sh -c "wget -qO- --timeout=3 https://api.ipify.org 2>/dev/null || curl -fsS --max-time 3 https://api.ipify.org 2>/dev/null"; then
  echo "[警告] 容器竟然能直连外网！请检查 docker-compose.yml 中 ai-internal 是否设置了 internal: true。"
else
  echo "[通过] cli-proxy-api 无法直连公网，Fail-Closed 硬隔离生效！"
fi

echo ""
echo "=== 2. 验证 sing-box 四个独立出口 IP ==="
for port in 10801 10802 10803 10804; do
  printf "端口 %-5s -> " "$port"
  ip=$(docker run --rm --network "$(docker inspect -f '{{range $k,$v := .NetworkSettings.Networks}}{{$k}} {{end}}' cli-proxy-api | awk '{print $1}')"     curlimages/curl:8.11.1 -fsS --max-time 8 --socks5-hostname "sing-box:${port}" https://api.ipify.org 2>/dev/null || echo "连接失败（未配置或节点不可用）")
  echo "$ip"
done
