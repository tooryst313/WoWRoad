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

local function normalize(value)
    return " " .. value:lower():gsub("É", "é"):gsub("È", "è"):gsub("À", "à")
        :gsub("\194\160", " "):gsub("\226\128\175", " "):gsub("[%p%c]+", " ")
        :gsub("%s+", " ") .. " "
end

function Rules.matchObjective(step, rows)
    local mapping = journal[step.questId]
    local terms = step.journalText and { step.journalText } or mapping and mapping[step.objectiveId]
    if not terms then return end
    if not rows then return nil, true end
    local matched
    for _, row in ipairs(rows) do
        local title = normalize(row.text)
        for _, term in ipairs(terms) do
            local forge = step.questId == 97952 and not step.journalText
            if title:find(normalize(term), 1, true) and (not forge or title:find(" 20 ", 1, true)) then
                if matched then return nil, true end
                matched = row
                break
            end
        end
    end
    return matched, true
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
