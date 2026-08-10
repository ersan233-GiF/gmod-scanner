# GMod Scanner — 场景扫描器

> 状态: **半成品 / 开发中** · 版本 v5 (Scanner Sombre)

场景扫描工具，参考 Show_Hidden 的 autorun 加载模式实现。

## 安装
将 `gmod_scanner` 文件夹放入 `garrysmod/addons/`。

## 组成
- `lua/autorun/ss_loader.lua` — 加载器
  - SERVER: `AddCSLuaFile` 发送客户端文件
  - CLIENT: 加载 `gmod_scanner/cl_scanner.lua`
- `lua/gmod_scanner/cl_scanner.lua` — 客户端扫描逻辑

## 用途
- 场景几何 / 实体扫描
- 与 lidar_core / game_bridge 配合的数据采集
