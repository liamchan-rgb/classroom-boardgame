#!/usr/bin/env python3
"""Regenerate the small checked-in Xcode project without XcodeGen/Homebrew."""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
objects = {}


def identifier(name):
    return hashlib.sha256(name.encode()).hexdigest()[:24].upper()


def add(label, isa, **fields):
    key = identifier(label)
    objects[key] = dict(isa=isa, **fields)
    return key


def encode(value, level=0):
    if isinstance(value, dict):
        body = "\n".join("\t" * (level + 1) + json.dumps(key) + " = " + encode(item, level + 1) + ";"
                         for key, item in value.items())
        return "{\n" + body + "\n" + "\t" * level + "}"
    if isinstance(value, list):
        return "(\n" + "".join("\t" * (level + 1) + encode(item, level + 1) + ",\n" for item in value) + "\t" * level + ")"
    return json.dumps(str(value), ensure_ascii=False)


sources = []
files = []
for name in ['App.swift', 'AutoChessCoordinator.swift', 'AutoChessBattleChoreographer.swift', 'AutoChessWorldMapView.swift', 'AutoChessSetupSheet.swift', 'AutoChessBookAndWheelViews.swift', 'AutoChessStageView.swift', 'ClassroomGlass.swift', 'ClassroomTools.swift', 'ClassroomTheme.swift', 'DeckRenderer.swift', 'DeckShapes.swift', 'DeckText.swift', 'DeckChart.swift', 'DeckPlayback.swift', 'Meadow/Game/EnvironmentShaders.swift', 'Meadow/Game/GaitReviewScene.swift', 'Meadow/Game/GaitTest.swift', 'Meadow/Game/GameScene.swift', 'Meadow/Game/HeroFrames.swift', 'Meadow/Game/JourneySimulation.swift', 'Meadow/Game/LivingWorld.swift', 'Meadow/Game/MeadowAmbientLife.swift', 'Meadow/Game/MeadowBattleActorView.swift', 'Meadow/Game/MeadowBattleDiceView.swift', 'Meadow/Game/MeadowBattleEncounter.swift', 'Meadow/Game/MeadowBattleLandscapeView.swift', 'Meadow/Game/MeadowBattleLayout.swift', 'Meadow/Game/MeadowBattlePlateProcessor.swift', 'Meadow/Game/MeadowBattlePreviewView.swift', 'Meadow/Game/MeadowBattleScenePresentation.swift', 'Meadow/Game/MeadowGPUDiagnostics.swift', 'Meadow/Game/MeadowLoader.swift', 'Meadow/Game/MeadowLoadingView.swift', 'Meadow/Game/MeadowPartyBattleView.swift', 'Meadow/Game/MeadowPartyStageView.swift', 'Meadow/Game/MeadowRoadMask.swift', 'Meadow/Game/MeadowShadowRenderer.swift', 'Meadow/Game/MeadowViewport.swift', 'Meadow/Game/ProjectedShadow.swift', 'Meadow/Game/SceneDefinition.swift', 'Meadow/Game/Trail.swift', 'Meadow/Game/TrailNetwork.swift', 'Meadow/Game/WalkCycle.swift', 'Meadow/GameViewController.swift', 'Meadow/ShadowLab/ShadowLabGeometry.swift', 'Meadow/ShadowLab/ShadowLabRenderer.swift', 'Meadow/ShadowLab/ShadowLabShaders.metal', 'Meadow/ShadowLab/ShadowLabViewController.swift', 'Meadow/UI/MeadowEncounterPreviewView.swift', 'Meadow/UI/MeadowInventoryViewController.swift', 'Meadow/UI/MeadowMapSettingsViewController.swift', 'Meadow/UI/ParchmentButton.swift', 'Meadow/Game/HeroBreathing.swift', 'Meadow/Game/MeadowBattleFormation.swift', 'Meadow/Game/MeadowBattleHitFeel.swift', 'Meadow/Game/MeadowBattleHitFeelPainter.swift', 'Meadow/Game/MeadowBattleNumber.swift', 'Meadow/Game/MeadowPostProcess.metal', 'Meadow/Game/MeadowPostProcess.swift', 'Meadow/Game/MeadowSkillAmbientLight.swift', 'Meadow/Game/MeadowSkillGPU.swift', 'Meadow/Game/MeadowSkillProcedural.swift', 'Meadow/Game/MeadowSkillProceduralPainter.swift', 'Meadow/Game/MeadowTargetMarkerView.swift', 'Meadow/Game/MeadowTurnOrderView.swift', 'Meadow/Game/MeadowPixelMarkers.swift', 'Meadow/Game/MeadowShapeSprite.swift', 'Meadow/UI/MeadowGainPopup.swift', 'Meadow/UI/MeadowGlass.swift', 'Meadow/UI/MeadowLotteryView.swift', 'Meadow/UI/MeadowPrizeWheel.swift', 'Meadow/UI/MeadowQuizCard.swift', 'Meadow/UI/MeadowQuizAnswerPanel.swift', 'Meadow/UI/MeadowItemIcon.swift', 'Meadow/UI/MeadowShopViewController.swift', 'MeadowClassroomFrameMirror.swift', 'MeadowPublicOutput.swift', 'MeadowTeacherCoordinator.swift', 'MeadowTeacherDashboard.swift', 'MeadowTeacherMapInput.swift', 'MeadowTeamConsole.swift', 'TeacherGMConsole.swift', 'TeacherArchiveConsole.swift', 'TeacherCharacterStudio.swift', 'TeacherHeirloomConsole.swift', 'TeacherSaveTransferConsole.swift', 'TeacherBookGrantBar.swift', 'QuizReportView.swift', 'ClassroomQuiz.swift', 'ClassroomLaser.swift', 'ClassroomNotesWords.swift', 'ClassroomDecks.swift', 'ClassroomCustomWheel.swift', 'ClassroomQuizPrompts.swift', 'ClassroomBankEditor.swift', 'ClassroomQuizRecords.swift', 'ClassroomMiniGames.swift', 'MonsterBrawlViews.swift', 'TeacherDropConsole.swift', 'TrialTowerViews.swift', 'ClassroomRosterLive.swift', 'MacDisplays.swift', 'TeacherSession.swift', 'Views.swift', 'PixelCharacters/PixelBaker.swift', 'PixelCharacters/PixelHero.swift', 'PixelCharacters/PixelCharacterLab.swift', 'Meadow/Game/MeadowPixelFX.swift', 'Voxel/VoxelModel.swift', 'Voxel/VoxelSculptedLibrary.swift', 'Voxel/VoxelProceduralAssets.swift', 'Voxel/VoxelShaders.metal', 'Voxel/VoxelLabRenderer.swift', 'Voxel/VoxelLabView.swift', 'Voxel/AutoChessVoxelWorldMap.swift', 'Voxel/AutoChessVoxelCombatStage.swift', 'Voxel/VoxelSpriteBaker.swift', 'Voxel/MiniGameVoxelStage.swift', 'Voxel/VoxelArtReviewBench.swift', 'Voxel/VoxelPainterlyCreatures.swift', 'Voxel/VoxelHybridGIPass.swift', 'Voxel/VoxelHybridGIShaders.metal', 'Voxel/VoxelBenchPathTracer.swift', 'Voxel/VoxelBenchPathTracer.metal']:
    ref = add("file:" + name, "PBXFileReference", lastKnownFileType="sourcecode.metal" if name.endswith(".metal") else "sourcecode.swift", path=name, sourceTree="<group>")
    files.append(ref)
    sources.append(add("build:" + name, "PBXBuildFile", fileRef=ref))
