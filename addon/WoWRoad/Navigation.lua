local _, S=...
local sqrt,atan2=math.sqrt,math.atan2
function S.World(p)
    local frame=S.route.frames[p.frame or "era"]
    local b=frame and frame[tostring(p.uiMapId)]
    if b then return {c=b.c,map=p.uiMapId,x=b.top+(b.bottom-b.top)*p.y/100,y=b.left+(b.right-b.left)*p.x/100,z=p.z} end
end
local function distance(a,b)
    if not a or not b or a.c~=b.c then return math.huge end
    return sqrt((a.x-b.x)^2+(a.y-b.y)^2)
end
S.Distance=distance
function S.Arrived(p,pos)
    if not pos or not p then return nil end
    if p.z and not pos.z then return nil end
    return distance(pos,S.World(p))<=12 and (not p.z or math.abs(pos.z-p.z)<8)
end
function S.Near(kind)
    local best,minDist
    local position=S.Position()
    for _,v in ipairs(S.route.services) do
        if v.kind==kind then
            local d=distance(S.World(v.point),position)
            if d<math.huge and (not minDist or d<minDist) then best,minDist=v,d end
        end
    end
    if best then return {id="service-"..kind,label=best.name,point=best.point} end
end

local target,job,token,points,index,last,origin=nil,nil,0,nil,1,-100,nil
local baked,following
local function nearby(pos,p,r)
    return distance(pos,p)<=r and (not p.z or not pos.z or math.abs(pos.z-p.z)<9)
end
local worldLines,miniLines,areaLines={},{},{}
local function paint(pool,parent,coords,area)
    local count=0
    if parent and parent.CreateLine then
        for i=2,#coords do
            local a,b=coords[i-1],coords[i]
            if a and b then
                count=count+1
                local line=pool[count]
                if not line then
                    line=parent:CreateLine(nil,"OVERLAY");pool[count]=line
                    line:SetThickness(area and 1 or 2)
                    if area then line:SetColorTexture(.38,.83,1,.62)
                    else line:SetColorTexture(1,.75,.22,.85) end
                end
                line:SetStartPoint("TOPLEFT",parent,a[1],-a[2])
                line:SetEndPoint("TOPLEFT",parent,b[1],-b[2]);line:Show()
            end
        end
    end
    for i=count+1,#pool do pool[i]:Hide() end
end
-- Intersection segment/cercle, d'après le découpage du tracé dans Polestar Nav/Pins.lua.
local function clipCircle(ax,ay,bx,by,radius)
    local dx,dy=bx-ax,by-ay
    local a=dx*dx+dy*dy
    if a==0 then return end
    local b=ax*dx+ay*dy
    local disc=b*b-a*(ax*ax+ay*ay-radius*radius)
    if disc<=0 then return end
    local root=sqrt(disc)
    local first,last=math.max(0,(-b-root)/a),math.min(1,(-b+root)/a)
    if first<last then return first,last end
end
local pin,pinX,pinY
local function drawPin(coords)
    if not coords then
        if pin then pin:Hide() end
        return
    end
    if not pin then
        pin=Minimap:CreateTexture(nil,"OVERLAY")
        pin:SetSize(12,12)
        pin:SetTexture("Interface\\AddOns\\WoWRoad\\Media\\pin.tga")
        pin:SetDrawLayer("OVERLAY",2)
        pin:SetVertexColor(1,.78,.28,1)
    end
    local x,y=coords[1],coords[2]
    if pinX~=x or pinY~=y then
        pin:ClearAllPoints()
        pin:SetPoint("CENTER",Minimap,"TOPLEFT",x,-y)
        pinX,pinY=x,y
    end
    pin:Show()
end

