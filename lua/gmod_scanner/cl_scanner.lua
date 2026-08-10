-- ============================================================
-- GMod Scanner Sombre v4 — LIDAR点云雷达系统
-- ============================================================
-- GMod 2026.04 兼容版: 全局render函数(BrushMaterialOverride/
-- SetColorModulation/SuppressEngineLighting)已失效。
-- 采用纯点云方案 — Scanner Sombre 风格点云覆盖层。
-- ============================================================

local SYS = SYS or {}
SYS.scanner = false       -- 默认关闭，使用 lidar_core 代替
SYS.radar = false         -- 默认关闭
SYS.labels = false        -- 默认关闭
SYS.boundary = false      -- 默认关闭
SYS.hud = false           -- 默认关闭
SYS.trail = false         -- 默认关闭
SYS.crosshair = false     -- 默认关闭
SYS.coords = false        -- 默认关闭
SYS.minimap = false       -- 默认关闭

-- 轨迹存储
SYS.trailPoints = {}
SYS.maxTrail = 300

-- ============================================================
-- PART 1: LIDAR 球面射线扫描
-- ============================================================
SYS.pointLimit = 80000
SYS.scanRange = 4000
SYS.raysPerFrame = 150
SYS.pointSize = 3.5
SYS.fadeTime = 45
SYS.points = {}
SYS.scanIndex = 1
SYS.totalRays = 0
SYS.renderCount = 0
SYS.lastScanPos = nil

