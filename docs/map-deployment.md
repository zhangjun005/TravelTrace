# 湖北地图服务部署

本仓库通过 Docker Compose 启动 Nginx 底图服务和 Valhalla 算路服务。数据目录相对仓库根路径，Windows 与 Linux 服务器使用同一份 Compose 配置。

## 数据文件

| 路径 | 用途 |
| --- | --- |
| `data/maps/hubei.pmtiles` | 湖北全省矢量底图，缩放级别 z0–13 |
| `data/maps/routing/valhalla_tiles.tar` | 湖北驾车和步行路网 |
| `data/maps/routing/valhalla.json` | 与路网一起生成的 Valhalla 运行配置 |
| `data/maps/source/hubei.osm.pbf` | 重新生成路网使用的湖北原始数据 |

底图、原始数据和生成的路网存放在仓库工作目录，由 Git 忽略。部署需要把上表前三个文件随仓库交付，保持相对路径。原始 PBF 只在重建路网时需要。 [湖北 OSM 数据来源](https://download.geofabrik.de/asia/china/hubei.html) · [OSM 数据许可](https://www.openstreetmap.org/copyright)

## 启动与验证

从仓库根目录执行。首次准备镜像需要联网，随后可使用本地镜像、瓦片和路网运行。

```bash
docker compose pull maps
docker compose build routing
docker compose up -d
docker compose ps
curl -fsS -D - -o /dev/null -H 'Range: bytes=0-126' http://127.0.0.1:8080/maps/hubei.pmtiles
curl -fsS http://127.0.0.1:8080/routing/route \
  -H 'Content-Type: application/json' \
  -d '{"locations":[{"lon":114.2902776,"lat":30.5483762},{"lon":114.28566,"lat":30.54509}],"costing":"pedestrian","units":"kilometers"}'
```

瓦片请求预期返回 `206 Partial Content`，算路预期返回 `trip.status=0`、路线形状、距离和耗时。服务默认绑定 `127.0.0.1:8080`。服务器上可通过站点反向代理接入 `/maps/` 和 `/routing/route`，端口冲突时可设置 `TRAVELTRACE_MAPS_PORT`。

本机 Windows 使用 E 盘 `TravelTrace-Docker` 环境。重启 Windows 后，可从 PowerShell 打开该环境，再在 Linux shell 中启动服务。开发期间保持此会话打开，让 Windows 浏览器可以访问本地服务。

```powershell
wsl -d TravelTrace-Docker -u root --cd /mnt/e/works/TravelTrace
```

```bash
docker compose up -d
```

## 重建路网

将湖北 PBF 放在 `data/maps/source/hubei.osm.pbf`。先构建运行所需的 Valhalla 镜像，再启动路网构建容器。构建容器禁用网络，产物写入 `data/maps/routing/`。

```bash
docker compose build routing
docker compose --profile map-build run --rm build-routing
docker compose restart routing
```

部署到 Linux 服务器时，可在开发机将三个运行文件打包，再传输到同版本的仓库根目录解包。

```bash
tar -cf traveltrace-maps.tar data/maps/hubei.pmtiles data/maps/routing/valhalla_tiles.tar data/maps/routing/valhalla.json
```
