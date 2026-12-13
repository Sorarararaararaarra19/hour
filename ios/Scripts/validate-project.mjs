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
assert(app && tests);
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
assert.deepEqual(compiled(tests), ['HourTests/HourCoreTests.swift']);
assert(tests.dependencies.some(id => objects[id].target === Object.keys(objects).find(id => objects[id] === app)));
for (const config of ['Debug', 'Release']) {
  const settingsFor = target => objects[objects[target.buildConfigurationList].buildConfigurations
    .find(id => objects[id].name === config)].buildSettings;
  assert.equal(settingsFor(app).GENERATE_INFOPLIST_FILE, 'YES');
  assert.equal(settingsFor(tests).TEST_HOST, '$(BUILT_PRODUCTS_DIR)/Hour.app/Hour');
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
const testCount = [...read('HourTests/HourCoreTests.swift').matchAll(/func test\w+\(/g)].length;
assert(testCount >= 15);
assert(read('Package.swift').includes('path: "Hour/Core"'));
assert.equal(swiftFiles.filter(file => read(file).includes('@main')).length, 1);
console.log(`PASS: OpenStep project parsed; ${Object.keys(objects).length} objects and all references resolved.`);
console.log(`PASS: ${swiftFiles.length} app Swift sources, test target, dependency, Debug/Release settings and shared scheme.`);
console.log(`PASS: asset JSON, opaque 1024px app icon and ${testCount} declared XCTest cases.`);
console.log('NOT RUN: Swift compilation, XCTest execution, Xcode build, simulator, signing or real device.');
