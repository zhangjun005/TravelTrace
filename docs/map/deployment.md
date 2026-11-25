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

## 前后端接入

| 数据 | 消费方式 |
| --- | --- |
| 湖北矢量底图 | 前端用 MapLibre 和 PMTiles 读取 `GET /maps/hubei.pmtiles`，可渲染道路、水系、地名、建筑、边界和 POI 等图层。地图样式、中文字体和图标由前端部署，通过同源路径读取瓦片。 |
| 路线预览 | 后端调用 `POST /routing/route`，传有序的 `{lon, lat}` 点和 `costing`（`auto` 或 `pedestrian`）。默认响应含 `trip.summary.length`（请求 `kilometers` 时为公里）、`trip.summary.time`（秒）和 `trip.legs[].shape`。传 `format: "osrm"` 和 `shape_format: "geojson"` 可从 `routes[0].geometry` 直接读取用于前端绘制的 GeoJSON `LineString`。 |
| 湖北提取边界 | `data/maps/source/hubei-boundary.geojson` 是 GeoJSON `MultiPolygon`，可用于地图范围和边界叠加。通过构建资源或业务接口提供给前端。 |
| POI 联调样例 | `data/maps/source/poi-samples.json` 含住宿、餐饮、景点各 6 条分类样例，及指定地点样例。分类样例包含 `id`、`name` 和 `coordinates`。正式点位搜索、入库和标定接口待实现。 |

点位文件使用 WGS84，GeoJSON 坐标按 `[经度, 纬度]` 排列。OSM PBF 和 Valhalla 路网归档用于构建、导入和服务运行。 [GeoJSON 坐标标准](https://www.rfc-editor.org/rfc/rfc7946.html#section-4) · [Valhalla 路由接口](https://valhalla.github.io/valhalla/api/route/api-reference/)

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

本机 Windows 使用 Docker Desktop 的 `desktop-linux` 引擎。从仓库根目录运行相同的 Compose 命令，使用以下命令核对容器所在的引擎。

```powershell
docker --context desktop-linux compose ps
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
