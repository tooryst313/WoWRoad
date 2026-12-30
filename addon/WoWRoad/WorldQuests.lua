local _, S=...
-- Affichage autonome, sans fournisseur de données ni pin acquis à Blizzard.
-- Comme Polestar MapCanvas : création sans parent, puis rattachement au canvas.
local pool, owner={},nil
local function hideTooltip(f)
    if owner==f then
        if GameTooltip and GameTooltip:IsOwned(f) then GameTooltip:Hide() end
        owner=nil
    end
end
local function tooltip(f)
    if not GameTooltip or not f.entry then return end
    GameTooltip:SetOwner(f,"ANCHOR_RIGHT")
    GameTooltip:SetText("WoWRoad",.38,.83,1)
    for _,q in ipairs(f.entry.quests) do
        GameTooltip:AddLine(q.title,1,.85,.4,true)
        for _,line in ipairs(q.lines) do GameTooltip:AddLine(line,1,1,1,true) end
    end
    GameTooltip:Show();owner=f
end
local function frame(parent)
    local f=CreateFrame("Frame")
    f:SetParent(parent)
    local bg=f:CreateTexture(nil,"ARTWORK")
    bg:SetTexture("Interface\\AddOns\\WoWRoad\\Media\\disc-16.tga")
    bg:SetAllPoints();bg:SetVertexColor(.06,.22,.35,1)
    f.ring=f:CreateTexture(nil,"OVERLAY")
    f.ring:SetTexture("Interface\\AddOns\\WoWRoad\\Media\\ring.tga")
    f.ring:SetAllPoints()
    f.letter=f:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    f.letter:SetPoint("CENTER",f,"CENTER",0,0)
    f.letter:SetTextColor(1,1,1)
    -- Uniquement le survol, sans intercepter clics, zoom ou déplacement.
    if type(f.EnableMouseMotion)=="function" then
        f:EnableMouseMotion(true)
        f:SetScript("OnEnter",tooltip)
        f:SetScript("OnLeave",hideTooltip)
        f:SetScript("OnHide",hideTooltip)
    end
    return f
end
local function title(id)
    local value=S.read(C_QuestLog and C_QuestLog.GetTitleForQuestID,id)
    if type(value)=="string" and value~="" then return value end
    local row=S.obs and S.obs.active and S.obs.active[id]
    local name=row and S.readable(row.title)
    if type(name)=="string" and name~="" then return name end
    return S.questTitles[id] or "Quête #"..id
end
local function line(o,row)
    local q=S.obs and S.obs.quests and S.obs.quests[o.questId]
    local native=o.kind=="objective" and q and q.active and q.rows and o.index and q.rows[o.index]
    local text=native and native.text
    if type(text)~="string" or not text:find("%S") then text=o.label end
    if row.count~=nil and row.need and not text:find("%d+%s*/%s*%d+") then
        text=text.."  "..row.count.."/"..row.need
    end
    return text
end
-- Un repère par quête dans le groupe courant, priorité au point réellement
-- guidé. Si plusieurs quêtes partagent une position, un repère les rassemble.
local function entries(map,b,aimPoint)
    local group=S.route.groups[S.state.cursor]
    local byQuest,ordered,byPlace,result={},{},{},{}
    if not group or S.state.detour or S.dead then return result end
    local function add(o)
        local row=S.rows[o.id]
        if o.questId and row and not row.done and not row.locked then
            local p
            if o==S.aim then p=aimPoint else p=S.Destination(o) end
            local w=p and p.uiMapId==map and S.World(p)
            if w and w.c==b.c then
                local x,y=(w.y-b.left)/(b.right-b.left),(w.x-b.top)/(b.bottom-b.top)
                if x>=0 and x<=1 and y>=0 and y<=1 then
                    local q=byQuest[o.questId]
                    if not q then
                        q={id=o.questId,title=S.QuestLabel(o,title(o.questId)),lines={},x=x,y=y}
                        byQuest[o.questId]=q;ordered[#ordered+1]=q
                    end
                    q.lines[#q.lines+1]=line(o,row)
                    if o==S.aim and aimPoint then q.x,q.y,q.selected=x,y,true end
                end
            end
        end
    end
    for _,o in ipairs(group.objectives) do add(o) end
    for _,o in ipairs(S.opportunities or {}) do add(o) end
    for _,q in ipairs(ordered) do
        local key=string.format("%.7f:%.7f",q.x,q.y)
        local e=byPlace[key]
        if not e then e={x=q.x,y=q.y,quests={}};byPlace[key]=e;result[#result+1]=e end
        e.quests[#e.quests+1]=q;e.selected=e.selected or q.selected
    end
    return result
end
function S.WorldCanvas()
    local map=WorldMapFrame
    local id=map and map:IsShown() and S.read(map.GetMapID,map)
    local canvas=id and S.read(map.GetCanvas,map)
    if id and not canvas and map.ScrollContainer then
        canvas=S.read(map.ScrollContainer.GetScrollChild,map.ScrollContainer) or map.ScrollContainer.Child
    end
    return id,canvas
end

function S.DrawWorldQuests(aimPoint)
    local map=WorldMapFrame
    local id,canvas=S.WorldCanvas()
    local b=id and S.route.frames.forever[tostring(id)]
    local w,h=canvas and canvas:GetWidth(),canvas and canvas:GetHeight()
    local list={}
    if b and w and h and w>0 and h>0 and b.right~=b.left and b.bottom~=b.top then
        list=entries(id,b,aimPoint)
    end
    local scale=id and (S.read(map.GetCanvasScale,map) or (canvas and S.read(canvas.GetScale,canvas))) or 1
    if type(scale)~="number" or scale<=0 then scale=1 end
    for i,e in ipairs(list) do
        local f=pool[i]
        if not f then f=frame(canvas);pool[i]=f
        elseif f:GetParent()~=canvas then f:SetParent(canvas) end
        local levels=S.read(map.GetPinFrameLevelsManager,map)
        local level=levels and S.read(levels.GetValidFrameLevel,levels,"PIN_FRAME_LEVEL_SUPER_TRACKED_QUEST")
        local base=S.read(canvas.GetFrameLevel,canvas) or 1
        -- Les points de chasse peuvent être sous le curseur du joueur au zoom initial.
        f:SetFrameLevel(math.max(base,level or 0)+(e.selected and 3 or 2))
        local size=e.selected and 30 or 24
        f:SetScale(1/scale);f:SetSize(size,size)
        f:ClearAllPoints();-- Les offsets sont exprimés dans le référentiel du repère (cf. Polestar placeAt).
        f:SetPoint("CENTER",canvas,"TOPLEFT",e.x*w*scale,-e.y*h*scale)
        if e.selected then f.ring:SetVertexColor(1,.78,.28,1) else f.ring:SetVertexColor(.38,.83,1,1) end
        f.letter:SetText(#e.quests>1 and ("W"..#e.quests) or "W")
        f.entry=e;f:Show()
        if owner==f then tooltip(f) end
    end
    for i=#list+1,#pool do
        local f=pool[i];hideTooltip(f);f.entry=nil;f:Hide()
    end
end
