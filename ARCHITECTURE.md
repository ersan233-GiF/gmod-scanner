# GMod Scanner — 架构说明

## 文件结构
```
gmod_scanner/
└── lua/
    ├── autorun/ss_loader.lua        # 加载器（SERVER: AddCSLuaFile / CLIENT: include）
    └── gmod_scanner/cl_scanner.lua  # 客户端扫描逻辑
```

## 加载流程
- SERVER：`AddCSLuaFile("gmod_scanner/cl_scanner.lua")` 发送给客户端
- CLIENT：`include("gmod_scanner/cl_scanner.lua")` 执行扫描

## 依赖
- 仅 GMod，无第三方
