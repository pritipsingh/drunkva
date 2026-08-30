"""Generate Drunkva.xcodeproj from whatever is in Drunkva/.

Hand-editing a pbxproj is how weekends disappear, so the project file is a build
artifact here: add or move a Swift file, rerun this, open the project.

    python3 make_xcodeproj.py

Emits objectVersion 56, which Xcode 14 and newer all open without migrating.
"""

import hashlib
from pathlib import Path
from typing import Dict, List, Tuple

ROOT = Path(__file__).resolve().parent
SOURCE_DIR = ROOT / "Drunkva"
PROJECT = ROOT / "Drunkva.xcodeproj"

APP_NAME = "Drunkva"
BUNDLE_ID = "com.drunkva.app"
DEPLOYMENT_TARGET = "17.0"
SWIFT_VERSION = "5.0"
MARKETING_VERSION = "1.0"

# Files that are compiled versus copied into the bundle.
SOURCE_SUFFIXES = {".swift"}
RESOURCE_NAMES = {"Assets.xcassets"}
# Shown in the navigator but not in any build phase - Xcode consumes the
# Info.plist through INFOPLIST_FILE, not by copying it.
LISTED_SUFFIXES = {".plist"}


def uid(*parts: str) -> str:
    """Stable 24-character hex id, so regenerating does not churn the diff."""
    digest = hashlib.sha1("::".join(parts).encode()).hexdigest().upper()
    return digest[:24]


class Node:
    """One entry in the project navigator."""

    def __init__(self, path: Path, is_dir: bool):
        self.path = path
        self.is_dir = is_dir
        self.children: List["Node"] = []

    @property
    def rel(self) -> str:
        return str(self.path.relative_to(ROOT))

    @property
    def name(self) -> str:
        return self.path.name


def build_tree(directory: Path) -> Node:
    node = Node(directory, True)
    for child in sorted(directory.iterdir(), key=lambda p: (p.is_file(), p.name.lower())):
        if child.name.startswith("."):
            continue
        if child.name in RESOURCE_NAMES:
            node.children.append(Node(child, False))
        elif child.is_dir():
            node.children.append(build_tree(child))
        elif child.suffix in SOURCE_SUFFIXES or child.suffix in LISTED_SUFFIXES:
            node.children.append(Node(child, False))
    return node


def collect_files(node: Node) -> List[Node]:
    if not node.is_dir:
        return [node]
    found: List[Node] = []
    for child in node.children:
        found.extend(collect_files(child))
    return found


def file_type(node: Node) -> str:
    if node.name.endswith(".xcassets"):
        return "folder.assetcatalog"
    if node.path.suffix == ".plist":
        return "text.plist.xml"
    return "sourcecode.swift"


