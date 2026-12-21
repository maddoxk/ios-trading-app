#!/usr/bin/env python3
"""Generates TradingApp.xcodeproj/project.pbxproj and shared scheme deterministically."""

import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT_NAME = "TradingApp"
XCODEPROJ_DIR = ROOT / f"{PROJECT_NAME}.xcodeproj"


def make_id(key: str) -> str:
    return hashlib.md5(key.encode("utf-8")).hexdigest()[:24].upper()


def rel_path(path: Path) -> str:
    return path.relative_to(ROOT).as_posix()


def pbx_quote(value: str) -> str:
    if value and all(c.isalnum() or c in "_." for c in value):
        return value
    escaped = value.replace("\\", "\\\\").replace('"', '\\"')
    return f'"{escaped}"'


def main() -> None:
    XCODEPROJ_DIR.mkdir(parents=True, exist_ok=True)
    schemes_dir = XCODEPROJ_DIR / "xcshareddata" / "xcschemes"
    schemes_dir.mkdir(parents=True, exist_ok=True)

    pbx_file_refs = []
    pbx_build_files = []
    pbx_groups = []
    xc_version_groups = []

    app_sources = []
    app_resources = []
    unit_sources = []
    ui_sources = []

    def add_build_file(ref_id: str, name: str, bucket: list, is_product: bool = False) -> str:
        bf_id = make_id(f"bf:{name}:{ref_id}:{len(bucket)}")
        key = "productRef" if is_product else "fileRef"
        pbx_build_files.append(f"\t\t{bf_id} /* {name} */ = {{isa = PBXBuildFile; {key} = {ref_id} /* {name} */; }};")
        bucket.append((bf_id, name))
        return bf_id

    def scan_dir(directory: Path, target_bucket: list) -> list:
        children = []
        entries = sorted(directory.iterdir(), key=lambda p: (not p.is_dir(), p.name.lower()))
        for entry in entries:
            if entry.name.startswith("."):
                continue
            rpath = rel_path(entry)
            if entry.is_dir():
                if entry.name.endswith(".xcassets"):
                    ref_id = make_id(f"ref:{rpath}")
                    qname = pbx_quote(entry.name)
                    pbx_file_refs.append(
                        f"\t\t{ref_id} /* {entry.name} */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; name = {qname}; path = {qname}; sourceTree = \"<group>\"; }};"
                    )
                    add_build_file(ref_id, entry.name, app_resources)
                    children.append((ref_id, entry.name))
                elif entry.name.endswith(".icon"):
                    ref_id = make_id(f"ref:{rpath}")
                    pbx_file_refs.append(
                        f"\t\t{ref_id} /* {entry.name} */ = {{isa = PBXFileReference; lastKnownFileType = folder.iconcomposer.icon; path = {pbx_quote(entry.name)}; sourceTree = \"<group>\"; }};"
                    )
                    add_build_file(ref_id, entry.name, app_resources)
                    children.append((ref_id, entry.name))
                elif entry.name.endswith(".xcdatamodeld"):
                    model_dirs = sorted([d for d in entry.iterdir() if d.name.endswith(".xcdatamodel")])
                    vg_id = make_id(f"vg:{rpath}")
                    vg_children = []
                    current_id = None
                    for md in model_dirs:
                        md_id = make_id(f"ref:{rel_path(md)}")
                        qmd = pbx_quote(md.name)
                        pbx_file_refs.append(
                            f"\t\t{md_id} /* {md.name} */ = {{isa = PBXFileReference; lastKnownFileType = wrapper.xcdatamodel; path = {qmd}; sourceTree = \"<group>\"; }};"
                        )
                        vg_children.append((md_id, md.name))
                        current_id = md_id
                    vg_children_str = "\n".join(f"\t\t\t\t{cid} /* {cname} */," for cid, cname in vg_children)
                    current_line = f"\t\t\tcurrentVersion = {current_id} /* {model_dirs[-1].name} */;" if current_id else ""
                    xc_version_groups.append(
                        f"\t\t{vg_id} /* {entry.name} */ = {{\n"
                        f"\t\t\tisa = XCVersionGroup;\n"
                        f"\t\t\tchildren = (\n{vg_children_str}\n\t\t\t);\n"
                        f"{current_line}\n"
                        f"\t\t\tpath = {pbx_quote(entry.name)};\n"
                        f"\t\t\tsourceTree = \"<group>\";\n"
                        f"\t\t\tversionGroupType = wrapper.xcdatamodel;\n"
                        f"\t\t}};"
                    )
                    add_build_file(vg_id, entry.name, target_bucket)
                    children.append((vg_id, entry.name))
                else:
                    sub_children = scan_dir(entry, target_bucket)
                    if sub_children:
                        grp_id = make_id(f"grp:{rpath}")
                        sub_str = "\n".join(f"\t\t\t\t{cid} /* {cname} */," for cid, cname in sub_children)
                        pbx_groups.append(
                            f"\t\t{grp_id} /* {entry.name} */ = {{\n"
                            f"\t\t\tisa = PBXGroup;\n"
                            f"\t\t\tchildren = (\n{sub_str}\n\t\t\t);\n"
                            f"\t\t\tpath = {pbx_quote(entry.name)};\n"
                            f"\t\t\tsourceTree = \"<group>\";\n"
                            f"\t\t}};"
                        )
                        children.append((grp_id, entry.name))
            else:
                if entry.suffix == ".swift":
                    ref_id = make_id(f"ref:{rpath}")
                    pbx_file_refs.append(
                        f"\t\t{ref_id} /* {entry.name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {pbx_quote(entry.name)}; sourceTree = \"<group>\"; }};"
                    )
                    add_build_file(ref_id, entry.name, target_bucket)
                    children.append((ref_id, entry.name))
                elif entry.suffix == ".storyboard":
                    ref_id = make_id(f"ref:{rpath}")
                    pbx_file_refs.append(
                        f"\t\t{ref_id} /* {entry.name} */ = {{isa = PBXFileReference; lastKnownFileType = file.storyboard; path = {pbx_quote(entry.name)}; sourceTree = \"<group>\"; }};"
                    )
                    add_build_file(ref_id, entry.name, app_resources)
                    children.append((ref_id, entry.name))
                elif entry.name == "Info.plist":
                    ref_id = make_id(f"ref:{rpath}")
                    pbx_file_refs.append(
                        f"\t\t{ref_id} /* {entry.name} */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = {pbx_quote(entry.name)}; sourceTree = \"<group>\"; }};"
                    )
                    children.append((ref_id, entry.name))
        return children

    app_children = scan_dir(ROOT / "TradingApp", app_sources)
    unit_children = scan_dir(ROOT / "TradingAppTests", unit_sources)
    ui_children = scan_dir(ROOT / "TradingAppUITests", ui_sources)

    def make_top_group(name: str, children: list) -> str:
        gid = make_id(f"grp:{name}")
        c_str = "\n".join(f"\t\t\t\t{cid} /* {cname} */," for cid, cname in children)
        pbx_groups.append(
            f"\t\t{gid} /* {name} */ = {{\n"
            f"\t\t\tisa = PBXGroup;\n"
            f"\t\t\tchildren = (\n{c_str}\n\t\t\t);\n"
            f"\t\t\tpath = {name};\n"
            f"\t\t\tsourceTree = \"<group>\";\n"
            f"\t\t}};"
        )
        return gid

    app_grp_id = make_top_group("TradingApp", app_children)
    unit_grp_id = make_top_group("TradingAppTests", unit_children)
    ui_grp_id = make_top_group("TradingAppUITests", ui_children)

    # Products
    app_prod_id = make_id("prod:TradingApp.app")
    unit_prod_id = make_id("prod:TradingAppTests.xctest")
    ui_prod_id = make_id("prod:TradingAppUITests.xctest")
    pbx_file_refs.extend([
        f"\t\t{app_prod_id} /* TradingApp.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = TradingApp.app; sourceTree = BUILT_PRODUCTS_DIR; }};",
        f"\t\t{unit_prod_id} /* TradingAppTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = TradingAppTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};",
        f"\t\t{ui_prod_id} /* TradingAppUITests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = TradingAppUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};",
    ])

    products_grp_id = make_id("grp:Products")
    pbx_groups.append(
        f"\t\t{products_grp_id} /* Products */ = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{app_prod_id} /* TradingApp.app */,\n"
        f"\t\t\t\t{unit_prod_id} /* TradingAppTests.xctest */,\n"
        f"\t\t\t\t{ui_prod_id} /* TradingAppUITests.xctest */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = Products;\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};"
    )

    root_grp_id = make_id("grp:ROOT")
    pbx_groups.append(
        f"\t\t{root_grp_id} = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{app_grp_id} /* TradingApp */,\n"
        f"\t\t\t\t{unit_grp_id} /* TradingAppTests */,\n"
        f"\t\t\t\t{ui_grp_id} /* TradingAppUITests */,\n"
        f"\t\t\t\t{products_grp_id} /* Products */,\n"
        f"\t\t\t);\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};"
    )

    # SPM Package: RxSwift 6
    rx_pkg_id = make_id("pkg:RxSwift")
    app_pkg_products = []
    app_fw_files = []
    for pname in ["RxSwift", "RxCocoa", "RxRelay"]:
        pid = make_id(f"pkgprod:app:{pname}")
        app_pkg_products.append((pid, pname))
        add_build_file(pid, pname, app_fw_files, is_product=True)

    unit_pkg_products = []
    unit_fw_files = []
    for pname in ["RxSwift", "RxCocoa", "RxRelay", "RxTest", "RxBlocking"]:
        pid = make_id(f"pkgprod:unit:{pname}")
        unit_pkg_products.append((pid, pname))
        add_build_file(pid, pname, unit_fw_files, is_product=True)

    pkg_product_deps_section = []
    for pid, pname in app_pkg_products + unit_pkg_products:
        pkg_product_deps_section.append(
            f"\t\t{pid} /* {pname} */ = {{\n"
            f"\t\t\tisa = XCSwiftPackageProductDependency;\n"
            f"\t\t\tpackage = {rx_pkg_id} /* XCRemoteSwiftPackageReference \"RxSwift\" */;\n"
            f"\t\t\tproductName = {pname};\n"
            f"\t\t}};"
        )

    # Target IDs
    app_target_id = make_id("target:TradingApp")
    unit_target_id = make_id("target:TradingAppTests")
    ui_target_id = make_id("target:TradingAppUITests")
    project_id = make_id("project:TradingApp")

    # Build phases
    app_src_phase = make_id("phase:app:sources")
    app_fw_phase = make_id("phase:app:frameworks")
    app_res_phase = make_id("phase:app:resources")

    unit_src_phase = make_id("phase:unit:sources")
    unit_fw_phase = make_id("phase:unit:frameworks")
    unit_res_phase = make_id("phase:unit:resources")

    ui_src_phase = make_id("phase:ui:sources")
    ui_fw_phase = make_id("phase:ui:frameworks")
    ui_res_phase = make_id("phase:ui:resources")

    def format_files(bucket):
        return "\n".join(f"\t\t\t\t{bf_id} /* {name} */," for bf_id, name in bucket)

    # Target dependencies
    unit_dep_proxy = make_id("proxy:unit->app")
    unit_dep_id = make_id("dep:unit->app")
    ui_dep_proxy = make_id("proxy:ui->app")
    ui_dep_id = make_id("dep:ui->app")

    # Build configurations
    proj_dbg = make_id("cfg:proj:Debug")
    proj_rel = make_id("cfg:proj:Release")
    proj_cfg_list = make_id("cfglist:proj")

    app_dbg = make_id("cfg:app:Debug")
    app_rel = make_id("cfg:app:Release")
    app_cfg_list = make_id("cfglist:app")

    unit_dbg = make_id("cfg:unit:Debug")
    unit_rel = make_id("cfg:unit:Release")
    unit_cfg_list = make_id("cfglist:unit")

    ui_dbg = make_id("cfg:ui:Debug")
    ui_rel = make_id("cfg:ui:Release")
    ui_cfg_list = make_id("cfglist:ui")

    pbxproj = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{chr(10).join(pbx_build_files)}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
