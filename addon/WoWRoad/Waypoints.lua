local _, S=...
-- Une visite ne valide jamais un objectif : Groupes.lua lit le journal natif.
-- Cache limité au groupe courant, non sérialisé (pas de changement de sauvegarde).
local current, group, state, route
local VISIT_RADIUS, VISIT_MEMORY, REFUSAL, HYSTERESIS=12,300,20,4

function S.PointKey(p)
    return table.concat({p.uiMapId,p.frame or "era",p.x,p.y,tostring(p.z or ""),tostring(p.phase or "")},":")
end

local function cache(aim)
    if S.state~=state or S.state.cursor~=group or S.route~=route then
        state,group,route,current=S.state,S.state.cursor,S.route,{}
    end
    local obj=current[aim]
    if obj then return obj end
    local points,seen,worldSeen,outline={},{},{},{}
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
                points[#points+1]={point=point,world=world,key=key,worldKey=worldKey}
            end
        end
    end
    add(aim.point)
    for _,point in ipairs(aim.alternatives or {}) do add(point) end
    for _,point in ipairs(aim.spawns or {}) do add(point) end
    for _,vertex in ipairs(aim.contour or {}) do
        local world=S.World({uiMapId=aim.point.uiMapId,frame=aim.point.frame,x=vertex[1],y=vertex[2]})
        if world then outline[#outline+1]=world end
    end
    obj={points=points,outline=outline}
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

function S.ObjectiveGeometry(aim)
    return cache(aim)
end

function S.SpawnRecentlyVisited(candidate,now)
    return candidate.visitedAt and now-candidate.visitedAt<VISIT_MEMORY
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

function S.Waypoint(aim,pos,now,keep)
    if not aim or not aim.point then return S.Destination(aim) end
    -- Destination éditoriale conservée pour l'entrée de carte, les sentiers,
    -- et les intérieurs sans altitude. Aucun nouveau choix à l'aveugle.
    if not pos or pos.map~=aim.point.uiMapId or aim.path or not S.IsSectorObjective(aim)
        or (IsIndoors and IsIndoors() and not aim.point.z) then return aim.point end
    local obj=cache(aim)
    local chosen=obj.chosen
    if now<(obj.next or 0) and chosen and S.SpawnEligible(aim,chosen,pos)
        and now>=(chosen.refusedUntil or 0) then return chosen.point end
    obj.next=now+.5
    local fresh,freshDistance,currentDistance,oldest,oldestDistance,inside,insideDistance
    local retain=false
    for _,candidate in ipairs(obj.points) do
        if S.SpawnEligible(aim,candidate,pos) then
            local d=S.Distance(pos,candidate.world)
            local z=candidate.point.z
            local reached=d<=VISIT_RADIUS and (not z or math.abs(z-pos.z)<8)
            if reached and not candidate.inside then candidate.visitedAt=now end
            candidate.inside=reached
            if now>=(candidate.refusedUntil or 0) then
                if candidate==chosen and candidate.point==keep then retain=true end
                if reached then
                    if not inside or d<insideDistance then inside,insideDistance=candidate,d end
                elseif not S.SpawnRecentlyVisited(candidate,now) then
                    if candidate==chosen then currentDistance=d end
                    if not fresh or d<freshDistance then fresh,freshDistance=candidate,d end
                elseif not oldest or candidate.visitedAt<oldest.visitedAt
                    or (candidate.visitedAt==oldest.visitedAt and d<oldestDistance) then
                    oldest,oldestDistance=candidate,d
                end
            end
        else
            candidate.inside=false
        end
    end
    -- Les visites restent enregistrées pendant le combat. Ne conserver
    -- le point tracé que tant qu'il est admissible et non refusé.
    if retain then return chosen.point end
    if fresh then
        obj.chosen=(currentDistance and freshDistance+math.min(HYSTERESIS,currentDistance*.1)>=currentDistance) and chosen or fresh
    else
        -- Tous visités : repartir vers le moins récent hors du rayon immédiat.
        -- Si tous sont refusés, ne pas réintroduire le point principal par défaut.
        obj.chosen=oldest or inside
    end
    return obj.chosen and obj.chosen.point
end

function S.RefuseWaypoint(aim,p,now)
    local obj=aim and current and current[aim]
    if obj and obj.chosen and obj.chosen.point==p then
        obj.chosen.refusedUntil=now+REFUSAL
        obj.next=0
    end
end

function S.ResetWaypoints(id)
    if not id then current=nil;state=nil;return end
    if current then
        for aim in pairs(current) do if aim.id==id then current[aim]=nil end end
    end
end
