#!/usr/bin/env python3
"""Generate the checked-in Xcode project with only Python's standard library."""
import hashlib
import json
from pathlib import Path

root = Path(__file__).resolve().parent.parent
objects = {}

def uid(name):
    return hashlib.sha256(name.encode()).hexdigest()[:24].upper()

def add(key, isa, **properties):
    ident = uid(key)
    objects[ident] = {"isa": isa, **properties}
    return ident

def ref(path, kind="sourcecode.swift", source="<group>"):
    return add("file:" + path, "PBXFileReference", lastKnownFileType=kind, path=path, sourceTree=source)

base = ref("Configuration/Base.xcconfig", "text.xcconfig")
core = sorted(str(p.relative_to(root)) for p in (root / "Sources/GuardCore").glob("*.swift"))
product_ids = {}
target_ids = {}
for name, extension, kind in [("AntiClaude", ".app", "wrapper.application"),
                              ("AntiClaudeFilter", ".systemextension", "wrapper.system-extension"),
                              ("GuardBridge", "", "compiled.mach-o.executable")]:
    product_ids[name] = add("product:" + name, "PBXFileReference", explicitFileType=kind,
                            includeInIndex=0, path=name + extension, sourceTree="BUILT_PRODUCTS_DIR")
    target_ids[name] = uid("target:" + name)

all_files = [base]
for name, directory, product_type in [
    ("AntiClaude", "AntiClaude", "com.apple.product-type.application"),
    ("AntiClaudeFilter", "GuardExtension", "com.apple.product-type.system-extension"),
    ("GuardBridge", "GuardBridge", "com.apple.product-type.tool")
]:
    files = core + sorted(str(p.relative_to(root)) for p in (root / "Sources" / directory).glob("*.swift"))
    builds = []
    for path in files:
        file_id = ref(path)
        all_files.append(file_id)
        builds.append(add("source:" + name + path, "PBXBuildFile", fileRef=file_id))
    phases = [add("sources:" + name, "PBXSourcesBuildPhase", buildActionMask=2147483647,
                  files=builds, runOnlyForDeploymentPostprocessing=0),
              add("frameworks:" + name, "PBXFrameworksBuildPhase", buildActionMask=2147483647,
                  files=[], runOnlyForDeploymentPostprocessing=0)]
    dependencies = []
    if name == "AntiClaude":
        icon = ref("Assets/AppIcon.icns", "image.icns")
        all_files.append(icon)
        icon_build = add("resource:icon", "PBXBuildFile", fileRef=icon)
        phases.append(add("resources:" + name, "PBXResourcesBuildPhase", buildActionMask=2147483647,
                          files=[icon_build], runOnlyForDeploymentPostprocessing=0))
        for dependency, destination, path in [("AntiClaudeFilter", 16, "$(CONTENTS_FOLDER_PATH)/Library/SystemExtensions"),
                                               ("GuardBridge", 6, "")]:
            build = add("embed-file:" + dependency, "PBXBuildFile", fileRef=product_ids[dependency],
                        settings={"ATTRIBUTES": ["CodeSignOnCopy", "RemoveHeadersOnCopy"]})
            phases.append(add("embed:" + dependency, "PBXCopyFilesBuildPhase", buildActionMask=2147483647,
                              dstPath=path, dstSubfolderSpec=destination, files=[build],
                              name="Embed " + dependency, runOnlyForDeploymentPostprocessing=0))
            proxy = add("proxy:" + dependency, "PBXContainerItemProxy", containerPortal=uid("project"),
                        proxyType=1, remoteGlobalIDString=target_ids[dependency], remoteInfo=dependency)
            dependencies.append(add("dependency:" + dependency, "PBXTargetDependency",
                                    target=target_ids[dependency], targetProxy=proxy))
    configs = []
    for configuration in ["Debug", "Release"]:
        settings = {
            "PRODUCT_NAME": "$(TARGET_NAME)", "SDKROOT": "macosx",
            "SWIFT_OPTIMIZATION_LEVEL": "-Onone" if configuration == "Debug" else "-O",
            "SWIFT_COMPILATION_MODE": "singlefile" if configuration == "Debug" else "wholemodule",
            "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/../Frameworks"],
            "GENERATE_INFOPLIST_FILE": "NO", "SKIP_INSTALL": "NO" if name == "AntiClaude" else "YES",
        }
        if name == "AntiClaude":
            settings.update(PRODUCT_BUNDLE_IDENTIFIER="io.github.anticlaude.AntiClaude",
                            SWIFT_INCLUDE_PATHS=["$(inherited)", "$(SRCROOT)/Sources/CBoundHTTPS"],
                            INFOPLIST_FILE="Configuration/App-Info.plist", CODE_SIGN_ENTITLEMENTS="Configuration/App.entitlements")
        elif name == "AntiClaudeFilter":
            settings.update(PRODUCT_BUNDLE_IDENTIFIER="io.github.anticlaude.AntiClaude.Filter",
                            INFOPLIST_FILE="Configuration/Filter-Info.plist", CODE_SIGN_ENTITLEMENTS="Configuration/Filter.entitlements")
        else:
            settings.update(PRODUCT_BUNDLE_IDENTIFIER="io.github.anticlaude.AntiClaude.Bridge",
                            CREATE_INFOPLIST_SECTION_IN_BINARY="NO")
        configs.append(add("config:" + name + configuration, "XCBuildConfiguration", name=configuration,
                           baseConfigurationReference=base, buildSettings=settings))
    config_list = add("config-list:" + name, "XCConfigurationList", buildConfigurations=configs,
                      defaultConfigurationIsVisible=0, defaultConfigurationName="Release")
    add("target:" + name, "PBXNativeTarget", buildConfigurationList=config_list, buildPhases=phases,
        buildRules=[], dependencies=dependencies, name=name, productName=name,
        productReference=product_ids[name], productType=product_type)