\t\t{unit_dep_proxy} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {project_id} /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {app_target_id};
\t\t\tremoteInfo = TradingApp;
\t\t}};
\t\t{ui_dep_proxy} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {project_id} /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {app_target_id};
\t\t\tremoteInfo = TradingApp;
\t\t}};
/* End PBXContainerItemProxy section */

/* Begin PBXFileReference section */
{chr(10).join(pbx_file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{app_fw_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{format_files(app_fw_files)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{unit_fw_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{format_files(unit_fw_files)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{ui_fw_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
{chr(10).join(pbx_groups)}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{app_target_id} /* TradingApp */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {app_cfg_list} /* Build configuration list for PBXNativeTarget "TradingApp" */;
\t\t\tbuildPhases = (
\t\t\t\t{app_src_phase} /* Sources */,
\t\t\t\t{app_fw_phase} /* Frameworks */,
\t\t\t\t{app_res_phase} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = TradingApp;
\t\t\tpackageProductDependencies = (
{chr(10).join(f"\t\t\t\t{pid} /* {pname} */," for pid, pname in app_pkg_products)}
\t\t\t);
\t\t\tproductName = TradingApp;
\t\t\tproductReference = {app_prod_id} /* TradingApp.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
\t\t{unit_target_id} /* TradingAppTests */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {unit_cfg_list} /* Build configuration list for PBXNativeTarget "TradingAppTests" */;
\t\t\tbuildPhases = (
\t\t\t\t{unit_src_phase} /* Sources */,
\t\t\t\t{unit_fw_phase} /* Frameworks */,
\t\t\t\t{unit_res_phase} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t{unit_dep_id} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = TradingAppTests;
\t\t\tpackageProductDependencies = (
{chr(10).join(f"\t\t\t\t{pid} /* {pname} */," for pid, pname in unit_pkg_products)}
\t\t\t);
\t\t\tproductName = TradingAppTests;
\t\t\tproductReference = {unit_prod_id} /* TradingAppTests.xctest */;
\t\t\tproductType = "com.apple.product-type.bundle.unit-test";
\t\t}};
\t\t{ui_target_id} /* TradingAppUITests */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {ui_cfg_list} /* Build configuration list for PBXNativeTarget "TradingAppUITests" */;
\t\t\tbuildPhases = (
\t\t\t\t{ui_src_phase} /* Sources */,
\t\t\t\t{ui_fw_phase} /* Frameworks */,
\t\t\t\t{ui_res_phase} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t{ui_dep_id} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = TradingAppUITests;
\t\t\tproductName = TradingAppUITests;
\t\t\tproductReference = {ui_prod_id} /* TradingAppUITests.xctest */;
\t\t\tproductType = "com.apple.product-type.bundle.ui-testing";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{project_id} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1540;
\t\t\t\tLastUpgradeCheck = 1540;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{app_target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 15.4;
\t\t\t\t\t}};
\t\t\t\t\t{unit_target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 15.4;
\t\t\t\t\t\tTestTargetID = {app_target_id};
\t\t\t\t\t}};
\t\t\t\t\t{ui_target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 15.4;
\t\t\t\t\t\tTestTargetID = {app_target_id};
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {proj_cfg_list} /* Build configuration list for PBXProject "TradingApp" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {root_grp_id};
\t\t\tpackageReferences = (
\t\t\t\t{rx_pkg_id} /* XCRemoteSwiftPackageReference "RxSwift" */,
\t\t\t);
\t\t\tproductRefGroup = {products_grp_id} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{app_target_id} /* TradingApp */,
\t\t\t\t{unit_target_id} /* TradingAppTests */,
\t\t\t\t{ui_target_id} /* TradingAppUITests */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t{app_res_phase} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{format_files(app_resources)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{unit_res_phase} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{ui_res_phase} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{app_src_phase} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{format_files(app_sources)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{unit_src_phase} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{format_files(unit_sources)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{ui_src_phase} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{format_files(ui_sources)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
\t\t{unit_dep_id} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = {app_target_id} /* TradingApp */;
\t\t\ttargetProxy = {unit_dep_proxy} /* PBXContainerItemProxy */;
\t\t}};
\t\t{ui_dep_id} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = {app_target_id} /* TradingApp */;
\t\t\ttargetProxy = {ui_dep_proxy} /* PBXContainerItemProxy */;
\t\t}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
\t\t{proj_dbg} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ANALYZER_NONNULL = YES;
\t\t\t\tCLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tENABLE_TESTABILITY = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tGCC_DYNAMIC_NO_PIC = NO;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;
\t\t\t\tGCC_PREPROCESSOR_DEFINITIONS = (
\t\t\t\t\t"DEBUG=1",
\t\t\t\t\t"$(inherited)",
\t\t\t\t);
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{proj_rel} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ANALYZER_NONNULL = YES;
\t\t\t\tCLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
\t\t\t\tENABLE_NS_ASSERTIONS = NO;
\t\t\t\tENABLE_STRICT_OBJC_MSGSEND = YES;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t\tVALIDATE_PRODUCT = YES;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{app_dbg} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = TradingApp/App/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.tradingapp.TradingApp;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tSUPPORTS_MACCATALYST = NO;
\t\t\t\tSUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = NO;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{app_rel} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = TradingApp/App/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.tradingapp.TradingApp;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tSUPPORTS_MACCATALYST = NO;
\t\t\t\tSUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD = NO;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{unit_dbg} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tBUNDLE_LOADER = "$(TEST_HOST)";
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t\t"@loader_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.tradingapp.TradingAppTests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/TradingApp.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/TradingApp";
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{unit_rel} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tBUNDLE_LOADER = "$(TEST_HOST)";
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t\t"@loader_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.tradingapp.TradingAppTests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/TradingApp.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/TradingApp";
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{ui_dbg} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t\t"@loader_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.tradingapp.TradingAppUITests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t\tTEST_TARGET_NAME = TradingApp;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{ui_rel} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t\t"@loader_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.tradingapp.TradingAppUITests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t\tTEST_TARGET_NAME = TradingApp;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{proj_cfg_list} /* Build configuration list for PBXProject "TradingApp" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{proj_dbg} /* Debug */,
\t\t\t\t{proj_rel} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{app_cfg_list} /* Build configuration list for PBXNativeTarget "TradingApp" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{app_dbg} /* Debug */,
\t\t\t\t{app_rel} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{unit_cfg_list} /* Build configuration list for PBXNativeTarget "TradingAppTests" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{unit_dbg} /* Debug */,
\t\t\t\t{unit_rel} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{ui_cfg_list} /* Build configuration list for PBXNativeTarget "TradingAppUITests" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{ui_dbg} /* Debug */,
\t\t\t\t{ui_rel} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */

/* Begin XCVersionGroup section */
{chr(10).join(xc_version_groups)}
/* End XCVersionGroup section */

/* Begin XCRemoteSwiftPackageReference section */
\t\t{rx_pkg_id} /* XCRemoteSwiftPackageReference "RxSwift" */ = {{
\t\t\tisa = XCRemoteSwiftPackageReference;
\t\t\trepositoryURL = "https://github.com/ReactiveX/RxSwift.git";
\t\t\trequirement = {{
\t\t\t\tkind = upToNextMajorVersion;
\t\t\t\tminimumVersion = 6.7.0;
\t\t\t}};
\t\t}};
/* End XCRemoteSwiftPackageReference section */

/* Begin XCSwiftPackageProductDependency section */
{chr(10).join(pkg_product_deps_section)}
/* End XCSwiftPackageProductDependency section */
\t}};
\trootObject = {project_id} /* Project object */;
}}
"""

    (XCODEPROJ_DIR / "project.pbxproj").write_text(pbxproj, encoding="utf-8")

    scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1540"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{app_target_id}"
               BuildableName = "TradingApp.app"
               BlueprintName = "TradingApp"
               ReferencedContainer = "container:TradingApp.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "NO">
      <Testables>
         <TestableReference
            skipped = "NO"
            parallelizable = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{unit_target_id}"
               BuildableName = "TradingAppTests.xctest"
               BlueprintName = "TradingAppTests"
               ReferencedContainer = "container:TradingApp.xcodeproj">
            </BuildableReference>
         </TestableReference>
         <TestableReference
            skipped = "NO"
            parallelizable = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ui_target_id}"
               BuildableName = "TradingAppUITests.xctest"
               BlueprintName = "TradingAppUITests"
               ReferencedContainer = "container:TradingApp.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target_id}"
            BuildableName = "TradingApp.app"
            BlueprintName = "TradingApp"
            ReferencedContainer = "container:TradingApp.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target_id}"
            BuildableName = "TradingApp.app"
            BlueprintName = "TradingApp"
            ReferencedContainer = "container:TradingApp.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
    (schemes_dir / "TradingApp.xcscheme").write_text(scheme, encoding="utf-8")
    print(f"Generated {XCODEPROJ_DIR}")


if __name__ == "__main__":
    main()
