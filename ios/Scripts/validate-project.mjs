import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';

// Structural validation only. Swift type checking and Xcode builds require macOS.
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const read = relative => fs.readFileSync(path.join(root, relative), 'utf8');
const source = read('Hour.xcodeproj/project.pbxproj');

// Parse the OpenStep property list rather than checking balanced delimiters alone.
const clean = source.replace(/\/\/[^\n]*|\/\*[\s\S]*?\*\//g, '');
const tokens = clean.match(/"(?:\\.|[^"\\])*"|[{}()=;,]|[^\s{}()=;,]+/g);
let cursor = 0;
const take = expected => {
  const token = tokens[cursor++];
  if (expected) assert.equal(token, expected, `Expected ${expected} at token ${cursor}`);
  return token;
};
function value() {
  if (tokens[cursor] === '{') {
    take('{'); const object = {};
    while (tokens[cursor] !== '}') {
      assert(cursor < tokens.length, 'Unclosed dictionary');
      const key = atom(take()); take('=');
      assert(!Object.hasOwn(object, key), `Duplicate key ${key}`);
      object[key] = value(); take(';');
    }
    take('}'); return object;
  }
  if (tokens[cursor] === '(') {
    take('('); const array = [];
    while (tokens[cursor] !== ')') {
      assert(cursor < tokens.length, 'Unclosed array');
      array.push(value());
      if (tokens[cursor] === ',') take(',');
      else assert.equal(tokens[cursor], ')');
    }
    take(')'); return array;
  }
  return atom(take());
}
function atom(token) {
  assert(token !== undefined, 'Unexpected end');
  return token.startsWith('"') ? JSON.parse(token) : token;
}
const project = value();
assert.equal(cursor, tokens.length, 'Trailing project data');
const objects = project.objects;
assert.equal(objects[project.rootObject].isa, 'PBXProject');
for (const [key, object] of Object.entries(objects)) {
  assert.match(key, /^[0-9A-F]{24}$/);
  const visit = entry => {
    if (typeof entry === 'string' && /^[0-9A-F]{24}$/.test(entry)) assert(objects[entry], `Missing reference ${entry}`);
    else if (Array.isArray(entry)) entry.forEach(visit);
    else if (entry && typeof entry === 'object') Object.values(entry).forEach(visit);
  };
  visit(object);
}
const files = Object.values(objects).filter(o => o.isa === 'PBXFileReference' && o.sourceTree === 'SOURCE_ROOT');
for (const file of files) assert(fs.existsSync(path.join(root, file.path)), `Missing file: ${file.path}`);
const app = Object.values(objects).find(o => o.isa === 'PBXNativeTarget' && o.name === 'Hour');
const tests = Object.values(objects).find(o => o.isa === 'PBXNativeTarget' && o.name === 'HourTests');
const uiTests = Object.values(objects).find(o => o.isa === 'PBXNativeTarget' && o.name === 'HourUITests');
assert(app && tests && uiTests);
const compiled = target => target.buildPhases.map(id => objects[id]).filter(o => o.isa === 'PBXSourcesBuildPhase')
  .flatMap(o => o.files.map(id => objects[objects[id].fileRef].path));