plist = add("info", "PBXFileReference", lastKnownFileType="text.plist.xml", path="Info.plist", sourceTree="<group>")
files.append(plist)
mac_plist = add("info-mac", "PBXFileReference", lastKnownFileType="text.plist.xml", path="Info-Mac.plist", sourceTree="<group>")
files.append(mac_plist)
resource_builds = []
for name in ("sample.pptx", "ThirdPartyNotices.txt", "design-tokens.json", "quiz-sample.txt", "quiz-prompt-rules.txt", "ecdict-classroom.tsv"):
    ref = add("resource:" + name, "PBXFileReference", lastKnownFileType="file", path="Resources/" + name, sourceTree="<group>")
    files.append(ref)
    resource_builds.append(add("build:" + name, "PBXBuildFile", fileRef=ref))
for name,kind in [("Assets.xcassets","folder.assetcatalog"),("SceneMap.json","text.json"),("hero-gait.json","text.json"),("custom-appearance.json","text.json"),("meadow-port-provenance.json","text.json"),("pixel-baker.js","sourcecode.javascript")]:
    ref = add("resource:"+name,"PBXFileReference",lastKnownFileType=kind,path="Resources/"+name,sourceTree="<group>")
    files.append(ref);resource_builds.append(add("build:"+name,"PBXBuildFile",fileRef=ref))
