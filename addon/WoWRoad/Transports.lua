local _, S=...
if not S.route or not S.Open then return end
local read=S.read
local groups=S.route.groups
local actions={}
for i,g in ipairs(groups) do
    for _,o in ipairs(g.transports or {}) do
        actions[#actions+1]={o=o,first=i,last=S.groupIndex[o.afterGroup],localVisit=o.kind=="bind" or o.kind=="discover"}
    end
end
if #actions==0 then return end

-- Une offre n'est jamais un objectif ni une dépendance. Seuls les résultats
-- prouvés, les refus et les fins de visite sont définitifs pour cette ligne.
local watching,taxiView,readyAt,bindEvent,lastPlace
local function status(o,value)
    local st=S.state
    if st.transport[o.id]~=value then
        st.transport[o.id]=value
        if value then S.Record("transport-"..value,o.id) end
    end
    if value~="offered" and st.detour and st.detour.id==o.id then S.Detour(nil) end
end

local lower={["À"]="à",["Â"]="â",["Ç"]="ç",["É"]="é",["È"]="è",["Ê"]="ê",["Ë"]="ë",
    ["Î"]="î",["Ï"]="ï",["Ô"]="ô",["Ù"]="ù",["Û"]="û",["Ü"]="ü"}
local function location(name)
    if type(name)~="string" then return nil end
    local part=name:match("^[ \t]*([^,]-)[ \t]*,") or name:match("^[ \t]*(.-)[ \t]*$")
    if part~="" then
        -- Le lower de Lua 5.1 peut modifier les octets d'une séquence UTF-8.
        return (part:gsub("’","'"):gsub("‘","'"):gsub("[ \t]+"," "):gsub("[A-Z]",string.lower):gsub("\195.",lower))
    end
end

local function bound(o)
    local place=location(read(GetBindLocation))
    if not place then return nil end
    local saved=WoWRoadCharacter.boundInn
    if saved and saved.place==place then return saved.home==o.home end
    for _,alias in ipairs(o.aliases) do if location(alias)==place then return true end end
    return false
end

local function hearth(o)
    if not bound(o) then return false end
    local count=read(C_Item and C_Item.GetItemCount or GetItemCount,6948,false)
    if type(count)~="number" or count<1 then return false end
    local delay=S.StoneCooldown()
    if not delay then return false end
    if delay>0 then readyAt=GetTime()+delay;return false end
    return read(C_Item and C_Item.IsUsableItem or IsUsableItem,6948)~=false
end

local function network()
    local report=WoWRoadCharacterReport
    local section=report and report.sections and report.sections.flightPaths
    return section and section.data or {}
end

local function node(view,id)
    if view then
        for _,n in ipairs(view.nodes or {}) do if n.nodeId==id then return n end end
    end
end

local function flight(o,obs)
    local db=network()
    local known=db.knownByNode or {}
    if not (known[o.from] or o.knownFrom) or not (known[o.node] or o.knownTo) then return false end
    local view=db.byMaster and db.byMaster[o.from]
    local row=node(view,o.node)
    local reachable,at,price=o.reachable,o.observedAt,o.price
    local live=S.taxiOpen
    if live then
        -- La fenêtre courante prime, y compris si la lecture a échoué.
        if not S.taxiView or S.taxiView.masterNodeId~=o.from then return false end
        row=node(S.taxiView,o.node)
        if not row or row.state~="reachable" or not row.price then return false end
        reachable,price=true,row.price
    elseif row and view.capturedAt and view.capturedAt<=obs.at and (not at or view.capturedAt>=at) then
        if view==S.taxiView and row.state=="reachable" and not row.price then return false end
        reachable,at,price=row.state=="reachable",view.capturedAt,row.price or price
    end
    local learned=type(known[o.node])=="table" and known[o.node].capturedAt
    if reachable==false and at and learned and learned>at and learned<=obs.at then
        reachable=nil -- une nouvelle découverte peut ouvrir cette desserte
    end
    -- Sans vue du départ, une correspondance reste à vérifier chez le maître.
    if reachable==false then return false end
    if price and (not obs.copper or obs.copper<price) then return false end
    if live then return true,"accessible · "..price.." cuivres" end
    return true,"à vérifier chez le maître"..(price and " · "..price.." cuivres estimés" or "")
end

local function arrival(a,pos)
    if a.o.kind=="flight" then
        -- Au chargement et entre deux continents, attendre une position du
        -- côté du maître avant de mémoriser le départ ou de guider vers lui.
        local from=S.World(a.o.point)
        if not (pos and from and pos.c==from.c) then return "waiting" end
    end
    if not pos then return false end
    if S.Arrived(a.o.destination or a.o.point,pos) then return true end
    for i=a.first,a.last do
        local g=groups[i]
        if S.Arrived(g.point,pos) then return true end
        for _,objective in ipairs(g.objectives) do if S.Arrived(objective.point,pos) then return true end end
    end
    if a.origin then
        local service=S.World(a.o.point)
        -- La zone d'une halte est donnée par ses repères. Après le rendu,
        -- l'offre reste visible si le joueur rejoint le service de lui-même.
        if a.localVisit then return S.Distance(pos,service)<=S.Distance(a.origin,service) end
        -- Un joueur qui a poursuivi à pied côté destination ne doit pas
        -- être renvoyé vers le départ. Aucun rayon ni coût de trajet ici.
        local goal=S.World(a.o.destination or a.o.point)
        local left=S.Distance(pos,a.origin)>S.Distance(pos,goal)
        return left and (a.o.kind=="hearth" or S.Distance(pos,service)>S.Distance(pos,goal))
    end
    return false
end

local function offer(o,note)
    S.opportunities[#S.opportunities+1]=o
    S.rows[o.id]={optional=true,transport=true,note=note}
end

local function localAction(o)
    if o.kind=="discover" then
        local known=network().knownByNode
        if known and known[o.node] or o.known then
            local view=S.taxiView
            local discovered=S.state.transport[o.id]=="offered" and view and view.masterNodeId==o.node
            status(o,discovered and "completed" or "known")
            return
        end
    else
        local same=bound(o)
        if bindEvent and bindEvent.home==o.home and lastPlace and lastPlace~=bindEvent.before
            and (same or bindEvent.atInn) then
            WoWRoadCharacter.boundInn={home=o.home,place=lastPlace}
            bindEvent=nil
            status(o,"completed")
            return
        end
        if same then status(o,"known");return end
        if same==nil then status(o,"unavailable");return end
    end
    status(o,"offered")
    offer(o)
end

local function update(a,obs)
    local st,o=S.state,a.o
    local value=st.transport[o.id]
    if value and value~="offered" and value~="unavailable"
        and not (o.kind=="bind" and value=="known") then return end
    if st.cursor<a.first then return end
    if st.groups[groups[a.first].id]=="skipped" then status(o,"ignored");return end
    if st.cursor>a.last+1 and value~="offered" then return end
    local here=arrival(a,obs.position)
    local active=st.detour and st.detour.id==o.id
    -- Une prise ou un rendu peut avancer le curseur avant le premier affichage.
    -- Garder le service sur place et le détour explicite pendant cette transition.
    if st.cursor>a.last and not (a.localVisit and st.cursor==a.last+1 and (here or active)) then
        if value=="offered" then status(o,"expired") end
        return
    end
    if S.journalAdvice or S.onTaxi then return end
    watching[a]=here
    if here=="waiting" then status(o,"unavailable");return end
    if not a.origin and (here or not a.localVisit) then a.origin=obs.position end
    if a.localVisit then
        if here or active or value=="offered" then localAction(o) end
    elseif here then
        status(o,"expired")
    else
        local possible,note
        if o.kind=="hearth" then possible=hearth(o)
        else possible,note=flight(o,obs) end
        if possible then
            if o.kind=="flight" then a.proposed=true end
            status(o,"offered")
            offer(o,note)
        else status(o,"unavailable") end
    end
end

local function taxi(obs)
    local st=S.state
    local riding=read(UnitOnTaxi,"player")
    if riding==nil then return end
    if riding and not S.onTaxi then
        local view=S.taxiView
        for _,a in ipairs(actions) do
            local o=a.o
            -- PLAYER_MONEY peut masquer la ligne dès le débit, avant UnitOnTaxi.
            -- La preuve reste le départ observé puis l'arrivée à cette station.
            local value=st.transport[o.id]
            if a.proposed and (value=="offered" or value=="unavailable" and st.cursor==a.first) then
                local dest=node(view,o.node)
                if view and view.masterNodeId==o.from and dest and dest.state=="reachable" then
                    st.riding=o.id
                end
                if st.detour and st.detour.id==o.id then S.Detour(nil) end
            end
        end
    elseif not riding and st.riding and obs.position then
        for _,a in ipairs(actions) do
            if a.o.id==st.riding then
                status(a.o,S.Arrived(a.o.destination,obs.position) and "completed" or "interrupted")
                break
            end
        end
        st.riding=nil
    end
    S.onTaxi=riding
end

function S.RefreshTransports(obs)
    local st=S.state
    if not st.transport then
        st.transport={}
        for _,a in ipairs(actions) do a.origin,a.proposed=nil,nil end
        bindEvent=nil
    end
    taxi(obs)
    watching,taxiView,readyAt={},S.taxiView,nil
    lastPlace=location(read(GetBindLocation))
    for _,a in ipairs(actions) do update(a,obs) end
    if bindEvent and st.transport[bindEvent.id]~="offered" and st.transport[bindEvent.id]~="unavailable" then bindEvent=nil end
    if st.detour and st.detour.transport and not S.rows[st.detour.id] then S.Detour(nil) end
end

function S.TransportsChanged()
    if taxiView~=S.taxiView or (readyAt and GetTime()>=readyAt) then return true end
    if watching and next(watching) and location(read(GetBindLocation))~=lastPlace then return true end
    local riding=read(UnitOnTaxi,"player")
    if riding~=nil and (riding~=S.onTaxi or (not riding and S.state.riding)) then return true end
    local pos
    for a,wasHere in pairs(watching or {}) do
        pos=pos or S.Position()
        if pos and arrival(a,pos)~=wasHere then return true end
    end
end

function S.TransportClick(o,button)
    if button=="RightButton" then status(o,"ignored")
    elseif button=="LeftButton" and o.kind~="hearth" then
        S.Detour({id=o.id,label=o.label,point=o.point,transport=true})
    end
end

function S.TransportEvent(event,unit,spell)
    if not S.state.transport or S.dead then return true end
    if event=="HEARTHSTONE_BOUND" then
        WoWRoadCharacter.boundInn=nil
        bindEvent=nil
        for _,a in ipairs(actions) do
            local o=a.o
            if o.kind=="bind" and S.state.transport[o.id]=="offered" then
                bindEvent={home=o.home,id=o.id,before=lastPlace,atInn=S.Arrived(o.point,S.Position())}
                break
            end
        end
    elseif event=="UNIT_SPELLCAST_SUCCEEDED" then
        if S.readable(unit)~="player" then return end
        local _,id=read(C_Item and C_Item.GetItemSpell or GetItemSpell,6948)
        if S.readable(spell)~=(id or 8690) then return end
        for _,a in ipairs(actions) do
            local o=a.o
            if o.kind=="hearth" and S.state.transport[o.id]=="offered" and bound(o) then status(o,"completed") end
        end
    end
    return true
end
