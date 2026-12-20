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
local baked,following,offSince
local view={}
local function nearby(pos,p,r)
    return distance(pos,p)<=r and (not p.z or not pos.z or math.abs(pos.z-p.z)<9)
end
-- Seules les coordonnées changent pendant la marche. Réutiliser les lignes
-- et ne masquer que le surplus après avoir placé les nouveaux segments.
local worldLines,miniLines,areaLines={shown=0},{shown=0},{shown=0}
local function plot(pool,parent,i,x1,y1,x2,y2)
    local line=pool[i]
    if not line then
        line=parent:CreateLine(nil,"OVERLAY");pool[i]=line
        line:SetThickness(pool==areaLines and 1 or 2)
        if pool==areaLines then line:SetColorTexture(.38,.83,1,.62)
        else line:SetColorTexture(1,.75,.22,.85) end
    end
    line:SetStartPoint("TOPLEFT",parent,x1,-y1)
    line:SetEndPoint("TOPLEFT",parent,x2,-y2)
    if i>pool.shown then line:Show() end
end
local function finish(pool,n)
    for i=n+1,pool.shown do pool[i]:Hide() end
    pool.shown=n
end

local function segmentGap(pos,a,b)
    local dx,dy=b.x-a.x,b.y-a.y
    local squared=dx*dx+dy*dy
    local t=squared>0 and ((pos.x-a.x)*dx+(pos.y-a.y)*dy)/squared or 0
    t=math.max(0,math.min(1,t))
    local z=a.z and b.z and (a.z+t*(b.z-a.z))
    -- Un premier nœud peut donner la hauteur absente du point de départ.
    if squared==0 and not a.z then z=b.z end
    if z and pos.z and math.abs(pos.z-z)>=9 then return math.huge,t end
    return (pos.x-a.x-t*dx)^2+(pos.y-a.y-t*dy)^2,t
end

local FAR_SQUARED=40*40
-- Contrôle local du seul segment affiché, même entre deux passages logiques.
-- Ne jamais avancer l'index, modifier la flèche ou demander un trajet ici.
local function pathStart(pos)
    if not points or not pos then return end
    if following then return pos end
    local a=points[index-1] or origin
    -- Une lecture sans altitude ne lève pas une incompatibilité d'étage constatée.
    local b=points[index]
    if view.wrongFloor==b and not pos.z then return end
    local gap=segmentGap(pos,a,b)
    if gap==math.huge then view.wrongFloor=b;return end
    view.wrongFloor=nil
    -- En dehors du trajet, conserver l'arête réelle, sans raccourci depuis le joueur.
    if gap>FAR_SQUARED then return a end
    return pos
end

-- Le reste du tracé sur la carte du monde ne dépend pas du joueur.
local function drawWorld(pos)
    local map,canvas=S.WorldCanvas()
    local b=map and S.route.frames.forever[tostring(map)]
    local start=pathStart(pos)
    if not start or not b or pos.c~=b.c or not canvas or not canvas.CreateLine then
        finish(worldLines,0)
        return
    end
    if worldLines.canvas~=canvas then
        finish(worldLines,0)
        worldLines={shown=0,canvas=canvas}
    end
    local w,h=canvas:GetWidth(),canvas:GetHeight()
    if w<=0 or h<=0 or b.left==b.right or b.top==b.bottom then finish(worldLines,0);return end
    local dx,dy=w/(b.right-b.left),h/(b.bottom-b.top)
    local x,y=(start.y-b.left)*dx,(start.x-b.top)*dy
    local first=index
    if start~=pos and start.x==points[first].x and start.y==points[first].y then first=first+1 end
    local n=#points-first+1
    if n==0 then finish(worldLines,0);return end
    local changed=worldLines.path~=points or worldLines.shown~=n or worldLines.bounds~=b
        or worldLines.w~=w or worldLines.h~=h
    if not changed and x==worldLines.x and y==worldLines.y then return end
    worldLines.x,worldLines.y=x,y
    for i=first,changed and #points or first do
        local p=points[i]
        local u,v=(p.y-b.left)*dx,(p.x-b.top)*dy
        plot(worldLines,canvas,i-first+1,x,y,u,v)
        x,y=u,v
    end
    worldLines.path,worldLines.bounds,worldLines.w,worldLines.h=points,b,w,h
    finish(worldLines,n)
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
local function drawPin(x,y)
    if not x then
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
    if pinX~=x or pinY~=y then
        pin:ClearAllPoints()
        pin:SetPoint("CENTER",Minimap,"TOPLEFT",x,-y)
        pinX,pinY=x,y
    end
    pin:Show()
