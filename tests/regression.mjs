import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const packageDir = process.argv[2] ? path.resolve(process.argv[2]) : path.join(root, 'WoWRoad');
const wowpex = process.env.WOWPEX_REPO || path.join(root, '..', 'WoWPex');
const project = (file) => path.join(wowpex, file);
const { renderLua } = await import(pathToFileURL(project('app/addon.mjs')));
const load = (file) => JSON.parse(fs.readFileSync(project(file), 'utf8'));
const paladinBytes = fs.readFileSync(project('Routes/route-forever-paladin-reprouve-01-10.json'));
assert.equal(createHash('sha256').update(paladinBytes).digest('hex'),
  '60d4eda6060b1c74e64b9ec3d58ffb04dc00c65b5660d859dfed9dff168cdb9d');
const paladin = JSON.parse(paladinBytes);
const glas = load('examples/route-glas-groupe.json');
const revision = structuredClone(paladin);
revision.revision = 2;
revision.steps.find((step) => step.id === 'niveau-2').condition = { kind: 'niveau', min: 2 };
revision.steps.find((step) => step.id === 'apprendre-forge').condition = { kind: 'metier', skillId: 164, min: 1 };
revision.steps.find((step) => step.id === 'depart-glas').condition = { kind: 'arrivee' };
const objective = revision.steps.find((step) => step.id === 'q96607-objectif-Object:2');
objective.journalText = 'repos amplifié';
objective.optional = true;

const temp = fs.mkdtempSync(path.join(os.tmpdir(), 'wowroad-test-'));
const addon = path.join(temp, 'WoWRoad');
fs.cpSync(packageDir, addon, { recursive: true });
const manifest = fs.readFileSync(path.join(addon, 'WoWRoad.toc'), 'utf8');
assert.match(manifest, /^## SavedVariablesPerCharacter: WoWPexProgress, WoWRoadReport\r?$/m);
assert.doesNotMatch(manifest, /^Dynamic\.lua\r?$/m);
for (const [name, route] of [['paladin', paladin], ['glas', glas], ['revision2', revision]])
  fs.writeFileSync(path.join(temp, name + '.lua'), renderLua(route));
// Exécuter la recette historique avec le bouton désormais permanent.
const harness = fs.readFileSync(project('tests/forever-addon.lua'), 'utf8')
  .replaceAll('panel.follow', 'panel.restore')
  .replaceAll('equal(panel.restore:IsShown(), false)', 'equal(panel.restore:IsShown(), true)')
  .replace('panel.text:GetText():find("Objectif", 1, true)', 'panel.text:GetText():find("Lire le parchemin consacré", 1, true)')
  .replaceAll(/shows\("([•✓]) (.*?) · (.*?)"\)/gu, (_, mark, label, count) => {
    const nativeLabels = {
      'Squelettes Cliquethorax': 'Squelettes Cliquethorax tués',
      'Pattes de charognard': 'Patte de charognard',
      'Ailes de chauve-souris': 'Aile de chauve-souris du crépuscule',
    };
    if (count === 'Ligne du journal indisponible') return 'shows("' + label + '")';
    return 'shows("' + (mark === '✓' ? '✓ ' : '') + (nativeLabels[label] ?? label) + ' — ' + count + '")';
  })
  .replaceAll('shows("✓ Ailes de chauve-souris")', 'shows("✓ Aile de chauve-souris du crépuscule")')
  .replaceAll('shows("Les champs du Glas")', 'shows("Squelettes Cliquethorax tués")');

const reportTest = fs.readFileSync(path.join(root, 'tests/report.lua'), 'utf8');
const guidanceTest = fs.readFileSync(path.join(root, 'tests/guidance.lua'), 'utf8');
const terrainTest = fs.readFileSync(path.join(root, 'tests/terrain.lua'), 'utf8');
const lua = project('runtime/tools/lua-binary/lua.exe');
function run(script, mode) {
  fs.writeFileSync(path.join(temp, 'test.lua'), script);
  const result = spawnSync(lua, ['test.lua', mode], { cwd: temp, encoding: 'utf8' });
  process.stdout.write(result.stdout || '');
  assert.equal(result.status, 0, result.stderr || result.error?.message);
}
const prelude = harness.slice(0, harness.indexOf('local packagedGlas'));
const helpers = harness.slice(harness.indexOf('local function characterState()'), harness.indexOf('local first, second'));
run(prelude + 'local reference = addon.routes["wowroad-demo"]\n' + helpers + `
equal(reference.routeId, "wowroad-demo")
boot(reference)
active("decouverte")
equal(WoWRoadReport.sections.wowroad.data.routeId, "wowroad-demo")
panel.done.OnClick(panel.done)
flush()
equal(state().active, nil)
equal(WoWRoadReport.sections.wowroad.data.finished.decouverte, "termine")
print("La démonstration du paquet démarre et le rapport suit sa progression.")
`, 'demo');
run(prelude + 'local reference = addon.routes["wowroad-demo"]\n' + helpers + terrainTest, 'terrain');
for (const [mode, fixture] of [['paquet', 'glas.lua'], ['paladin', 'paladin.lua']]) {
  fs.copyFileSync(path.join(temp, fixture), path.join(addon, 'Routes', 'demo.lua'));
  console.log(mode === 'paquet' ? 'Glas groupé' : 'Paladin original');
  run([harness, mode === 'paquet' ? guidanceTest : '', reportTest].join('\n'), mode);
}
for (const name of ['report-quests', 'report-context'])
  run(fs.readFileSync(path.join(root, 'tests', name + '.lua'), 'utf8'), name);
console.log('Paquets fictifs et sorties Lua vérifiés dans ' + temp);