def render(tree: Node) -> str:
    files = collect_files(tree)
    sources = [f for f in files if f.path.suffix in SOURCE_SUFFIXES]
    resources = [f for f in files if f.name in RESOURCE_NAMES]

    file_refs: Dict[str, str] = {f.rel: uid("fileRef", f.rel) for f in files}
    build_files: Dict[str, str] = {f.rel: uid("buildFile", f.rel) for f in files}

    project_id = uid("project", APP_NAME)
    target_id = uid("target", APP_NAME)
    product_id = uid("product", APP_NAME)
    main_group = uid("group", "mainGroup")
    products_group = uid("group", "Products")
    sources_phase = uid("phase", "sources")
    resources_phase = uid("phase", "resources")
    frameworks_phase = uid("phase", "frameworks")
    project_config_list = uid("configList", "project")
    target_config_list = uid("configList", "target")

    lines: List[str] = []
    add = lines.append

    add("// !$*UTF8*$!")
    add("{")
    add("\tarchiveVersion = 1;")
    add("\tclasses = {")
    add("\t};")
    add("\tobjectVersion = 56;")
    add("\tobjects = {")

    # PBXBuildFile
    add("\n/* Begin PBXBuildFile section */")
    for node in sources + resources:
        add(
            f"\t\t{build_files[node.rel]} /* {node.name} in "
            f"{'Sources' if node in sources else 'Resources'} */ = {{isa = PBXBuildFile; "
            f"fileRef = {file_refs[node.rel]} /* {node.name} */; }};"
        )
    add("/* End PBXBuildFile section */")

    # PBXFileReference
    add("\n/* Begin PBXFileReference section */")
    add(
        f"\t\t{product_id} /* {APP_NAME}.app */ = {{isa = PBXFileReference; "
        f"explicitFileType = wrapper.application; includeInIndex = 0; "
        f'path = {APP_NAME}.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    for node in files:
        add(
            f"\t\t{file_refs[node.rel]} /* {node.name} */ = {{isa = PBXFileReference; "
            f"lastKnownFileType = {file_type(node)}; path = {node.name}; "
            f"sourceTree = \"<group>\"; }};"
        )
    add("/* End PBXFileReference section */")

    # PBXGroup
    add("\n/* Begin PBXGroup section */")

    def group_id(node: Node) -> str:
        return uid("group", node.rel)

    def emit_group(node: Node, name: str, gid: str, extra: List[Tuple[str, str]] = ()) -> None:
        add(f"\t\t{gid} /* {name} */ = {{")
        add("\t\t\tisa = PBXGroup;")
        add("\t\t\tchildren = (")
        for child in node.children if node else []:
            cid = group_id(child) if child.is_dir else file_refs[child.rel]
            add(f"\t\t\t\t{cid} /* {child.name} */,")
        for cid, cname in extra:
            add(f"\t\t\t\t{cid} /* {cname} */,")
        add("\t\t\t);")
        if node is not None and node.path != SOURCE_DIR.parent:
            add(f"\t\t\tpath = {name};")
        add("\t\t\tsourceTree = \"<group>\";")
        add("\t\t};")

    # Root group holds the app folder and the Products group.
    add(f"\t\t{main_group} = {{")
    add("\t\t\tisa = PBXGroup;")
    add("\t\t\tchildren = (")
    add(f"\t\t\t\t{group_id(tree)} /* {APP_NAME} */,")
    add(f"\t\t\t\t{products_group} /* Products */,")
    add("\t\t\t);")
    add("\t\t\tsourceTree = \"<group>\";")
    add("\t\t};")

    add(f"\t\t{products_group} /* Products */ = {{")
    add("\t\t\tisa = PBXGroup;")
    add("\t\t\tchildren = (")
    add(f"\t\t\t\t{product_id} /* {APP_NAME}.app */,")
    add("\t\t\t);")
    add("\t\t\tname = Products;")
    add("\t\t\tsourceTree = \"<group>\";")
    add("\t\t};")

    def walk_groups(node: Node) -> None:
        emit_group(node, node.name, group_id(node))
        for child in node.children:
            if child.is_dir:
                walk_groups(child)

    walk_groups(tree)
    add("/* End PBXGroup section */")

    # PBXNativeTarget
    add("\n/* Begin PBXNativeTarget section */")
    add(f"\t\t{target_id} /* {APP_NAME} */ = {{")
    add("\t\t\tisa = PBXNativeTarget;")
    add(f"\t\t\tbuildConfigurationList = {target_config_list};")
    add("\t\t\tbuildPhases = (")
    add(f"\t\t\t\t{sources_phase} /* Sources */,")
    add(f"\t\t\t\t{frameworks_phase} /* Frameworks */,")
    add(f"\t\t\t\t{resources_phase} /* Resources */,")
    add("\t\t\t);")
    add("\t\t\tbuildRules = (")
    add("\t\t\t);")
    add("\t\t\tdependencies = (")
    add("\t\t\t);")
    add(f"\t\t\tname = {APP_NAME};")
    add(f"\t\t\tproductName = {APP_NAME};")
    add(f"\t\t\tproductReference = {product_id} /* {APP_NAME}.app */;")
    add("\t\t\tproductType = \"com.apple.product-type.application\";")
    add("\t\t};")
    add("/* End PBXNativeTarget section */")

    # PBXProject
    add("\n/* Begin PBXProject section */")
    add(f"\t\t{project_id} /* Project object */ = {{")
    add("\t\t\tisa = PBXProject;")
    add("\t\t\tattributes = {")
    add("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
    add("\t\t\t\tLastSwiftUpdateCheck = 1520;")
    add("\t\t\t\tLastUpgradeCheck = 1520;")
    add("\t\t\t\tTargetAttributes = {")
    add(f"\t\t\t\t\t{target_id} = {{")
    add("\t\t\t\t\t\tCreatedOnToolsVersion = 15.2;")
    add("\t\t\t\t\t};")
    add("\t\t\t\t};")
    add("\t\t\t};")
    add(f"\t\t\tbuildConfigurationList = {project_config_list};")
    add("\t\t\tcompatibilityVersion = \"Xcode 14.0\";")
    add("\t\t\tdevelopmentRegion = en;")
    add("\t\t\thasScannedForEncodings = 0;")
    add("\t\t\tknownRegions = (")
    add("\t\t\t\ten,")
    add("\t\t\t\tBase,")
    add("\t\t\t);")
    add(f"\t\t\tmainGroup = {main_group};")
    add(f"\t\t\tproductRefGroup = {products_group} /* Products */;")
    add("\t\t\tprojectDirPath = \"\";")
    add("\t\t\tprojectRoot = \"\";")
    add("\t\t\ttargets = (")
    add(f"\t\t\t\t{target_id} /* {APP_NAME} */,")
    add("\t\t\t);")
    add("\t\t};")
    add("/* End PBXProject section */")

    # Build phases
    add("\n/* Begin PBXResourcesBuildPhase section */")
    add(f"\t\t{resources_phase} /* Resources */ = {{")
    add("\t\t\tisa = PBXResourcesBuildPhase;")
    add("\t\t\tbuildActionMask = 2147483647;")
    add("\t\t\tfiles = (")
    for node in resources:
        add(f"\t\t\t\t{build_files[node.rel]} /* {node.name} in Resources */,")
    add("\t\t\t);")
    add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    add("\t\t};")
    add("/* End PBXResourcesBuildPhase section */")

    add("\n/* Begin PBXSourcesBuildPhase section */")
    add(f"\t\t{sources_phase} /* Sources */ = {{")
    add("\t\t\tisa = PBXSourcesBuildPhase;")
    add("\t\t\tbuildActionMask = 2147483647;")
    add("\t\t\tfiles = (")
    for node in sources:
        add(f"\t\t\t\t{build_files[node.rel]} /* {node.name} in Sources */,")
    add("\t\t\t);")
    add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    add("\t\t};")
    add("/* End PBXSourcesBuildPhase section */")

    add("\n/* Begin PBXFrameworksBuildPhase section */")
    add(f"\t\t{frameworks_phase} /* Frameworks */ = {{")
    add("\t\t\tisa = PBXFrameworksBuildPhase;")
    add("\t\t\tbuildActionMask = 2147483647;")
    add("\t\t\tfiles = (")
    add("\t\t\t);")
    add("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    add("\t\t};")
    add("/* End PBXFrameworksBuildPhase section */")

    # Build configurations
    add("\n/* Begin XCBuildConfiguration section */")

    def project_settings(debug: bool) -> List[str]:
        common = [
            "ALWAYS_SEARCH_USER_PATHS = NO;",
            "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;",
            "CLANG_ENABLE_MODULES = YES;",
            "CLANG_ENABLE_OBJC_ARC = YES;",
            "COPY_PHASE_STRIP = NO;",
            "ENABLE_STRICT_OBJC_MSGSEND = YES;",
            "GCC_C_LANGUAGE_STANDARD = gnu17;",
            f"IPHONEOS_DEPLOYMENT_TARGET = {DEPLOYMENT_TARGET};",
            "MTL_FAST_MATH = YES;",
            "SDKROOT = iphoneos;",
            f"SWIFT_VERSION = {SWIFT_VERSION};",
        ]
        if debug:
            return common + [
                "DEBUG_INFORMATION_FORMAT = dwarf;",
                "ENABLE_TESTABILITY = YES;",
                "GCC_OPTIMIZATION_LEVEL = 0;",
                "GCC_PREPROCESSOR_DEFINITIONS = (\n\t\t\t\t\t\"DEBUG=1\",\n\t\t\t\t\t\"$(inherited)\",\n\t\t\t\t);",
                "MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;",
                "ONLY_ACTIVE_ARCH = YES;",
                "SWIFT_ACTIVE_COMPILATION_CONDITIONS = \"DEBUG $(inherited)\";",
                "SWIFT_OPTIMIZATION_LEVEL = \"-Onone\";",
            ]
        return common + [
            "DEBUG_INFORMATION_FORMAT = \"dwarf-with-dsym\";",
            "ENABLE_NS_ASSERTIONS = NO;",
            "MTL_ENABLE_DEBUG_INFO = NO;",
            "SWIFT_COMPILATION_MODE = wholemodule;",
            "VALIDATE_PRODUCT = YES;",
        ]

    def target_settings(debug: bool) -> List[str]:
        return [
            "ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;",
            "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;",
            "CODE_SIGN_STYLE = Automatic;",
            "CURRENT_PROJECT_VERSION = 1;",
            "DEVELOPMENT_ASSET_PATHS = \"\";",
            "ENABLE_PREVIEWS = YES;",
            "GENERATE_INFOPLIST_FILE = NO;",
            # A real Info.plist, because App Transport Security needs a dictionary
            # and there is no INFOPLIST_KEY_ shorthand for one.
            "INFOPLIST_FILE = Drunkva/Info.plist;",
            "LD_RUNPATH_SEARCH_PATHS = (\n\t\t\t\t\t\"$(inherited)\",\n\t\t\t\t\t\"@executable_path/Frameworks\",\n\t\t\t\t);",
            f"MARKETING_VERSION = {MARKETING_VERSION};",
            f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};",
            "PRODUCT_NAME = \"$(TARGET_NAME)\";",
            "SWIFT_EMIT_LOC_STRINGS = YES;",
            "TARGETED_DEVICE_FAMILY = \"1,2\";",
        ]

    configs = [
        (uid("config", "projectDebug"), "Debug", project_settings(True)),
        (uid("config", "projectRelease"), "Release", project_settings(False)),
        (uid("config", "targetDebug"), "Debug", target_settings(True)),
        (uid("config", "targetRelease"), "Release", target_settings(False)),
    ]
    for config_id, name, settings in configs:
        add(f"\t\t{config_id} /* {name} */ = {{")
        add("\t\t\tisa = XCBuildConfiguration;")
        add("\t\t\tbuildSettings = {")
        for setting in settings:
            add(f"\t\t\t\t{setting}")
        add("\t\t\t};")
        add(f"\t\t\tname = {name};")
        add("\t\t};")
    add("/* End XCBuildConfiguration section */")

    add("\n/* Begin XCConfigurationList section */")
    for list_id, label, ids in [
        (project_config_list, "PBXProject", (configs[0][0], configs[1][0])),
        (target_config_list, "PBXNativeTarget", (configs[2][0], configs[3][0])),
    ]:
        add(f"\t\t{list_id} /* Build configuration list for {label} */ = {{")
        add("\t\t\tisa = XCConfigurationList;")
        add("\t\t\tbuildConfigurations = (")
        add(f"\t\t\t\t{ids[0]} /* Debug */,")
        add(f"\t\t\t\t{ids[1]} /* Release */,")
        add("\t\t\t);")
        add("\t\t\tdefaultConfigurationIsVisible = 0;")
        add("\t\t\tdefaultConfigurationName = Release;")
        add("\t\t};")
    add("/* End XCConfigurationList section */")

    add("\t};")
    add(f"\trootObject = {project_id} /* Project object */;")
    add("}")
    return "\n".join(lines) + "\n"


SCHEME = """<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1520" version="1.7">
   <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
            <BuildableReference
               BuildableIdentifier="primary"
               BlueprintIdentifier="{target_id}"
               BuildableName="{app}.app"
               BlueprintName="{app}"
               ReferencedContainer="container:{app}.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
      <Testables>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" debugServiceExtension="internal" allowLocationSimulation="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">
         <BuildableReference
            BuildableIdentifier="primary"
            BlueprintIdentifier="{target_id}"
            BuildableName="{app}.app"
            BlueprintName="{app}"
            ReferencedContainer="container:{app}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration="Release" shouldUseLaunchSchemeArgsEnv="YES" savedToolIdentifier="" useCustomWorkingDirectory="NO" debugDocumentVersioning="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">
         <BuildableReference
            BuildableIdentifier="primary"
            BlueprintIdentifier="{target_id}"
            BuildableName="{app}.app"
            BlueprintName="{app}"
            ReferencedContainer="container:{app}.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration="Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES">
   </ArchiveAction>
</Scheme>
"""


def main() -> None:
    tree = build_tree(SOURCE_DIR)
    PROJECT.mkdir(parents=True, exist_ok=True)
    (PROJECT / "project.pbxproj").write_text(render(tree))

    schemes = PROJECT / "xcshareddata" / "xcschemes"
    schemes.mkdir(parents=True, exist_ok=True)
    (schemes / f"{APP_NAME}.xcscheme").write_text(
        SCHEME.format(target_id=uid("target", APP_NAME), app=APP_NAME)
    )

    workspace = PROJECT / "project.xcworkspace"
    workspace.mkdir(parents=True, exist_ok=True)
    (workspace / "contents.xcworkspacedata").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<Workspace version="1.0">\n'
        '   <FileRef location="self:">\n'
        "   </FileRef>\n"
        "</Workspace>\n"
    )

    count = len(collect_files(tree))
    print(f"Wrote {PROJECT} with {count} files")


if __name__ == "__main__":
    main()
