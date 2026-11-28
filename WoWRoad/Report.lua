local _, addon = ...
local Game, Data = addon.Game, addon.ReportData
local Report = {}
Report.__index = Report
addon.Report = Report

local schema = "wowroad.character-report/1"
local sections = { "identity", "position", "quests", "professions", "recipes", "talents",
    "spells", "equipment", "bags", "money", "flightPaths", "hearthstone", "wowroad" }
local events = {
    PLAYER_ENTERING_WORLD = sections,
    PLAYER_LEVEL_UP = { "identity", "wowroad" },
    PLAYER_XP_UPDATE = { "identity" },
    QUEST_LOG_UPDATE = { "quests", "wowroad" },
    QUEST_ACCEPTED = { "quests", "wowroad" },
    QUEST_REMOVED = { "quests", "wowroad" },
    QUEST_TURNED_IN = { "quests", "wowroad" },
    SKILL_LINES_CHANGED = { "professions", "wowroad" },
    TRADE_SKILL_SHOW = { "recipes", "professions" },
    TRADE_SKILL_LIST_UPDATE = { "recipes" },
    TRADE_SKILL_UPDATE = { "recipes" },
    TRADE_SKILL_DATA_SOURCE_CHANGED = { "recipes" },
    TRADE_SKILL_CLOSE = { "recipes" },
    PLAYER_TALENT_UPDATE = { "talents" },
    ACTIVE_PLAYER_SPECIALIZATION_CHANGED = { "talents", "spells" },
    TRAIT_CONFIG_UPDATED = { "talents" },
    SPELLS_CHANGED = { "spells" },
    PLAYER_EQUIPMENT_CHANGED = { "equipment", "bags" },
    BAG_UPDATE_DELAYED = { "bags", "hearthstone" },
    PLAYER_MONEY = { "money" },
    ZONE_CHANGED = { "position", "wowroad" },
    ZONE_CHANGED_INDOORS = { "position", "wowroad" },
    ZONE_CHANGED_NEW_AREA = { "position", "flightPaths", "wowroad" },
    PLAYER_STARTED_MOVING = { "position" },
    PLAYER_STOPPED_MOVING = { "position", "wowroad" },
    TAXIMAP_OPENED = { "flightPaths" },
    TAXI_NODE_STATUS_CHANGED = { "flightPaths" },
    HEARTHSTONE_BOUND = { "hearthstone" },
}

local function timeStamp()
    local value = Game.call(GetServerTime)
    if type(value) == "number" and value > 0 and value < math.huge then return value end
end

function Report.new(name, progress)
    return setmetatable({ name = name, progress = progress, dirty = {} }, Report)
end

function Report:register(frame)
    for event in pairs(events) do pcall(frame.RegisterEvent, frame, event) end
    frame:RegisterEvent("PLAYER_LOGOUT")
end

function Report:schedule()
    if not self.inWorld or self.queued or self.closed or not next(self.dirty) then return end
    self.queued = true
    C_Timer.After(.25, function()
        self.queued = false
        if not self.closed then self:capture("session") end
    end)
end

function Report:markProgress()
    self.dirty.wowroad = true
    self:schedule()
end

local function observedData(key, data, previous, now)
    local saved = previous and type(previous.data) == "table" and previous.data or {}
    if key == "flightPaths" then
        local maps = type(saved.byMap) == "table" and saved.byMap or {}
        maps[data.uiMapId] = { known = data.known, capturedAt = now }
        return { uiMapId = data.uiMapId, byMap = maps }
    end
    if key == "recipes" then
        local professions = type(saved.byProfession) == "table" and saved.byProfession or {}
        professions[data.profession] = { learned = data.learned, capturedAt = now }
        return { profession = data.profession, byProfession = professions }
    end
    return data
end

function Report:capture(reason)
    local guid = Game.characterID()
    if not guid then return end
    local report = WoWRoadReport
    if type(report) ~= "table" or report.schema ~= schema or report.characterGuid ~= guid
        or type(report.sections) ~= "table" then
        report = { schema = schema, characterGuid = guid, sections = {} }
        for _, key in ipairs(sections) do self.dirty[key] = true end
    end
    local now = timeStamp()
    report.capturedAt, report.reason = now, reason
    report.client = Data.client(self.name)
    for key in pairs(self.dirty) do
        local collect = key == "wowroad" and self.progress or Data[key]
        local previous = report.sections[key]
        local ok, data, status = pcall(collect, guid, previous and previous.data, self.completedDirty, now)
        if ok and data ~= nil then
            report.sections[key] = { status = status or "ok", checkedAt = now,
                dataCapturedAt = now, data = observedData(key, data, previous, now) }
        else
            report.sections[key] = { status = "unavailable", checkedAt = now,
                dataCapturedAt = previous and previous.dataCapturedAt,
                data = previous and previous.data, retained = previous and previous.data ~= nil or nil }
        end
    end
    self.dirty = {}
    self.completedDirty = nil
    WoWRoadReport = report
end

function Report:onEvent(event)
    if event == "PLAYER_ENTERING_WORLD" then self.inWorld, self.closed = true, false end
    if not self.inWorld then return end
    if event == "PLAYER_ENTERING_WORLD" or event == "QUEST_TURNED_IN" or event == "PLAYER_LOGOUT" then
        self.completedDirty = true
    end
    if event == "PLAYER_LOGOUT" then
        self.closed = true
        for _, key in ipairs({ "identity", "position", "quests", "money", "wowroad" }) do self.dirty[key] = true end
        self:capture("session-end")
        return
    end
    if not events[event] then return end
    for _, key in ipairs(events[event]) do self.dirty[key] = true end
    self:schedule()
end
