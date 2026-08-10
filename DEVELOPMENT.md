# GMod Scanner — 开发心得与经验

> 版本 v5 (Scanner Sombre) · 场景扫描器 · 半成品

## 项目定位
场景几何/实体扫描工具，参考 Show_Hidden 的 autorun 加载模式实现（autorun 直接放 `lua/autorun/` 下，规避部分 addon 加载顺序问题）。

## 核心技术要点
- **加载模式**：`ss_loader.lua` 在 SERVER 端 `AddCSLuaFile` 发送客户端文件，CLIENT 端 `include` 主逻辑——与 `Show_Hidden` 一致的推荐模式。
- **命名规范**：`cl_scanner.lua` 约定 `cl_` 前缀 = 客户端专属。

## 踩过的坑
1. **加载路径**：客户端文件放 `lua/gmod_scanner/` 而非 `lua/autorun/`，避免客户端自动执行顺序问题；SERVER 端显式 `AddCSLuaFile` 控制分发。
2. **版本命名**：沿用 "Scanner Sombre" 名称（v5），与历史上其他扫描器版本区分。

## 下一步规划
- [ ] 明确扫描输出（当前主逻辑较简，待补充实体/几何收集）
- [ ] 与 `gmod-lidar-core` 的采集数据整合

## 关联仓库
- `gmod-lidar-core` — 点云采集（同属场景感知）
- `Show_Hidden`（第三方）— 加载模式参考
