local _, S=...
local tracker=CreateFrame("Frame")
local routeBox,craftBox,lastGroup,lastOldest
local window,position,moving
local panelWidth,routeHeight,craftHeight,gap=370,298,190,4
local windowHeight=routeHeight+craftHeight+gap
local elapsed,visual,dirty,ready,leaving=0,0,false,false,false
local function label(parent,template,x,y)
    local f=parent:CreateFontString(nil,"OVERLAY",template)
    f:SetPoint("TOPLEFT",parent,"TOPLEFT",x,y);f:SetJustifyH("LEFT")
    return f
end
local function button(parent,title,fn)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetText(title);b:SetScript("OnClick",fn);return b
end
local function box(height,anchor,offset)
    local f=CreateFrame("Frame",nil,window,"BackdropTemplate")
    f:SetSize(panelWidth,height)
    f:SetPoint("TOPLEFT",anchor,anchor==window and "TOPLEFT" or "BOTTOMLEFT",0,offset)
    f:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=12})
    f.title=label(f,"GameFontNormalLarge",12,-10)
    f.tip=label(f,"GameFontHighlightSmall",12,-34);f.tip:SetWidth(344)
    f.scroll=CreateFrame("ScrollFrame",nil,f,"UIPanelScrollFrameTemplate")
    f.scroll:SetPoint("TOPLEFT",12,-70);f.scroll:SetPoint("BOTTOMRIGHT",-30,height==craftHeight and 12 or 35)
    f.child=CreateFrame("Frame",nil,f.scroll);f.child:SetSize(324,1);f.scroll:SetScrollChild(f.child)
    f.buttons={};return f
end
local function placeWindow()
    local width,height=UIParent:GetWidth(),UIParent:GetHeight()
    if width<=0 or height<=0 then return end
    local scale=math.min(1,width/panelWidth,height/windowHeight)
    local right=math.max(0,math.min(position.right or 24,width-panelWidth*scale))
    local top=math.max(0,math.min(position.top or 170,height-windowHeight*scale))
    window:SetScale(scale)
    window:ClearAllPoints()
    window:SetPoint("TOPRIGHT",UIParent,"TOPRIGHT",-right/scale,-top/scale)
end
local function stopMoving()
    if not moving then return end
    moving=false
    window:StopMovingOrSizing()
    window:SetUserPlaced(false)
    local right,top=window:GetRight(),window:GetTop()
    if right and top then
        local scale=window:GetEffectiveScale()/UIParent:GetEffectiveScale()
        position.right=math.max(0,UIParent:GetRight()-right*scale)
        position.top=math.max(0,UIParent:GetTop()-top*scale)
    end
    placeWindow()
end
local function addDragHandle(panel,rightInset)
    local handle=CreateFrame("Frame",nil,panel)
    handle:SetPoint("TOPLEFT",panel,"TOPLEFT",0,0)
    handle:SetPoint("TOPRIGHT",panel,"TOPRIGHT",-rightInset,0)
    handle:SetHeight(32)
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnDragStart",function()
        if position.locked or moving then return end
        window:StartMoving()
        moving=true
    end)
    handle:SetScript("OnDragStop",stopMoving)
end
local function refresh()
    local obs=S.Sample()
    S.Refresh(obs);S.Paint()
end
local function row(f,i,y,text,color,click)
    local b=f.buttons[i]
    if not b then
        b=CreateFrame("Button",nil,f.child);f.buttons[i]=b;b:SetWidth(324)
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        b.txt=label(b,"GameFontHighlightSmall",0,-2);b.txt:SetWidth(320)
    end
    if not text then
        b:Hide();b:SetScript("OnClick",nil);b.txt:SetText("")
        return y
    end
    b:ClearAllPoints();b:SetPoint("TOPLEFT",0,-y);b.txt:SetText(text)
    b.txt:SetTextColor(unpack(color));b:SetHeight(math.max(21,b.txt:GetStringHeight()+7))
    b:SetScript("OnClick",click);b:Show();return y+b:GetHeight()
