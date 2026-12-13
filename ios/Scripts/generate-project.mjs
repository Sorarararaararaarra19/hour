import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import zlib from 'node:zlib';
import {fileURLToPath} from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const id = name => crypto.createHash('sha1').update(name).digest('hex').slice(0, 24).toUpperCase();
const objects = [];
const add = (name, body) => { objects.push(`${id(name)} = { ${body} };`); return id(name); };
const quote = value => JSON.stringify(value);
const list = names => `(${names.map(id).join(', ')})`;
function swiftFiles(dir) {
  return fs.readdirSync(path.join(root,dir),{withFileTypes:true}).flatMap(e=>e.isDirectory()?swiftFiles(dir+'/'+e.name):e.name.endsWith('.swift')?[dir+'/'+e.name]:[]).sort();
}
const sources = swiftFiles('Hour');
const unitSources = swiftFiles('HourTests');
const uiSources = swiftFiles('HourUITests');
for (const file of [...sources, ...unitSources, ...uiSources]) {
  add(file, `isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ${quote(file)}; sourceTree = SOURCE_ROOT;`);
  add('build:'+file, `isa = PBXBuildFile; fileRef = ${id(file)};`);
}
add('assets', 'isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Hour/Assets.xcassets; sourceTree = SOURCE_ROOT;');
add('assetsBuild', `isa = PBXBuildFile; fileRef = ${id('assets')};`);
add('sample', 'isa = PBXFileReference; lastKnownFileType = image.png; path = Hour/Resources/sample-garden.png; sourceTree = SOURCE_ROOT;');
add('sampleBuild', `isa = PBXBuildFile; fileRef = ${id('sample')};`);
add('product', 'isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Hour.app; sourceTree = BUILT_PRODUCTS_DIR;');
add('testProduct', 'isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = HourTests.xctest; sourceTree = BUILT_PRODUCTS_DIR;');
add('uiProduct', 'isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = HourUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR;');
add('appGroup', `isa = PBXGroup; children = ${list([...sources, 'assets','sample'])}; name = Hour; sourceTree = "<group>";`);
add('testGroup', `isa = PBXGroup; children = ${list(unitSources)}; name = HourTests; sourceTree = "<group>";`);
add('uiGroup', `isa = PBXGroup; children = ${list(uiSources)}; name = HourUITests; sourceTree = "<group>";`);
add('products', `isa = PBXGroup; children = ${list(['product','testProduct','uiProduct'])}; name = Products; sourceTree = "<group>";`);
add('mainGroup', `isa = PBXGroup; children = ${list(['appGroup','testGroup','uiGroup','products'])}; sourceTree = "<group>";`);
add('sources', `isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ${list(sources.map(f=>'build:'+f))}; runOnlyForDeploymentPostprocessing = 0;`);
add('resources', `isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = ${list(['assetsBuild','sampleBuild'])}; runOnlyForDeploymentPostprocessing = 0;`);
add('frameworks', 'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;');
add('testSources', `isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ${list(unitSources.map(f=>'build:'+f))}; runOnlyForDeploymentPostprocessing = 0;`);
add('testResources', 'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;');
add('testFrameworks', 'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;');
add('uiSources', `isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = ${list(uiSources.map(f=>'build:'+f))}; runOnlyForDeploymentPostprocessing = 0;`);
add('uiResources', 'isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;');
add('uiFrameworks', 'isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0;');
add('proxy', `isa = PBXContainerItemProxy; containerPortal = ${id('project')}; proxyType = 1; remoteGlobalIDString = ${id('target')}; remoteInfo = Hour;`);
add('dependency', `isa = PBXTargetDependency; target = ${id('target')}; targetProxy = ${id('proxy')};`);
const settings = map => Object.entries(map).map(([key,value])=>`${quote(key)} = ${quote(value)};`).join('\n');
for (const config of ['Debug','Release']) {
  const debug = config === 'Debug';
  add('project'+config, `isa = XCBuildConfiguration; name = ${config}; buildSettings = { ${settings({
    ALWAYS_SEARCH_USER_PATHS:'NO', CLANG_ENABLE_MODULES:'YES', CLANG_ENABLE_OBJC_ARC:'YES',
    CLANG_WARN_DOCUMENTATION_COMMENTS:'YES', GCC_C_LANGUAGE_STANDARD:'gnu17',
    GCC_OPTIMIZATION_LEVEL:debug?'0':'s', IPHONEOS_DEPLOYMENT_TARGET:'17.0', SDKROOT:'iphoneos',
    SWIFT_VERSION:'5.0', SWIFT_OPTIMIZATION_LEVEL:debug?'-Onone':'-O',
    DEBUG_INFORMATION_FORMAT:debug?'dwarf':'dwarf-with-dsym',
    ENABLE_TESTABILITY:debug?'YES':'NO', ONLY_ACTIVE_ARCH:debug?'YES':'NO',
    SWIFT_ACTIVE_COMPILATION_CONDITIONS:debug?'DEBUG $(inherited)':'$(inherited)',
    SWIFT_COMPILATION_MODE:debug?'singlefile':'wholemodule'
  })} };`);
  add('app'+config, `isa = XCBuildConfiguration; name = ${config}; buildSettings = { ${settings({
    ASSETCATALOG_COMPILER_APPICON_NAME:'AppIcon', ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME:'AccentColor',
    CODE_SIGN_STYLE:'Automatic', CURRENT_PROJECT_VERSION:'1', MARKETING_VERSION:'0.1.0',
    GENERATE_INFOPLIST_FILE:'YES', INFOPLIST_KEY_CFBundleDisplayName:'hour',
    INFOPLIST_KEY_LSApplicationCategoryType:'public.app-category.productivity',
    INFOPLIST_KEY_UIApplicationSceneManifest_Generation:'YES', INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents:'YES',
    INFOPLIST_KEY_UILaunchScreen_Generation:'YES', INFOPLIST_KEY_UIUserInterfaceStyle:'Light',
    INFOPLIST_KEY_UISupportedInterfaceOrientations:'UIInterfaceOrientationPortrait',
    PRODUCT_BUNDLE_IDENTIFIER:'com.example.hour.prototype', PRODUCT_NAME:'$(TARGET_NAME)',
    SUPPORTED_PLATFORMS:'iphoneos iphonesimulator', SUPPORTS_MACCATALYST:'NO',
    TARGETED_DEVICE_FAMILY:'1', LD_RUNPATH_SEARCH_PATHS:'$(inherited) @executable_path/Frameworks',
    SWIFT_EMIT_LOC_STRINGS:'YES'
  })} };`);
  add('test'+config, `isa = XCBuildConfiguration; name = ${config}; buildSettings = { ${settings({
    CODE_SIGN_STYLE:'Automatic', GENERATE_INFOPLIST_FILE:'YES', PRODUCT_NAME:'$(TARGET_NAME)',
    PRODUCT_BUNDLE_IDENTIFIER:'com.example.hour.prototype.tests', TARGETED_DEVICE_FAMILY:'1',
    TEST_HOST:'$(BUILT_PRODUCTS_DIR)/Hour.app/Hour', BUNDLE_LOADER:'$(TEST_HOST)',
    LD_RUNPATH_SEARCH_PATHS:'$(inherited) @executable_path/Frameworks @loader_path/Frameworks'
  })} };`);
  add('ui'+config, `isa = XCBuildConfiguration; name = ${config}; buildSettings = { ${settings({
    CODE_SIGN_STYLE:'Automatic', GENERATE_INFOPLIST_FILE:'YES', PRODUCT_NAME:'$(TARGET_NAME)',
    PRODUCT_BUNDLE_IDENTIFIER:'com.example.hour.prototype.uitests', TARGETED_DEVICE_FAMILY:'1', TEST_TARGET_NAME:'Hour',
    LD_RUNPATH_SEARCH_PATHS:'$(inherited) @executable_path/Frameworks @loader_path/Frameworks'
  })} };`);
}
for(const kind of ['project','app','test','ui']) {
  add(kind+'Configs', `isa = XCConfigurationList; buildConfigurations = ${list([kind+'Debug',kind+'Release'])}; defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;`);
}
add('target', `isa = PBXNativeTarget; buildConfigurationList = ${id('appConfigs')}; buildPhases = ${list(['sources','frameworks','resources'])}; buildRules = (); dependencies = (); name = Hour; productName = Hour; productReference = ${id('product')}; productType = "com.apple.product-type.application";`);
add('testTarget', `isa = PBXNativeTarget; buildConfigurationList = ${id('testConfigs')}; buildPhases = ${list(['testSources','testFrameworks','testResources'])}; buildRules = (); dependencies = ${list(['dependency'])}; name = HourTests; productName = HourTests; productReference = ${id('testProduct')}; productType = "com.apple.product-type.bundle.unit-test";`);
add('uiTarget', `isa = PBXNativeTarget; buildConfigurationList = ${id('uiConfigs')}; buildPhases = ${list(['uiSources','uiFrameworks','uiResources'])}; buildRules = (); dependencies = ${list(['dependency'])}; name = HourUITests; productName = HourUITests; productReference = ${id('uiProduct')}; productType = "com.apple.product-type.bundle.ui-testing";`);
add('project', `isa = PBXProject; attributes = { BuildIndependentTargetsInParallel = YES; LastSwiftUpdateCheck = 1500; LastUpgradeCheck = 1500; TargetAttributes = { ${id('target')} = { CreatedOnToolsVersion = 15.0; }; ${id('testTarget')} = { CreatedOnToolsVersion = 15.0; TestTargetID = ${id('target')}; }; ${id('uiTarget')} = { CreatedOnToolsVersion = 15.0; TestTargetID = ${id('target')}; }; }; }; buildConfigurationList = ${id('projectConfigs')}; compatibilityVersion = "Xcode 14.0"; developmentRegion = ja; hasScannedForEncodings = 0; knownRegions = (ja, en, Base); mainGroup = ${id('mainGroup')}; productRefGroup = ${id('products')}; projectDirPath = ""; projectRoot = ""; targets = ${list(['target','testTarget','uiTarget'])};`);
function write(file, text) { const full = path.join(root,file); fs.mkdirSync(path.dirname(full),{recursive:true}); fs.writeFileSync(full,text); }
write('Hour.xcodeproj/project.pbxproj', `// !$*UTF8*$!\n{ archiveVersion = 1; classes = {}; objectVersion = 56; objects = {\n${objects.join('\n')}\n}; rootObject = ${id('project')}; }\n`);
write('Hour.xcodeproj/project.xcworkspace/contents.xcworkspacedata', '<?xml version="1.0" encoding="UTF-8"?>\n<Workspace version="1.0"><FileRef location="self:"></FileRef></Workspace>\n');
const ref = (name, product, target) => `<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="${id(target)}" BuildableName="${product}" BlueprintName="${name}" ReferencedContainer="container:Hour.xcodeproj"/>`;
write('Hour.xcodeproj/xcshareddata/xcschemes/Hour.xcscheme', `<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1500" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
    <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">${ref('Hour','Hour.app','target')}</BuildActionEntry>
    <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES">${ref('HourTests','HourTests.xctest','testTarget')}</BuildActionEntry>
    <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="YES">${ref('HourUITests','HourUITests.xctest','uiTarget')}</BuildActionEntry>
  </BuildActionEntries></BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES"><Testables><TestableReference skipped="NO">${ref('HourTests','HourTests.xctest','testTarget')}</TestableReference><TestableReference skipped="NO">${ref('HourUITests','HourUITests.xctest','uiTarget')}</TestableReference></Testables></TestAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES"><BuildableProductRunnable runnableDebuggingMode="0">${ref('Hour','Hour.app','target')}</BuildableProductRunnable></LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"><BuildableProductRunnable runnableDebuggingMode="0">${ref('Hour','Hour.app','target')}</BuildableProductRunnable></ProfileAction>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
`);
write('Hour/Assets.xcassets/Contents.json', JSON.stringify({info:{author:'xcode',version:1}},null,2)+'\n');
write('Hour/Assets.xcassets/AccentColor.colorset/Contents.json', JSON.stringify({colors:[{idiom:'universal',color:{'color-space':'srgb',components:{red:'0.192157',green:'0.282353',blue:'0.227451',alpha:'1.000'}}}],info:{author:'xcode',version:1}},null,2)+'\n');
// Code-drawn, opaque 1024px icon: forest background and a cream h.
const size=1024, raw=Buffer.alloc((size*3+1)*size);
for(let y=0;y<size;y++)for(let x=0;x<size;x++){
  const mark=(x>=286&&x<374&&y>=230&&y<794)||(x>=374&&x<650&&y>=428&&y<516)||(x>=650&&x<738&&y>=428&&y<794);
  const at=y*(size*3+1)+1+x*3;
  raw.set(mark?[247,246,241]:[49,72,58],at);
}
function crc32(data){let crc=0xffffffff;for(const b of data){crc^=b;for(let i=0;i<8;i++)crc=(crc>>>1)^((crc&1)?0xedb88320:0);}return (crc^0xffffffff)>>>0;}
function chunk(type,data){const name=Buffer.from(type),body=Buffer.concat([name,data]),len=Buffer.alloc(4),crc=Buffer.alloc(4);len.writeUInt32BE(data.length);crc.writeUInt32BE(crc32(body));return Buffer.concat([len,body,crc]);}
const ihdr=Buffer.alloc(13);ihdr.writeUInt32BE(size,0);ihdr.writeUInt32BE(size,4);ihdr[8]=8;ihdr[9]=2;
write('Hour/Assets.xcassets/AppIcon.appiconset/AppIcon.png',Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',ihdr),chunk('IDAT',zlib.deflateSync(raw)),chunk('IEND',Buffer.alloc(0))]));
write('Hour/Assets.xcassets/AppIcon.appiconset/Contents.json',JSON.stringify({images:[{filename:'AppIcon.png',idiom:'universal',platform:'ios',size:'1024x1024'}],info:{author:'xcode',version:1}},null,2)+'\n');
// Fictional garden illustration used only as a repeatable sample image fixture.
const w=800,h=600,garden=Buffer.alloc((w*3+1)*h);
for(let y=0;y<h;y++)for(let x=0;x<w;x++){
  let color=y<360?[232,238,228]:[165,205,176];
  if((x-640)**2+(y-115)**2<55**2)color=[234,208,128];
  if(x>210&&x<245&&y>250&&y<430)color=[117,76,54];
  if((x-225)**2+(y-220)**2<125**2)color=[82,117,94];
  if(y>445&&y<478&&x>355&&x<650)color=[155,105,75];
  if(y>478&&y<550&&((x>378&&x<393)||(x>610&&x<625)))color=[117,76,54];
  if(y>390&&y<435&&x>355&&x<650)color=[173,126,91];
  garden.set(color,y*(w*3+1)+1+x*3);
}
const gardenHeader=Buffer.from(ihdr);gardenHeader.writeUInt32BE(w,0);gardenHeader.writeUInt32BE(h,4);
write('Hour/Resources/sample-garden.png',Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',gardenHeader),chunk('IDAT',zlib.deflateSync(garden)),chunk('IEND',Buffer.alloc(0))]));
console.log('Generated Xcode app, unit-test target, shared scheme and asset catalog.');
