# 湖北全省离线地图调研

调研日期 2026-11-12。湖北全省底图、业务点位标定和省内驾车、步行算路都可以自托管。首次准备数据和软件需要联网，部署好后，浏览器只访问 TravelTrace，算路服务只读取本地路网。高德原版底图如需离线自托管，须取得对应授权。 [高德开放平台服务协议](https://lbs.amap.com/pages/terms)

## 本机验证

| 项目 | 方法和结果 |
| --- | --- |
| 湖北全省底图 | 用 Geofabrik 的湖北提取边界，从 Protomaps 的 OSM 底图裁出 z0–13 的 PMTiles。实测文件为 57,587,914 字节，归档校验通过。武汉视口实际渲染了道路和地名。 |
| 断网加载 | 在 Windows 的 Edge 空缓存会话中仅允许访问本机测试服务。加载地图并完成点位操作后，PMTiles 共收到 16 次 HTTP 206 分段读取，浏览器无外部请求。原型使用本地 JS、CSS、系统字体和样式。 |
| 点位标定 | 从湖北 OSM 数据取出「黄鹤楼公园」点位，在本地按名称检索并标记。随后点击地图另选坐标、拖动微调、保存至本机 SQLite。刷新后读取到相同坐标并恢复标记。 |
| 本地算路 | 将 56,375,551 字节的 `hubei-latest.osm.pbf` 在现有 Ubuntu WSL2 内用 Valhalla 3.9.1 构建路网，约 15 秒、117 MiB。Valhalla 在本地进程读取路网并返回路线形状、距离、耗时。 |

| 本地算路样例 | 距离 | 路网预计耗时 |
| --- | ---: | ---: |
| 武汉至宜昌，驾车 | 318.012 km | 约 3 小时 7 分钟 |
| 武汉至恩施，驾车 | 516.023 km | 约 5 小时 1 分钟 |
| 武汉市内，步行 | 849 m | 约 10 分钟 |

浏览器和算路分别验证。正式前端与算路服务的联调、各地市州和省直辖县级行政区抽检、目标服务器并发压测仍待完成。底图原型采用 Protomaps 现成瓦片裁剪。另试的 Planetiler 默认制图流程需要全球辅助数据，C 盘空间检查未通过。原型的 Windows 临时资源与 WSL2 虚拟磁盘均位于 C 盘，以上用时仅代表本机。 [湖北 OSM 数据](https://download.geofabrik.de/asia/china/hubei.html) · [PMTiles 裁剪与校验](https://docs.protomaps.com/pmtiles/cli) · [Valhalla 路网构建](https://valhalla.github.io/valhalla/building/)

## 点位如何标定

1. **直接选点**。旅行社或商户点击底图获得经纬度，拖动校正并保存。酒店和景点可以把展示点标在主体位置，把算路入口标在访客实际到达的位置。MapLibre 的点击和拖动事件在浏览器内完成。 [点击取坐标](https://maplibre.org/maplibre-gl-js/docs/API/classes/MapMouseEvent/) · [可拖动标记](https://maplibre.org/maplibre-gl-js/docs/examples/create-a-draggable-marker/)
2. **搜点后标定**。将名称、类别、行政区和坐标导入业务数据库，支持按名称和类别查找。结果由商户或旅行社确认；空结果时仍能手动选点。黄鹤楼同名结果中就有公交站。面积要素用于候选落点时，可提取其代表点，实际入口由人工核对。 [Geofabrik GIS 数据模型](https://download.geofabrik.de/osm-data-in-gis-formats-free.pdf)
3. **批量导入**。允许从商户自有且坐标系已知的资源表导入名称、类别、地址和坐标，记录来源与确认状态。业务库与 GeoJSON 统一使用 WGS84，经纬度传输顺序为 `[经度, 纬度]`。高德坐标为 GCJ-02，已有点需识别坐标系后重新标定或通过获授权的流程转换。 [GeoJSON RFC 7946](https://www.rfc-editor.org/rfc/rfc7946.html#section-4) · [高德坐标说明](https://lbs.amap.com/faq/advisory/others/39838)

对实测湖北 PBF 的带名 OSM 要素计数如下，节点、面和关系均纳入，未按真实商户去重。

| 类别 | 标签范围 | 带名要素 |
| --- | --- | ---: |
| 住宿 | 酒店、旅馆、青旅、公寓、度假村等 | 392 |
| 餐饮 | 餐厅、快餐、咖啡馆、美食广场 | 1,207 |
| 景点 | 景点、博物馆、主题公园、动物园、观景点、水族馆 | 408 |

这份数据可作为本地候选点目录。商户自有数据可补充营业场所和入口，3 万条压测资源继续用合成数据生成。如果产品需要输入门牌地址自动落点，可另行评估本地 Nominatim。命中率取决于湖北源数据的门牌覆盖，当前未验证。 [Nominatim 数据导入](https://nominatim.org/release-docs/latest/admin/Import/)

## 部署与验收

- **底图**。先裁剪湖北全省的 Protomaps PMTiles，在街区视角试验 z14–15 的实际细节和体积。放大超过瓦片最高级别时会复用已有瓦片，新增道路细节取决于数据和切片级别。需要统一底图和路网的数据快照时，可改用 Planetiler 在构建机离线制图。将 PMTiles、MapLibre JS/CSS、样式、图标和所需字体资源同源部署。验证 Nginx 对 Range 请求返回 `206`，空缓存浏览器仍能显示中文地名。 [PMTiles 地图集成](https://docs.protomaps.com/pmtiles/maplibre) · [地图资源自托管](https://docs.protomaps.com/guide/security-privacy)
- **算路**。在构建机预生成湖北路网，服务器以本地 Valhalla 提供驾车和步行预览。路线耗时来自离线路网模型。省界附近如果存在出省后再入省的路线，再按样例检查是否需要给路网增加周边缓冲区。 [Valhalla 路由模式](https://valhalla.github.io/valhalla/api/route/api-reference/)
- **压测**。4 核 8 GB 机器用于静态服务、业务库、应用和路由服务，构建工作在部署前完成。瓦片请求、路线请求、业务 API 分别记录吞吐、延迟和内存占用，再跑含地图的端到端场景。浏览器及服务器仅允许访问测试网段，检查瓦片、中文标注、点位增改回读、跨市路线和高德调用数为零。地图点位接口按可视范围筛选，低缩放级别可聚合。 [MapLibre 点聚合](https://maplibre.org/maplibre-gl-js/docs/examples/create-and-style-clusters/)
- **数据许可**。使用 OSM 底图时显示来源署名。若面向公众发布，在发布前核对地图审核和审图号要求。 [OpenStreetMap 数据许可](https://www.openstreetmap.org/copyright) · [地图管理条例](https://www.mee.gov.cn/zcwj/gwywj/202001/t20200114_759322.shtml)
