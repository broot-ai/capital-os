#!/usr/bin/env python3
"""
Генератор ios/CapitalOS.xcodeproj (Xcode 26, objectVersion 77, синхронизированные папки).

Цели:
  • CapitalOS          — приложение: папки CapitalOS/ + Shared/, пакет CapitalCore, встраивает расширение;
  • CapitalWidgets     — расширение WidgetKit: папки CapitalWidgets/ + Shared/;
  • CapitalOSDemo      — UI-тест «демо-тур»: проходит приложение как пользователь (для промо-записи в CI).
Папки синхронизированы: новые .swift-файлы подхватываются без правки проекта.
Подпись и идентификаторы — Config/Signing.xcconfig (APP_BUNDLE_ID).

Запуск: python3 scripts/generate-xcodeproj.py
"""
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "ios")
counter = [0]
ids = {}


def I(name):
    if name not in ids:
        counter[0] += 1
        ids[name] = "CA905000000000000000%04X" % counter[0]
    return ids[name]


def settings(d, indent=4):
    pad = "\t" * indent
    out = []
    for k, v in d.items():
        if isinstance(v, list):
            out.append(f"{pad}{k} = (")
            out += [f'{pad}\t"{x}",' for x in v]
            out.append(f"{pad});")
        else:
            out.append(f"{pad}{k} = {v};")
    return "\n".join(out)


PROJECT_COMMON = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "COPY_PHASE_STRIP": "NO",
    "CURRENT_PROJECT_VERSION": "2",
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "IPHONEOS_DEPLOYMENT_TARGET": "26.0",
    "MARKETING_VERSION": "1.1",
    "SDKROOT": "iphoneos",
    "SWIFT_VERSION": "5.0",
}
PROJECT_DEBUG = dict(PROJECT_COMMON, **{
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_TESTABILITY": "YES",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"],
    "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE",
    "ONLY_ACTIVE_ARCH": "YES",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": '"DEBUG $(inherited)"',
    "SWIFT_OPTIMIZATION_LEVEL": '"-Onone"',
})
PROJECT_RELEASE = dict(PROJECT_COMMON, **{
    "DEBUG_INFORMATION_FORMAT": '"dwarf-with-dsym"',
    "ENABLE_NS_ASSERTIONS": "NO",
    "MTL_ENABLE_DEBUG_INFO": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
    "VALIDATE_PRODUCT": "YES",
})
APP = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_ENTITLEMENTS": "Config/CapitalOS.entitlements",
    "CODE_SIGN_STYLE": "Automatic",
    "DEVELOPMENT_TEAM": '""',
    "ENABLE_PREVIEWS": "YES",
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": '"Config/CapitalOS-Info.plist"',
    "INFOPLIST_KEY_CFBundleDisplayName": '"CAPITAL OS"',
    "INFOPLIST_KEY_ITSAppUsesNonExemptEncryption": "NO",
    "INFOPLIST_KEY_LSApplicationCategoryType": '"public.app-category.finance"',
    "INFOPLIST_KEY_NSCameraUsageDescription": '"Камера нужна сканеру операций: он распознаёт суммы на экране, чеке или выписке прямо на iPhone."',
    "INFOPLIST_KEY_NSFaceIDUsageDescription": '"CAPITAL OS использует Face ID, чтобы защитить ваши финансовые данные."',
    "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
    "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES",
    "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad": '"UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight"',
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone": "UIInterfaceOrientationPortrait",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
    "PRODUCT_BUNDLE_IDENTIFIER": '"$(APP_BUNDLE_ID)"',
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SUPPORTED_PLATFORMS": '"iphoneos iphonesimulator"',
    "SUPPORTS_MACCATALYST": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "TARGETED_DEVICE_FAMILY": '"1,2"',
}
WIDGETS = {
    "CODE_SIGN_ENTITLEMENTS": "Config/Widgets.entitlements",
    "CODE_SIGN_STYLE": "Automatic",
    "DEVELOPMENT_TEAM": '""',
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": '"Config/Widgets-Info.plist"',
    "INFOPLIST_KEY_CFBundleDisplayName": '"CAPITAL OS"',
    "INFOPLIST_KEY_NSHumanReadableCopyright": '""',
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"],
    "PRODUCT_BUNDLE_IDENTIFIER": '"$(APP_BUNDLE_ID).widgets"',
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SKIP_INSTALL": "YES",
    "SUPPORTED_PLATFORMS": '"iphoneos iphonesimulator"',
    "SUPPORTS_MACCATALYST": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "TARGETED_DEVICE_FAMILY": '"1,2"',
}

