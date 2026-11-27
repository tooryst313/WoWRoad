local _, addon = ...
local Game, Rules = addon.Game, addon.Rules
local SearchArea = {}
SearchArea.__index = SearchArea
addon.SearchArea = SearchArea

local prototypeMap, radius, segments = 1420, 60, 48
local circle = {}
for i = 0, segments do
    local angle = i * 2 * math.pi / segments
    circle[i + 1] = { x = radius * math.cos(angle), y = radius * math.sin(angle) }
end

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function project(mapID, position)
    if not position then return end
    local worldID, world = Game.call((C_Map or {}).GetWorldPosFromMapPos, mapID, position)
    if not world then return end
    local north, west = Game.call(function() return world:GetXY() end)
    if worldID ~= nil and finite(north) and finite(west) then return worldID, north, west end
end

local function onTargetMap(map, minimap, mapID)
    local playerMap = Game.call(map.GetBestMapForUnit, "player")
    if playerMap ~= mapID then
        return false, playerMap and ("Carte du personnage : %d, carte %d attendue."):format(playerMap, mapID)
            or "Carte du personnage indisponible."
    end

    -- GetUiMapID peut légitimement ne rien renvoyer sur la mini-carte.
    -- Un refus, une valeur secrète ou une autre carte restent bloquants.
    if type(minimap.GetUiMapID) == "function" then
        local ok, displayMap = pcall(minimap.GetUiMapID)
        if not ok or (issecretvalue and issecretvalue(displayMap)) then
            return false, "Carte de la mini-carte non accessible."
        end
        if displayMap ~= nil then
            if displayMap == mapID then return true end
            return false, ("Autre carte sur la mini-carte : %d."):format(displayMap)
        end
    end
    if Game.call(IsInInstance) == true or Game.call(IsIndoors) == true then
        return false, "Carte de la mini-carte inconnue en intérieur."
    end
    return true
end

local function minimapCenter(mapID)
    local map, minimap, cvar = C_Map or {}, C_Minimap or {}, C_CVar or {}
    local onMap, reason = onTargetMap(map, minimap, mapID)
    if not onMap then return nil, reason end
    local zoomRadius = Game.call(minimap.GetViewRadius)
    if not finite(zoomRadius) or zoomRadius <= 0 then return nil, "Rayon de la mini-carte indisponible." end

    local rotates = Game.call(cvar.GetCVarBool, "rotateMinimap")
    if type(rotates) ~= "boolean" then return nil, "Réglage de rotation indisponible." end
    local facing = 0
    if rotates then
        local ignored = Game.call(minimap.IsRotateMinimapIgnored)
        if type(ignored) ~= "boolean" then return nil, "Rotation effective de la mini-carte inconnue." end
        if not ignored then
            facing = Game.call(GetPlayerFacing)
            if not finite(facing) then return nil, "Orientation du personnage indisponible." end
        end
    end

    local position = Game.call(map.GetPlayerMapPosition, mapID, "player")
    if not position then return nil, "Position du personnage indisponible." end
    local x, y = Game.call(function() return position:GetXY() end)
    if not finite(x) or not finite(y) or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then
        return nil, "Position du personnage indisponible."
    end
    local worldID, north, west = project(mapID, position)
    if worldID == nil then return nil, "Projection de la position indisponible." end
    return worldID, north, west, zoomRadius, math.sin(facing), math.cos(facing)
end

local function mapVertex(mapID, x, y)
    return project(mapID, Game.call(CreateVector2D, x / 100, y / 100))
end

