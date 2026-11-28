local _, addon = ...
local Game, Data = addon.Game, addon.ReportData
local Report = {}
Report.__index = Report
addon.Report = Report

local schema = "wowroad.character-report/1"
local sections = { "identity", "position", "quests", "professions", "talents", "spells",
    "equipment", "bags", "money", "hearthstone", "wowroad", "pet" }
local events = {
    PLAYER_ENTERING_WORLD = sections,
    PLAYER_LEAVING_WORLD = {},
    PLAYER_LOGOUT = {},
    PLAYER_LEVEL_UP = { "identity", "wowroad" },
    PLAYER_XP_UPDATE = { "identity" },
    QUEST_LOG_UPDATE = { "quests", "wowroad" },
    QUEST_ACCEPTED = { "quests", "wowroad" },
    QUEST_REMOVED = { "quests", "wowroad" },
    QUEST_TURNED_IN = { "quests", "wowroad" },
    SKILL_LINES_CHANGED = { "professions", "wowroad" },
    TRADE_SKILL_SHOW = { "recipes", "professions" },
    TRADE_SKILL_LIST_UPDATE = { "recipes" },
    TRADE_SKILL_DATA_SOURCE_CHANGED = { "recipes" },
    TRADE_SKILL_CLOSE = {},
    PLAYER_TALENT_UPDATE = { "talents" },
    ACTIVE_PLAYER_SPECIALIZATION_CHANGED = { "talents", "spells" },
    TRAIT_CONFIG_UPDATED = { "talents" },
    SPELLS_CHANGED = { "spells", "pet" },
    UNIT_PET = { "pet" },
    UNIT_LEVEL = { "pet" },
    PET_BAR_UPDATE = { "pet" },
    PET_UI_UPDATE = { "pet" },
    PLAYER_EQUIPMENT_CHANGED = { "equipment", "bags" },
    BAG_UPDATE_DELAYED = { "bags", "hearthstone" },
    PLAYER_MONEY = { "money" },
    ZONE_CHANGED = { "position", "wowroad" },
    ZONE_CHANGED_INDOORS = { "position", "wowroad" },
    ZONE_CHANGED_NEW_AREA = { "position", "wowroad" },
    PLAYER_STARTED_MOVING = { "position" },
    PLAYER_STOPPED_MOVING = { "position", "wowroad" },
    TAXIMAP_OPENED = { "flightPaths" },
    TAXIMAP_CLOSED = {},
    TAXI_NODE_STATUS_CHANGED = { "flightPaths" },
    HEARTHSTONE_BOUND = { "hearthstone" },
}
local immediate = {
    PLAYER_LEVEL_UP = "identity", PLAYER_XP_UPDATE = "identity",
    PLAYER_MONEY = "money", TAXIMAP_OPENED = "flightPaths",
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
end

function Report:bind()
    if self.snapshot then return self.snapshot end
    local guid = Game.characterID()
    if not guid then return end
    local report = WoWRoadReport
    if type(report) ~= "table" or report.schema ~= schema or report.characterGuid ~= guid
        or type(report.sections) ~= "table" then
        report = { schema = schema, characterGuid = guid, sections = {} }
    end
    for key, normalize in pairs({ recipes = Data.normalizeRecipes, flightPaths = Data.normalizeFlightPaths }) do
        local section = report.sections[key]
        if section and section.data then section.data = normalize(section.data) end
    end
    for _, key in ipairs({ "recipes", "flightPaths" }) do
        if not report.sections[key] then
            report.sections[key] = { status = "unavailable", reason = "not-observed" }
        end
    end
    report.client = Data.client(self.name)
    report.finalizedAt, report.reason = nil, "session"
    self.snapshot, WoWRoadReport = report, report
    return report
end

function Report:schedule()
    if not self.world or self.queued or not next(self.dirty) then return end
    local ticket = {}
    self.queued = ticket
    C_Timer.After(.25, function()
        if self.queued ~= ticket then return end
        self.queued = nil
        if not self.world then return end
        for key in pairs(self.dirty) do self:capture(key) end
    end)
end

function Report:retryInitialCompleted(data)
    if self.initialQuestRead then return end
    self.initialQuestRead = true
    if data and data.completed and #data.completed > 0 and not data.completedRetained then return end
    local world = self.world
    C_Timer.After(1, function()
        if self.world ~= world then return end
        self.dirty.quests, self.completedDirty = true, true
        self:schedule()
    end)
end

function Report:markProgress()
    if not self.world then return end
    self.dirty.wowroad = true
    self:schedule()
end

local function lastComplete(previous)
    if not previous then return end
    if previous.lastComplete then return previous.lastComplete end
    if previous.data and (previous.status == "ok" or previous.retained and previous.retainedStatus == "ok") then
        return { data = previous.data, dataCapturedAt = previous.dataCapturedAt }
    end
end

local function observedData(key, data, previous, now)
    local saved = previous and previous.data
    if key == "flightPaths" then return Data.updateFlightPaths(saved, data, now) end
    if key == "recipes" then return Data.updateRecipes(saved, data, now) end
    if saved and key == "identity" and data.xp == nil then
        data.lastKnownXP = saved.xpMax and saved.xpMax > 0 and {
            level = saved.level, xp = saved.xp, xpMax = saved.xpMax, capturedAt = previous.dataCapturedAt,
        } or saved.lastKnownXP
    elseif saved and key == "position" and data.x == nil then
        data.lastKnownCoordinates = saved.x and {
            uiMapId = saved.uiMapId, zone = saved.zone, x = saved.x, y = saved.y, capturedAt = previous.dataCapturedAt,
        } or saved.lastKnownCoordinates
    end
    return data
end

local keepsLastComplete = {
    bags = true, equipment = true, professions = true, spells = true, talents = true, hearthstone = true, pet = true,
}

function Report:capture(key)
    local report = self:bind()
    if not report then return end
    self.dirty[key] = nil
    local now = timeStamp()
    local previous = report.sections[key]
    local collect = key == "wowroad" and self.progress or Data[key]
    local ok, data, status, reason = pcall(collect, report.characterGuid, previous and previous.data,
        self.completedDirty, now)
    if key == "quests" then
        self:retryInitialCompleted(ok and data or nil)
        if ok then self.completedDirty = nil end
    end
    if ok and data ~= nil then
        local observedAt = now
        if key == "quests" then
            observedAt = math.max(data.activeCapturedAt or 0, data.completedCapturedAt or 0)
            if observedAt == 0 then observedAt = nil end
        end
        report.sections[key] = { status = status or "ok", reason = reason, checkedAt = now,
            dataCapturedAt = observedAt, data = observedData(key, data, previous, now),
            lastComplete = status == "partial" and keepsLastComplete[key] and lastComplete(previous) or nil }
        if observedAt and observedAt >= (report.capturedAt or 0) then report.capturedAt = observedAt end
        return true
    end
    report.sections[key] = { status = "unavailable", reason = ok and reason or "read-failed", checkedAt = now,
        dataCapturedAt = previous and previous.dataCapturedAt,
        data = previous and previous.data, retained = previous and previous.data ~= nil or nil,
        retainedStatus = previous and previous.data and (previous.retainedStatus or previous.status) or nil,
        lastComplete = previous and previous.lastComplete }
    return false
end

function Report:recordQuestSignal(event, id, arg2)
    if not Data.integer(id, 1) then return end
    local now = timeStamp()
    local signal = { event = event, id = id, at = now }
    if type(arg2) == "boolean" then signal.wasReplay = arg2 end
    if event == "QUEST_TURNED_IN" then self.completedDirty = true end
    local report = self:bind()
    if not report then return end
    local section = report.sections.quests or { status = "partial" }
    section.data = Data.recordQuestSignal(section.data, signal)
    if section.data.activeStatus ~= "ok" or section.data.completedStatus ~= "ok" then section.status = "partial" end
    report.sections.quests = section
    if now and now >= (report.capturedAt or 0) then report.capturedAt = now end
end

function Report:onEvent(event, arg1, arg2)
    if event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
        self.world, self.queued = nil, nil
        self.tradeOpen, self.taxiOpen = false, false
        self.dirty, self.completedDirty = {}, nil
        if event == "PLAYER_LOGOUT" and self.snapshot then
            self.snapshot.reason, self.snapshot.finalizedAt = "session-end", timeStamp()
        end
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        self.snapshot, self.queued = nil, nil
        self.world, self.initialQuestRead = {}, nil
        self.tradeOpen, self.taxiOpen = false, false
        self.dirty, self.completedDirty = {}, true
        self:bind()
    end
    if not self.world or not events[event] then return end
    local argument = Data.scalar(arg1)
    if (event == "PLAYER_XP_UPDATE" or event == "UNIT_PET") and argument ~= "player" then return end
    if event == "UNIT_LEVEL" and argument ~= "pet" then return end
    if event == "TRADE_SKILL_SHOW" then self.tradeOpen, self.tradeReadAttempted = true, nil end
    if event == "TRADE_SKILL_CLOSE" then self.tradeOpen, self.dirty.recipes = false, nil end
    if event == "TAXIMAP_OPENED" then self.taxiOpen = true end
    if event == "TAXIMAP_CLOSED" then self.taxiOpen, self.dirty.flightPaths = false, nil end
    if event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" then
        self:recordQuestSignal(event, argument, Data.scalar(arg2))
    end
    for _, key in ipairs(events[event]) do
        if (key ~= "recipes" or self.tradeOpen) and (key ~= "flightPaths" or self.taxiOpen) then
            self.dirty[key] = true
        end
    end
    local key = immediate[event]
    if event == "TRADE_SKILL_LIST_UPDATE" and self.tradeOpen and not self.tradeReadAttempted then
        self.tradeReadAttempted, key = true, "recipes"
    end
    if key and self:capture(key) == false and (key == "flightPaths" or key == "recipes") then
        self.dirty[key] = true
    end
    self:schedule()
end