for path in ["Configuration/App-Info.plist", "Configuration/Filter-Info.plist", "Configuration/App.entitlements", "Configuration/Filter.entitlements"]:
    all_files.append(ref(path, "text.plist.xml"))
products = add("products", "PBXGroup", children=list(product_ids.values()), name="Products", sourceTree="<group>")
main_group = add("group", "PBXGroup", children=list(dict.fromkeys(all_files)) + [products], sourceTree="<group>")
configs = [add("project-config:" + name, "XCBuildConfiguration", name=name,
               baseConfigurationReference=base, buildSettings={"CLANG_ENABLE_MODULES": "YES", "SWIFT_VERSION": "5.0"})
           for name in ["Debug", "Release"]]
config_list = add("project-config-list", "XCConfigurationList", buildConfigurations=configs,
                  defaultConfigurationIsVisible=0, defaultConfigurationName="Release")
add("project", "PBXProject", attributes={"LastUpgradeCheck": "1600", "BuildIndependentTargetsInParallel": "YES"},
    buildConfigurationList=config_list, compatibilityVersion="Xcode 14.0", developmentRegion="en",
    hasScannedForEncodings=0, knownRegions=["en", "Base"], mainGroup=main_group, productRefGroup=products,
    projectDirPath="", projectRoot="", targets=list(target_ids.values()))

def encode(value, depth=0):
    if isinstance(value, dict):
        return "{\n" + "".join("\t" * (depth + 1) + json.dumps(k) + " = " + encode(v, depth + 1) + ";\n" for k, v in value.items()) + "\t" * depth + "}"
    if isinstance(value, list):
        return "(" + ", ".join(encode(v, depth) for v in value) + ")"
    return str(value) if isinstance(value, int) else json.dumps(value)

project = root / "AntiClaude.xcodeproj"
project.mkdir(exist_ok=True)
(project / "project.pbxproj").write_text("// !$*UTF8*$!\n" + encode({"archiveVersion": 1, "classes": {}, "objectVersion": 56,
    "objects": objects, "rootObject": uid("project")}) + "\n")
scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.3">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES"><BuildActionEntries>
    <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
      <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_ids['AntiClaude']}" BuildableName="AntiClaude.app" BlueprintName="AntiClaude" ReferencedContainer="container:AntiClaude.xcodeproj"/>
    </BuildActionEntry>
  </BuildActionEntries></BuildAction>
  <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
    <BuildableProductRunnable runnableDebuggingMode="0"><BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{target_ids['AntiClaude']}" BuildableName="AntiClaude.app" BlueprintName="AntiClaude" ReferencedContainer="container:AntiClaude.xcodeproj"/></BuildableProductRunnable>
  </LaunchAction>
  <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES"/>
  <AnalyzeAction buildConfiguration="Debug"/><ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
'''
schemes = project / "xcshareddata/xcschemes"
schemes.mkdir(parents=True, exist_ok=True)
(schemes / "AntiClaude.xcscheme").write_text(scheme)
print(project)