product = add("product", "PBXFileReference", explicitFileType="wrapper.application", includeInIndex="0", path="ClassroomProbe.app", sourceTree="BUILT_PRODUCTS_DIR")
app_group = add("app-group", "PBXGroup", children=files, path="ClassroomProbe", sourceTree="<group>")
products_group = add("products-group", "PBXGroup", children=[product], name="Products", sourceTree="<group>")
main_group = add("main-group", "PBXGroup", children=[app_group, products_group], sourceTree="<group>")
package = add("core-package", "XCLocalSwiftPackageReference", relativePath="Packages/ProbeCore")
package_product = add("core-product", "XCSwiftPackageProductDependency", package=package, productName="ClassroomProbeCore")
framework_build = add("build:core", "PBXBuildFile", productRef=package_product)
game_package = add("game-package", "XCLocalSwiftPackageReference", relativePath="Packages/GameCore")
game_product = add("game-product", "XCSwiftPackageProductDependency", package=game_package, productName="ClassroomGameCore")
game_framework = add("build:game", "PBXBuildFile", productRef=game_product)
extra_products=[];extra_frameworks=[]
for name in ["MeadowBattleSupport","MeadowWorldSupport","MeadowClassroomSupport"]:
    prod=add("product:"+name,"XCSwiftPackageProductDependency",package=game_package,productName=name)
    extra_products.append(prod);extra_frameworks.append(add("framework:"+name,"PBXBuildFile",productRef=prod))
source_phase = add("sources", "PBXSourcesBuildPhase", buildActionMask="2147483647", files=sources, runOnlyForDeploymentPostprocessing="0")
resource_phase = add("resources", "PBXResourcesBuildPhase", buildActionMask="2147483647", files=resource_builds, runOnlyForDeploymentPostprocessing="0")
framework_phase = add("frameworks", "PBXFrameworksBuildPhase", buildActionMask="2147483647", files=[framework_build, game_framework]+extra_frameworks, runOnlyForDeploymentPostprocessing="0")
project_configs = []
target_configs = []
for name in ("Debug", "Release"):
    project_settings = dict(ALWAYS_SEARCH_USER_PATHS="NO", CLANG_ENABLE_MODULES="YES", CLANG_ENABLE_OBJC_ARC="YES",
                            IPHONEOS_DEPLOYMENT_TARGET="17.5", SDKROOT="iphoneos", SWIFT_VERSION="5.0",
                            SWIFT_OPTIMIZATION_LEVEL="-Onone" if name == "Debug" else "-O",
                            DEBUG_INFORMATION_FORMAT="dwarf" if name == "Debug" else "dwarf-with-dsym",
                            ENABLE_TESTABILITY="YES" if name == "Debug" else "NO")
    if name == "Debug":
        project_settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = "DEBUG $(inherited)"
    project_configs.append(add("project:" + name, "XCBuildConfiguration", name=name, buildSettings=project_settings))
    target_settings = dict(PRODUCT_NAME="$(TARGET_NAME)", PRODUCT_BUNDLE_IDENTIFIER="org.personal.classroom.stage0",
                           INFOPLIST_FILE="ClassroomProbe/Info.plist", GENERATE_INFOPLIST_FILE="NO",
                           CODE_SIGN_STYLE="Manual", CODE_SIGNING_ALLOWED="NO", CODE_SIGNING_REQUIRED="NO",
                           TARGETED_DEVICE_FAMILY="2", SUPPORTED_PLATFORMS="iphoneos iphonesimulator macosx",
                           # Mac Catalyst: own Info.plist (multiple windows for the public output),
                           # same bundle ID, ad-hoc "Sign to Run Locally". iPad settings are unchanged.
                           SUPPORTS_MACCATALYST="YES", SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD="NO",
                           DERIVE_MACCATALYST_PRODUCT_BUNDLE_IDENTIFIER="NO",
                           **{"INFOPLIST_FILE[sdk=macosx*]":"ClassroomProbe/Info-Mac.plist",
                              "CODE_SIGNING_ALLOWED[sdk=macosx*]":"YES","CODE_SIGN_IDENTITY[sdk=macosx*]":"-"},
                           SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD="NO", SWIFT_EMIT_LOC_STRINGS="NO",
                           LD_RUNPATH_SEARCH_PATHS=["$(inherited)", "@executable_path/Frameworks"],
                           CURRENT_PROJECT_VERSION="48", MARKETING_VERSION="0.32.4", ASSETCATALOG_COMPILER_APPICON_NAME="AppIcon")
    target_configs.append(add("target:" + name, "XCBuildConfiguration", name=name, buildSettings=target_settings))
