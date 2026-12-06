local _, S=...
local gear=S.Gear
local frame=CreateFrame("Frame")
local marks={}
local rewardOpen,dirty,notice,elapsed=false,false,nil,0

local function clearMarks()
    for _,mark in pairs(marks) do mark:Hide() end
end

function S.BagUpgrade()
    local best,bestDelta
    for bag=0,(NUM_BAG_SLOTS or 4) do
        for slot=1,gear.Client.BagSlots(bag) do
            local link=gear.Client.BagLink(bag,slot)
            if link then
                local upgrade,delta=gear.IsUpgrade(link)
                if (upgrade or gear.FillsEmptySlot(link)) and (not best or (delta or 0)>bestDelta) then
                    best,bestDelta=link,delta or 0
                end
            end
        end
    end
    return best,bestDelta
end

local function reward()
    local links={}
    for i=1,(S.read(GetNumQuestChoices) or 0) do
        local link=S.read(GetQuestItemLink,"choice",i)
        if not link then return nil end
        links[i]=link
    end
    if #links==0 then return end
    local book=S.progression and S.progression.bookRewards[tostring(S.read(GetQuestID))]
    if book and S.state and S.state.craft and S.obs and S.BookEligible(S.obs,393,15,3) then
        for index,link in ipairs(links) do
            if gear.ItemID(link)==book then return index,link,"Dépeçage" end
        end
    end
    local _,index,upgrade,_,byValue=gear.RankChoices(links)
    return index,index and links[index],upgrade and "amélioration" or byValue and "prix de revente" or "score"
end
S.RewardChoice=reward

local function drawReward(index,why)
    clearMarks()
    if not index then return end
    local rewards=(QuestInfoFrame and QuestInfoFrame.rewardsFrame) or QuestInfoRewardsFrame
    if not rewards or not rewards:IsShown() then return end
    for _,button in pairs(rewards.RewardButtons or {}) do
        if button and button.type=="choice" and (not button.objectType or button.objectType=="item")
            and button:GetID()==index and button:IsShown() then
            local mark=marks[button]
            if not mark then
                mark=button:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
                mark:SetPoint("TOPLEFT",button,"BOTTOMLEFT",0,1)
                marks[button]=mark
            end
            mark:SetText("Conseillé · "..why)
            mark:Show()
            return
        end
    end
end

function S.Rewards()
    local index,link,why=reward()
    if index then print("SillageRoute · Choix "..index.." · "..link.." ("..why..")")
    else print("SillageRoute · Aucun choix de récompense comparable.") end
end

function S.GearNotice(owner)
    notice=owner:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    notice:SetPoint("BOTTOMRIGHT",owner,"TOPRIGHT",-8,6)
    notice:SetJustifyH("RIGHT")
    notice:SetWidth(350)
    gear.RefreshPlayer()
    dirty=true
end

local invalidation={BAG_UPDATE_DELAYED="bags",PLAYER_EQUIPMENT_CHANGED="equipment",
    GET_ITEM_INFO_RECEIVED="items",SKILL_LINES_CHANGED="skills",SPELLS_CHANGED="skills",
    PLAYER_LEVEL_UP="level",TRAIT_CONFIG_UPDATED="spec",PLAYER_TALENT_UPDATE="spec",
    ACTIVE_TALENT_GROUP_CHANGED="spec",PLAYER_ENTERING_WORLD="spec"}
for event in pairs(invalidation) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then frame:RegisterEvent(event) end
end
for _,event in ipairs({"QUEST_COMPLETE","QUEST_FINISHED","QUEST_DETAIL"}) do frame:RegisterEvent(event) end
frame:SetScript("OnEvent",function(_,event)
    if not notice then return end
    if event=="QUEST_COMPLETE" then rewardOpen=true
    elseif not invalidation[event] then rewardOpen=false;clearMarks()
    elseif event=="PLAYER_LEVEL_UP" or event=="PLAYER_ENTERING_WORLD" then gear.RefreshPlayer()
    else gear.Invalidate(invalidation[event]) end
    dirty=true
end)
frame:SetScript("OnUpdate",function(_,dt)
    if not dirty then return end
    elapsed=elapsed+dt
    if elapsed<.25 then return end
    elapsed,dirty=0,false
    local best=S.BagUpgrade()
    local index,why
    if rewardOpen then
        local link
        index,link,why=reward()
        drawReward(index,why)
    end
    notice:SetText(index and ("Récompense conseillée : choix "..index.." · "..why)
        or best and ("Amélioration dans les sacs · "..best) or "")
end)
