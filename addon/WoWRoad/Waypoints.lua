local _, S=...
-- Une visite ne valide jamais un objectif : Groupes.lua lit le journal natif.
-- Cache limité au groupe courant, non sérialisé (pas de changement de sauvegarde).
local current, group, state, route, refused
local VISIT_RADIUS, VISIT_MEMORY, REFUSAL, HYSTERESIS=12,300,20,4

function S.PointKey(p)
    return table.concat({p.uiMapId,p.frame or "era",p.x,p.y,tostring(p.z or ""),tostring(p.phase or "")},":")
end

function S.ObjectiveGeometry(aim)
    if S.state~=state or S.state.cursor~=group or S.route~=route then
        state,group,route,current,refused=S.state,S.state.cursor,S.route,{},{}
    end
    local obj=current[aim]
    if obj then return obj end
    local points,seen,worldSeen={},{},{}
    local function add(point)
        local key=S.PointKey(point)
        if seen[key] then return end
        seen[key]=true
        -- Les autres cartes restent dans Route.lua, sans détour implicite.
        if point.uiMapId~=aim.point.uiMapId then return end
        local world=S.World(point)
        if world then
            local worldKey=table.concat({world.c,world.x,world.y,tostring(world.z or ""),tostring(point.phase or "")},":")
            if not worldSeen[worldKey] then
                worldSeen[worldKey]=true
                points[#points+1]={point=point,world=world,key=worldKey,owner=aim}
            end
        end
    end
    add(aim.point)
    for _,point in ipairs(aim.spawns or {}) do add(point) end
    for _,point in ipairs(aim.alternatives or {}) do add(point) end
    obj={points=points}
    current[aim]=obj
    return obj
end

-- Partagé par le guidage et l'affichage. Ne jamais interpréter une phase
-- inconnue comme la confirmation d'une phase explicitement demandée.
function S.SpawnEligible(aim,candidate,pos)
    local point=candidate.point
    if not pos or candidate.world.c~=pos.c or pos.map~=point.uiMapId
        or point.uiMapId~=aim.point.uiMapId then return false end
    if point.phase~=nil and pos.phase~=point.phase then return false end
    if aim.point.phase~=nil and point.phase~=aim.point.phase then return false end
    if aim.point.z and not point.z then return false end
    if point.z and (not pos.z or math.abs(point.z-pos.z)>9) then return false end
    return true
end

-- Un repère natif désigne la quête, jamais une preuve de réalisation.
-- Ne le consulter que si la route ne fournit aucune position.
function S.Destination(o)
    if not o or o.point then return o and o.point end
    if not o.questId or (o.kind~="manual" and o.kind~="objective") then return end
    local q=S.obs and S.obs.quests[o.questId]
    if not q or not q.active or q.ready then return end
    local log=C_QuestLog or {}
    local function point(map,x,y)
        if type(map)=="number" and S.route.frames.forever[tostring(map)]
            and type(x)=="number" and x>=0 and x<=1 and type(y)=="number" and y>=0 and y<=1
            and (x>0 or y>0) then
            return {uiMapId=map,x=x*100,y=y*100,frame="forever",source="C_QuestLog"}
        end
    end
    local nextPoint=point(S.read(log.GetNextWaypoint,o.questId))
    if nextPoint then return nextPoint end
    local map=S.read(C_Map and C_Map.GetBestMapForUnit,"player")
    local pois=map and S.read(log.GetQuestsOnMap,map)
    if type(pois)=="table" then
        for _,p in ipairs(pois) do
            if S.readable(p.questID)==o.questId and S.readable(p.isQuestStart)==false and S.readable(p.inProgress)==true then
                local result=point(map,S.readable(p.x),S.readable(p.y))
                if result then return result end
            end
        end
    end
end

function S.IsSectorObjective(o)
    return o.kind=="objective" or (o.kind=="manual" and o.questId and o.spawns)
end

-- La mémoire de visite appartient à chaque ligne. Un refus du routeur
-- concerne la position physique, même si deux lignes la proposent.
local function localTarget(o,pos,indoors)
    return o and o.point and pos.map==o.point.uiMapId and not o.path
        and S.IsSectorObjective(o) and (not indoors or o.point.z)
end

function S.Waypoint(aim,pos,now,keep)
    if S.dead or not pos or not pos.map then return S.Destination(aim) end
    local indoors=IsIndoors and IsIndoors()
    local targets=S.sectorTargets
    local shared=targets and targets[aim] and not S.state.detour
    local pin=shared and S.state.pinned
    local localAim=localTarget(aim,pos,indoors)
    if not localAim and (not targets or #targets==0) then return S.Destination(aim) end
    local obj=localAim and S.ObjectiveGeometry(aim)
    local chosen=obj and obj.chosen
    if chosen and now<(obj.next or 0) and (not pin or pin==aim.id)
        and S.SpawnEligible(aim,chosen,pos) and now>=(refused[chosen.key] or 0) then
        return chosen.point
    end

    local fresh,oldest,inside,retained
    local currentDistance
    local function scan(o,selectable)
        if not localTarget(o,pos,indoors) then return end
        local geo=S.ObjectiveGeometry(o)
        if not selectable and not (keep and o==aim) and now<(geo.observed or 0) then return end
        geo.observed=now+.5
        for _,candidate in ipairs(geo.points) do
            if S.SpawnEligible(o,candidate,pos) then
                local d=S.Distance(pos,candidate.world)
                local z=candidate.point.z
                local reached=d<=VISIT_RADIUS and (not z or math.abs(z-pos.z)<8)
                if reached and not candidate.inside then candidate.visitedAt=now end
                candidate.inside=reached
                if now>=(refused[candidate.key] or 0) then
                    if candidate==chosen and candidate.point==keep then retained=candidate end
                    if selectable then
                        candidate.distance=d
                        if candidate==chosen then currentDistance=d end
                        if reached then
                            if not inside or d<inside.distance then inside=candidate end
                        elseif not candidate.visitedAt or now-candidate.visitedAt>=VISIT_MEMORY then
                            if not fresh or d<fresh.distance then fresh=candidate end
                        elseif not oldest or candidate.visitedAt<oldest.visitedAt
                            or (candidate.visitedAt==oldest.visitedAt and d<oldest.distance) then
                            oldest=candidate
                        end
                    end
                end
            else
                candidate.inside=false
            end
        end
    end

    -- Un seul classement, même lorsque les candidats proviennent de quêtes
    -- différentes. Un choix manuel limite le classement, jamais les visites.
    if targets then
        for _,o in ipairs(targets) do
            if shared or o~=aim then scan(o,shared and targets[o] and (not pin or pin==o.id)) end
        end
    end
    if not shared and localAim then scan(aim,true) end
    if retained then
        obj.next=now+.5
        return retained.point
    end
    local winner=fresh or oldest or inside
    if not winner then
        -- Un clic demandé pendant un combat peut viser une autre carte
        -- ou une ligne momentanément sans point admissible.
        local fallback=pin and S.byId[pin] or aim
        if not localTarget(fallback,pos,indoors) then return S.Destination(fallback),fallback end
        S.ObjectiveGeometry(fallback).chosen=nil
        return nil,fallback
    end
    -- Même marge de stabilité entre deux quêtes et entre deux points
    -- d'une même ligne. Une visite ne peut pas évincer un point encore neuf.
    if currentDistance and winner~=chosen then
        local sameTier=(fresh and not chosen.inside and
            (not chosen.visitedAt or now-chosen.visitedAt>=VISIT_MEMORY))
            or (winner==oldest and not chosen.inside and chosen.visitedAt==oldest.visitedAt)
            or (winner==inside and chosen.inside)
        if sameTier and winner.distance+math.min(HYSTERESIS,currentDistance*.1)>=currentDistance then
            winner=chosen
        end
    end
    local owner=winner.owner
    local geo=current[owner]
    geo.chosen,geo.next=winner,now+.5
    return winner.point,owner
end

function S.RefuseWaypoint(aim,p,now)
    local obj=aim and current and current[aim]
    if obj and obj.chosen and obj.chosen.point==p then
        refused[obj.chosen.key]=now+REFUSAL
        obj.next=0
    end
end

function S.ResetWaypoints(id)
    if not id then current=nil;state=nil;refused=nil;return end
    if current then
        for aim in pairs(current) do if aim.id==id then current[aim]=nil end end
    end
end
