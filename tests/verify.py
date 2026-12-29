"""Verify the assembled TOCs, passivity, reporting and both actual Nav packs in LuaJIT."""
import argparse
import base64
import json
from pathlib import Path, PurePosixPath
import re
import sys
import xml.etree.ElementTree as ET
import zlib
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "contract"))
from route import lua, render

BANNED = re.compile(rb"\b(?:AcceptQuest|CompleteQuest|GetQuestReward|SelectGossipOption|SelectAvailableQuest|"
                    rb"SelectActiveQuest|BuyMerchantItem|RepairAllItems|DeleteCursorItem|PickupContainerItem|"
                    rb"UseContainerItem|TakeTaxiNode|UseItemByName|LearnTrainerService|BuyTrainerService|"
                    rb"EquipItemByName|CastSpellByID|InteractUnit|TargetUnit|RunMacroText|SetAttribute|"
                    rb"SendAddonMessage|SendChatMessage|SecureActionButtonTemplate|AbandonQuest|SelectOption|"
                    rb"DoTradeSkill|CraftRecipe|MoveForwardStart|FollowUnit|AttackTarget|CastSpellByName|"
                    rb"UseAction|UseInventoryItem|LootSlot|ConfirmLootSlot|CreateMacro|SetBinding|SendMail)\b")
FOLDERS = {"WoWRoad", "WoWRoad_Nav", "WoWRoad_Nav_EK", "WoWRoad_Nav_Kalimdor"}


def scripts(package, name):
    lines = package.read(f"{name}/{name}.toc").decode("utf-8-sig").splitlines()
    for line in (line.strip() for line in lines):
        if not line or line.startswith("#"):
            continue
        file = PurePosixPath(name, line.replace("\\", "/"))
        if file.suffix == ".lua":
            yield str(file)
        elif file.suffix == ".xml":
            xml = ET.fromstring(package.read(str(file)))
            for script in xml.findall("{*}Script"):
                yield str(file.parent / script.attrib["file"])


def report_to_lua(report, value_type):
    if value_type(report) == "table":
        return {report_to_lua(key, value_type): report_to_lua(value, value_type) for key, value in report.items()}
    return report.decode("utf-8") if isinstance(report, bytes) else report


