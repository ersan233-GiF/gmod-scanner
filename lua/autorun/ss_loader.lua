-- Scanner Sombre v5 — autorun loader
-- 参考 Show_Hidden 的模式: autorun 直接在 lua/autorun/ 下

if SERVER then
    AddCSLuaFile("gmod_scanner/cl_scanner.lua")
    print("[Scanner Sombre] Server: AddCSLuaFile sent")
else
    include("gmod_scanner/cl_scanner.lua")
    print("[Scanner Sombre] Client: scanner loaded")
end