local function projectOutline(mapID, area, point)
    local outline, worldID = {}, nil
    if area then
        for i, vertex in ipairs(area.vertices) do
            local id, north, west = mapVertex(mapID, vertex[1], vertex[2])
            if id == nil or (worldID ~= nil and id ~= worldID) then return end
            worldID = id
            outline[i] = { north = north, west = west }
        end
        outline[#outline + 1] = outline[1]
    else
        local id, north, west = mapVertex(mapID, point.x, point.y)
        if id == nil then return end
        worldID = id
        for i, vertex in ipairs(circle) do
            outline[i] = { north = north + vertex.y, west = west - vertex.x }
        end
    end
    return outline, worldID
end

local function screenPosition(vertex, playerNorth, playerWest, sin, cos)
    -- Les axes mondiaux sont nord/ouest, ceux de l’écran droite/haut.
    local east, north = playerWest - vertex.west, vertex.north - playerNorth
    return east * cos + north * sin, north * cos - east * sin
end

local function clipLine(ax, ay, bx, by, view)
    local dx, dy = bx - ax, by - ay
    local a = dx * dx + dy * dy
    local b = ax * dx + ay * dy
    local c = ax * ax + ay * ay - view * view
    local discriminant = b * b - a * c
    if discriminant <= 0 then return end
    local root = math.sqrt(discriminant)
    local start = math.max(0, (-b - root) / a)
    local finish = math.min(1, (-b + root) / a)
    if start >= finish then return end
    return ax + start * dx, ay + start * dy, ax + finish * dx, ay + finish * dy
end

function SearchArea.new()
    return setmetatable({ elapsed = 0 }, SearchArea)
end

function SearchArea:hide(reason)
    self.status = reason
    if not self.drawn then return end
    for _, line in ipairs(self.lines) do line:Hide() end
    self.drawn = false
end

local function draw(self)
    if Game.call(Minimap.IsVisible, Minimap) ~= true then return self:hide("Mini-carte masquée.") end
    local worldID, north, west, view, sin, cos = minimapCenter(self.mapID)
    if worldID == nil then return self:hide(north) end
    if not self.outline then
        self.outline, self.worldID = projectOutline(self.mapID, self.area, self.point)
    end
    if not self.outline or worldID ~= self.worldID then
        return self:hide("Projection du contour indisponible.")
    end
    local width = Game.call(Minimap.GetWidth, Minimap)
    local height = Game.call(Minimap.GetHeight, Minimap)
    if not finite(width) or not finite(height) or width <= 0 or height <= 0 then
        return self:hide("Dimensions de la mini-carte indisponibles.")
    end

    local sx, sy = width / (2 * view), height / (2 * view)
    local clip = view - 1.5 / math.min(sx, sy)
    if clip <= 0 then return self:hide("Dimensions de la mini-carte indisponibles.") end
    local ax, ay = screenPosition(self.outline[1], north, west, sin, cos)
    if self.point then
        -- Le premier sommet du cercle est 60 yards à l’est de son centre.
        local x, y = ax - radius * cos, ay + radius * sin
        if x * x + y * y >= (clip + radius)^2 then
            return self:hide("Contour hors champ. Rapproche-toi du repère.")
        end
    end
    local count = #self.outline - 1
    local drawn = 0
    self.drawn = true
    for index = 1, count do
        local line = self.lines[index]
        if not line then
            line = self.frame:CreateLine(nil, "OVERLAY")
            self.lines[index] = line
            line:SetThickness(2)
            line:SetColorTexture(0.45, 0.86, 0.84, 0.90)
        end
        local bx, by = screenPosition(self.outline[index + 1], north, west, sin, cos)
        local startX, startY, endX, endY = clipLine(ax, ay, bx, by, clip)
        if startX then
            line:SetStartPoint("CENTER", self.frame, startX * sx, startY * sy)
            line:SetEndPoint("CENTER", self.frame, endX * sx, endY * sy)
            line:Show()
            drawn = drawn + 1
        else
            line:Hide()
        end
        ax, ay = bx, by
    end
    for index = count + 1, #self.lines do self.lines[index]:Hide() end
    self.drawn = drawn > 0
    self.status = self.drawn and ("Contour dessiné : %d segments."):format(drawn)
        or "Contour hors champ. Recule le zoom de la mini-carte."
    if self.area then self.status = self.area.id .. " · " .. self.status end
end

function SearchArea:draw()
    if not pcall(draw, self) then self:hide("Dessin du contour refusé par l’interface.") end
end

function SearchArea:create()
    local frame = CreateFrame("Frame", nil, Minimap)
    frame:Hide()
    frame:SetAllPoints(Minimap)
    frame:EnableMouse(false)
    frame:SetScript("OnUpdate", function(_, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed >= 0.1 then
            self.elapsed = 0
            self:draw()
        end
    end)
    self.frame, self.lines = frame, {}
end

function SearchArea:diagnostic()
    if self.frame and self.mapID then self:draw() end
    return self.status or "Aucun contour associé à cette étape."
end

function SearchArea:update(step, area, grouped)
    local point
    if not grouped and not area and step and step.action == "objectif" and step.questId == 376 and step.objectiveId == "Item:2" then
        point = Rules.reliablePoint(step)
        if point and point.uiMapId ~= prototypeMap then point = nil end
    end
    if point ~= self.point or area ~= self.area then self.outline = nil end
    self.point, self.area = point, area
    self.mapID = area and area.uiMapId or (point and prototypeMap)
    if not self.mapID then
        self:hide()
        if self.frame then
            self.frame:Hide()
        end
        return
    end
    if not Minimap then
        self.status = "Mini-carte Blizzard indisponible."
        return
    end
    if not self.frame and not self.unavailable then
        Game.call(self.create, self)
        self.unavailable = not self.frame
    end
    if self.frame then
        self.frame:Show()
        self:draw()
    else
        self.status = "Dessin du contour refusé par l’interface."
    end
end