def verify(package, module, route_json, report_path):
    members = set(package.namelist())
    assert {name.split("/")[0] for name in members} == FOLDERS
    assert package.testzip() is None
    for name in ("arrow", "ring", "pin", "disc-16", "qol-upgrade"):
        data = package.read("WoWRoad/Media/" + name + ".tga")
        assert len(data) > 18 and data[16] == 32
    for folder in FOLDERS:
        metadata = package.read(f"{folder}/{folder}.toc")
        assert b"## Interface: 16001" in metadata
        if folder != "WoWRoad":
            parent = b"WoWRoad" if folder == "WoWRoad_Nav" else b"WoWRoad_Nav"
            assert b"## LoadOnDemand: 1" in metadata and b"## Dependencies: " + parent in metadata.splitlines()
    toc = package.read("WoWRoad/WoWRoad.toc")
    assert b"## X-Route-Schema: wowroad.route/1" in toc and b"WoWRoadCharacterReport" in toc
    assert all(not BANNED.search(package.read(name)) for name in members if name.endswith(".lua")), [
        name for name in members if name.endswith(".lua") and BANNED.search(package.read(name))]
    assert not any(name.endswith((".sqlite", ".jsonl", ".mjs", ".exe")) or "Progression.lua" in name for name in members)
    script_files = {folder: list(scripts(package, folder)) for folder in FOLDERS}
    assert all(files and set(files) <= members for files in script_files.values())

    def client(route=None, empty=False, runtime=module):
        vm = runtime.LuaRuntime(encoding=None)
        ns = vm.table()
        vm.execute((ROOT / "tests/client.lua").read_bytes(), ns)
        for file in script_files["WoWRoad"]:
            source = package.read(file)
            if file.endswith("/Route.lua"):
                if empty:
                    source = b"local _, ns = ...\nns.route = nil\n"
                elif route:
                    source = render(route)
            vm.execute(source, b"WoWRoad", ns)
        return vm, ns

    vm, ns = client(empty=True)
    vm.execute(b"""
        active[788]={{text="Objectif de recette",finished=false,numFulfilled=1,numRequired=3}}
        GetRealmName=function()return "" end
        C_Container.GetContainerNumSlots=function(bag)return bag==0 and 1 or 0 end
        C_Container.GetContainerItemInfo=function()return {itemID=117,stackCount=2} end
        GetProfessions=function()return 1,nil,nil,nil,nil,nil end
        GetProfessionInfo=function()return "Couture",nil,50,75,nil,nil,197 end
        send("PLAYER_LOGIN")
        local snapshot=assert(WoWRoadCharacterReport)
        assert(snapshot.schema=="wowroad.character-report/2")
        assert(snapshot.sections.identity.data.realm==nil)
        assert(snapshot.sections.position.data.uiMapId==1411)
        assert(snapshot.sections.quests.data.activeCapacity==20)
        assert(snapshot.sections.quests.data.active[1].objectives[1].fulfilled==1)
        assert(snapshot.sections.quests.data.activeStatus=="ok")
        assert(snapshot.sections.bags.data[1].count==2 and snapshot.sections.professions.data[1].rank==50)
        observeContext()
        history[788]=true;active[788]=nil
        send("QUEST_TURNED_IN",788);tick();send("PLAYER_LOGOUT")
        checkContext()
        assert(WoWRoadCharacterReport.sections.quests.data.completed[1]==788)
        assert(WoWRoadCharacterReport.sections.quests.data.observedTurnIns[788])
        assert(WoWRoadCharacterReport.finalizedAt and calls==0)
    """)
    assert ns[b"route"] is None and ns[b"state"] is None
    value = report_to_lua(vm.globals().WoWRoadCharacterReport, module.lua_type)
    saved_report = ("WoWRoadCharacterReport = " + lua(value) + "\n").encode()
    if report_path:
        report_path.write_bytes(saved_report)

    reloaded, _ = client(empty=True)
    reloaded.execute(saved_report)
    reloaded.execute(b"""
        t=5;send("PLAYER_LOGIN");send("PLAYER_ENTERING_WORLD",false,true);tick()
        local quests=WoWRoadCharacterReport.sections.quests.data
        assert(quests.observedTurnIns[788])
        assert(quests.completedStatus=="unavailable" and quests.lastCompleteCompleted.data[1]==788)
        history[788]=true
        send("QUEST_TURNED_IN",789);send("PLAYER_LOGOUT");tick()
        local report=WoWRoadCharacterReport
        assert(report.finalizedAt and report.reason=="session-end")
        assert(report.sections.quests.data.completed[1]==788)
        assert(report.sections.quests.data.observedTurnIns[788] and report.sections.quests.data.observedTurnIns[789])
    """)

    for response in ("{}", "nil", "{747}", "{747, false}"):
        exit_vm, _ = client(empty=True)
        exit_vm.execute(b"""
            history[747]=true;history[752]=true
            send("PLAYER_LOGIN");tick()
            local at=WoWRoadCharacterReport.sections.quests.data.completedCapturedAt
            t=t+7;send("QUEST_TURNED_IN",755)
            C_QuestLog.GetAllCompletedQuestIDs=function()return """ + response.encode() + b""" end
            send("PLAYER_LEAVING_WORLD");send("PLAYER_LOGOUT")
            local q=WoWRoadCharacterReport.sections.quests.data
            assert(q.completedStatus=="ok" and q.completedSource=="session-snapshot")
            assert(q.completedCapturedAt==at and #q.completed==2 and q.completed[2]==752)
            assert(q.observedTurnIns[755].at==time() and q.completedReadStatus~="ok")
            assert(WoWRoadCharacterReport.finalizedAt>at)
        """)
    conflict, _ = client(empty=True)
    conflict.execute(b"""
        C_AddOns={GetAddOnMetadata=function()return "test" end}
        history[747]=true;send("PLAYER_LOGIN")
        assert(WoWRoadCharacterReport.addonVersion=="test")
        history={[752]=true};send("QUEST_LOG_UPDATE");tick()
        history={};send("PLAYER_LOGOUT")
        assert(WoWRoadCharacterReport.sections.quests.data.completedStatus~="ok")
    """)
    unknown, _ = client(empty=True)
    unknown.execute(b"""
        C_QuestLog.GetAllCompletedQuestIDs=function()return nil end
        send("PLAYER_LOGIN")
        C_QuestLog.GetAllCompletedQuestIDs=function()return {} end
        send("PLAYER_LOGOUT")
        assert(WoWRoadCharacterReport.sections.quests.data.completedStatus=="unavailable")
    """)

    other_character, _ = client(empty=True)
    other_character.execute(saved_report)
    other_character.execute(b"""
        UnitGUID=function() return "Player-1-FB01" end
        send("PLAYER_LOGIN");send("PLAYER_ENTERING_WORLD",true,false);tick()
        local quests=WoWRoadCharacterReport.sections.quests.data
        assert(next(quests.observedTurnIns)==nil and #quests.completed==0)
        assert(not WoWRoadCharacterReport.sections.recipes.data)
        send("QUEST_TURNED_IN",790)
        UnitGUID=function() return nil end
        send("PLAYER_LOGOUT");tick()
        local report=WoWRoadCharacterReport
        assert(report.characterGuid=="Player-1-FB01" and report.finalizedAt)
        assert(report.sections.quests.data.observedTurnIns[790])
    """)

    for same_zone in (True, False):
        ending, _ = client(empty=True)
        ending.execute(b"""
            local sameZone=...
            GetRealZoneText=function() return "Mulgore" end
            UnitXP=function() return 75 end
            send("PLAYER_LOGIN");send("PLAYER_STOPPED_MOVING");tick()
            local observed=WoWRoadCharacterReport.sections
            assert(observed.position.status=="ok")
            local x,y=observed.position.data.x,observed.position.data.y
            local captured=observed.position.dataCapturedAt
            C_Map.GetBestMapForUnit=function() return nil end
            if not sameZone then GetRealZoneText=function() return "Autre zone" end end
            UnitXP=function() return 0 end;UnitXPMax=function() return 0 end
            t=t+3;send("PLAYER_LEAVING_WORLD");send("PLAYER_LOGOUT")
            local report=WoWRoadCharacterReport
            local location=report.sections.position
            local identity=report.sections.identity
            assert(report.finalizedAt==time())
            assert(identity.data.xp==75 and identity.data.xpMax==400)
            assert(identity.data.lastKnownXP.capturedAt==captured)
            if sameZone then
                assert(location.status=="partial" and location.dataCapturedAt==captured)
                assert(location.data.uiMapId==1411 and location.data.x==x and location.data.y==y)
            else
                assert(location.data.zone=="Autre zone" and not location.data.x)
            end
        """, same_zone)

    vm, ns = client()
    if ns[b"route"] is not None:
        vm.execute(b"""
            send("PLAYER_LOGIN");tick()
            local ns=WoWRoadContext
            assert(ns.state.cursor==1)
            testWindow()
            ns.state.manual["lire"]=true
            ns.Refresh(ns.Sample())
            assert(ns.state.cursor==2 and calls==0)
        """)
        before = render(json.loads((ROOT / "contract/example.json").read_bytes()))
        assert package.read("WoWRoad/Route.lua") == before

    fixture = json.loads((ROOT / "contract/example.json").read_bytes())
    bounds = {"c":1,"left":-4500,"right":-3600,"top":-250,"bottom":-1050}
    fixture["frames"] = {"era":{"1411":bounds}, "forever":{"1411":dict(bounds,left=-4505)}}
    vm, ns = client(route=fixture)
    vm.execute(b"testWorldQuests()")

    point = {"uiMapId":1411,"x":50,"y":50,"frame":"era","source":"test"}
    offer = {"id":"opt","kind":"accept","questId":790,"minLevel":1,"point":point,"label":"Sarkoth","planOrder":1}
    passage = {"id":"optcamp","type":"camp","name":"Passage","instruction":"","objectives":[],
               "craft":[],"point":point,"optionalAccepts":[offer]}
    vm, ns = client(route={**fixture, "groups":[passage,*fixture["groups"]]})
    vm.execute(b"""
        send("PLAYER_LOGIN")
        local s=WoWRoadContext
        assert(s.state.cursor==2)
        local obs=s.Sample()
        obs.position={c=1,map=1412,x=-650,y=-4050}
        s.Refresh(obs);assert(#s.opportunities==0)
        obs.position.map=1411
        s.Refresh(obs);assert(#s.opportunities==1 and s.opportunities[1].questId==790)
        obs.position.x=-400
        s.Refresh(obs);assert(#s.opportunities==0)
        obs.position.x=-650
        obs.journalFree=0
        s.Refresh(obs);assert(#s.opportunities==0)
        s.state.manual.lire=true
        s.Refresh(obs);assert(s.state.cursor==3 and calls==0)
    """)

    durotar = {"c":1, "left":-1962.5, "right":-7250, "top":1808.333, "bottom":-1716.667}
    wide = {**fixture, "frames":{frame:{"1411":durotar} for frame in ("era","forever")}}
    for scenario in ("testMinimap", "testGeography", "testFlexibleNavigation"):
        vm, ns = client(route=fixture if scenario == "testMinimap" else wide)
        vm.execute((scenario + "()").encode())

    mulgore = {"c":1, "left":2479.167, "right":-3675, "top":266.666, "bottom":-3835.416}
    site = {"uiMapId":1412, "frame":"forever", "x":42.1, "y":86.58, "source":"Test"}
    steps = [
        {"id":"a1-q750-0", "kind":"objective", "questId":750, "index":1, "label":"Peau", "point":site},
        {"id":"a2-q750", "kind":"turnin", "questId":750, "label":"Rends La chasse continue — PNJ."},
        {"id":"a3-q755-0", "kind":"manual", "questId":755, "label":"Rencontre"},
    ]
    lifecycle = {**fixture, "frames":{"era":{}, "forever":{"1412":mulgore}},
        "services":[{"point":site,"kind":k,"name":k} for k in ("vendor","métier")],
        "groups":[{"id":"g"+str(i),"type":"sector","name":"Test","instruction":"","objectives":[step],"craft":[]}
                  for i,step in enumerate(steps)]}
    vm, ns = client(route=lifecycle)
    vm.execute(b"testMapLifecycle()")

    from lupa import lua51
    craft = dict(id="learn", kind="skill", label="Apprendre", point=dict(site, x=43), skill=393, quantity=1)
    detour = {**lifecycle, "groups":[dict(lifecycle["groups"][0], craft=[craft])]}
    navigation = ("testFlexibleTrace", "testDynamicWalk", "testCombatNavigation", "testCombatSpawn", "testNavigationDetour",
                  "testNavigationFrames", "testNavigationRecovery", "testNavigationProgress", "testNavigationAltitude",
                  "testNavigationTrail", "testTraceGapCombat", "testTraceGapFree",
                  "testTraceGapReturn", "testTraceGapLateAnswer", "testTraceGapEdges")
    for runtime in (module, lua51):
        for scenario in navigation:
            vm, ns = client(route=detour if scenario == "testNavigationDetour" else wide, runtime=runtime)
            vm.execute((scenario + "()").encode())
        print(runtime.__name__, len(navigation), "scénarios de continuité du tracé réussis")

        vm, ns = client(route=fixture, runtime=runtime)
        vm.execute(b"testEquipment()")

    restored, _ = client(route=fixture)
    restored.execute(b"""
        WoWRoadCharacter.window={right=420,top=85,locked=true}
        send("PLAYER_LOGIN");testRestoredWindow()
    """)

    vm, ns = client(route=fixture)
    vm.execute(b'''
        send("PLAYER_LOGIN")
        local ns=WoWRoadContext
        local item={id="craft-test",kind="product",item=2304,recipe=2152,
            skill=165,minSkill=1,quantity=1,materials={{item=2318,quantity=1}}}
        local obs=ns.Sample()
        obs.skills[165]=1;obs.recipes[2152]=true;obs.items[2318]=1;obs.items[2304]=0
        local done, count, needed, note=ns.Evaluate(item,obs)
        assert(not done and count==0 and needed==1 and note:find("fabrication manuelle"))
        assert(obs.items[2318]==1 and calls==0)
    ''')

    point = {"uiMapId": 1411, "x": 42, "y": 68, "frame": "forever", "source": "Fixture de recette"}
    handoff = {**fixture, "groups": [
        {"id": "g4", "type": "sector", "name": "Repere", "instruction": "", "craft": [], "objectives": [
            {"id": "manual-752", "kind": "manual", "questId": 752, "label": "Trouver le personnage"},
        ]},
        {"id": "g5", "type": "camp", "name": "Rendu", "instruction": "", "craft": [], "objectives": [
            {"id": "turnin-752", "kind": "turnin", "questId": 752, "label": "Rendre", "point": point,
             "requires": ["manual-752"]},
            {"id": "accept-753", "kind": "accept", "questId": 753, "label": "Prendre", "point": point,
             "minLevel": 1, "requires": ["turnin-752"]},
        ]},
        {"id": "g6", "type": "sector", "name": "Suite", "instruction": "", "craft": [], "objectives": [
            {"id": "objective-753", "kind": "objective", "questId": 753, "label": "Collecter", "point": point,
             "index": 1, "requires": ["accept-753"]},
        ]},
    ]}
    vm, ns = client(route=handoff)
    vm.execute(b"""
        active[752]={}
        send("PLAYER_LOGIN");tick()
        local ns=WoWRoadContext
        assert(WoWRoadCharacterReport.sections.identity.data.realm=="Local")
        assert(ns.state.cursor==1 and ns.aim==nil)
        assert(ns.Evaluate(ns.byId["manual-752"], {quests={[752]={active=true,ready=true}}}))
        active[752]=nil
        send("QUEST_TURNED_IN",752)
        active[753]={{text="Collecter",finished=false,numFulfilled=0,numRequired=1}}
        send("QUEST_ACCEPTED",1,753);tick()
        assert(ns.state.cursor==3 and ns.state.groups.g4=="done" and ns.state.groups.g5=="done")
        assert(not ns.state.manual["manual-752"])
        assert(ns.aim and ns.aim.id=="objective-753" and ns.aim.index==1 and calls==0)
    """)

    if route_json:
        route = json.loads(route_json.read_bytes())
        vm, ns = client(route=route)
        vm.globals()[b"recipeRace"] = route["profile"]["race"].encode()
        vm.globals()[b"recipeClass"] = route["profile"]["playerClass"].encode()
        vm.globals()[b"recipeFaction"] = route["profile"]["faction"].encode()
        vm.execute(b"""
            UnitRace=function() return recipeRace,recipeRace end
            UnitClass=function() return recipeClass,recipeClass end
            UnitFactionGroup=function() return recipeFaction end
            send("PLAYER_LOGIN");tick()
            assert(WoWRoadContext.state and WoWRoadCharacterReport)
            testPublishedMap()
            assert(WoWRoadContext.route.schema=="wowroad.route/1" and calls==0)
        """)

    vm, ns = client(empty=True)
    loaded = set()

    def load(value):
        folder = value.decode("ascii")
        assert folder in FOLDERS
        if folder in loaded:
            return True
        loaded.add(folder)
        nav = vm.table()
        for file in script_files[folder]:
            vm.execute(package.read(file), value, nav)
        return True

    vm.globals()[b"loadPack"] = load
    vm.globals()[b"decode64"] = base64.b64decode
    vm.globals()[b"inflate"] = zlib.decompress
    vm.execute(b"""
        C_AddOns={LoadAddOn=function(folder) return loadPack(folder) end,
            IsAddOnLoaded=function() return false end}
        C_EncodingUtil={DecodeBase64=function(raw)return decode64(raw)end,DecompressString=function(raw)return inflate(raw)end}
        Enum={CompressionMethod={Zlib=1}}
        debugprofilestop=function()return os.clock()*1000 end
        function geterrorhandler()return function(err)error(err,0)end end
    """)
    load(b"WoWRoad_Nav")
    nav_result = vm.execute(b"""
        local path=assert(WoWRoad_NavEngine)
        local function find(continent,from,to,faction)
            local tasks={}
            path.after=function(fn) tasks[#tasks+1]=fn end
            path.budget=math.huge
            local points,reason,yards
            path.Find(continent,from,to,function(p,r,j)points,reason,yards=p,r,j and j.yards end,
                {style="balanced",profile=faction})
            local count=0
            while #tasks>0 do
                table.remove(tasks,1)();count=count+1
                assert(count<1000000)
            end
            assert(points and #points>1 and yards>0,tostring(reason))
            return yards
        end
        local k=find(1,{map=1,x=-576,y=-4250},{map=1,x=-621,y=-4182},"Horde")
        local e=find(0,{map=0,x=-8910,y=-129},{map=0,x=-8940,y=-115},"Alliance")
        assert(calls==0)
        return {k,e}
    """)
    assert loaded == {"WoWRoad_Nav", "WoWRoad_Nav_Kalimdor", "WoWRoad_Nav_EK"}, loaded
    return {"files": len(members), "passive_calls": 0, "route_and_empty_report": True,
            "kalimdor_yards": round(nav_result[1], 3), "eastern_kingdoms_yards": round(nav_result[2], 3)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("zip", type=Path)
    parser.add_argument("--lupa-path", type=Path)
    parser.add_argument("--route-json", type=Path)
    parser.add_argument("--report-out", type=Path)
    args = parser.parse_args()
    if args.lupa_path:
        sys.path.insert(0, str(args.lupa_path))
    from lupa import luajit21
    with ZipFile(args.zip) as package:
        print(json.dumps(verify(package, luajit21, args.route_json, args.report_out)))
