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
local worldLines,miniLines,areaLines,areaPins={},{},{},{}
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
local function drawObjectives(pos,project)
    local pins,outlines={},{}
    local group=S.route.groups[S.state.cursor]
    if group and pos then
        for _,objective in ipairs(group.objectives) do
            local row=S.rows[objective.id]
            local point=objective.point
            if objective.kind=="objective" and point and row and not row.done and not row.locked
                and (not pos.map or point.uiMapId==pos.map) then
                local function pin(position,area)
                    local coords=project(S.World(position))
                    if coords and #pins<16 then pins[#pins+1]={coords=coords,area=area} end
                end
                local zones=S.progression and S.progression.zones[objective.id]
                for _,zone in ipairs(zones or {{point=point,contour=objective.contour}}) do
                    local polygon=zone.contour
                    local area=polygon and #polygon>=3
                    pin(zone.point,area)
                    if area and #outlines+#polygon<120 then
                        for i=1,#polygon+1 do
                            local vertex=polygon[(i-1)%#polygon+1]
                            outlines[#outlines+1]=project(S.World({uiMapId=zone.point.uiMapId,frame=zone.point.frame,x=vertex[1],y=vertex[2]}))
                        end
                        outlines[#outlines+1]=false
                    end
                end
                if not zones and objective.contour and #objective.contour>=3 then
                    for i=1,math.min(2,#(objective.alternatives or {})) do
                        local alternative=objective.alternatives[i]
                        if alternative.uiMapId==point.uiMapId then pin(alternative,true) end
                    end
                end
            end
        end
    end
    paint(areaLines,Minimap,outlines,true)
    for i,entry in ipairs(pins) do
        local pin=areaPins[i]
        if not pin then pin=Minimap:CreateTexture(nil,"OVERLAY");areaPins[i]=pin end
        local size=entry.area and 8 or 12
        pin:SetSize(size,size)
        pin:SetTexture("Interface\\AddOns\\SillageRoute\\Media\\"..(entry.area and "ring.tga" or "pin.tga"))
        if entry.area then pin:SetVertexColor(.38,.83,1,.9) else pin:SetVertexColor(1,.78,.28,1) end
        pin:SetPoint("CENTER",Minimap,"TOPLEFT",entry.coords[1],-entry.coords[2])
        pin:Show()
    end
    for i=#pins+1,#areaPins do areaPins[i]:Hide() end
end
local function draw(pos,goal)
    local map=WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame:GetMapID()
    local canvas=map and WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()
    local b=map and S.route.frames.forever[tostring(map)]
    local world,mini={},{}
    local w,h=Minimap:GetWidth(),Minimap:GetHeight()
    local diameter=S.read(C_Minimap and C_Minimap.GetViewRadius)
    if not diameter then
        local outdoor={466.667,400,333.333,266.667,200,133.333}
        local indoor={300,240,180,120,80,50}
        local zoom=Minimap:GetZoom() or 0
        diameter=((IsIndoors() and indoor or outdoor)[zoom+1] or outdoor[1])/2
    end
    local cvar=C_CVar and C_CVar.GetCVarBool or GetCVarBool
    local rotates=S.read(cvar,"rotateMinimap") and not S.read(C_Minimap and C_Minimap.IsRotateMinimapIgnored)
    local rotation=rotates and (S.read(GetPlayerFacing) or 0) or 0
    local cos,sin=math.cos(rotation),math.sin(rotation)
    local function miniPoint(p)
        if not p or not pos or p.c~=pos.c or not diameter or diameter<=0 then return false end
        local n,e=p.x-pos.x,pos.y-p.y
        if n*n+e*e>diameter*diameter then return false end
        return {w/2+(e*cos+n*sin)*w/(2*diameter),h/2-(n*cos-e*sin)*h/(2*diameter)}
    end
    local function project(p)
        if b and canvas and pos and pos.c==b.c then
            world[#world+1]={(p.y-b.left)/(b.right-b.left)*canvas:GetWidth(),(p.x-b.top)/(b.bottom-b.top)*canvas:GetHeight()}
        end
        mini[#mini+1]=miniPoint(p)
    end
    if pos and goal and points then
        project(pos)
        for i=index,#points do project(points[i]) end
    end
    paint(worldLines,canvas,world);paint(miniLines,Minimap,mini)
    drawObjectives(pos,miniPoint)
end

function S.NavTick(now)
    local aim=S.aim
    local pos=S.Position()
    local p=S.Waypoint(aim,pos,now)
    local goal=p and S.World(p)
    local key=p and table.concat({aim.id,p.uiMapId,p.x,p.y},":")
    local engine=SillageRoute_NavEngine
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
        draw(pos,nil);S.arrow:Hide();return
    end
    if not engine and not InCombatLockdown() then
        local load=C_AddOns and C_AddOns.LoadAddOn
        if load then load("SillageRoute_Nav") end
        engine=SillageRoute_NavEngine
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
        end,{profile="Horde",style="balanced",walkLevel=S.obs.level})
    end
    while points and index<#points and nearby(pos,{c=pos.c,x=points[index].x,y=points[index].y,z=points[index].z},following and 6 or 10) do index=index+1 end
    local nextPoint=points and points[index] or goal
    local facing=S.read(GetPlayerFacing) or 0
    S.arrow.tex:SetRotation(atan2(nextPoint.y-pos.y,nextPoint.x-pos.x)-facing)
    S.arrow.label:SetText((following and "Sentier Polestar" or (points and "Chemin" or "Direction estimée")).." · "..math.floor(distance(pos,goal)).." yd")
    S.arrow:Show();draw(pos,goal)
end