DEMO = {
    "CODE_SIGN_STYLE": "Automatic",
    "DEVELOPMENT_TEAM": '""',
    "GENERATE_INFOPLIST_FILE": "YES",
    "PRODUCT_BUNDLE_IDENTIFIER": '"$(APP_BUNDLE_ID).demo"',
    "PRODUCT_NAME": '"$(TARGET_NAME)"',
    "SUPPORTED_PLATFORMS": '"iphoneos iphonesimulator"',
    "SUPPORTS_MACCATALYST": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "TARGETED_DEVICE_FAMILY": '"1,2"',
    "TEST_TARGET_NAME": "CapitalOS",
}


def sync_group(key, path):
    return f"""		{I(key)} /* {path} */ = {{
			isa = PBXFileSystemSynchronizedRootGroup;
			path = {path};
			sourceTree = "<group>";
		}};"""


def config(key, name, body, base=None):
    base_line = f"\n\t\t\tbaseConfigurationReference = {I('xcconfig')} /* Signing.xcconfig */;" if base else ""
    return f"""		{I(key)} /* {name} */ = {{
			isa = XCBuildConfiguration;{base_line}
			buildSettings = {{
{settings(body)}
			}};
			name = {name};
		}};"""


CONFIG_FILES = [
    ("xcconfig", "Signing.xcconfig", "text.xcconfig"),
    ("appplist", "CapitalOS-Info.plist", "text.plist.xml"),
    ("widgetplist", "Widgets-Info.plist", "text.plist.xml"),
    ("appent", "CapitalOS.entitlements", "text.plist.entitlements"),
    ("widgetent", "Widgets.entitlements", "text.plist.entitlements"),
]
file_refs = "\n".join(
    f"\t\t{I(k)} /* {n} */ = {{isa = PBXFileReference; lastKnownFileType = {t}; path = {n}; sourceTree = \"<group>\"; }};"
    for k, n, t in CONFIG_FILES)
config_children = "\n".join(f"\t\t\t\t{I(k)} /* {n} */," for k, n, _ in CONFIG_FILES)

P = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 77;
	objects = {{

/* Begin PBXBuildFile section */
		{I('bf_core')} /* CapitalCore in Frameworks */ = {{isa = PBXBuildFile; productRef = {I('dep_core')} /* CapitalCore */; }};
		{I('bf_embed')} /* CapitalWidgets.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {I('appex')} /* CapitalWidgets.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
		{I('proxy')} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {I('project')} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {I('t_widgets')};
			remoteInfo = CapitalWidgets;
		}};
		{I('proxy_demo')} /* PBXContainerItemProxy */ = {{
			isa = PBXContainerItemProxy;
			containerPortal = {I('project')} /* Project object */;
			proxyType = 1;
			remoteGlobalIDString = {I('t_app')};
			remoteInfo = CapitalOS;
		}};
/* End PBXContainerItemProxy section */

/* Begin PBXCopyFilesBuildPhase section */
		{I('embed')} /* Embed Foundation Extensions */ = {{
			isa = PBXCopyFilesBuildPhase;
			buildActionMask = 2147483647;
			dstPath = "";
			dstSubfolderSpec = 13;
			files = (
				{I('bf_embed')} /* CapitalWidgets.appex in Embed Foundation Extensions */,
			);
			name = "Embed Foundation Extensions";
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXFileReference section */
		{I('app')} /* CapitalOS.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = CapitalOS.app; sourceTree = BUILT_PRODUCTS_DIR; }};
		{I('appex')} /* CapitalWidgets.appex */ = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = CapitalWidgets.appex; sourceTree = BUILT_PRODUCTS_DIR; }};
		{I('xctest')} /* CapitalOSDemo.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = CapitalOSDemo.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};
{file_refs}
/* End PBXFileReference section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
{sync_group('g_app', 'CapitalOS')}
{sync_group('g_shared', 'Shared')}
{sync_group('g_widgets', 'CapitalWidgets')}
{sync_group('g_demo', 'CapitalOSDemo')}
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFrameworksBuildPhase section */
		{I('fw_app')} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{I('bf_core')} /* CapitalCore in Frameworks */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{I('fw_widgets')} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{I('fw_demo')} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{I('main')} = {{
			isa = PBXGroup;
			children = (
				{I('g_app')} /* CapitalOS */,
				{I('g_shared')} /* Shared */,
				{I('g_widgets')} /* CapitalWidgets */,
				{I('g_demo')} /* CapitalOSDemo */,
				{I('config')} /* Config */,
				{I('products')} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{I('config')} /* Config */ = {{
			isa = PBXGroup;
			children = (
{config_children}
			);
			path = Config;
			sourceTree = "<group>";
		}};
		{I('products')} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{I('app')} /* CapitalOS.app */,
				{I('appex')} /* CapitalWidgets.appex */,
				{I('xctest')} /* CapitalOSDemo.xctest */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{I('t_app')} /* CapitalOS */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {I('cl_app')} /* Build configuration list for PBXNativeTarget "CapitalOS" */;
			buildPhases = (
				{I('src_app')} /* Sources */,
				{I('fw_app')} /* Frameworks */,
				{I('res_app')} /* Resources */,
				{I('embed')} /* Embed Foundation Extensions */,
			);
			buildRules = (
			);
			dependencies = (
				{I('dep_widgets')} /* PBXTargetDependency */,
			);
			fileSystemSynchronizedGroups = (
				{I('g_app')} /* CapitalOS */,
				{I('g_shared')} /* Shared */,
			);
			name = CapitalOS;
			packageProductDependencies = (
				{I('dep_core')} /* CapitalCore */,
			);
			productName = CapitalOS;
			productReference = {I('app')} /* CapitalOS.app */;
			productType = "com.apple.product-type.application";
		}};
		{I('t_widgets')} /* CapitalWidgets */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {I('cl_widgets')} /* Build configuration list for PBXNativeTarget "CapitalWidgets" */;
			buildPhases = (
				{I('src_widgets')} /* Sources */,
				{I('fw_widgets')} /* Frameworks */,
				{I('res_widgets')} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			fileSystemSynchronizedGroups = (
				{I('g_widgets')} /* CapitalWidgets */,
				{I('g_shared')} /* Shared */,
			);
			name = CapitalWidgets;
			productName = CapitalWidgets;
			productReference = {I('appex')} /* CapitalWidgets.appex */;
			productType = "com.apple.product-type.app-extension";
		}};
		{I('t_demo')} /* CapitalOSDemo */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {I('cl_demo')} /* Build configuration list for PBXNativeTarget "CapitalOSDemo" */;
			buildPhases = (
				{I('src_demo')} /* Sources */,
				{I('fw_demo')} /* Frameworks */,
				{I('res_demo')} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
				{I('dep_demo')} /* PBXTargetDependency */,
			);
			fileSystemSynchronizedGroups = (
				{I('g_demo')} /* CapitalOSDemo */,
			);
			name = CapitalOSDemo;
			productName = CapitalOSDemo;
			productReference = {I('xctest')} /* CapitalOSDemo.xctest */;
			productType = "com.apple.product-type.bundle.ui-testing";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{I('project')} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 2600;
				LastUpgradeCheck = 2600;
				TargetAttributes = {{
					{I('t_app')} = {{
						CreatedOnToolsVersion = 26.0;
					}};
					{I('t_widgets')} = {{
						CreatedOnToolsVersion = 26.0;
					}};
					{I('t_demo')} = {{
						CreatedOnToolsVersion = 26.0;
						TestTargetID = {I('t_app')};
					}};
				}};
			}};
			buildConfigurationList = {I('cl_project')} /* Build configuration list for PBXProject "CapitalOS" */;
			developmentRegion = ru;
			hasScannedForEncodings = 0;
			knownRegions = (
				ru,
				en,
				Base,
			);
			mainGroup = {I('main')};
			minimizedProjectReferenceProxies = 1;
			packageReferences = (
				{I('pkg_core')} /* XCLocalSwiftPackageReference "CapitalCore" */,
			);
			preferredProjectObjectVersion = 77;
			productRefGroup = {I('products')} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{I('t_app')} /* CapitalOS */,
				{I('t_widgets')} /* CapitalWidgets */,
				{I('t_demo')} /* CapitalOSDemo */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{I('res_app')} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{I('res_widgets')} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{I('res_demo')} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{I('src_app')} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{I('src_widgets')} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{I('src_demo')} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
		{I('dep_widgets')} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {I('t_widgets')} /* CapitalWidgets */;
			targetProxy = {I('proxy')} /* PBXContainerItemProxy */;
		}};
		{I('dep_demo')} /* PBXTargetDependency */ = {{
			isa = PBXTargetDependency;
			target = {I('t_app')} /* CapitalOS */;
			targetProxy = {I('proxy_demo')} /* PBXContainerItemProxy */;
		}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
{config('c_project_debug', 'Debug', PROJECT_DEBUG, base=True)}
{config('c_project_release', 'Release', PROJECT_RELEASE, base=True)}
{config('c_app_debug', 'Debug', APP)}
{config('c_app_release', 'Release', APP)}
{config('c_widgets_debug', 'Debug', WIDGETS)}
{config('c_widgets_release', 'Release', WIDGETS)}
{config('c_demo_debug', 'Debug', DEMO)}
{config('c_demo_release', 'Release', DEMO)}
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{I('cl_project')} /* Build configuration list for PBXProject "CapitalOS" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{I('c_project_debug')} /* Debug */,
				{I('c_project_release')} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{I('cl_app')} /* Build configuration list for PBXNativeTarget "CapitalOS" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{I('c_app_debug')} /* Debug */,
				{I('c_app_release')} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{I('cl_widgets')} /* Build configuration list for PBXNativeTarget "CapitalWidgets" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{I('c_widgets_debug')} /* Debug */,
				{I('c_widgets_release')} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{I('cl_demo')} /* Build configuration list for PBXNativeTarget "CapitalOSDemo" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{I('c_demo_debug')} /* Debug */,
				{I('c_demo_release')} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */

/* Begin XCLocalSwiftPackageReference section */
		{I('pkg_core')} /* XCLocalSwiftPackageReference "CapitalCore" */ = {{
			isa = XCLocalSwiftPackageReference;
			relativePath = CapitalCore;
		}};
/* End XCLocalSwiftPackageReference section */

/* Begin XCSwiftPackageProductDependency section */
		{I('dep_core')} /* CapitalCore */ = {{
			isa = XCSwiftPackageProductDependency;
			productName = CapitalCore;
		}};
/* End XCSwiftPackageProductDependency section */
	}};
	rootObject = {I('project')} /* Project object */;
}}
"""

with open(os.path.join(ROOT, "CapitalOS.xcodeproj", "project.pbxproj"), "w") as f:
    f.write(P)

ref = lambda t, name, product: (f'<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{I(t)}" '
                                f'BuildableName = "{product}" BlueprintName = "{name}" ReferencedContainer = "container:CapitalOS.xcodeproj"></BuildableReference>')
scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "2600" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            {ref('t_app', 'CapitalOS', 'CapitalOS.app')}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference skipped = "NO">
            {ref('t_demo', 'CapitalOSDemo', 'CapitalOSDemo.xctest')}
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {ref('t_app', 'CapitalOS', 'CapitalOS.app')}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {ref('t_app', 'CapitalOS', 'CapitalOS.app')}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
with open(os.path.join(ROOT, "CapitalOS.xcodeproj", "xcshareddata", "xcschemes", "CapitalOS.xcscheme"), "w") as f:
    f.write(scheme)
print("objects:", len(ids))
