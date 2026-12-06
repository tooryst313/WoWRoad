local _, S=...
-- API minimale pour le moteur Gear passif de Polestar.
local defaults
S.L=setmetatable({},{__index=function(_,key) return key end})
function S.RegisterDefaults(_,settings) defaults=settings end
function S.Get(path) return defaults[path:match("^gear%.([^%.]+)$")] end
function S.Fire() end
local function known(spell)
    return S.read(C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell or IsSpellKnown,spell)
end
local function rank(info)
    if not info or info.isHeader then return nil end
    local value,cap=tonumber(info.rank) or 0,tonumber(info.maxRank) or 0
    if value>0 or cap>0 then return value end
end
S.Compat={
    Readable=function(value) if not issecretvalue or not issecretvalue(value) then return value end end,
    IsSpellKnown=known,
    IsPlayerSpell=function(spell) return S.read(IsPlayerSpell,spell) end,
    GetSkillRank=function(id)
        local api=C_SkillInfo
        if not api then return nil end
        local byID=rank(S.read(api.GetSkillLineInfoByID,id))
        if byID then return byID end
        for i=1,(S.read(api.GetNumSkillLines) or 0) do
            local info=S.read(api.GetSkillLineInfo,i)
            if info and info.skillID==id then return rank(info) end
        end
    end,
    TalentConfigs=function()
        local spec=C_SpecializationInfo
        local group=S.read(spec and spec.GetActiveSpecGroup)
        local config=group and S.read(spec.GetCombatConfigIDForSpecGroup,group)
        local active=S.read(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
        local list={}
        if config then list[#list+1]=config end
        if active and active~=config then list[#list+1]=active end
        return list,group,config,active
    end,
}
S.Gear={Scales={FromSetting=function() end}}
S.QoL={Client={SellPrice=function(link) return S.Gear.SellPrice(link) end}}