local function drawObjectives(pos,project,segment,aimPoint)
    local outlines,coords={}
    local group=S.route.groups[S.state.cursor]
    if group and pos and not S.dead then
        for _,objective in ipairs(group.objectives) do
            local row=S.rows[objective.id]
            local point=objective.point
            if S.IsSectorObjective(objective) and point and row and not row.done and not row.locked
                and point.uiMapId==pos.map then
                local geo=S.ObjectiveGeometry(objective)
                -- Waypoint ne fournit qu'une destination. Les autres spawns ne sont pas ordonnés.
                if objective==S.aim and aimPoint then
                    local selected=aimPoint==point and geo.points[1] or geo.chosen
                    if selected and selected.point==aimPoint and S.SpawnEligible(objective,selected,pos) then
                        coords=project(selected.world)
                    end
                end
                -- Chaque contour reste visible, même si ses sommets sont hors champ.
                if #geo.outline>=3 and geo.points[1] and S.SpawnEligible(objective,geo.points[1],pos) then
                    for i=1,#geo.outline do
                        segment(outlines,geo.outline[i],geo.outline[i%#geo.outline+1])
                    end
                end
            end
        end
    end
    paint(areaLines,Minimap,outlines,true)
    drawPin(coords)
end
local function draw(pos,goal,aimPoint)
    local map,canvas=S.WorldCanvas()
    local b=map and S.route.frames.forever[tostring(map)]
    local world,mini={},{}
    local w,h=Minimap:GetWidth(),Minimap:GetHeight()
    local radius=S.read(C_Minimap and C_Minimap.GetViewRadius)
    if type(radius)~="number" or radius<=0 then
        local outdoor={466.667,400,333.333,266.667,200,133.333}
        local indoor={300,240,180,120,80,50}
        local zoom=Minimap:GetZoom() or 0
        radius=((IsIndoors() and indoor or outdoor)[zoom+1] or outdoor[1])/2
    end
    local cvar=C_CVar and C_CVar.GetCVarBool or GetCVarBool
    local rotates=S.read(cvar,"rotateMinimap") and not S.read(C_Minimap and C_Minimap.IsRotateMinimapIgnored)
    local rotation=rotates and (S.read(GetPlayerFacing) or 0) or 0
    local cos,sin=math.cos(rotation),math.sin(rotation)
    local function onMinimap(n,e)
        return {w/2+(e*cos+n*sin)*w/(2*radius),h/2-(n*cos-e*sin)*h/(2*radius)}
    end
    local function miniPoint(p)
        if not p or not pos or p.c~=pos.c then return false end
        local n,e=p.x-pos.x,pos.y-p.y
        if n*n+e*e>radius*radius then return false end
        return onMinimap(n,e)
    end
    local function miniSegment(pool,a,b)
        if not pos or not a or not b or (a.c and a.c~=pos.c) or (b.c and b.c~=pos.c) then return end
        local ax,ay=a.x-pos.x,pos.y-a.y
        local bx,by=b.x-pos.x,pos.y-b.y
        local first,last=clipCircle(ax,ay,bx,by,radius)
        if first then
            pool[#pool+1]=onMinimap(ax+(bx-ax)*first,ay+(by-ay)*first)
            pool[#pool+1]=onMinimap(ax+(bx-ax)*last,ay+(by-ay)*last)
            pool[#pool+1]=false
        end
    end
    local function projectWorld(p)
        if b and canvas and pos and pos.c==b.c then
            world[#world+1]={(p.y-b.left)/(b.right-b.left)*canvas:GetWidth(),(p.x-b.top)/(b.bottom-b.top)*canvas:GetHeight()}
        end
    end
    if pos and goal and points then
        projectWorld(pos)
        local previous=pos
        for i=index,#points do
            -- Find retourne des nœuds x/y/z. Leur continent est celui
            -- de l'appel Find, contrôlé avant de demander le chemin.
            local point=points[i]
            miniSegment(mini,previous,point)
            projectWorld(point)
            previous=point
        end
    end
    paint(worldLines,canvas,world);paint(miniLines,Minimap,mini)
    drawObjectives(pos,miniPoint,miniSegment,aimPoint)
end

function S.NavTick(now,showArrow)
    local aim=S.Guidance()
    local pos=S.Position()
    local p=S.Waypoint(aim,pos,now)
    -- La carte reste disponible même si la minimap ou le routeur sont indisponibles.
    S.DrawWorldQuests(p)
    local goal=p and S.World(p)
    local key=p and aim.id..":"..S.PointKey(p)
    local engine=WoWRoad_NavEngine
    if key~=target then
        token=token+1
        if job and engine then engine.Cancel(job) end
        target,points,job,index,last=key,nil,nil,1,-100
        baked,following=nil,false
        if aim and aim.path then
            baked={}
            for _,pt in ipairs(aim.path) do baked[#baked+1]=S.World(pt) end
            -- La hauteur permet de reprendre sur le bon lacet après une reconnexion.
            if pos then
                local best=14
                for i,pt in ipairs(baked) do
                    local d=distance(pos,pt)
                    if d<best and nearby(pos,pt,14) and (pos.z or i==1) then
                        index,best,following=i,d,true
                    end
                end
            end
        end
    end
    if not goal or not pos or goal.c~=pos.c then
        draw(pos,nil,nil);S.arrow:Hide();return
    end
    if not engine and not InCombatLockdown() then
        local load=C_AddOns and C_AddOns.LoadAddOn
        if load then load("WoWRoad_Nav") end
        engine=WoWRoad_NavEngine
    end
    if baked then
        if not following and nearby(pos,baked[1],14) then
            token=token+1
            if job and engine then engine.Cancel(job) end
            following,job,index=true,nil,1
        end
        if following then points=baked else goal=baked[1] end
    end
    if not following and engine and not job and now-last>=4 and (not points or distance(pos,origin)>45) then
        token=token+1
        local serial=token
        last,origin=now,pos
        local from={map=pos.c,x=pos.x,y=pos.y,z=pos.z}
        local to={map=goal.c,x=goal.x,y=goal.y,z=goal.z}
        job=engine.Find(pos.c,from,to,function(line)
            if serial==token then
                points,index,job=line,1,nil
                if not line then S.RefuseWaypoint(aim,p,GetTime()) end
            end
        end,{profile=S.faction,style="balanced",walkLevel=S.obs.level})
    end
    while points and index<#points and nearby(pos,{c=pos.c,x=points[index].x,y=points[index].y,z=points[index].z},following and 6 or 10) do index=index+1 end
    if showArrow~=false then
        local nextPoint=points and points[index] or goal
        local facing=S.read(GetPlayerFacing) or 0
        S.arrow.tex:SetRotation(atan2(nextPoint.y-pos.y,nextPoint.x-pos.x)-facing)
        local mode=following and "Sentier Polestar" or (points and "Chemin" or "Direction estimée")
        S.arrow.label:SetText((S.dead and "Corps · " or "")..mode.." · "..math.floor(distance(pos,goal)).." yd")
        S.arrow:Show()
    else
        S.arrow:Hide()
    end
    draw(pos,goal,p)
end