end
local function crop(f,n,height)
    for i=n+1,#f.buttons do f.buttons[i]:Hide() end
    f.child:SetHeight(math.max(1,height))
end
local function service(kind)
    if S.dead then return end
    if S.state.detour then S.Detour(nil)
    else
        local v=S.Near(kind)
        if not v then print("WoWRoad · Service sans position connue.") return end
        S.Detour(v)
    end
    refresh()
end
local function returned(o)
    local q=o.questId and S.obs.quests[o.questId]
    return o.questId and (S.state.history[o.questId] or (q and q.turned))
end

local function actionLabel(o,note)
    if o.kind=="objective" and (not o.acquisition or note=="journal") then
        local q=S.obs.quests[o.questId]
        local native=q and q.active and q.rows and q.rows[o.index]
        if native and type(native.text)=="string" and native.text:find("%S") then return native.text,true end
    end
    return o.label,false
end

local function heading(o)
    if not o then return "Prérequis en attente" end
    if o.kind=="abandon" then return "Vérifier la place au journal" end
    local status=S.rows[o.id]
    local text=actionLabel(o,status and status.note)
    if o.kind=="accept" or o.kind=="turnin" then text=text:gsub(" — .*$","") end
    return S.QuestLabel(o,text:match("^[^\n]+") or text)
end