-- 预计算球面采样方向
local scanDirs = {}
do
    local as, em, eM, es = 180, -40, 40, 16
    for ei = 0, es do
        local el = em + (eM - em) * (ei / es)
        local st = as
        if math.abs(el) > 30 then st = math.floor(as * 0.5) end
        if math.abs(el) > 35 then st = math.floor(as * 0.3) end
        for ai = 0, st - 1 do
            local az = (ai / st) * 360
            scanDirs[#scanDirs + 1] = Angle(el, az, 0):Forward()
        end
    end
end

-- 表面颜色采样 (基于实体类型和高度)
local function SampleColor(ent, hitpos, dist)
    if not IsValid(ent) then return Color(0, 200, 100, 255) end
    if ent:IsWorld() then
        local h = math.Clamp((hitpos.z + 500) / 1500, 0, 1)
        return Color(h * 150 + 50, (1 - h) * 200 + 50, (0.5 - math.abs(h - 0.5)) * 200 + 50, 255)
    end
    local cls = ent:GetClass()
    if ent:IsPlayer() then return Color(0, 255, 100, 255)
    elseif ent:IsNPC() then return Color(255, 150, 0, 255)
    elseif cls:find("prop_physics") then return Color(100, 180, 255, 255)
    elseif cls:find("door") then return Color(255, 255, 100, 255)
    else
        local col = ent:GetColor()
        if col and (col.r ~= 255 or col.g ~= 255 or col.b ~= 255) then
            return Color(col.r, col.g, col.b, 255)
        end
        return Color(0, 220, 120, 255)
    end
end

-- Think hook: LIDAR扫描
hook.Add("Think", "SS_Lidar", function()
    if not SYS.scanner then return end
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then return end
    
    local ep = ply:EyePos()
    local ea = ply:EyeAngles()
    local ct = CurTime()
    
    if SYS.lastScanPos then
        if ep:Distance(SYS.lastScanPos) > 100 then
            local np = {}
            for _, pt in ipairs(SYS.points) do
                if pt.pos:Distance(ep) < SYS.scanRange * 1.5 and ct - pt.time < SYS.fadeTime then
                    np[#np + 1] = pt
                end
            end
            SYS.points = np
            SYS.scanIndex = 1
            SYS.lastScanPos = ep
        end
    else
        SYS.lastScanPos = ep
    end
    
    local si = SYS.scanIndex
    for i = 1, SYS.raysPerFrame do
        local di = ((si + i - 2) % #scanDirs) + 1
        local d = scanDirs[di]
        local wd = ea:Forward() * d.x + ea:Right() * d.y + ea:Up() * d.z
        wd:Normalize()
        
        local tr = util.TraceLine({
            start = ep, endpos = ep + wd * SYS.scanRange,
            mask = MASK_SOLID_BRUSHONLY, filter = {ply}
        })
        if tr.Hit then
            local dist = ep:Distance(tr.HitPos)
            local alpha = math.Clamp(255 * (1 - dist / SYS.scanRange), 30, 255)
            local col = SampleColor(tr.Entity, tr.HitPos, dist)
            col.a = alpha
            SYS.points[#SYS.points + 1] = {
                pos = tr.HitPos, color = Color(col.r, col.g, col.b, alpha),
                time = ct, normal = tr.HitNormal, dist = dist,
            }
        end
    end
    SYS.scanIndex = si + SYS.raysPerFrame
    SYS.totalRays = SYS.totalRays + SYS.raysPerFrame
    
    while #SYS.points > SYS.pointLimit do
        table.remove(SYS.points, 1)
    end
end)

-- ============================================================
-- PART 2: 点云渲染
-- ============================================================
local matDot = CreateMaterial("ss_dot", "UnlitGeneric", {
    ["$basetexture"] = "sprites/light_glow02",
    ["$vertexcolor"] = 1, ["$vertexalpha"] = 1,
    ["$additive"] = 1, ["$translucent"] = 1,
})

hook.Add("PostDrawOpaqueRenderables", "SS_Points", function()
    if not SYS.scanner then return end
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    
    local curTime = CurTime()
    local eyePos = ply:EyePos()
    local maxDist = SYS.scanRange * 1.2
    local renderCount = 0
    
    if matDot and not matDot:IsError() then
        render.SetMaterial(matDot)
    end
    
    for _, pt in ipairs(SYS.points) do
        local dist = eyePos:Distance(pt.pos)
        if dist <= maxDist then
            local age = curTime - pt.time
            if age <= SYS.fadeTime then
                local size = SYS.pointSize * (1 - dist / maxDist * 0.7)
                size = math.max(size, 0.8)
                local fadeAlpha = math.Clamp(1 - age / SYS.fadeTime, 0, 1)
                local fa = math.floor(pt.color.a * fadeAlpha)

                render.DrawQuadEasy(pt.pos, (eyePos - pt.pos):GetNormalized(), size, size,
                    Color(pt.color.r, pt.color.g, pt.color.b, fa))
                renderCount = renderCount + 1
            end
        end
    end
    SYS.renderCount = renderCount
end)

-- ============================================================
-- PART 3: NavMesh 地形边界检测
-- ============================================================
SYS.boundaryPoints = {}
local boundaryTime = 0

hook.Add("Think", "SS_Boundary", function()
    if not SYS.boundary then return end
    if CurTime() - boundaryTime < 3 then return end
    boundaryTime = CurTime()
    
    local areas = navmesh and navmesh.GetAllNavAreas and navmesh.GetAllNavAreas() or {}
    if #areas == 0 then return end
    
    local gridSize = 100
    local grid = {}
    for _, area in ipairs(areas) do
        local c = area:GetCenter()
        local gx, gy = math.floor(c.x / gridSize), math.floor(c.y / gridSize)
        local key = gx .. "_" .. gy
        if not grid[key] then grid[key] = {} end
        grid[key][#grid[key] + 1] = Vector(c.x, c.y, c.z)
    end
    
    SYS.boundaryPoints = {}
    for key, cells in pairs(grid) do
        local gx, gy = key:match("(-?%d+)_(-?%d+)")
        gx, gy = tonumber(gx), tonumber(gy)
        local neighbors = 0
        for dx = -1, 1 do
            for dy = -1, 1 do
                if not (dx == 0 and dy == 0) then
                    if grid[(gx+dx) .. "_" .. (gy+dy)] then neighbors = neighbors + 1 end
                end
            end
        end
        if neighbors < 8 then
            for _, cell in ipairs(cells) do
                SYS.boundaryPoints[#SYS.boundaryPoints + 1] = cell
            end
        end
    end
end)

hook.Add("PostDrawOpaqueRenderables", "SS_BoundaryDraw", function()
    if not SYS.boundary or not SYS.scanner then return end
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    local eyePos = ply:EyePos()
    for _, bp in ipairs(SYS.boundaryPoints) do
        if bp:Distance(eyePos) <= 2500 then
            render.DrawLine(Vector(bp.x-10, bp.y, bp.z), Vector(bp.x+10, bp.y, bp.z), Color(255, 100, 0, 80), true)
            render.DrawLine(Vector(bp.x, bp.y-10, bp.z), Vector(bp.x, bp.y+10, bp.z), Color(255, 100, 0, 80), true)
        end
    end
end)

-- ============================================================
-- PART 4: 2D LIDAR 点状雷达 (左上角)
-- ============================================================
local RADAR = {cx = 185, cy = 165, radius = 155, range = 3000}

hook.Add("HUDPaint", "SS_Radar", function()
    if not SYS.radar or not SYS.scanner then return end
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    
    local px, py = ply:GetPos().x, ply:GetPos().y
    local ea = ply:EyeAngles()
    local range = RADAR.range
    local scale = RADAR.radius / range
    local cx, cy, cr = RADAR.cx, RADAR.cy, RADAR.radius
    
    draw.RoundedBox(0, cx-cr-4, cy-cr-4, cr*2+8, cr*2+8, Color(0,0,0,120))
    
    for i = 1, 4 do
        local r = cr * i / 4
        surface.SetDrawColor(0, 150, 60, 30)
        for j = 1, 64 do
            local a1 = (j-1)/64*math.pi*2; local a2 = j/64*math.pi*2
            surface.DrawLine(cx+math.cos(a1)*r, cy+math.sin(a1)*r, cx+math.cos(a2)*r, cy+math.sin(a2)*r)
        end
        draw.SimpleText(math.floor(range*i/4), "DermaDefault", cx+r-8, cy, Color(0,140,70,100), TEXT_ALIGN_CENTER)
    end
    
    surface.SetDrawColor(0, 200, 80, 50)
    surface.DrawLine(cx-cr, cy, cx+cr, cy)
    surface.DrawLine(cx, cy-cr, cx, cy+cr)
    
    for _, pt in ipairs(SYS.points) do
        local dx = (pt.pos.x-px)*scale; local dy = (pt.pos.y-py)*scale
        local ang = -math.rad(ea.yaw)
        local rx = dx*math.cos(ang)-dy*math.sin(ang)
        local ry = dx*math.sin(ang)+dy*math.cos(ang)
        if math.abs(rx)<cr and math.abs(ry)<cr then
            local h = math.Clamp((pt.pos.z-ply:GetPos().z+200)/400, 0, 1)
            surface.SetDrawColor(math.floor(h*220+30), math.floor((1-math.abs(h-0.5)*2)*200+30), math.floor((1-h)*220+30), 160)
            surface.DrawRect(cx+rx-0.4, cy+ry-0.4, 0.8, 0.8)
        end
    end
    
    local fr = math.rad(35)
    surface.SetDrawColor(0, 255, 100, 20)
    for j = 1, 20 do
        local a1 = -fr+(j-1)/20*fr*2; local a2 = -fr+j/20*fr*2
        surface.DrawLine(cx+math.cos(a1)*cr*0.7, cy+math.sin(a1)*cr*0.7, cx+math.cos(a2)*cr*0.7, cy+math.sin(a2)*cr*0.7)
    end
    surface.DrawLine(cx, cy, cx+math.cos(-fr)*cr*0.7, cy+math.sin(-fr)*cr*0.7)
    surface.DrawLine(cx, cy, cx+math.cos(fr)*cr*0.7, cy+math.sin(fr)*cr*0.7)
    surface.SetDrawColor(0, 255, 100, 255)
    surface.DrawRect(cx-2, cy-2, 4, 4)
    
    draw.SimpleText("LIDAR", "DefaultSmall", cx, cy-cr-10, Color(0,200,100,160), TEXT_ALIGN_CENTER)
    draw.SimpleText(string.format("%.0fm", range), "DermaDefault", cx+cr+4, cy, Color(0,140,70,100))
end)

-- ============================================================
-- PART 5: 实体检测标注
-- ============================================================
hook.Add("HUDPaint", "SS_Labels", function()
    if not SYS.labels then return end
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    local eyePos = ply:EyePos()
    
    for _, ent in ipairs(ents.FindInSphere(eyePos, 3000)) do
        if ent ~= ply and IsValid(ent) then
            local epos = ent:GetPos()
            local dist = eyePos:Distance(epos)
            local sp = epos:ToScreen()
            if sp.visible then
        
        local col = Color(150, 150, 150, 200)
        local cls = ent:GetClass()
        if ent:IsPlayer() then col = Color(0, 255, 100, 220)
        elseif ent:IsNPC() then col = Color(255, 150, 0, 200)
        elseif cls:find("prop_physics") then col = Color(100, 180, 255, 150)
        elseif cls:find("door") then col = Color(255, 255, 100, 180)
        elseif cls:find("weapon") then col = Color(255, 100, 255, 180) end
        
        local size = 10*(1-dist/3000)+3
        surface.SetDrawColor(col.r, col.g, col.b, col.a)
        surface.DrawOutlinedRect(sp.x-size, sp.y-size, size*2, size*2)
        
        local name = ent:IsPlayer() and ent:Nick() or cls
        if dist < 2000 then
            draw.SimpleText(name, "DermaDefault", sp.x, sp.y-size-10, Color(col.r, col.g, col.b, 180), TEXT_ALIGN_CENTER)
        end
            end -- sp.visible
        end -- valid ent & not ply
    end
end)

-- ============================================================
-- PART 6: 状态面板 (左下)
-- ============================================================
hook.Add("HUDPaint", "SS_Status", function()
    if not SYS.hud then return end
    local x, y = 10, ScrH() - 85
    draw.RoundedBox(2, x-2, y-2, 210, 78, Color(0,0,0,120))
    draw.SimpleText(string.format("POINTS: %d", #SYS.points), "DefaultSmall", x, y, Color(0,255,100,200))
    draw.SimpleText(string.format("RAYS: %d", SYS.totalRays), "DefaultSmall", x, y+16, Color(0,200,150,200))
    draw.SimpleText(string.format("RENDER: %d/f", SYS.renderCount or 0), "DefaultSmall", x, y+32, Color(0,180,120,200))
    draw.SimpleText(string.format("BOUNDARY: %d", #(SYS.boundaryPoints or {})), "DefaultSmall", x, y+48, Color(255,120,0,180))
    draw.SimpleText("SCANNER v4", "DefaultSmall", x, y+64, Color(0,150,100,160))
end)

-- ============================================================
-- PART 7: HUD 框架 (扫描线 + 边框)
-- ============================================================
hook.Add("HUDPaint", "SS_HUD_Frame", function()
    if not SYS.hud then return end
    local sw, sh = ScrW(), ScrH()
    local t = CurTime()
    
    for y = 60, sh, 60 do
        surface.SetDrawColor(0, 80, 40, 40)
        surface.DrawLine(0, y, sw, y)
        draw.SimpleText(math.floor((sh-y)/sh*100).."m", "DefaultSmall", 5, y-6, Color(0,150,200,120))
    end
    
    local sy = t * 100 % sh
    surface.SetDrawColor(0, 255, 100, 80)
    surface.DrawLine(0, sy, sw, sy)
    
    surface.SetDrawColor(0, 255, 100, 100)
    surface.DrawOutlinedRect(2, 2, sw-4, sh-4)
    
    local cl = 25
    surface.DrawLine(2,2+cl,2,2); surface.DrawLine(2,2,2+cl,2)
    surface.DrawLine(sw-2-cl,2,sw-2,2); surface.DrawLine(sw-2,2,sw-2,2+cl)
    surface.DrawLine(2,sh-2-cl,2,sh-2); surface.DrawLine(2,sh-2,2+cl,sh-2)
    surface.DrawLine(sw-2-cl,sh-2,sw-2,sh-2); surface.DrawLine(sw-2,sh-2,sw-2,sh-2-cl)
end)

-- ============================================================
-- PART 8: 移动轨迹预绘制 (3D世界线 + 屏幕拖尾)
-- ============================================================
hook.Add("Think", "SS_Trail", function()
    if not SYS.trail then return end
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then return end
    
    local pos = ply:GetPos()
    local vel = ply:GetVelocity()
    local ct = CurTime()
    
    if vel:Length() > 10 then
        local last = SYS.trailPoints[#SYS.trailPoints]
        if not last or pos:Distance(last.pos) > 8 then
            SYS.trailPoints[#SYS.trailPoints + 1] = {pos = pos, vel = vel, time = ct}
            while #SYS.trailPoints > SYS.maxTrail do table.remove(SYS.trailPoints, 1) end
        end
    end
end)

-- 3D轨迹渲染 (世界空间)
hook.Add("PostDrawOpaqueRenderables", "SS_Trail3D", function()
    if not SYS.trail or #SYS.trailPoints < 2 then return end
    local curTime = CurTime()
    local lifeTime = 5
    for i = 2, #SYS.trailPoints do
        local p = SYS.trailPoints[i-1]
        local c = SYS.trailPoints[i]
        local age = curTime - c.time
        if age <= lifeTime then
            local alpha = math.Clamp((1 - age / lifeTime) * 180, 0, 180)
            local spd = c.vel:Length()
            local r = math.Clamp(spd / 400 * 200, 0, 200)
            local g = math.Clamp(255 - spd / 400 * 100, 80, 255)
            render.DrawLine(p.pos, c.pos, Color(r, g, 80, alpha), true)
        end
    end
end)

-- ============================================================
-- PART 9: 准星移动向量箭头 (屏幕中央)
-- ============================================================
hook.Add("HUDPaint", "SS_Crosshair", function()
    if not SYS.crosshair then return end
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:Alive() then return end
    
    local cx, cy = ScrW()/2, ScrH()/2
    local vel = ply:GetVelocity()
    local speed = vel:Length()
    if speed < 5 then return end
    
    local ang = ply:EyeAngles()
    local fwd = ang:Forward()
    local right = ang:Right()
    local dx = vel:Dot(right) / speed * 50
    local dy = -vel:Dot(fwd) / speed * 50
    local len = math.sqrt(dx*dx + dy*dy)
    if len > 80 then dx = dx/len*80; dy = dy/len*80; len = 80 end
    
    surface.SetDrawColor(0, 255, 150, 200)
    surface.DrawLine(cx, cy, cx+dx, cy+dy)
    
    local tx, ty = cx+dx, cy+dy
    local nx, ny = -dy/len*8, dx/len*8
    surface.SetDrawColor(0, 255, 200, 220)
    surface.DrawLine(tx, ty, tx-dx/len*10+nx, ty-dy/len*10+ny)
    surface.DrawLine(tx, ty, tx-dx/len*10-nx, ty-dy/len*10-ny)
    
    draw.SimpleText(string.format("%.0f u/s", speed), "DermaDefault", tx+4, ty-8, Color(0,255,200,200), TEXT_ALIGN_LEFT)
end)

-- ============================================================
-- PART 10: 3D坐标HUD (左下) — 含速度向量指示
-- ============================================================
hook.Add("HUDPaint", "SS_Coords", function()
    if not SYS.coords then return end
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    
    local pos = ply:GetPos()
    local vel = ply:GetVelocity()
    local speed = vel:Length()
    local ang = ply:EyeAngles()
    
    local x, y = 10, ScrH() - 185
    draw.RoundedBox(2, x-2, y-2, 220, 96, Color(0,0,0,120))
    
    draw.SimpleText(string.format("X: %.0f", pos.x), "DefaultSmall", x, y, Color(255,100,100,220))
    draw.SimpleText(string.format("Y: %.0f", pos.y), "DefaultSmall", x, y+18, Color(100,255,100,220))
    draw.SimpleText(string.format("Z: %.0f", pos.z), "DefaultSmall", x, y+36, Color(100,100,255,220))
    draw.SimpleText(string.format("SPD: %.0f u/s", speed), "DefaultSmall", x, y+54, Color(0,255,200,220))
    draw.SimpleText(string.format("ANG: %.0f deg", ang.yaw), "DefaultSmall", x, y+72, Color(200,200,100,220))
    
    -- 速度向量小箭头
    if speed > 10 then
        local ax, ay = x+190, y+45
        local fwd = ang:Forward(); local right = ang:Right()
        local dx = vel:Dot(right)/speed*22; local dy = -vel:Dot(fwd)/speed*22
        surface.SetDrawColor(0,255,200,200)
        surface.DrawLine(ax, ay, ax+dx, ay+dy)
        surface.DrawLine(ax+dx, ay+dy, ax+dx-5, ay+dy-5)
        surface.DrawLine(ax+dx, ay+dy, ax+dx+5, ay+dy-5)
    end
    
    draw.SimpleText("COORDS", "DefaultSmall", x, y-14, Color(0,200,100,160))
end)

-- ============================================================
-- PART 11: 2D平面小地图 (右上角) — 地面高度热力
-- ============================================================
hook.Add("HUDPaint", "SS_Minimap", function()
    if not SYS.minimap then return end
    local ply = LocalPlayer()
    if not IsValid(ply) then return end
    
    local sw, sh = ScrW(), ScrH()
    local size = 170; local range = 4000
    local mx, my = sw-size-10, 10
    local scale = size / range
    
    -- 更暗背景 + 双层边框
    draw.RoundedBox(2, mx-2, my-2, size+4, size+4, Color(0,0,0,180))
    surface.SetDrawColor(0, 220, 120, 160)
    surface.DrawOutlinedRect(mx-1, my-1, size+2, size+2)
    surface.SetDrawColor(0, 200, 100, 100)
    surface.DrawOutlinedRect(mx, my, size, size)
    
    local cx, cy = mx+size/2, my+size/2
    surface.SetDrawColor(0, 180, 100, 80)
    surface.DrawLine(cx-size/2, cy, cx+size/2, cy)
    surface.DrawLine(cx, cy-size/2, cx, cy+size/2)
    
    -- 比例尺环
    for i = 1, 3 do
        local r = size/2 * i/3
        surface.SetDrawColor(0, 150, 80, 40)
        surface.DrawOutlinedRect(cx-r, cy-r, r*2, r*2)
    end
    
    -- 用点云中的地面点绘制地形 (更大的点)
    local px, py, pz = ply:GetPos().x, ply:GetPos().y, ply:GetPos().z
    local mapped = 0
    for _, pt in ipairs(SYS.points) do
        if pt.normal and pt.normal.z > 0.5 then
            local nx = cx + (pt.pos.x-px)*scale
            local ny = cy + (pt.pos.y-py)*scale
            if nx>=mx+1 and nx<=mx+size-1 and ny>=my+1 and ny<=my+size-1 then
                local h = math.Clamp((pt.pos.z-pz+300)/600, 0, 1)
                surface.SetDrawColor(math.floor(h*220+20), math.floor((1-h)*220+40), math.floor((0.5-math.abs(h-0.5))*220+80), 160)
                surface.DrawRect(nx-0.5, ny-0.5, 1.2, 1.2)
                mapped = mapped + 1
            end
        end
    end
    
    -- 玩家位置 (更大)
    surface.SetDrawColor(0, 255, 100, 255)
    surface.DrawLine(cx-6, cy, cx+6, cy)
    surface.DrawLine(cx, cy-6, cx, cy+6)
    surface.SetDrawColor(0, 255, 100, 100)
    surface.DrawOutlinedRect(cx-3, cy-3, 6, 6)
    
    -- 视野方向 (更粗)
    local fyaw = -math.rad(ply:EyeAngles().yaw)
    surface.SetDrawColor(0, 255, 200, 230)
    surface.DrawLine(cx, cy, cx+math.cos(fyaw)*30, cy+math.sin(fyaw)*30)
    
    draw.SimpleText("MAP", "DefaultSmall", cx, my-2, Color(0,220,120,200), TEXT_ALIGN_CENTER)
    draw.SimpleText(string.format("%.0fm", range), "DermaDefault", cx, my+size+2, Color(0,200,100,160), TEXT_ALIGN_CENTER)
end)

-- ============================================================
-- 控制命令
-- ============================================================
concommand.Add("ss_scan", function() SYS.scanner = not SYS.scanner print("[SS] Scanner: " .. tostring(SYS.scanner)) end)
concommand.Add("ss_radar", function() SYS.radar = not SYS.radar print("[SS] Radar: " .. tostring(SYS.radar)) end)
concommand.Add("ss_labels", function() SYS.labels = not SYS.labels print("[SS] Labels: " .. tostring(SYS.labels)) end)
concommand.Add("ss_bound", function() SYS.boundary = not SYS.boundary print("[SS] Boundary: " .. tostring(SYS.boundary)) end)
concommand.Add("ss_hud", function() SYS.hud = not SYS.hud print("[SS] HUD: " .. tostring(SYS.hud)) end)
concommand.Add("ss_trail", function() SYS.trail = not SYS.trail print("[SS] Trail: " .. tostring(SYS.trail)) end)
concommand.Add("ss_cross", function() SYS.crosshair = not SYS.crosshair print("[SS] Crosshair: " .. tostring(SYS.crosshair)) end)
concommand.Add("ss_coords", function() SYS.coords = not SYS.coords print("[SS] Coords: " .. tostring(SYS.coords)) end)
concommand.Add("ss_map", function() SYS.minimap = not SYS.minimap print("[SS] Minimap: " .. tostring(SYS.minimap)) end)
concommand.Add("ss_clear", function() SYS.points = {}; SYS.totalRays = 0; SYS.scanIndex = 1; SYS.lastScanPos = nil; SYS.trailPoints = {} print("[SS] Cleared") end)
concommand.Add("ss_help", function()
    print("=== Scanner Sombre v5 ===")
    print("  ss_scan   - LIDAR: " .. tostring(SYS.scanner))
    print("  ss_radar  - 雷达: " .. tostring(SYS.radar))
    print("  ss_labels - 标注: " .. tostring(SYS.labels))
    print("  ss_bound  - 边界: " .. tostring(SYS.boundary))
    print("  ss_hud    - HUD: " .. tostring(SYS.hud))
    print("  ss_trail  - 轨迹: " .. tostring(SYS.trail))
    print("  ss_cross  - 准星: " .. tostring(SYS.crosshair))
    print("  ss_coords - 坐标: " .. tostring(SYS.coords))
    print("  ss_map    - 地图: " .. tostring(SYS.minimap))
    print("  ss_clear  - 清除")
end)

print("=== Scanner Sombre v5 ===")
print("  扫描:" .. tostring(SYS.scanner) .. " 雷达:" .. tostring(SYS.radar) .. " 标注:" .. tostring(SYS.labels))
print("  边界:" .. tostring(SYS.boundary) .. " HUD:" .. tostring(SYS.hud))
print("  轨迹:" .. tostring(SYS.trail) .. " 准星:" .. tostring(SYS.crosshair) .. " 坐标:" .. tostring(SYS.coords) .. " 地图:" .. tostring(SYS.minimap))
print("  命令: ss_help")