end

-- Sélection des repères au rythme logique. Le rendu rapide ne consulte
-- ni le journal, ni les autres points d'apparition.
local outlines,marker={},nil
local function selectOverlays(pos,aimPoint)
    local old=marker
    marker=nil
    local n=0
    local group=S.route.groups[S.state.cursor]
    if group and pos and not S.dead then
        for _,objective in ipairs(group.objectives) do
            local row=S.rows[objective.id]
            local point=objective.point
            if S.IsSectorObjective(objective) and point and row and not row.done and not row.locked
                and point.uiMapId==pos.map then
                local geo=S.ObjectiveGeometry(objective)
                if objective==S.aim and aimPoint then
                    local selected=aimPoint==point and geo.points[1] or geo.chosen
                    if selected and selected.point==aimPoint and S.SpawnEligible(objective,selected,pos) then
                        marker=selected.world
                    end
                end
                if #geo.outline>=3 and geo.points[1] and S.SpawnEligible(objective,geo.points[1],pos) then
                    n=n+1
                    if outlines[n]~=geo.outline then view.dirty=true end
                    outlines[n]=geo.outline
                end
            end
        end
    end
    if n~=#outlines or old~=marker then view.dirty=true end
    for i=n+1,#outlines do outlines[i]=nil end
end

-- Conserver aussi les segments qui traversent la minicarte sans sommet
-- visible. La marge de 16 yd permet de réutiliser la liste en mouvement.
local near={}
local function visibleSegments(pos,radius)
    if near.path==points and near.index==index and near.radius==radius
        and math.abs(pos.x-near.x)<=16 and math.abs(pos.y-near.y)<=16 then return end
    near.path,near.index,near.radius,near.x,near.y=points,index,radius,pos.x,pos.y
    local r=radius+16
    local left,right,bottom,top=pos.x-r,pos.x+r,pos.y-r,pos.y+r
    local n=0
    for i=index+1,#points do
        local a,b=points[i-1],points[i]
        if (a.x>=left or b.x>=left) and (a.x<=right or b.x<=right)
            and (a.y>=bottom or b.y>=bottom) and (a.y<=top or b.y<=top) then
            n=n+1;near[n]=i
        end
    end
    near.n=n
end