local function header(g)
    local st=S.state
    if S.dead then return "Guidage suspendu",S.corpse and "Fantôme · retour au corps" or "Reprise à la résurrection" end
    local advice=S.journalAdvice
    if advice then
        if advice.cleanup then
            return "Nettoyage facultatif du journal",advice.message or
                "Tu peux abandonner ces quêtes dans le journal.\nContinuer conserve les quêtes restantes."
        end
        if advice.message then return "Journal à vérifier",advice.message end
        local n=#advice.rows
        return "Journal de quêtes", "Il manque "..n..(n==1 and " place. " or " places. ")..
            "Abandonne uniquement les quêtes indiquées dans le journal du jeu."
    end
    local main,retired
    for _,o in ipairs(g and g.objectives or {}) do
        local row=S.rows[o.id]
        if returned(o) then retired=true
        elseif row and not row.done and not row.locked and (not main or st.selected==o.id) then main=o end
    end
    local aim=S.Guidance()
    local optional=aim and S.rows[aim.id] and S.rows[aim.id].optional
    if st.detour or optional then
        local tag=optional and "Facultatif · " or "Détour · "
        return tag..heading(aim),g and ("Reprise · "..heading(main)) or "Parcours terminé"
    end
    if not g then return "Parcours terminé","Niveau et quêtes consignés dans le rapport local." end
    local title=heading(aim or main)
    if g.instructionQuests then
        local kept,index={},0
        for line in (g.instruction.."\n"):gmatch("([^\n]*)\n") do
            index=index+1
            local id=g.instructionQuests[index]
            local q=S.obs.quests[id]
            if id and not S.state.history[id] and not (q and q.turned) then
                local needed=false
                for _,o in ipairs(g.objectives) do
                    if o.questId==id and S.rows[o.id] and not S.rows[o.id].done then needed=true end
                end
                if needed or not (q and q.active) then kept[#kept+1]=line end
            end
        end
        if #kept>0 and index==#g.instructionQuests then return title,table.concat(kept,"\n") end
    elseif not retired and g.instruction~="" then return title,g.instruction end
    local following=S.NextRequired()
    return title,following and ("Suite · "..heading(following)) or "Suite · fin"
end

local function rows(f,list)
    local y=0
    for i,o in ipairs(list) do
        local craft=S.craftGroup[o.id]
        local state=S.rows[o.id] or {}
        local done,count,need,note=state.done,state.count,state.need,state.note
        if not state.transport and (craft or state.optional or S.dead) then done,count,need,note=S.Evaluate(o,S.obs) end
        if state.optional and o.kind=="turnin" then
            local q=S.obs.quests[o.questId]
            if not (q and q.ready) then note="vérifier le crédit avant de rendre" end
        end
        local locked=state.locked or S.dead
        local aimed=S.aim and S.aim.id==o.id
        local prefix=done and "✓ " or (locked and "· " or (aimed and "› " or "○ "))
        if S.state.pinned==o.id then prefix=prefix.."[Fixé] " end
        local objectiveLabel,nativeCount=actionLabel(o,note)
        if nativeCount then
            -- Le libellé natif peut déjà contenir le compteur.
            if type(count)=="number" and type(need)=="number" then
                nativeCount=objectiveLabel:find("%f[%d]"..count.."%s*/%s*"..need.."%f[^%d]")~=nil
            else
                nativeCount=objectiveLabel:find("%f[%d]%d+%s*/%s*%d+%f[^%d]")~=nil
            end
        end
        local confirm=not craft and not locked and S.CanConfirm(o,done,state.optional)
        local tag=state.optional and "Facultatif · " or ""
        if craft and not state.optional then
            tag=f==routeBox and "Craft · " or (craft==S.state.cursor and "En cours · " or "G"..craft.." · ")
        end
        if not done and not locked then objectiveLabel=S.QuestLabel(o,objectiveLabel) end
        local text=prefix..tag..objectiveLabel
        if not nativeCount and (need or (o.kind=="objective" and not (done and o.acquisition))) then text=text.."   "..(count or "?").."/"..(need or o.quantity or "?") end
        if note then text=text.."  ("..note..")" end
        local pickup=state.optional and not craft and o.kind=="item"
        if pickup then
            text=text..(o.point and " · Clic pour guider" or "").." · Clic droit pour ignorer"
        elseif state.transport then
            text=text..(o.kind=="hearth" and " · Utilise-la dans tes sacs" or " · Clic pour guider").." · Clic droit pour ignorer"
        end
        if confirm and (o.kind=="accept" or o.kind=="turnin" or o.acquisition or o.watch=="bag") then
            text=text.." · Clic droit pour confirmer cette ligne"
        end
        local color=done and {.53,.82,.59} or locked and {.65,.65,.65} or pickup and {.38,.68,1}
            or craft and not state.optional and {.47,.88,1} or {1,.94,.79}
        if not craft and done and returned(o) then text=nil end
        y=row(f,i,y,text,color,function(_,mouse)
            if locked or done then return end
            if state.transport then
                S.TransportClick(o,mouse)
            elseif mouse=="RightButton" and (confirm or (craft and o.kind=="manual" and not o.watch)) then
                S.state.manual[o.id]=true;S.Record("confirmation",o.id)
            elseif mouse=="RightButton" and state.optional then
                -- Écarter une offre de quête ne vaut ni prise ni rendu.
                S.state.expired[o.id]=true;S.Record("ignoré",o.id)
            elseif mouse=="LeftButton" then
                if state.optional and not o.point then return end
                if craft then
                    if o.point then S.Detour({id=o.id,label=o.label,point=o.point,craft=true}) end
                else
                    if S.state.detour then S.Detour(nil) end
                    local st,targets=S.state,S.sectorTargets
                    if targets and targets[o] and targets.multiple then
                        -- Un second clic libère le choix. En combat le guidage
                        -- conserve le tracé courant tant qu'il reste valable.
                        st.pinned=st.pinned~=o.id and o.id or nil
                        if not (InCombatLockdown() and targets[S.aim]) then st.selected=o.id end
                    else
                        st.pinned=nil;st.selected=o.id
                    end
                end
            end
            refresh()
        end)
    end
    crop(f,#list,y)
end
function S.Paint()
    local st=S.state;local g=S.route.groups[st.cursor];local n=#S.route.groups
    if lastGroup~=st.cursor then
        lastGroup=st.cursor
        routeBox.scroll:SetVerticalScroll(0)
        if not st.craft then craftBox.scroll:SetVerticalScroll(0) end
    end
    local title,tip=header(g)
    routeBox.title:SetText(g and (st.cursor.."/"..n.."  "..title) or title)
    routeBox.tip:SetText(tip)
    routeBox.action:SetText(S.journalAdvice and S.journalAdvice.cleanup and "Continuer"
        or st.detour and "Reprendre" or "Vendeur")
    routeBox.bags:SetText(S.obs.free==0 and "|cffff7050Sacs pleins|r" or ((S.obs.free or "?").." places libres"..(S.obs.slots and (" / "..S.obs.slots) or "")))
    local objectives,craft={},{}
    for _,o in ipairs(g and g.objectives or {}) do
        if o.kind~="abandon" then objectives[#objectives+1]=o end
    end
    for _,o in ipairs(S.opportunities) do objectives[#objectives+1]=o end
    local current=st.craft and objectives or craft
    for _,o in ipairs(S.craftHere) do current[#current+1]=o end
    if S.journalAdvice then
        local list,y=S.journalAdvice.rows or {},0
        for i,o in ipairs(list) do
            y=row(routeBox,i,y,"#"..o.questId.." · "..o.label,{1,.84,.48},nil)
        end
        crop(routeBox,#list,y)
    else rows(routeBox,objectives) end
    craftBox.check:SetChecked(st.craft)
    -- Les activités précédentes continuent d'être suivies dans l'ordre de la route.
    local oldest=S.pendingRows[1]
    if oldest~=lastOldest and #craft==0 then craftBox.scroll:SetVerticalScroll(0) end
    lastOldest=oldest
    if oldest then craft[#craft+1]=oldest end
    local pending=#S.pendingRows
    local waiting=pending>1 and ("Plus ancienne sur "..pending.." en attente") or ("En attente ("..pending..")")
    craftBox.tip:SetText("Groupe actuel ("..#S.craftHere..")  ·  "..waiting)
    rows(craftBox,craft)
end
local function build()
    WoWRoadCharacter.window=WoWRoadCharacter.window or {}
    position=WoWRoadCharacter.window
    window=CreateFrame("Frame",nil,UIParent)
    window:SetSize(panelWidth,windowHeight)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:SetScript("OnHide",stopMoving)
    placeWindow()
    routeBox=box(routeHeight,window,0);craftBox=box(craftHeight,routeBox,-gap)
    routeBox.title:SetWidth(344);routeBox.title:SetWordWrap(false)
    routeBox.tip:SetHeight(32)
    addDragHandle(routeBox,0)
    addDragHandle(craftBox,38)
    craftBox.title:SetText("Craft")
    local craftCheck=CreateFrame("CheckButton",nil,craftBox,"UICheckButtonTemplate")
    craftBox.check=craftCheck
    craftCheck:SetSize(24,24);craftCheck:SetPoint("TOPRIGHT",-9,-6)
    local option=craftBox:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    option:SetPoint("RIGHT",craftCheck,"LEFT",-3,0)
    option:SetText("Dans le panneau principal")
    craftCheck:SetScript("OnClick",function(self)
        if S.dead then self:SetChecked(S.state.craft);return end
        S.state.craft=self:GetChecked() and true or false
        craftBox.scroll:SetVerticalScroll(0)
        S.Paint()
    end)
    routeBox.bags=routeBox:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    routeBox.bags:SetPoint("BOTTOMRIGHT",-12,14)
    routeBox.action=button(routeBox,"Vendeur",function()
        if S.journalAdvice and S.journalAdvice.cleanup then S.Skip();refresh()
        else service("vendor") end
    end)
    routeBox.action:SetPoint("BOTTOMLEFT",12,8);routeBox.action:SetSize(144,22)
    routeBox.map=button(routeBox,"Carte",function()
        local p=S.Destination(S.Guidance())
        local open=C_Map and C_Map.OpenWorldMap or OpenWorldMap
        if not p then print("WoWRoad · Aucun repère de destination disponible.")
        elseif open and not InCombatLockdown() then open(p.uiMapId) end
    end)
    routeBox.map:SetPoint("LEFT",routeBox.action,"RIGHT",6,0);routeBox.map:SetSize(60,22)
    local arrow=CreateFrame("Frame",nil,UIParent);S.arrow=arrow
    arrow:SetSize(44,44);arrow:SetPoint("TOP",0,-95)
    arrow.tex=arrow:CreateTexture(nil,"ARTWORK");arrow.tex:SetAllPoints()
    arrow.tex:SetTexture("Interface\\AddOns\\WoWRoad\\Media\\arrow");arrow.tex:SetVertexColor(1,.82,.25)
    arrow.label=arrow:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");arrow.label:SetPoint("TOP",arrow,"BOTTOM");arrow:Hide()
end

SLASH_WOWROAD1="/wowroad"
SlashCmdList.WOWROAD=function(msg)
    if msg=="rapport" then
        local report=S.CaptureCharacter()
        print(report and "WoWRoad · Rapport actualisé à "..date("%H:%M:%S") or "WoWRoad · Personnage indisponible.")
        return
    end
    if not ready then print("WoWRoad · Chargez une route compatible pour afficher le guidage.");return end
    if msg=="" then
        if window:IsShown() then window:Hide();S.arrow:Hide() else window:Show();refresh() end
    elseif msg=="etat" then
        local _,build=S.read(GetBuildInfo)
        local id,canvas=S.WorldCanvas()
        local point=S.Destination(S.Guidance())
        print("WoWRoad · build "..tostring(build).." · "..S.route.name.." r"..S.route.revision..
            " · groupe "..S.state.cursor.." · destination "..(point and point.uiMapId or "—")..
            " · carte "..(canvas and id or "fermée ou indisponible"))
        if S.navDiagnostic then print("WoWRoad · "..S.navDiagnostic) end
    elseif msg=="zone" then
        local o=S.Guidance()
        print("WoWRoad · "..(o and o.label or "—").." · "..(o and o.point and #S.ObjectiveGeometry(o).points or 0).." positions sur la carte")
    elseif msg=="repartir" then
        print("WoWRoad · /wowroad repartir confirmer pour réinitialiser cette route sur ce personnage.")
    elseif msg=="repartir confirmer" then S.Restart();refresh()
    elseif msg=="lockposition" then
        stopMoving()
        position.locked=not position.locked
        print(position.locked and "WoWRoad · Position verrouillée." or "WoWRoad · Position déverrouillée.")
    elseif msg=="resetposition" then
        stopMoving()
        position.right,position.top=nil,nil
        placeWindow()
    elseif msg=="ignorer confirmer" then S.Skip();refresh()
    elseif msg=="réparer" then service("repair")
    elseif msg=="vendeur" then service("vendor")
    elseif msg=="classe" then service("classe")
    elseif msg=="métier" then service("métier")
    elseif msg=="équipement" then S.Rewards()
    elseif msg:match("^composant %d+$") then
        local id=msg:match("%d+")
        local v=S.Near("item:"..id)
        if v then v.craft=true;S.Detour(v);refresh()
        else print("WoWRoad · Aucun vendeur documenté pour #"..id..". Consultez les stocks de Craft.") end
    elseif msg=="vol" then service("flightmaster")
    elseif msg=="auberge" then service("innkeeper")
    elseif msg=="reprise" then S.Detour(nil);refresh()
    else print("WoWRoad · Glissez un en-tête pour déplacer les panneaux. /wowroad etat, zone, repartir, lockposition, resetposition, vendeur, réparer, classe, métier, auberge, vol, composant <ID>, équipement, reprise, rapport, ignorer confirmer.") end
end
tracker:SetScript("OnEvent",function(_,event,a,b,c)
    if event=="PLAYER_LOGIN" then
        S.StartGearAdvice()
        if not S.Open then return end
        local _,race=S.read(UnitRace,"player")
        local _,class=S.read(UnitClass,"player")
        local faction=S.read(UnitFactionGroup,"player")
        S.faction=faction
        if race=="Skyborne" and faction then race="Skyborne"..faction end
        local profile=S.route.profile
        if (profile.race and race~=profile.race) or (profile.playerClass and class~=profile.playerClass)
            or (profile.faction and faction~=profile.faction) then
            print("WoWRoad · La route active demande un autre profil de personnage.");return
        end
        WoWRoadCharacter=WoWRoadCharacter or {};S.Open(WoWRoadCharacter)
        S.ObserveHistory();S.ObserveLife(event);build();ready=true;refresh()
    elseif ready then
        if S.TransportEvent and not S.TransportEvent(event,a,c) then return end
        if S.journalChanges and (event=="QUEST_ACCEPTED" or event=="QUEST_REMOVED" or event=="QUEST_TURNED_IN") then
            local id=event=="QUEST_ACCEPTED" and S.readable(b) or S.readable(a)
            if type(id)=="number" and id>0 then S.journalChanges[id]=event=="QUEST_ACCEPTED" end
        end
        if event=="QUEST_TURNED_IN" and type(a)=="number" then S.state.history[a]=true;S.Record(event,a)
        elseif event=="QUEST_ACCEPTED" then S.Record(event,b or a)
        elseif event=="PLAYER_LOGOUT" or event=="PLAYER_LEAVING_WORLD" then
            if event=="PLAYER_LOGOUT" then stopMoving() end
            leaving=true;S.ResetNavigation();return
        elseif event=="PLAYER_ENTERING_WORLD" then leaving=false;S.baselines={}
        elseif event=="DISPLAY_SIZE_CHANGED" or event=="UI_SCALE_CHANGED" then stopMoving();placeWindow();return end
        if event=="PLAYER_DEAD" or event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST" or event=="PLAYER_ENTERING_WORLD" then
            S.ObserveLife(event)
        end
        dirty=true
    end
end)
if S.journalChanges and (not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid("QUEST_REMOVED")) then
    tracker:RegisterEvent("QUEST_REMOVED")
end
if S.TransportEvent then
    for _,event in ipairs({"HEARTHSTONE_BOUND","TAXIMAP_OPENED","TAXIMAP_CLOSED","TAXI_NODE_STATUS_CHANGED",
        "UNIT_SPELLCAST_SUCCEEDED","BAG_UPDATE_COOLDOWN"}) do
        if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then tracker:RegisterEvent(event) end
    end
end
for _,event in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD","PLAYER_LOGOUT","PLAYER_MONEY","PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST","QUEST_LOG_UPDATE","QUEST_ACCEPTED","QUEST_TURNED_IN","BAG_UPDATE_DELAYED","SKILL_LINES_CHANGED","SPELLS_CHANGED","TRADE_SKILL_LIST_UPDATE","PLAYER_LEVEL_UP","PLAYER_XP_UPDATE","ZONE_CHANGED_NEW_AREA","DISPLAY_SIZE_CHANGED","UI_SCALE_CHANGED"}) do
    if not C_EventUtils or not C_EventUtils.IsEventValid or C_EventUtils.IsEventValid(event) then tracker:RegisterEvent(event) end
end
tracker:SetScript("OnUpdate",function(_,dt)
    if not ready or leaving then return end
    elapsed=elapsed+dt
    visual=visual+dt
    -- Une seule image par passage, sans rattrapage après une chute de FPS.
    local repaint=visual>=.05
    if repaint then visual=visual%.05 end
    if elapsed<.25 then
        if repaint then S.NavFrame(GetTime(),window:IsShown()) end
        return
    end
    elapsed=0
    local g=S.route.groups[S.state.cursor]
    if S.ObserveLife() or dirty or (not S.dead and ((S.TransportsChanged and S.TransportsChanged()) or S.OffersChanged() or
        (g and g.type=="travel" and S.Arrived(g.objectives[1].point,S.Position())))) then
        dirty=false;refresh()
    end
    if S.onTaxi then S.ResetNavigation();S.DrawWorldQuests(nil);return end
    S.NavTick(GetTime(),window:IsShown(),not repaint)
end)

