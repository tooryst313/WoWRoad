-- Relevés sur un client simulé sans route, ni équipement ou fichier de joueur.
local secret={}
issecretvalue=function(v)return v==secret end
local function failed() error("lecture indisponible") end
local function record(event)
    t=t+3
    send(event or "BAG_UPDATE_DELAYED")
    if not event then tick() end
    return WoWRoadCharacterReport.sections
end
local function unavailable(s)
    assert(s.status=="unavailable" and not s.data and not s.dataCapturedAt)
end
local function empty(s)
    assert(s.status=="ok" and #s.data==0 and s.dataCapturedAt==time())
end
local function partial(s,n)
    assert(s.status=="partial" and #s.data==n and s.dataCapturedAt==time())
end

-- Les API absentes ou défaillantes ne prouvent pas que les listes sont vides.
local first=record("PLAYER_LOGIN")
unavailable(first.bags)
unavailable(first.professions)
C_Container.GetContainerNumSlots=failed
C_Container.GetContainerItemInfo=failed
GetProfessions=failed
GetProfessionInfo=failed
local missed=record()
unavailable(missed.bags)
unavailable(missed.professions)

-- Emplacements libres, sacs non équipés et compétence au rang zéro.
GetProfessions=function()return nil,nil,nil,nil,nil,nil end
C_Container.GetContainerNumSlots=function(bag)return bag==0 and 4 or 0 end
C_Container.GetContainerItemInfo=function()return nil end
C_Container.GetContainerItemID=function()return nil end
local clear=record()
empty(clear.bags)
empty(clear.professions)
GetProfessions=function()return 1,nil,nil,nil,2,nil end
local rank,cap,id=0,75,393
GetProfessionInfo=function(i)
    if i==1 then return "Dépeçage",nil,rank,cap,nil,nil,id end
    return "Cuisine",nil,1,75,nil,nil,185
end
local normal=record().professions
assert(normal.status=="ok" and #normal.data==2 and normal.data[1].rank==0)
local saved=normal.dataCapturedAt
for _,bad in ipairs({{-1,75,393},{76,75,393},{1.25,75,393},{secret,75,393},
        {2,75,secret},{4,75,0},{math.huge,75,393},{2,75,false}}) do
    rank,cap,id=bad[1],bad[2],bad[3]
    local s=record().professions
    partial(s,1)
    assert(s.data[1].skillId==185 and s.lastComplete.dataCapturedAt==saved)
end
rank,cap,id=4,nil,393
local noCap=record().professions
partial(noCap,2)
assert(noCap.data[1].rank==4 and not noCap.data[1].maxRank)
rank,cap,id=4,75,393
for _,bad in ipairs({0,-1,false,secret,1.5,"1",2}) do
    GetProfessions=function()return bad,2 end
    partial(record().professions,1)
end

-- La même compétence peut figurer dans deux interfaces. Un désaccord de
-- rang interdit de promouvoir le relevé en dernière observation complète.
GetProfessions=function()return 1 end
local lines={{isHeader=true,name="Métiers",isCollapsed=false},
    {skillID=393,rank=4,maxRank=75},{skillID=185,rank=0,maxRank=75}}
C_SkillInfo.GetNumSkillLines=function()return #lines end
C_SkillInfo.GetSkillLineInfo=function(i)return lines[i] end
local same=record().professions
assert(same.status=="ok" and #same.data==2 and same.data[2].rank==0)
lines[2].rank=3
local conflict=record().professions
partial(conflict,2)
assert(conflict.data[1].rank==nil and conflict.lastComplete.data[1].rank==4)
lines[2].rank=4
lines[1].isCollapsed=true
partial(record().professions,2)
lines[1].isCollapsed=false
GetProfessions=nil
local fallback=record().professions
assert(fallback.status=="ok" and #fallback.data==2 and fallback.data[1].category=="Métiers")
lines[3].maxRank=-1
partial(record().professions,2)
lines[3].maxRank=75
lines[3].rank=76
partial(record().professions,1)
lines[3]=setmetatable({},{__index=failed})
partial(record().professions,1)
GetProfessions=function()return 1 end
C_SkillInfo.GetNumSkillLines=failed
partial(record().professions,1)
C_SkillInfo={}

-- Différencier une case vide d'une erreur, d'une valeur masquée ou d'une
-- case qui signale encore un identifiant mais n'expose plus la quantité.
local second
C_Container.GetContainerItemInfo=function(bag,slot)
    if slot==1 then return {itemID=2318,stackCount=1} end
    if slot==2 then return second() end
    if slot==4 then return {itemID=2318,stackCount=2} end
end
second=function()end
local good=record().bags
assert(good.status=="ok" and #good.data==2 and good.data[2].slot==4)
for _,bad in ipairs({failed,function()return false end,function()return secret end,
        function()return {itemID=123,stackCount=secret} end,
        function()return {itemID=0,stackCount=1} end,
        function()return {itemID=123,stackCount=0} end,
        function()return {itemID=123,stackCount=1.5} end,
        function()return setmetatable({},{__index=failed}) end}) do
    second=bad
    local broken=record().bags
    partial(broken,2)
    assert(broken.data[2].count==2 and broken.lastComplete.dataCapturedAt==good.dataCapturedAt)
end
second=function()end
C_Container.GetContainerItemID=function(_,slot)if slot==2 then return 2318 end end
partial(record().bags,2)
C_Container.GetContainerItemID=nil
C_Container.GetContainerNumSlots=function(bag)
    if bag==0 then return 4 end
    if bag==1 then return -1 end
    return 0
end
partial(record().bags,2)
C_Container.GetContainerNumSlots=function(bag)return bag==0 and 1 or 0 end
C_Container.GetContainerItemInfo=failed
unavailable(record().bags)

-- À la sortie, l'échec total ne peut pas remplacer les valeurs datées.
C_Container.GetContainerItemInfo=function()return {itemID=2318,stackCount=9} end
local fresh=record()
assert(fresh.professions.status=="ok" and fresh.bags.status=="ok")
C_Container.GetContainerItemInfo=failed
GetProfessions=failed
for _,event in ipairs({"PLAYER_LEAVING_WORLD","PLAYER_LOGOUT"}) do
    local out=record(event)
    assert(out.professions.readReason=="profession-read-failed")
    assert(out.bags.readReason=="container-read-failed")
    assert(out.bags.lastComplete.data[1].count==9)
    assert(out.professions.lastComplete.data[1].rank==4)
    for _,key in ipairs({"bags","professions"}) do
        assert(out[key].readStatus=="unavailable" and out[key].status=="ok")
        assert(out[key].source=="session-snapshot" and out[key].dataCapturedAt==fresh[key].dataCapturedAt)
        assert(out[key].lastComplete.dataCapturedAt==fresh[key].dataCapturedAt)
    end
end
assert(calls==0)