project_config_list = add("project-config-list", "XCConfigurationList", buildConfigurations=project_configs,
                          defaultConfigurationIsVisible="0", defaultConfigurationName="Release")
target_config_list = add("target-config-list", "XCConfigurationList", buildConfigurations=target_configs,
                         defaultConfigurationIsVisible="0", defaultConfigurationName="Release")
target = add("target", "PBXNativeTarget", name="ClassroomProbe", productName="ClassroomProbe", productReference=product,
             productType="com.apple.product-type.application", buildConfigurationList=target_config_list,
             buildPhases=[source_phase, framework_phase, resource_phase], buildRules=[], dependencies=[],
             packageProductDependencies=[package_product, game_product]+extra_products)
project = add("project", "PBXProject", attributes=dict(LastUpgradeCheck="2700", BuildIndependentTargetsInParallel="YES"),
              buildConfigurationList=project_config_list, compatibilityVersion="Xcode 14.0", developmentRegion="zh-Hans",
              hasScannedForEncodings="0", knownRegions=["zh-Hans", "en", "Base"], mainGroup=main_group,
              productRefGroup=products_group, projectDirPath="", projectRoot="", targets=[target], packageReferences=[package, game_package])
project_path = ROOT / "ClassroomProbe.xcodeproj"
(project_path / "project.pbxproj").write_text("// !$*UTF8*$!\n" + encode(dict(archiveVersion="1", classes={}, objectVersion="56",
                                                                            objects=objects, rootObject=project)) + "\n", encoding="utf-8")
scheme_dir = project_path / "xcshareddata" / "xcschemes"
scheme_dir.mkdir(parents=True, exist_ok=True)
(scheme_dir / "ClassroomProbe.xcscheme").write_text(f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2700" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries>
      <BuildActionEntry buildForTesting="NO" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
        <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="ClassroomProbe.app" BlueprintName="ClassroomProbe" ReferencedContainer="container:ClassroomProbe.xcodeproj"/>
      </BuildActionEntry>
    </BuildActionEntries>
  </BuildAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
    <BuildableProductRunnable runnableDebuggingMode="0">
      <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target}" BuildableName="ClassroomProbe.app" BlueprintName="ClassroomProbe" ReferencedContainer="container:ClassroomProbe.xcodeproj"/>
    </BuildableProductRunnable>
  </LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"/>
  <AnalyzeAction buildConfiguration="Debug"/>
  <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
''', encoding="utf-8")
print("Generated ClassroomProbe.xcodeproj and shared ClassroomProbe scheme.")