local outdoor={466.667,400,333.333,266.667,200,133.333}
local indoor={300,240,180,120,80,50}
local function drawMini(pos,rotation,force)
    local w,h=Minimap:GetWidth(),Minimap:GetHeight()
    local radius=S.read(C_Minimap and C_Minimap.GetViewRadius)
    if type(radius)~="number" or radius<=0 then
        local zoom=S.read(Minimap.GetZoom,Minimap) or 0
        radius=((S.read(IsIndoors) and indoor or outdoor)[zoom+1] or outdoor[1])/2
    end
    local m=miniLines
    local start=pathStart(pos)
    local mode=not start and "hidden" or start==pos and "player" or "path"
    if not force and m.path==points and m.index==index and m.mode==mode
        and m.x==pos.x and m.y==pos.y and m.rotation==rotation
        and m.radius==radius and m.w==w and m.h==h then return end
    m.path,m.index,m.mode=points,index,mode
    m.x,m.y,m.rotation,m.radius,m.w,m.h=pos.x,pos.y,rotation,radius,w,h
    local cos,sin=math.cos(rotation),math.sin(rotation)
    local sx,sy=w/(2*radius),h/(2*radius)
    local function project(n,e)
        return w/2+(e*cos+n*sin)*sx,h/2-(n*cos-e*sin)*sy
    end
    local function segment(pool,n,a,b)
        if (a.c and a.c~=pos.c) or (b.c and b.c~=pos.c) then return n end
        local ax,ay=a.x-pos.x,pos.y-a.y
        local dx,dy=b.x-a.x,a.y-b.y
        local first,last=clipCircle(ax,ay,ax+dx,ay+dy,radius)
        if not first then return n end
        local x,y=project(ax+dx*first,ay+dy*first)
        plot(pool,Minimap,n+1,x,y,project(ax+dx*last,ay+dy*last))
        return n+1
    end
    local n=0
    if start then
        visibleSegments(pos,radius)
        n=segment(m,0,start,points[index])
        for j=1,near.n do
            local i=near[j]
            n=segment(m,n,points[i-1],points[i])
        end
    end
    finish(m,n)
    n=0
    for _,outline in ipairs(outlines) do
        for i=1,#outline do
            n=segment(areaLines,n,outline[i],outline[i%#outline+1])
        end
    end
    finish(areaLines,n)
    if marker then
        local a,b=marker.x-pos.x,pos.y-marker.y
        if a*a+b*b<=radius*radius then return drawPin(project(a,b)) end
    end
    drawPin()
end

-- Project onto a short forward window. A crossing or a nearby switchback
-- must not move us to a distant part of the walk or a different floor.
local function resumeWalk(pos,now)
    local a=points[index-1] or origin
    local gap=segmentGap(pos,a,points[index])
    local best,nextIndex=gap,index
    local ahead=0
    for i=index+1,math.min(#points,index+5) do
        local u,v=points[i-1],points[i]
        local d,t=segmentGap(pos,u,v)
        local span=sqrt((v.x-u.x)^2+(v.y-u.y)^2)
        if ahead+t*span>75 then break end
        -- Prefer the current segment on ties. Require actual forward progress
        -- and a close match before bypassing a corner.
        if d<=10*10 and t*span>2 and d+4<best then
            best,nextIndex=d,i
        end
        ahead=ahead+span
    end
    index=nextIndex
    if best<=18*18 then offSince=nil;return false end
    offSince=offSince or now
    return best>FAR_SQUARED or now-offSince>=.75,best>FAR_SQUARED
end

-- État local d'affichage. Aucune position de remplacement n'est exposée
-- à S.Position, S.Arrived, S.Waypoint ou au suivi des quêtes.
local pending
local GRACE=1
local function hideVisuals()
    finish(worldLines,0);finish(miniLines,0);finish(areaLines,0)
    drawPin();S.arrow:Hide()
    miniLines.x,view.angle,view.dirty=nil,nil,true
end

local function cancel()
    token=token+1
    if job and WoWRoad_NavEngine then WoWRoad_NavEngine.Cancel(job) end
    job,pending=nil,nil
end

function S.ResetNavigation()
    cancel()
    target,points,index,last,origin=nil,nil,1,-100,nil
    baked,following,offSince=nil,false,nil
    near.path,worldLines.path,miniLines.path=nil,nil,nil
    view={}
    hideVisuals()
end

local function sameContext(aim)
    return view.state==S.state and view.cursor==S.state.cursor and view.dead==S.dead
        and view.detour==S.state.detour and view.id==(aim and aim.id)
end

-- Ne pas laisser un manque transitoire de carte ou de hauteur changer
-- la clé d'un point secondaire. Une autre carte connue reste traitée.
local function missingHeight(pos)
    return view.sector and view.point and view.point.z and not pos.z
        and (not pos.map or pos.map==view.map)
end

local function hold(now,showArrow)
    if not view.seen or now-view.seen>GRACE then
        view.suspended=true
        hideVisuals()
        return
    end
    if showArrow==false then S.arrow:Hide() end
    if worldLines.shown>0 then
        local map,canvas=S.WorldCanvas()
        if canvas~=worldLines.canvas or S.route.frames.forever[tostring(map)]~=worldLines.bounds then
            finish(worldLines,0)
        end
    end
end

-- offRoute pilote le guidage et l'adoption des réponses. Le rendu peut
-- encore montrer le parcours lui-même si l'écart est horizontal.
local function track(pos,now)
    while points and index<#points and nearby(pos,{c=pos.c,x=points[index].x,y=points[index].y,z=points[index].z},following and 6 or 10) do
        index=index+1
    end
    view.offRoute=false
    if not points or following then return false end
    local deviated,tooFar=resumeWalk(pos,now)
    view.offRoute=tooFar
    return deviated
end

-- Le rappel ne touche pas aux lignes affichées. Publier la réponse au
-- premier rendu compatible, avec sa propre origine et son propre index.
local function adopt(pos,now)
    local answer=pending
    pending=nil
    if not answer.line then
        points,index,origin=nil,1,nil
        return
    end
    local old,oldIndex,oldOrigin,oldOff=points,index,origin,offSince
    points,index,origin,offSince=answer.line,1,answer.origin,nil
    local deviated=track(pos,now)
    -- Une recherche suspendue en combat a pu démarrer beaucoup trop loin.
    if not view.offRoute then return deviated end
    points,index,origin,offSince=old,oldIndex,oldOrigin,oldOff
    return track(pos,now)
end

-- Un refus explicite et une réponse inexploitable sont deux cas distincts.
-- Ne vérifier les nœuds qu'à la livraison du calcul.
local function usableLine(line,continent)
    if type(line)~="table" or #line==0 then return false end
    for i=1,#line do
        local p=line[i]
        if type(p)~="table" or type(p.x)~="number" or type(p.y)~="number"
            or (p.z~=nil and type(p.z)~="number") or (p.c and p.c~=continent) then return false end
    end
    return true
end

local function label(pos)
    local mode=following and "Sentier Polestar" or (points and not view.offRoute and "Chemin" or "Direction estimée")
    local yards=math.floor(distance(pos,view.goal))
    if mode~=view.mode or yards~=view.yards then
        S.arrow.label:SetText((S.dead and "Corps · " or "")..mode.." · "..yards.." yd")
        view.mode,view.yards=mode,yards
    end
end

local function render(pos,now,showArrow)
    view.seen=now
    local facing=S.read(GetPlayerFacing)
    local cvar=C_CVar and C_CVar.GetCVarBool or GetCVarBool
    local rotates=S.read(cvar,"rotateMinimap") and not S.read(C_Minimap and C_Minimap.IsRotateMinimapIgnored)
    if type(facing)=="number" then view.faced=now else facing=nil end
    local lost=not view.faced or now-view.faced>GRACE
    if not view.goal or showArrow==false or lost then
        S.arrow:Hide();view.angle=nil
    elseif facing then
        local nextPoint=points and not view.offRoute and points[index] or view.goal
        local angle=atan2(nextPoint.y-pos.y,nextPoint.x-pos.x)-facing
        if angle~=view.angle then
            S.arrow.tex:SetRotation(angle)
            view.angle=angle
        end
        if not S.arrow:IsShown() then S.arrow:Show() end
    end
    if not rotates or facing then
        drawMini(pos,rotates and facing or 0,view.dirty)
        view.dirty=false
    elseif lost then
        finish(miniLines,0);finish(areaLines,0);drawPin()
        view.dirty=true
    end
end

function S.NavFrame(now,showArrow)
    if not view.active then return end
    if not sameContext(S.Guidance()) then S.ResetNavigation();return end
    local pos=S.Position()
    if pos and pos.c~=view.c then S.ResetNavigation();return end
    if not pos or missingHeight(pos) then hold(now,showArrow);return end
    -- Après une coupure, attendre le contrôle du chemin par le suivi normal.
    if view.suspended or (pos.map and pos.map~=view.map) then return end
    if pending then
        adopt(pos,now)
        drawWorld(pos)
        label(pos)
        view.dirty=true
    end
    render(pos,now,showArrow)
end

function S.NavTick(now,showArrow,deferFrame)
    local aim=S.Guidance()
    local pos=S.Position()
    if not sameContext(aim) or (pos and view.c and pos.c~=view.c) then S.ResetNavigation() end
    if view.active and (not pos or (missingHeight(pos)
        and (not pos.map or not view.seen or now-view.seen<=GRACE))) then
        S.DrawWorldQuests(view.point)
        hold(now,showArrow)
        return
    end
    if not pos then
        S.DrawWorldQuests(S.Destination(aim))
        hideVisuals()
        return
    end
    view.suspended=false
    if view.active and view.sector and view.map and not pos.map then
        -- Les coordonnées du continent restent utilisables. Ne pas choisir
        -- un autre spawn ni enregistrer une visite sans carte confirmée.
        S.DrawWorldQuests(view.point)
        selectOverlays(nil,nil)
        if pending then adopt(pos,now);deferFrame=false else track(pos,now) end
        drawWorld(pos)
        if view.goal then label(pos) end
        if not deferFrame then render(pos,now,showArrow) end
        return
    end
    local combat=InCombatLockdown()
    -- Un autre point du même objectif invaliderait le tracé alors que
    -- le moteur ne peut pas encore calculer son remplaçant.
    local keep=combat and view.map==pos.map and (points or (pending and pending.line)) and view.point
    local p=S.Waypoint(aim,pos,now,keep)
    S.DrawWorldQuests(p)
    local goal=p and S.World(p)
    if goal and goal.c~=pos.c then goal=nil end
    local key=goal and aim.id..":"..S.PointKey(p)
    local engine=WoWRoad_NavEngine
    if key~=target then
        if target then S.ResetNavigation() end
        target=key
        if key and aim.path then
            baked={}
            for _,pt in ipairs(aim.path) do baked[#baked+1]=S.World(pt) end
            -- La hauteur permet de reprendre sur le bon lacet après une reconnexion.
            local best=14
            for i,pt in ipairs(baked) do
                local d=distance(pos,pt)
                if d<best and nearby(pos,pt,14) and (pos.z or i==1) then
                    index,best,following=i,d,true
                end
            end
        end
    end
    view.state,view.cursor,view.dead,view.detour=S.state,S.state.cursor,S.dead,S.state.detour
    view.id,view.c,view.map=aim and aim.id,pos.c,pos.map
    view.point,view.sector=p,aim and S.IsSectorObjective(aim)
    selectOverlays(pos,goal and p)
    view.active=goal~=nil or #outlines>0
    if not view.active then hideVisuals();return end
    if goal and not engine and not combat then
        local load=C_AddOns and C_AddOns.LoadAddOn
        if load then load("WoWRoad_Nav") end
        engine=WoWRoad_NavEngine
    end
    if baked then
        if not following and nearby(pos,baked[1],14) then
            cancel()
            following,index=true,1
        end
        if following then points=baked else goal=baked[1] end
    end
    view.goal=goal
    local deviated
    if pending then
        deviated=adopt(pos,now)
        deferFrame=false
    else
        deviated=track(pos,now)
    end
    if goal and not following and engine and not combat and not job and now-last>=4 and (not points or deviated) then
        token=token+1
        local serial=token
        last,offSince=now,nil
        local from={map=pos.c,x=pos.x,y=pos.y,z=pos.z}
        local to={map=goal.c,x=goal.x,y=goal.y,z=goal.z}
        job=engine.Find(pos.c,from,to,function(line)
            if serial~=token then return end
            job=nil
            if not line then
                S.RefuseWaypoint(aim,p,GetTime())
            elseif not usableLine(line,pos.c) then
                return
            end
            pending={line=line,origin=pos}
        end,{profile=S.faction,style="balanced",walkLevel=S.obs.level})
    end
    drawWorld(pos)
    if goal then label(pos) end
    if not deferFrame then render(pos,now,showArrow) end
end
