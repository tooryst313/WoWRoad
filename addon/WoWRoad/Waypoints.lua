local _, S=...
-- Comme le cycle de cibles de Polestar, la visite fait avancer le guidage.
-- Les compteurs et la validation restent dans Groupes.lua.
local current, group, state
local function safe(aim, point, pos)
    if point.uiMapId~=aim.point.uiMapId then return false end
    if pos.map and pos.map~=point.uiMapId then return false end
    if aim.point.z and (not point.z or not pos.z or math.abs(point.z-pos.z)>9) then return false end
    if aim.point.phase and point.phase and aim.point.phase~=point.phase then return false end
    return true
end

function S.Waypoint(aim,pos,now)
    if not aim or not aim.point then return nil end
    if not pos or aim.path or aim.kind~="objective" or not aim.alternatives
        or (IsIndoors and IsIndoors() and not aim.point.z) then return aim.point end
    if S.state~=state or S.state.cursor~=group then
        state,group,current=S.state,S.state.cursor,{}
    end
    local obj=current[aim.id]
    if not obj then
        local points,seen={},{}
        local function add(point)
            local key=table.concat({point.uiMapId,point.frame or "era",point.x,point.y,point.z or ""},":")
            if seen[key] then return end
            seen[key]=true
            local world=S.World(point)
            if world then points[#points+1]={point=point,world=world} end
        end
        add(aim.point)
        for _,point in ipairs(aim.alternatives) do add(point) end
        for _,zone in ipairs(S.progression and S.progression.zones[aim.id] or {}) do
            add(zone.point)
            for _,point in ipairs(zone.points) do add(point) end
        end
        obj={points=points,visited={},refused={}}
        current[aim.id]=obj
    end
    if now<(obj.next or 0) and obj.chosen and safe(aim,obj.chosen.point,pos) then return obj.chosen.point end
    obj.next=now+1
    local best,minDistance,currentDistance
    for _,candidate in ipairs(obj.points) do
        if candidate.world.c==pos.c and safe(aim,candidate.point,pos) then
            local distance=S.Distance(pos,candidate.world)
            if S.Arrived(candidate.point,pos) then obj.visited[candidate]=true end
            if not obj.visited[candidate] and now>=(obj.refused[candidate] or 0) then
                if candidate==obj.chosen then currentDistance=distance end
                if not best or distance<minDistance then best,minDistance=candidate,distance end
            end
        end
    end
    if best and (not currentDistance or minDistance+28<currentDistance) then obj.chosen=best end
    return obj.chosen and now>=(obj.refused[obj.chosen] or 0) and safe(aim,obj.chosen.point,pos)
        and obj.chosen.point or aim.point
end

function S.RefuseWaypoint(aim,p,now)
    local obj=aim and current and current[aim.id]
    if obj and obj.chosen and obj.chosen.point==p then
        obj.refused[obj.chosen]=now+20
        obj.next=0
    end
end

function S.ResetWaypoints(id)
    if current then current[id]=nil end
end
