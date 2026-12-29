local _, S=...
local gear=S.Gear
local recommendations=S.QoL.Rewards
local frame=CreateFrame("Frame")
local media="Interface\\AddOns\\WoWRoad\\Media\\"
local arrows,dots=setmetatable({},{__mode="k"}),setmetatable({},{__mode="k"})
local bagsHooked=setmetatable({},{__mode="k"})
local rewardOpen,dirty,ready,elapsed,retries=false,false,false,0,0
local equippedReady
local hands=gear.SLOTS_OF[gear.EQUIP_LOC.INVTYPE_WEAPON]

local function equipmentLoaded(link)
    local info=gear.GetItemInfo(link)
    if not info then return false end
    local slots=gear.SLOTS_OF[info.inv]
    -- Une arme à deux mains remplace les deux pièces. Une main gauche peut remplacer une arme à deux mains.
    if info.inv==gear.EQUIP_LOC.INVTYPE_2HWEAPON or slots[1]==hands[2] then slots=hands end
    equippedReady=equippedReady or {}
    for _,slot in ipairs(slots) do
        if equippedReady[slot]==nil then
            local worn=gear.Client.InventoryLink(slot)
            equippedReady[slot]=not worn or gear.GetItemInfo(worn)~=nil
        end
        if not equippedReady[slot] then return false end
    end
    return true
end

local function marker(button,pool,shown)
    local mark=pool[button]
    if shown and not mark then
        mark=button:CreateTexture(nil,"OVERLAY",nil,3)
        local icon=button.Icon or button.icon or button
        if pool==arrows then
            mark:SetSize(20,20)
            mark:SetPoint("TOPLEFT",icon,"TOPLEFT",0,0)
            mark:SetTexture(media.."qol-upgrade.tga")
            mark:SetVertexColor(.35,1,.43,1)
        else
            mark:SetSize(11,11)
            mark:SetPoint("TOPRIGHT",icon,"TOPRIGHT",-2,-2)
            mark:SetTexture(media.."disc-16.tga")
            mark:SetVertexColor(1,.79,.27,1)
        end
        pool[button]=mark
    end
    if mark then mark:SetShown(shown and true or false) end
end

local function reward()
    local choices,complete=recommendations.ReadChoices(false)
    if not complete or #choices==0 then return end
    -- Un seul gain incertain invalide le classement, y compris le repli sur la revente.
    for _,choice in ipairs(choices) do
        if choice.delta~=nil and not equipmentLoaded(choice.link) then return end
    end
    local order,reason=recommendations.Rank(choices)
    local index=order[1]
    return index,choices[index].link,reason=="upgrade" and "amélioration" or "prix de revente",choices
end
S.RewardChoice=reward

local rewardButtons=setmetatable({},{__mode="k"})
local function clearRewards()
    for button in pairs(rewardButtons) do
        marker(button,dots,false)
        marker(button,arrows,false)
    end
end

local function rewardsFrame()
    return (QuestInfoFrame and QuestInfoFrame.rewardsFrame) or QuestInfoRewardsFrame
end

local function drawReward()
    clearRewards()
    local rewards=rewardsFrame()
    if not rewards or not rewards:IsShown() then return end
    local index,_,_,choices=reward()
    if not choices then return end
    for _,button in pairs(rewards.RewardButtons or {}) do
        if button and button.type=="choice" and (not button.objectType or button.objectType=="item") and button:IsShown() then
            local id=button:GetID()
            local choice=choices[id]
            rewardButtons[button]=true
            marker(button,dots,id==index)
            marker(button,arrows,choice and choice.upgrade)
        end
    end
    return true
end

local paintedBags=setmetatable({},{__mode="k"})
local function drawBag(container)
    if not ready or type(container.EnumerateValidItems)~="function" then return end
    local painted=paintedBags[container] or {}
    paintedBags[container]=painted
    for button in pairs(painted) do marker(button,arrows,false);painted[button]=nil end
    for _,button in container:EnumerateValidItems() do
        local bag,slot=S.read(button.GetBagID,button),S.read(button.GetID,button)
        local link=bag and slot and gear.Client.BagLink(bag,slot)
        local upgrade=link and equipmentLoaded(link) and (gear.IsUpgrade(link) or gear.FillsEmptySlot(link))
        marker(button,arrows,upgrade)
        if upgrade then painted[button]=true end
    end
end

local function redrawBags()
    local function scan(container)
        if not bagsHooked[container] and hooksecurefunc and type(container.UpdateItems)=="function" then
            hooksecurefunc(container,"UpdateItems",drawBag)
            bagsHooked[container]=true
        end
        if container:IsShown() then drawBag(container) end
    end
    local list=ContainerFrameContainer and ContainerFrameContainer.ContainerFrames
    for _,container in ipairs(list or {}) do scan(container) end
    if ContainerFrameCombinedBags then scan(ContainerFrameCombinedBags) end
end

function S.Rewards()
    local index,link,why=reward()
    if index then print("WoWRoad · Choix "..index.." · "..link.." ("..why..")")
    else print("WoWRoad · Aucun choix de récompense comparable.") end
end

function S.StartGearAdvice()
    gear.RefreshPlayer()
    equippedReady=nil
    ready,dirty=true,true
end

local invalidation={BAG_UPDATE_DELAYED="bags",PLAYER_EQUIPMENT_CHANGED="equipment",
    GET_ITEM_INFO_RECEIVED="items",SKILL_LINES_CHANGED="skills",SPELLS_CHANGED="skills",
    PLAYER_LEVEL_UP="level",TRAIT_CONFIG_UPDATED="spec",PLAYER_TALENT_UPDATE="spec",
    ACTIVE_TALENT_GROUP_CHANGED="spec",PLAYER_ENTERING_WORLD="spec"}
for event in pairs(invalidation) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then frame:RegisterEvent(event) end
end
for _,event in ipairs({"QUEST_COMPLETE","QUEST_FINISHED","QUEST_DETAIL","ADDON_LOADED"}) do frame:RegisterEvent(event) end
frame:SetScript("OnEvent",function(_,event)
    if not ready then return end
    if event=="QUEST_COMPLETE" then rewardOpen,retries=true,3
    elseif event=="QUEST_FINISHED" or event=="QUEST_DETAIL" then rewardOpen=false;clearRewards()
    elseif event=="PLAYER_LEVEL_UP" or event=="PLAYER_ENTERING_WORLD" then gear.RefreshPlayer()
    elseif invalidation[event] then gear.Invalidate(invalidation[event]) end
    equippedReady=nil
    dirty=true
end)
frame:SetScript("OnUpdate",function(_,dt)
    if not dirty then return end
    elapsed=elapsed+dt
    if elapsed<.25 then return end
    elapsed,dirty=0,false
    redrawBags()
    if rewardOpen and not drawReward() and retries>0 then
        retries=retries-1
        dirty=true
    end
end)
