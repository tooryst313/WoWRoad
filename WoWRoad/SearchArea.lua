local _, addon = ...
local Game, Rules = addon.Game, addon.Rules
local SearchArea = {}
SearchArea.__index = SearchArea
addon.SearchArea = SearchArea

local mapID, radius, segments = 1420, 60, 48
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
    local worldID, world = Game.call(C_Map.GetWorldPosFromMapPos, mapID, position)
    if not world then return end
    local north, west = Game.call(function() return world:GetXY() end)
    if worldID ~= nil and finite(north) and finite(west) then return worldID, north, west end
end

local function minimapCenter(point)
    local map, minimap, cvar = C_Map or {}, C_Minimap or {}, C_CVar or {}
    if Game.call(map.GetBestMapForUnit, "player") ~= mapID or Game.call(minimap.GetUiMapID) ~= mapID then return end
    local zoomRadius = Game.call(minimap.GetViewRadius)
    if not finite(zoomRadius) or zoomRadius <= 0 then return end

    local rotates = Game.call(cvar.GetCVarBool, "rotateMinimap")
    if type(rotates) ~= "boolean" then return end
    local facing = 0
    if rotates then
        local ignored = Game.call(minimap.IsRotateMinimapIgnored)
        if type(ignored) ~= "boolean" then return end
        if not ignored then
            facing = Game.call(GetPlayerFacing)
            if not finite(facing) then return end
        end
    end

    local position = Game.call(map.GetPlayerMapPosition, mapID, "player")
    if not position then return end
    local x, y = Game.call(function() return position:GetXY() end)
    if not finite(x) or not finite(y) or x < 0 or x > 1 or y < 0 or y > 1 or (x == 0 and y == 0) then return end
    local playerWorld, playerNorth, playerWest = project(position)
    local pointWorld, pointNorth, pointWest = project(Game.call(CreateVector2D, point.x / 100, point.y / 100))
    if not playerWorld or playerWorld ~= pointWorld then return end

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

function SearchArea:hide()
    if not self.drawn then return end
    for _, line in ipairs(self.lines) do line:Hide() end
    self.drawn = false
end

function SearchArea:draw()
    if not self.point then return end
    local x, y, view = minimapCenter(self.point)
    local width = Game.call(self.frame.GetWidth, self.frame)
    local height = Game.call(self.frame.GetHeight, self.frame)
    if not x or not finite(width) or not finite(height) or width <= 0 or height <= 0
        or x * x + y * y >= (view + radius)^2 then
        self:hide()
        return
    end

    local sx, sy = width / (2 * view), height / (2 * view)
    local clip = view - 1 / math.min(sx, sy)
    if clip <= 0 then
        self:hide()
        return
    end
    for index, line in ipairs(self.lines) do
        local a, b = circle[index], circle[index + 1]
        local ax, ay, bx, by = clipLine(x + a.x, y + a.y, x + b.x, y + b.y, clip)
        if ax then
            line:SetStartPoint("CENTER", self.frame, ax * sx, ay * sy)
            line:SetEndPoint("CENTER", self.frame, bx * sx, by * sy)
            line:Show()
        else
            line:Hide()
        end
    end
    self.drawn = true
end

function SearchArea:create()
    if not Minimap then return end
    local frame = Game.call(CreateFrame, "Frame", nil, Minimap)
    if not frame or type(frame.CreateLine) ~= "function" then return end
    frame:Hide()
    frame:SetAllPoints(Minimap)
    frame:EnableMouse(false)
    local lines = {}
    for index = 1, segments do
        local line = Game.call(frame.CreateLine, frame, nil, "ARTWORK")
        if not line or type(line.SetColorTexture) ~= "function" then return end
        line:SetThickness(1.3)
        line:SetColorTexture(0.45, 0.86, 0.84, 0.65)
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

function SearchArea:update(step)
    local point
    if step and step.action == "objectif" and step.questId == 376 and step.objectiveId == "Item:2" then
        point = Rules.reliablePoint(step)
    end
    self.point = point and point.uiMapId == mapID and point or nil
    if not self.point then
        if self.frame then
            self:hide()
            self.frame:Hide()
        end
        return
    end
    if not self.frame and not self.unavailable then
        Game.call(self.create, self)
        self.unavailable = not self.frame
    end
    if self.frame then
        self:draw()
        self.frame:Show()
    end
end
