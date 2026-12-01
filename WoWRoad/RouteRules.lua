local _, addon = ...
local Rules = {}
addon.Rules = Rules

-- Clés du catalogue. Les libellés servent à identifier une ligne unique du journal.
local journal = {
    [364] = {
        ["Npc:1"] = { "zombie lunatique", "zombies lunatiques", "mindless zombie", "mindless zombies" },
        ["Npc:2"] = { "zombie décharné", "zombies décharnés", "wretched zombie", "wretched zombies" },
    },
    [382] = {
        ["Item:1"] = { "documents de la croisade écarlate", "scarlet crusade documents" },
    },
    [96607] = {
        ["Object:1"] = { "près du feu de camp", "near the campfire", "at the campfire", "near the camp fire" },
        ["Object:2"] = { "repos amplifié", "boosted rest", "amplified rest" },
    },
    [97952] = {
        ["Npc:1"] = { "forge", "blacksmithing" },
    },
}

function Rules.skippable(step)
    return step.optional == true
end

local accent = {
    ["à"] = "a", ["À"] = "a", ["â"] = "a", ["Â"] = "a", ["ç"] = "c", ["Ç"] = "c",
    ["é"] = "e", ["É"] = "e", ["è"] = "e", ["È"] = "e", ["ê"] = "e", ["Ê"] = "e",
    ["ë"] = "e", ["Ë"] = "e", ["î"] = "i", ["Î"] = "i", ["ï"] = "i", ["Ï"] = "i",
    ["ô"] = "o", ["Ô"] = "o", ["œ"] = "oe", ["Œ"] = "oe", ["û"] = "u", ["Û"] = "u",
    ["’"] = " ", [" "] = " ", [" "] = " ",
}

local function normalize(value)
    local text = value:lower():gsub("[\194-\244][\128-\191]+", accent)
    return " " .. text:gsub("[%p%c]+", " "):gsub("(%a%a%a+)[sx]%f[%A]", "%1")
        :gsub("%s+", " ") .. " "
end


function Rules.matchObjective(step, rows, soleNative)
    local mapping = journal[step.questId]
    local terms = step.journalText and { step.journalText } or mapping and mapping[step.objectiveId]
    if not rows then return nil, terms ~= nil end
    local matched
    for _, row in ipairs(rows) do
        local title = normalize(row.text)
        for _, term in ipairs(terms or {}) do
            local forge = step.questId == 97952 and not step.journalText
            if title:find(normalize(term), 1, true) and (not forge or title:find(" 20 ", 1, true)) then
                if matched then return nil, true end
                matched = row
                break
            end
        end
    end
    local firstKey = mapping and next(mapping)
    if not matched and soleNative and #rows == 1 and not (firstKey and next(mapping, firstKey)) then
        matched = rows[1]
    end
    return matched, terms ~= nil
end

local nativeTypes = { Npc = "monster", Item = "item" }

function Rules.remainingObjective(steps, state)
    if not steps or #steps < 2 or not state.rows
        or state.objectiveCount ~= #steps or #state.rows ~= #steps then return end
    -- Catalogue keys are numbered by kind, while native rows use one index for the quest.
    -- A different label can only be resolved by elimination across the whole quest.
    local used, missing = {}, nil
    for _, step in ipairs(steps) do
        local line = Rules.matchObjective(step, state.rows)
        if line then
            if used[line] then return end
            used[line] = true
        else
            if missing then return end
            missing = step
        end
    end
    if not missing then return end
    local kind = type(missing.objectiveId) == "string" and nativeTypes[missing.objectiveId:match("^(%a+):%d+$")]
    if not kind then return end
    for _, line in ipairs(state.rows) do
        if not used[line] and line.type == kind then return missing, line end
    end
end

function Rules.objectiveLine(step, state)
    if state.remainingStep == step then return state.remainingLine end
    return Rules.matchObjective(step, state.rows, state.soleNative)
end

function Rules.objectiveText(step, line, done)
    local label = line and line.text or step.instruction:match("^[^\n]+") or ""
    label = label:gsub("\194\160", " "):gsub("\226\128\175", " ")
        :gsub("%s*%(%s*%d+%s*/%s*%d+%s*%)%s*$", "")
        :gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", ""):gsub("%s*[:%.]+%s*$", "")
    if not line then
        label = label:gsub("%. Commencer en chemin.*", ""):gsub("%. En chemin, si à portée.*", "")
        local item = label:match("^[Uu]tilise[rz] .- sur (.-),")
        if item then label = "Interagir avec " .. item end
    end
    local count = line and type(line.required) == "number" and type(line.fulfilled) == "number"
        and (" — %d/%d"):format(line.fulfilled, line.required) or ""
    return (done and "✓ " or "") .. label .. count
end

function Rules.objectiveNote(step)
    return step.instruction:match("^([Uu]tilise[rz] [^%.]+)")
end

function Rules.reliablePoint(step)
    local point = step.point
    if point and (point.quality == "source" or point.quality == "manuel")
        and type(point.uiMapId) == "number" and point.uiMapId > 0
        and type(point.x) == "number" and type(point.y) == "number"
        and point.x >= 0 and point.x <= 100 and point.y >= 0 and point.y <= 100 then
        return point
    end
end
