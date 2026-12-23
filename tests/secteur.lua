-- À charger à la suite de client.lua pour partager les positions et le journal simulés.
local function point(x,y) return {uiMapId=1411,frame="era",x=x,y=y or 50} end
local function row(id,q,x)
    return {id=id,kind="objective",index=1,questId=q,label=id,point=point(x),spawns={point(x)}}
end
local a,b,c=row("Alpha",11,40),row("Bravo",12,46),row("Suite",13,44)
a.acquisition=true;a.item=411;a.quantity=2
a.spawns[2]=point(56)
b.alternatives={point(52),point(46)}
c.requires={"Bravo"}
local frame={c=1,top=0,bottom=1000,left=0,right=1000}
ns.route={id="hors-jeu",profile={},revision=1,schema="wowroad.route/1",services={},
    frames={era={["1411"]=frame},forever={["1411"]=frame}},
    groups={{id="s1",type="sector",objectives={a,b,c},name="Groupe",instruction="",craft={}},
            {id="s2",type="travel",objectives={{id="end",kind="arrive",point=point(80),label="Suite"}},name="Trajet",instruction="",craft={}}}}
ns.StartGearAdvice=function()end

return function(label)
    for i=11,13 do
        active[i]={{text=i==12 and "Bravo" or "Suite",numRequired=i==11 and 2 or 3,numFulfilled=0,finished=false}}
    end
    local combat=false
    InCombatLockdown=function()return combat end
    local function step(now,x)
        t=now;pos={x=500,y=x*10,c=1,map=1411}
        ns.NavTick(t,true)
    end
    local function refreshLog() ns.Refresh(ns.Sample());ns.Paint() end
    local function finish(q)
        active[q][1].finished=true;active[q][1].numFulfilled=active[q][1].numRequired
        refreshLog()
    end
    local function chosen(o)
        assert(ns.aim==o and ns.state.selected==o.id,"cible attendue "..o.id..", reçue "..tostring(ns.aim and ns.aim.id))
        return ns.ObjectiveGeometry(o).chosen.point.x
    end
    if label=="mixte" then
        c.requires=nil;c.originId="Trigger:1"
        a.spawns[3]={uiMapId=1411,frame="era",x=46,y=50}
        a.originId="Item:1";b.originId="Npc:1"
    end
    pos={x=500,y=445,c=1,map=1411}
    send("PLAYER_LOGIN")
    local _,handle=windowWidgets()
    local panel=handle.parent
    local function click(i) panel.buttons[i].scripts.OnClick(panel.buttons[i],"LeftButton") end
    if label=="mixte" then
        step(1,42.5)
        assert(chosen(a)==40 and not ns.sectorTargets[c] and #destinations==1,"déclencheur hors concurrence")
        step(1.5,44.5)
        assert(chosen(a)==46 and ns.ObjectiveGeometry(c).points[1].visitedAt==1.5)
        destinations[2].callback(nil)
        step(2,44.5)
        assert(chosen(a)==40 and #destinations==3,"refus partagé entre les lignes")
        step(2.5,44.5);assert(#destinations==3)
        step(22,44.5)
        assert(chosen(a)==46 and #destinations==4,"réessai après le délai")
        return
    end
    step(1,44.5)
    assert(ns.rows.Suite.locked and #ns.sectorTargets==2)
    assert(chosen(b)==46 and #destinations==1 and destinations[1].to.y==460)
    assert(panel.title.text:find("Bravo",1,true))
    local ageo,bgeo=ns.ObjectiveGeometry(a),ns.ObjectiveGeometry(b)
    if label=="choix" then
        step(1.5,42.9);assert(chosen(b)==46 and #destinations==1,"stabilité")
        step(2,42.5);assert(chosen(a)==40 and #destinations==2)
        destinations[1].callback(nil)
        step(2.5,40);assert(chosen(b)==46 and #destinations==3,"rappel périmé")
        step(3,46);assert(chosen(b)==52 and #destinations==4,"deux cibles consécutives du même objectif")
        step(3.5,52);assert(chosen(a)==56 and #destinations==5)
        step(4,56)
        assert(chosen(a)==40,"plus ancienne visite")
        refreshLog()
        assert(not ns.rows.Alpha.done and not ns.rows.Bravo.done and ns.rows.Suite.locked and ns.state.cursor==1)
        finish(12);step(5,42);assert(chosen(c)==44 and not ns.rows.Suite.locked)
        stock[411]=2;refreshLog()
        assert(ns.rows.Alpha.done and ns.state.cursor==1)
        finish(13);assert(ns.state.cursor==2)
    elseif label=="combat-choix" then
        destinations[1].callback({pos,ns.World(b.point)})
        combat=true;step(1.25,44.5);checkTrace(true,"chemin reçu")
        click(1);step(1.5,40.8)
        assert(chosen(b)==46 and ns.state.pinned==a.id and ageo.points[1].visitedAt==1.5)
        checkTrace(true,"tracé conservé en combat")
        step(2,46)
        assert(chosen(b)==46 and bgeo.points[1].visitedAt==2 and #destinations==1)
        combat=false;step(2.5,46)
        assert(chosen(a)==56 and #destinations==2 and ageo.points[1].visitedAt==1.5)
        step(3,52)
        assert(chosen(a)==56 and bgeo.points[2].visitedAt==3,"visite non guidée pendant choix manuel")
        click(1);assert(not ns.state.pinned)
        step(3.5,46);assert(chosen(a)==56 and #destinations==2)
        destinations[2].callback({pos,ns.World(a.spawns[2])})
        combat=true;step(4,46)
        stock[411]=2;refreshLog();step(4.5,46)
        assert(chosen(b)==52 and #destinations==2 and ns.state.cursor==1)
        combat=false;step(5,46);assert(#destinations==3)
    else error(label) end
end
