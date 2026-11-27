local _, addon = ...
local Game, Rules = addon.Game, addon.Rules
local SearchArea = {}
SearchArea.__index = SearchArea
addon.SearchArea = SearchArea

local targetMap, radius, segments = 1420, 60, 48
local circle = {}
for i = 0, segments do
    local angle = i * 2 * math.pi / segments
    circle[i + 1] = { x = radius * math.cos(angle), y = radius * math.sin(angle) }
end

local function finite(value)
    return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function project(position)
    if not position then return end
    local worldID, world = Game.call(C_Map.GetWorldPosFromMapPos, targetMap, position)
    if not world then return end
    local north, west = Game.call(function() return world:GetXY() end)
    if worldID ~= nil and finite(north) and finite(west) then return worldID, north, west end
end

local function onTargetMap(map, minimap)
    local playerMap = Game.call(map.GetBestMapForUnit, "player")
    if playerMap ~= targetMap then
        return false, playerMap and ("Carte du personnage : %d, Tirisfal attendu."):format(playerMap)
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
            if displayMap == targetMap then return true end
            return false, ("Autre carte sur la mini-carte : %d."):format(displayMap)
        end
    end
    if Game.call(IsInInstance) == true or Game.call(IsIndoors) == true then
        return false, "Carte de la mini-carte inconnue en intérieur."
    end
    return true
end

local function minimapCenter(point)
    local map, minimap, cvar = C_Map or {}, C_Minimap or {}, C_CVar or {}
    local onMap, reason = onTargetMap(map, minimap)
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

    local position = Game.call(map.GetPlayerMapPosition, targetMap, "player")
    if not position then return nil, "Position du personnage indisponible." end
    local x, y = Game.call(function() return position:GetXY() end)
    if not finite(x) or not finite(y) or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then
        return nil, "Position du personnage indisponible."
    end
    local playerWorld, playerNorth, playerWest = project(position)
    local pointWorld, pointNorth, pointWest = project(Game.call(CreateVector2D, point.x / 100, point.y / 100))
    if not playerWorld or playerWorld ~= pointWorld then return nil, "Projection de Tirisfal indisponible." end

    -- Map world vectors are north, west. The minimap axes are screen-right and screen-up.
    local east, north = playerWest - pointWest, pointNorth - playerNorth
    local sin, cos = math.sin(facing), math.cos(facing)
    return east * cos + north * sin, north * cos - east * sin, zoomRadius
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
    local x, y, view = minimapCenter(self.point)
    if not x then return self:hide(y) end
    local width = Game.call(Minimap.GetWidth, Minimap)
    local height = Game.call(Minimap.GetHeight, Minimap)
    if not finite(width) or not finite(height) or width <= 0 or height <= 0 then
        return self:hide("Dimensions de la mini-carte indisponibles.")
    end

    local sx, sy = width / (2 * view), height / (2 * view)
    local clip = view - 1.5 / math.min(sx, sy)
    local distance = math.sqrt(x * x + y * y)
    if clip <= 0 or distance >= clip + radius then
        return self:hide("Contour hors champ. Rapproche-toi du repère.")
    end
    local drawn = 0
    self.drawn = true
    for index, line in ipairs(self.lines) do
        local a, b = circle[index], circle[index + 1]
        local ax, ay, bx, by = clipLine(x + a.x, y + a.y, x + b.x, y + b.y, clip)
        if ax then
            line:SetStartPoint("CENTER", self.frame, ax * sx, ay * sy)
            line:SetEndPoint("CENTER", self.frame, bx * sx, by * sy)
            line:Show()
            drawn = drawn + 1
        else
            line:Hide()
        end
    end
    self.drawn = drawn > 0
    self.status = self.drawn and ("Contour dessiné : %d segments, rayon de %d yards."):format(drawn, radius)
        or "Contour hors champ. Recule le zoom de la mini-carte."
end

function SearchArea:draw()
    if not pcall(draw, self) then self:hide("Dessin du contour refusé par l’interface.") end
end

function SearchArea:create()
    local frame = CreateFrame("Frame", nil, Minimap)
    frame:Hide()
    frame:SetAllPoints(Minimap)
    frame:EnableMouse(false)
    local lines = {}
    for index = 1, segments do
        local line = frame:CreateLine(nil, "OVERLAY")
        line:SetThickness(2)
        line:SetColorTexture(0.45, 0.86, 0.84, 0.90)
        line:Hide()
        lines[index] = line
    end
    frame:SetScript("OnUpdate", function(_, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed >= 0.1 then
            self.elapsed = 0
            self:draw()
        end
    end)
    self.frame, self.lines = frame, lines
end

function SearchArea:diagnostic()
    if self.frame and self.point then self:draw() end
    return self.status or "Zone de test réservée à l’étape des ailes de chauves-souris (Les Maudits)."
end

function SearchArea:update(step)
    local point
    if step and step.action == "objectif" and step.questId == 376 and step.objectiveId == "Item:2" then
        point = Rules.reliablePoint(step)
    end
    self.point = point and point.uiMapId == targetMap and point or nil
    if not self.point then
        self:hide(step and step.questId == 376 and step.objectiveId == "Item:2"
            and "Point de route pour les ailes indisponible." or nil)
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