function walk(dir) {
  return fs.readdirSync(path.join(root, dir), { withFileTypes: true }).flatMap(item => {
    const relative = `${dir}/${item.name}`;
    return item.isDirectory() ? walk(relative) : [relative];
  });
}
const swiftFiles = walk('Hour').filter(f => f.endsWith('.swift')).sort();
assert.deepEqual(compiled(app).sort(), swiftFiles, 'App source membership mismatch');
assert.deepEqual(compiled(tests).sort(), walk('HourTests').filter(f => f.endsWith('.swift')).sort());
assert.deepEqual(compiled(uiTests), ['HourUITests/HourUITests.swift']);
assert(tests.dependencies.some(id => objects[id].target === Object.keys(objects).find(id => objects[id] === app)));
for (const config of ['Debug', 'Release']) {
  const settingsFor = target => objects[objects[target.buildConfigurationList].buildConfigurations
    .find(id => objects[id].name === config)].buildSettings;
  assert.equal(settingsFor(app).GENERATE_INFOPLIST_FILE, 'YES');
  assert.equal(settingsFor(tests).TEST_HOST, '$(BUILT_PRODUCTS_DIR)/Hour.app/Hour');
  assert.equal(settingsFor(uiTests).TEST_TARGET_NAME, 'Hour');
  assert(!settingsFor(app).DEVELOPMENT_TEAM, 'Do not commit developer credentials');
}
const scheme = read('Hour.xcodeproj/xcshareddata/xcschemes/Hour.xcscheme');
const blueprintIDs = [...scheme.matchAll(/BlueprintIdentifier="([^"]+)"/g)].map(match => match[1]);
assert(blueprintIDs.length >= 4);
for (const id of blueprintIDs) assert.equal(objects[id].isa, 'PBXNativeTarget');
assert(scheme.includes('<TestableReference skipped="NO">'));
for (const file of walk('Hour/Assets.xcassets').filter(f => f.endsWith('.json'))) JSON.parse(read(file));
const icon = fs.readFileSync(path.join(root, 'Hour/Assets.xcassets/AppIcon.appiconset/AppIcon.png'));
assert.equal(icon.readUInt32BE(16), 1024);
assert.equal(icon.readUInt32BE(20), 1024);
assert.equal(icon[25], 2, 'Icon must use opaque RGB');
const testCount = walk('HourTests').filter(f => f.endsWith('.swift')).reduce((count,file) => count + [...read(file).matchAll(/func test\w+\(/g)].length, 0);
const uiTestCount = [...read('HourUITests/HourUITests.swift').matchAll(/func test\w+\(/g)].length;
assert(testCount >= 22); assert.equal(uiTestCount, 6);
assert(read('Package.swift').includes('sources: ["Models", "Storage"]'));
assert.equal(swiftFiles.filter(file => read(file).includes('@main')).length, 1);
const resources = app.buildPhases.map(id => objects[id]).filter(o => o.isa === 'PBXResourcesBuildPhase')
  .flatMap(o => o.files.map(id => objects[objects[id].fileRef].path));
assert(resources.includes('Hour/Resources/sample-garden.png'), 'Sample fixture missing from resources');
const sample = fs.readFileSync(path.join(root, 'Hour/Resources/sample-garden.png'));
assert.equal(sample.readUInt32BE(16), 800); assert.equal(sample.readUInt32BE(20), 600);
const settingsSource = read('Hour/Settings/SettingsView.swift');
for (const item of ['アカウント','招待','端末間同期','写真のバックアップ・復元','外部カレンダー連携','ウィジェット']) assert(settingsSource.includes('"'+item+'"'));
// A lightweight lexical check catches accidental unclosed Swift strings/comments/delimiters.
for (const file of [...swiftFiles, ...compiled(tests), ...compiled(uiTests), 'Package.swift']) {
  const s = read(file); const stack = []; let i = 0;
  while (i < s.length) {
    if (s.startsWith('//', i)) { const end = s.indexOf('\n',i); i = end < 0 ? s.length : end; continue; }
    if (s.startsWith('/*', i)) {
      let level = 1; i += 2;
      while (i < s.length && level) { if(s.startsWith('/*',i)){level++;i+=2;}else if(s.startsWith('*/',i)){level--;i+=2;}else i++; }
      assert.equal(level,0,`Unclosed Swift comment: ${file}`); continue;
    }
    if (s[i] === '"' || s.startsWith('#"',i)) {
      const raw=s[i]==='#', close=raw?'"#':'"'; i+=raw?2:1; let closed=false;
      while(i<s.length) { if(s.startsWith(close,i)){i+=close.length;closed=true;break;}if(!raw&&s[i]==='\\')i+=2;else i++; }
      assert(closed,`Unclosed Swift string: ${file}`); continue;
    }
    const c=s[i++];
    if('({['.includes(c))stack.push(c);
    else if(')}]'.includes(c))assert.equal(stack.pop(),'({['[')}]'.indexOf(c)],`Mismatched Swift delimiter: ${file}`);
  }
  assert.equal(stack.length,0,`Unclosed Swift delimiter: ${file}`);
}
console.log(`PASS: OpenStep project parsed; ${Object.keys(objects).length} objects and all references resolved.`);
console.log(`PASS: ${swiftFiles.length} app Swift sources; unit/UI test targets; Debug/Release settings; shared scheme.`);
console.log(`PASS: asset JSON, opaque 1024px icon, bundled sample image, six planned settings and Swift lexical structure.`);
console.log(`PASS: ${testCount} declared unit tests and ${uiTestCount} UI tests are included in their targets (not executed).`);
console.log('NOT RUN: Swift compilation, XCTest execution, Xcode build, simulator, signing or real device.');
