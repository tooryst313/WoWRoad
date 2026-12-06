local _, S=...
-- API minimale pour le moteur Gear passif de Polestar.
local defaults
S.L=setmetatable({},{__index=function(_,key) return key end})
function S.RegisterDefaults(_,settings) defaults=settings end
function S.Get(path) return defaults[path:match("^gear%.([^%.]+)$")] end
function S.Fire() end
local function known(spell)
    return S.read(C_SpellBook and C_SpellBook.IsSpellKnown or IsSpellKnown,spell)
end
S.Compat={
    Readable=function(value) if not issecretvalue or not issecretvalue(value) then return value end end,
    IsSpellKnown=known,
    IsPlayerSpell=known,
    GetSkillRank=function(id)
        local info=S.read(C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID,id)
        return info and info.rank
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
