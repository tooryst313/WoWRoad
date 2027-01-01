local _, S = ...
local route = S.route
S.Nav = {danger={}}
function S.Log(message) S.navDiagnostic=message end
WoWRoadContext = S
if type(route)~="table" or route.schema~="wowroad.route/1" then return end
-- Only explicit acquisition rows have a durable inventory proof. The
-- quest ID links steps, it does not establish that the quest is in the log.
local pickups,hasPickup={},{}
local function pickup(o)
    return o.kind=="objective" and o.acquisition==true
        and type(o.item)=="number" and o.item>0 and o.item%1==0
        and type(o.quantity)=="number" and o.quantity>0 and o.quantity%1==0
end
local byId,questTitles,craftRows,groupIndex = {},{},{},{}
local followingTakes={}
local cleanup=route.groups[1]
if not (cleanup and cleanup.type=="camp" and cleanup.id=="journal-cleanup" and cleanup.journalCleanup==true) then
    cleanup=nil
end
S.craftGroup={}
for index, g in ipairs(route.groups) do
    groupIndex[g.id]=index
    for _, o in ipairs(g.craft) do
        craftRows[#craftRows+1]=o
        S.craftGroup[o.id]=index
    end
    for _, list in ipairs({g.objectives, g.craft, g.optionalAccepts or {},g.optionalTurnins or {},g.optionalPickups or {}}) do
        for _, o in ipairs(list) do
            byId[o.id] = o
            if o.kind=="abandon" then
                S.journalChanges=S.journalChanges or {}
                local following=g~=cleanup and route.groups[index+1]
                followingTakes[o]=following and following.objectives
            end
            if pickup(o) then
                pickups[#pickups+1]=o
                hasPickup[o.questId]=true
            end
            if o.questId and (o.kind=="accept" or o.kind=="turnin") and not o.itemRef then
                questTitles[o.questId]=o.label:gsub("^Prends? ",""):gsub("^Prendre ",""):gsub("^Rends? ",""):gsub("^Rendre ",""):gsub(" — .*$","")
            end
        end
    end
end
S.byId,S.questTitles,S.groupIndex = byId,questTitles,groupIndex

-- Le panneau et les infobulles gardent les libellés natifs du journal.
function S.QuestLabel(o,text)
    if o.classQuest==true then return "|cffc899ff"..text.."|r" end
    return text
end

function S.BookEligible(obs,skill,cap,minLevel)
    if not obs.level or obs.level<minLevel then return false,"niveau "..minLevel.." requis" end
    local rank=obs.skills[skill]
    if rank and rank>=cap then return false,"plafond du livre atteint" end
    if rank and rank>0 then return true end
    if obs.freePrimary==nil then return false,"places de métiers principaux à vérifier" end
    if obs.freePrimary==0 then return false,"deux métiers principaux déjà appris" end
    return true
end

function S.Open(character)
    local key = route.id .. "/" .. route.revision
    character.routes = character.routes or {}
    character.routes[key] = character.routes[key] or {
        cursor = 1, groups = {}, manual = {}, pending = {}, craft = true, events = {}, history = {}
    }
    S.state = character.routes[key]
    S.state.products = S.state.products or {}
    S.state.acquired = S.state.acquired or {}
    S.state.collected = S.state.collected or {}
    S.state.expired = S.state.expired or {}
    -- Une première lecture des sacs n'est pas un gain, même après reconnexion.
    S.baselines={}
end

function S.Restart()
    if S.dead then return end
    local st=S.state
    st.cursor,st.selected,st.detour,st.pinned=1,nil,nil,nil
    st.groups,st.manual,st.pending,st.products={},{},{},{}
    st.collected,st.acquired,st.expired,S.baselines={},{},{},{}
    st.transport,st.riding=nil,nil
    S.ResetWaypoints()
    S.Record("reprise",1)
end

function S.Pending(o) return S.state.pending[o.id] end

function S.Record(kind, value)
    local events = S.state.events
    events[#events+1] = {at=time(), kind=kind, value=value}
    if #events > 300 then table.remove(events,1) end
end

-- L'arrivée concerne le groupe desservi. Le repère de la ligne, s'il
-- existe, sert uniquement au détour au départ. Ne pas déduire une
-- arrivée d'une position inconnue.
local function passedLocation(o,pos)
    local condition=o.expireWhen
    if not (pos and condition and condition.onArrival) then return false end
    local group=route.groups[S.craftGroup[o.id]]
    if S.Arrived(group.point or group.objectives[1].point,pos) then return true end
    return condition.departureYards and S.Distance(pos,S.World(o.point))>condition.departureYards
end

local function expired(o,obs)
    local condition=o.expireWhen
    local st,id=S.state,o.id
    if st.expired[id] then return true end
    if condition.afterGroup then
        local first=S.craftGroup[id]
        if st.cursor<first then return false end
        if st.cursor<=groupIndex[condition.afterGroup] and st.groups[route.groups[first].id]~="skipped"
            and not passedLocation(o,obs.position) then return false end
    else
        local rank=condition.skill and obs.skills[condition.skill]
        if not ((type(rank)=="number" and rank>=condition.minSkill) or
                (condition.recipe and obs.recipes[condition.recipe]==true)) then return false end
    end
    -- Une validation déjà mémorisée reste une réussite.
    local record=st.collected[id]
    if st.manual[id] or st.acquired[id] or st.products[id] or
        (record and record.count>=o.quantity) then return false end
    st.expired[id]=true
    st.pending[id],S.baselines[id]=nil,nil
    return true
end

local function observeCollection(o,obs,remaining,eligible)
    if o.tracking~="collect" then return end
    local totals=S.state.collected
    local record=totals[o.id]
    if not record then record={count=0};totals[o.id]=record end
    if not eligible then S.baselines[o.id]=nil;return end
    local n=obs.items[o.item]
    local before=S.baselines[o.id]
    if n==nil or (before==nil and record.last~=nil and record.last~=n) then
        record.partial=true
    elseif before~=nil and n>before and record.count<o.quantity then
        -- craftRows suit déjà l'ordre de la route. Le solde ne vaut que pour ce relevé.
        local gain=remaining[o.item] or (n-before)
        local credit=math.min(gain,o.quantity-record.count)
        record.count=record.count+credit
        remaining[o.item]=gain-credit
    end
    S.baselines[o.id]=n
    if n~=nil then record.last=n end
end

local function validCredit(row,quantity)
    return row and row.need==quantity and type(row.count)=="number"
        and row.count>=0 and row.count%1==0 and row.count<=quantity
end

local function watch(o,obs,q)
    if o.watch=="budget" then
        local n=obs.items[o.item]
        if n==nil then return nil,nil,nil,"stock à vérifier" end
        if n>=o.quantity then return true,nil,nil,"déjà en sac" end
        local need=(o.quantity-n)*o.unitPrice
        return obs.copper and obs.copper>=need,obs.copper,need,"cuivres pour le solde"
    elseif o.watch=="recipe" then
        return obs.recipes[o.recipe],nil,nil,obs.recipes[o.recipe]==nil and "recette à vérifier" or nil
    end
    if S.state.history[o.questId] or (q and q.turned) then return true,nil,nil,"rendue" end
    if o.watch=="accept" then
        return q and q.active,nil,nil,(not q or not q.active) and "si proposée" or nil
    elseif o.watch=="turnin" then
        return q and q.turned,nil,nil,q and q.ready and "prête à rendre" or "attendre le crédit"
    end
    local row=q and q.rows and q.rows[o.index]
    if (q and q.ready) or (row and row.finished) then return true,nil,nil,"crédit obtenu" end
    if o.watch=="bag" then
        local n=obs.items[o.item]
        if o.includeCredit and n and n<o.quantity then
            if validCredit(row,o.quantity) then
                return n+row.count>=o.quantity,n+row.count,o.quantity,"sac et crédits"
            end
            return nil,n,o.quantity,"en sac · crédit à vérifier"
        end
        return n and n>=o.quantity,n,o.quantity,"en sac"
    end
    if o.minSkill then
        local n=obs.skills[o.skill]
        return n and n>=o.minSkill,n,o.minSkill,"compétence"
    end
    if row then return row.finished,row.count,row.need end
    return q and q.ready,nil,o.quantity,"suivi du journal"
end

-- Never sum a stock and its journal mirror. A count can be ahead of
-- 'finished' on the same event. Only trust it for the documented quantity.
local function acquired(o,obs,q)
    local item,quantity=o.item,o.quantity
    local row=q and q.active and q.rows and q.rows[o.index]
    if q and (q.ready or (row and row.finished)) then return true,nil,nil,"crédit obtenu" end
    if row and row.need and row.need~=quantity then
        return nil,row.count,row.need,"quantité à vérifier"
    end
    local n=(obs.items or {})[item]
    if type(n)~="number" or n<0 or n%1~=0 then n=nil end
    if validCredit(row,quantity) then
        local count=row.count
        if count==quantity then return true,count,quantity,"crédit obtenu" end
        if n==nil or n<count then return false,count,quantity,"journal" end
    end
    if n==nil then return nil,nil,quantity,"sacs à vérifier" end
    return n>=quantity,n,quantity,"en sac"
end

function S.CanConfirm(o,done,optional)
    if done or optional or o.kind=="abandon" then return false end
    if o.kind=="manual" and not o.watch then return true end
    if o.watch then return done==nil end
    if hasPickup[o.questId] and (o.kind=="accept" or o.kind=="turnin") then
        local q=S.obs.quests[o.questId]
        return not (q and q.active)
    end
    if pickup(o) then
        local q=S.obs.quests[o.questId]
        return done==nil or not (q and q.active)
    end
    return done==nil
end

-- L'étape porte sur le nombre de places, jamais sur une preuve
-- d'abandon individuel. Ne pas mémoriser les recommandations.
local function missingPlaces(o,obs)
    if not obs.journalVerified then return end
    local takes=followingTakes[o]
    local need=o.requiredFree
    if not takes or type(need)~="number" or need<1 or need%1~=0 or need>#takes then return end
    local certain=true
    -- Une prise anticipée occupe déjà sa place, même si la quête est prête.
    -- Un rendu enregistré n'exige plus de prise, y compris après reconnexion.
    for i=1,o.requiredFree do
        local take=takes[i]
        if take.kind~="accept" then return end
        local id=take.questId
        local q=obs.quests[id]
        if obs.active[id] or S.state.history[id] or (q and q.turned) then
            need=need-1
        elseif not q or q.active~=false or q.turned~=false then
            certain=false
        end
    end
    if need<=obs.journalFree then return 0 end
    if certain then return need-obs.journalFree end
end

local function activeUnready(id,obs)
    local q=obs.quests[id]
    return obs.active[id] and q and q.active and q.ready==false and q.turned==false
        and not q.objectivesPartial and not S.state.history[id]
end

local function unfinished(id,obs)
    -- L'état « prête » peut suivre les compteurs d'une mise à jour.
    -- Ne pas proposer une chasse dont toutes les lignes sont finies.
    for _,line in ipairs(obs.quests[id].rows or {}) do
        if line.finished==false and not (line.need and line.count and line.count>=line.need) then
            return S.read(C_QuestLog and C_QuestLog.IsOnQuest,id)==true
        end
    end
    return false
end

-- Une collecte commencée ou invérifiable est protégée, même si les
-- compteurs du journal et le contenu du sac se mettent à jour séparément.
local function cleanupProgress(o,obs)
    for _,line in ipairs(obs.quests[o.questId].rows) do
        if not line.count or not line.need or line.finished~=(line.count>=line.need) then return false end
        if o.cleanupItems and line.count~=0 then return false end
    end
    for _,id in ipairs(o.cleanupItems or {}) do
        if obs.items[id]~=0 then return false end
    end
    return true
end

local function cleanupAdvice(obs)
    if not obs.journalVerified then
        return {cleanup=true,message="Journal incertain. N’abandonne rien. Tu peux continuer."}
    end
    local rows={}
    for _,o in ipairs(cleanup.objectives) do
        if activeUnready(o.questId,obs) and unfinished(o.questId,obs) and cleanupProgress(o,obs) then
            rows[#rows+1]=o
        end
    end
    if #rows>0 then return {cleanup=true,rows=rows} end
end

local function journalAdvice(group,obs)
    local missing=missingPlaces(group.objectives[1],obs)
    if missing==0 then return end
    if not missing then
        return {message="Lecture du journal incertaine. N’abandonne aucune quête."}
    end
    local planned={}
    for _,o in ipairs(group.objectives) do
        local id=o.questId
        if activeUnready(id,obs) then
            if not unfinished(id,obs) then
                return {message="État des quêtes à vérifier. N’abandonne aucune quête."}
            end
            planned[#planned+1]=o
            if #planned==missing then return {rows=planned} end
        end
    end
    return {message="Quêtes prévues insuffisantes ou incertaines. N’abandonne rien. Actualise le rapport."}
end

function S.Evaluate(o, obs)
    local done, count, need, note
    local q = (obs.quests or {})[o.questId]
    if o.kind=="abandon" then return missingPlaces(o,obs)==0 end
    if o.expireWhen and S.state.expired[o.id] then return nil,nil,nil,"expirée" end
    if S.state.manual[o.id] then return true,nil,nil,"confirmé" end
    if S.state.acquired[o.id] then
        if pickup(o) then return true,o.quantity,o.quantity,"acquisition confirmée" end
        return true,nil,nil,"stock déjà observé"
    end
    if o.watch then return watch(o,obs,q) end
    if o.tracking=="collect" then
        local t=S.state.collected[o.id]
        local n=t and t.last~=nil and t.count or nil
        return n and n>=o.quantity,n,o.quantity,t and t.partial and "cumul partiel" or "gains observés"
    end
    if o.kind=="accept" or o.kind=="turnin" or o.kind=="objective" or (o.kind=="manual" and o.questId) then
        if S.state.history[o.questId] or (q and q.turned) then return true,nil,nil,"rendue" end
        if pickup(o) then return acquired(o,obs,q) end
        if o.kind=="accept" then
            done=q and q.active
            if obs.level and o.minLevel>obs.level then note="niveau "..o.minLevel.." requis · rendre les quêtes disponibles" end
        elseif o.kind=="turnin" then done=q and q.turned
        elseif o.kind=="manual" then
            if q and q.ready==true then return true,nil,nil,"prête à rendre" end
        elseif q then
            local row=q.rows and q.rows[o.index]
            if row then
                done,count,need=row.finished,row.count,row.need
                if done==nil and count and need and need>0 then done=count>=need end
            end
            if q.ready then done=true end
        end
    elseif o.kind=="level" then count,need=obs.level,o.quantity
    elseif o.kind=="arrive" then
        -- Survoler le quai ou l'entrée ne termine pas l'approche à pied.
        done=S.Arrived and S.Arrived(o.point,obs.position) and not S.read(UnitOnTaxi,"player")
    elseif o.kind=="skill" then count,need=obs.skills[o.skill],o.quantity
    elseif o.kind=="book" then
        count,need=obs.items[o.item],1
        local ok,reason=S.BookEligible(obs,o.skill,o.cap,o.minLevel)
        if count and count>0 then note=ok and "utiliser depuis les sacs" or reason
        elseif (obs.skills[o.skill] or 0)>0 then done=true;note="métier appris"
        else note="vérifier comment obtenir le livre" end
        if done==nil then done=false end
    elseif o.kind=="recipe" then
        local known=obs.recipes[o.recipe]
        done=known==true
        if not done then
            note=(obs.items[o.item] or 0)>0 and "apprendre la recette depuis les sacs" or "vérifier le stock du vendeur"
        end
    elseif o.kind=="item" or o.kind=="product" then
        count,need=obs.items[o.item],o.quantity
        if o.recipe and S.state.products[o.id] then return true,nil,nil,"produit déjà observé" end
        if o.recipe and (count or 0)<need then
            local parts,enough={},true
            for _,m in ipairs(o.materials) do
                local n=obs.items[m.item]
                if (n or 0)<m.quantity then enough=false end
                parts[#parts+1]="#"..m.item.." "..(n or "?").."/"..m.quantity
            end
            local known=obs.recipes[o.recipe]
            local status=known==true and "recette connue" or (known==false and "recette à apprendre" or "recette à vérifier")
            if o.minSkill and (obs.skills[o.skill] or 0)<o.minSkill then status="compétence à acquérir"
            elseif enough and known then status="fabrication manuelle possible" end
            note=status.." · "..table.concat(parts,", ")
        elseif (count or 0)<need then
            if o.minSkill and (obs.skills[o.skill] or 0)<o.minSkill then note="métier à apprendre"
            elseif o.tool and (obs.items[o.tool] or 0)==0 then note="outil manquant" end
        end
    end
    if done==nil and count~=nil and need and need>0 and o.kind~="objective" then done=count>=need end
    return done,count,need,note
end

-- Un camp sans objectif bloquant est franchi aussitôt. Ses prises restent
-- visibles à proximité pendant le départ, sans dévier le guidage.
local function localOffers(cursor,pos)
    local offers={}
    local first=cursor-1
    while first>0 and #route.groups[first].objectives==0 do first=first-1 end
    for i=math.max(first,1),math.min(cursor,#route.groups) do
        local g=route.groups[i]
        if S.state.groups[g.id]~="skipped" then
            for _,o in ipairs(g.optionalAccepts or {}) do
                local p=o.point
                local nearby=i<cursor and #g.objectives==0 and p and pos and pos.map==p.uiMapId
                    and not p.z and S.Distance(pos,S.World(p))<=115
                if nearby or ((not p or o.showInGroup) and i==cursor) or (p and pos and pos.map==p.uiMapId and S.Arrived(p,pos)) then
                    offers[#offers+1]=o
                end
            end
            if i==cursor then
                for _,o in ipairs(g.optionalTurnins or {}) do offers[#offers+1]=o end
                for _,o in ipairs(g.optionalPickups or {}) do offers[#offers+1]=o end
            end
        end
    end
    return offers
end

function S.OffersChanged()
    if not S.watchOffers then return false end
    local pos=S.Position()
    for _,o in ipairs(S.opportunities) do
        if passedLocation(o,pos) then return true end
    end
    local nextOffers=localOffers(S.state.cursor,pos)
    if #nextOffers~=#S.localOffers then return true end
    for i,o in ipairs(nextOffers) do if S.localOffers[i]~=o then return true end end
    return false
end

local function requirementsMet(o,obs)
    for _,id in ipairs(o.requires or {}) do
        if not S.Evaluate(byId[id],obs) then return false end
    end
    return true
end

local function available(o,obs)
    if not requirementsMet(o,obs) then return false end
    local q=o.questId and obs.quests[o.questId]
    if o.watch=="credit" or o.watch=="turnin" then
        if not (q and q.active) then return false end
        if o.watch=="turnin" and q.ready==false then return false end
    elseif o.watch=="accept" and not (q and q.active) then
        if o.recipe and obs.recipes[o.recipe] then return false end
        if o.minLevel and (not obs.level or obs.level<o.minLevel) then return false end
        if o.minSkill and (obs.skills[o.skill] or 0)<o.minSkill then return false end
        if obs.journalFree==0 then return false end
    end
    return true
end

local function showOffer(o)
    S.opportunities[#S.opportunities+1]=o
    S.rows[o.id]={optional=true}
    if o.expireWhen and o.expireWhen.onArrival then S.watchOffers=true end
end

local function showCraft(o,here)
    if o.expireWhen and o.expireWhen.afterGroup then
        if not S.dead then showOffer(o) end
        return
    end
    local list=here and S.craftHere or S.pendingRows
    list[#list+1]=o
end

local function trackCraft(current,obs)
    local st=S.state
    local remaining={}
    S.craftHere,S.pendingRows={},{}
    -- Un seul passage dans l'ordre des acquisitions, quel que soit le panneau.
    for _,o in ipairs(craftRows) do
        local group=route.groups[S.craftGroup[o.id]]
        local here=current==group
        -- La preuve peut être disponible avant l'arrivée au groupe concerné.
        local retired=o.expireWhen and expired(o,obs)
        if not retired and (here or st.groups[group.id]=="done" or st.pending[o.id]) then
            local visible=available(o,obs)
            observeCollection(o,obs,remaining,visible)
            if (o.tracking=="acquire" or o.watch=="budget") and (obs.items[o.item] or 0)>=o.quantity then
                st.acquired[o.id]=st.acquired[o.id] or obs.at
            end
            local done=S.Evaluate(o,obs)
            if done and o.kind=="product" then st.products[o.id]=st.products[o.id] or obs.at end
            st.pending[o.id]=visible and not done or nil
            if st.pending[o.id] then showCraft(o,here) end
        end
    end
    local d=st.detour
    if d and d.craft and byId[d.id] and not st.pending[d.id] then S.Detour(nil) end
end

-- A pickup may happen before the planned visit, including while the
-- player is at the acceptance step with no visible quest. Remember the
-- item, never the acceptance or hand-in. Do not credit unrelated future
-- tasks that happen to require the same item.
local function observePickups(obs,current)
    local st=S.state
    local here={}
    for _,o in ipairs(current.objectives) do
        if o.kind=="accept" or pickup(o) then here[o.questId]=true end
    end
    for _,o in ipairs(pickups) do
        local q=obs.quests[o.questId]
        if not st.acquired[o.id] and not st.manual[o.id] and not st.history[o.questId] then
            local relevant=here[o.questId] or (q and q.active)
            for _,id in ipairs(o.requires or {}) do
                local previous=byId[id]
                if previous.kind=="accept" and previous.questId==o.questId and st.manual[id] then
                    relevant=true
                end
            end
            if relevant and acquired(o,obs,q) then st.acquired[o.id]=obs.at end
        end
    end
end

-- Un passage déjà dépassé est attesté par les quêtes du secteur desservi.
local function coveredTravel(index,obs)
    if route.groups[index].type~="travel" then return false end
    local nextGroup=route.groups[index+1]
    if not nextGroup or #nextGroup.objectives==0 then return false end
    for _,o in ipairs(nextGroup.objectives) do
        if o.kind=="abandon" or not o.questId or not S.Evaluate(o,obs) then return false end
    end
    return true
end

-- Aperçu en lecture seule. Une dépendance encore en attente peut être
-- levée par le groupe courant. Seules les actions déjà validées disparaissent.
function S.NextRequired()
    for index=S.state.cursor+1,#route.groups do
        if not coveredTravel(index,S.obs) then
            for _,o in ipairs(route.groups[index].objectives) do
                if not S.Evaluate(o,S.obs) then return o end
            end
        end
    end
end

function S.Refresh(obs)
    local st=S.state
    -- Garder le dernier relevé lisible pendant le retour au corps.
    S.obs=S.dead and S.obs or obs
    S.rows={}
    S.opportunities={}
    S.journalAdvice=nil
    if S.dead then
        S.localOffers={}
        -- Au rechargement en fantôme, relire les activités en attente sans
        -- enregistrer de gain, de validation ou d'expiration.
        if not S.craftHere then
            S.craftHere,S.pendingRows={},{}
            for _,o in ipairs(craftRows) do
                if st.pending[o.id] and not st.expired[o.id] then showCraft(o,S.craftGroup[o.id]==st.cursor) end
            end
        end
        return route.groups[st.cursor]
    end
    if cleanup and st.cursor==1 then
        S.journalAdvice=cleanupAdvice(obs)
        if not S.journalAdvice then S.Skip() end
    end
    while not S.journalAdvice and route.groups[st.cursor] do
        local g=route.groups[st.cursor]
        local first=g.objectives[1]
        if first and first.kind=="abandon" then
            S.journalAdvice=journalAdvice(g,obs)
            if S.journalAdvice then break end
        end
        observePickups(obs,g)
        local complete=true
        for _,o in ipairs(g.objectives) do
            local done,count,need,note=S.Evaluate(o,obs)
            local locked=not requirementsMet(o,obs)
            S.rows[o.id]={done=done,count=count,need=need,note=note,locked=locked}
            if not done or (locked and pickup(o)) then complete=false end
        end
        if not complete and not coveredTravel(st.cursor,obs) then break end
        if st.detour and not st.detour.transport then S.Detour(nil) end
        st.groups[g.id]="done"
        st.cursor=st.cursor+1
        st.selected,st.pinned=nil,nil
        S.Record("groupe",g.id)
    end
    local current=route.groups[st.cursor]
    local previous=route.groups[st.cursor-1]
    S.watchOffers=not S.journalAdvice and ((current and current.optionalAccepts) or (previous and previous.optionalAccepts))
    trackCraft(current,obs)
    S.localOffers=S.journalAdvice and {} or localOffers(st.cursor,obs.position)
    for _,o in ipairs(S.localOffers) do
        local q=obs.quests[o.questId]
        local unlocked
        -- Ramasser en sac ne demande ni place au journal ni prise de quête.
        if o.kind=="item" then
            -- Le butin d'un objectif peut aussi concerner une quête en cours.
            unlocked=not st.history[o.questId] and not (q and q.turned)
                and (o.incidental or not (q and q.active))
        elseif o.kind=="turnin" then unlocked=q and (q.active or q.ready)
        else unlocked=obs.level and obs.level>=o.minLevel and obs.journalFree~=0 end
        if unlocked and not st.expired[o.id] and requirementsMet(o,obs) and not S.Evaluate(o,obs) then
            showOffer(o)
        end
    end
    if S.RefreshTransports then S.RefreshTransports(obs) end
    local function usable(o)
        if not o or not S.Destination(o) then return false end
        local row=S.rows[o.id]
        if row then return not row.done and not row.locked end
        return S.Pending(o)
    end
    -- Liste des lignes à observer. L'index par objectif ne retient que
    -- celles que le guidage peut choisir librement. Les étapes manuelles
    -- et les déclencheurs gardent leur place et leur propre guidage.
    local targets={}
    if current and current.type=="sector" then
        for _,o in ipairs(current.objectives) do
            local q=obs.quests[o.questId]
            if S.IsSectorObjective(o) and o.point and not o.path
                and q and q.active and not q.ready and usable(o) then
                targets[#targets+1]=o
                local source=type(o.originId)=="string" and o.originId:match("^([^:]+):")
                if o.kind=="objective" and not o.watch
                    and (not source or source=="Npc" or source=="Item" or source=="Object") then
                    targets[o]=true
                    if targets.first then targets.multiple=true else targets.first=o end
                end
            end
        end
    end
    S.sectorTargets=targets
    if st.pinned and not targets[byId[st.pinned]] then st.pinned=nil end
    local aim=st.selected and byId[st.selected]
    if not usable(aim) then
        aim=nil
        for _,o in ipairs(current and current.objectives or {}) do
            if usable(o) then aim=o;break end
        end
        st.selected=aim and aim.id
    end
    if aim and aim.kind=="objective" and not aim.path and not targets[aim] and targets.first
        and not (obs.quests[aim.questId] and obs.quests[aim.questId].active) then
        aim=targets.first;st.selected=aim.id
    end
    S.aim=st.detour or aim
    return current
end

function S.Skip()
    if S.dead then return end
    local st=S.state
    local g=route.groups[st.cursor]
    if g and g.objectives[1] and g.objectives[1].kind=="abandon" and g~=cleanup then return end
    if g and g==cleanup and st.detour then S.Detour(nil) end
    if g and not st.detour then
        st.groups[g.id]="skipped"; st.cursor=st.cursor+1; st.selected,st.pinned=nil,nil
        S.Record("ignoré",g.id)
    end
end

function S.Detour(service)
    if S.dead then return end
    local st=S.state
    st.detour=service
    S.Record(service and "détour" or "reprise",service and service.label or st.cursor)
end

