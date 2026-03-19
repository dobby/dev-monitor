#!/usr/bin/env ruby

require "pathname"
require "xcodeproj"

ROOT = Pathname.new(__dir__).join("..").expand_path
PROJECT_NAME = "DevMonitor"
PROJECT_PATH = ROOT.join("#{PROJECT_NAME}.xcodeproj")

def configure_common_settings(
  config,
  bundle_id: nil,
  product_name: nil,
  is_framework: false,
  is_test_bundle: false,
  only_active_arch: true
)
  config.build_settings["MACOSX_DEPLOYMENT_TARGET"] = "14.0"
  config.build_settings["SWIFT_VERSION"] = "6.0"
  config.build_settings["CODE_SIGNING_ALLOWED"] = "NO"
  config.build_settings["CODE_SIGNING_REQUIRED"] = "NO"
  config.build_settings["ENABLE_HARDENED_RUNTIME"] = "NO"
  config.build_settings["ONLY_ACTIVE_ARCH"] = only_active_arch ? "YES" : "NO"
  config.build_settings["DISABLE_MANUAL_TARGET_ORDER_BUILD_WARNING"] = "YES"
  config.build_settings["SUPPORTED_PLATFORMS"] = "macosx"
  config.build_settings["ASSETCATALOG_COMPILER_APPICON_NAME"] = ""

  if bundle_id
    config.build_settings["PRODUCT_BUNDLE_IDENTIFIER"] = bundle_id
  end

  if product_name
    config.build_settings["PRODUCT_NAME"] = product_name
  end

  if is_framework || is_test_bundle
    config.build_settings["DEFINES_MODULE"] = "YES"
    config.build_settings["SKIP_INSTALL"] = "YES"
  end

  if is_framework
    config.build_settings["GENERATE_INFOPLIST_FILE"] = "YES"
  end

  if is_test_bundle
    config.build_settings["GENERATE_INFOPLIST_FILE"] = "YES"
    config.build_settings["TEST_HOST"] = ""
  end
end

def add_source_files(target, group, files)
  files.each do |file|
    ref = group.new_file(file)
    target.source_build_phase.add_file_reference(ref)
  end
end

def add_group_files(group, files)
  files.each do |file|
    group.new_file(file)
  end
end

project = Xcodeproj::Project.new(PROJECT_PATH.to_s)
project.root_object.compatibility_version = "Xcode 26.0"
project.root_object.preferred_project_object_version = "77"

sources = project.main_group.new_group("Sources", "Sources")
core_sources = sources.new_group("MonitorCore", "MonitorCore")
bridge_sources = sources.new_group("MonitorBridge", "MonitorBridge")
fixtures_sources = sources.new_group("MonitorFixtures", "MonitorFixtures")
app_sources = sources.new_group("MonitorApp", "MonitorApp")
tests_group = project.main_group.new_group("Tests", "Tests")
test_sources = tests_group.new_group("MonitorTests", "MonitorTests")

core_target = project.new_target(:static_library, "MonitorCore", :osx, "14.0")
bridge_target = project.new_target(:static_library, "MonitorBridge", :osx, "14.0")
fixtures_target = project.new_target(:static_library, "MonitorFixtures", :osx, "14.0")
app_target = project.new_target(:application, "MonitorApp", :osx, "14.0")
tests_target = project.new_target(:unit_test_bundle, "MonitorTests", :osx, "14.0")

[
  [core_target, "com.eli.devmonitor.core", false, false],
  [bridge_target, "com.eli.devmonitor.bridge", false, false],
  [fixtures_target, "com.eli.devmonitor.fixtures", false, false],
  [app_target, "com.eli.devmonitor", false, false],
  [tests_target, "com.eli.devmonitor.tests", false, true]
].each do |target, bundle_id, is_framework, is_test_bundle|
  target.build_configurations.each do |config|
    configure_common_settings(
      config,
      bundle_id: bundle_id,
      product_name: target.name,
      is_framework: is_framework,
      is_test_bundle: is_test_bundle,
      only_active_arch: false
    )
  end
end

app_target.build_configurations.each do |config|
  config.build_settings["GENERATE_INFOPLIST_FILE"] = "YES"
  config.build_settings["INFOPLIST_KEY_CFBundleDisplayName"] = "Dev Monitor"
  config.build_settings["INFOPLIST_KEY_LSApplicationCategoryType"] = "public.app-category.developer-tools"
  config.build_settings["INFOPLIST_KEY_NSPrincipalClass"] = "NSApplication"
  config.build_settings["LD_RUNPATH_SEARCH_PATHS"] = ["$(inherited)", "@executable_path/../Frameworks"]
end

core_target.build_configurations.each do |config|
  config.build_settings["DEFINES_MODULE"] = "YES"
end

bridge_target.build_configurations.each do |config|
  config.build_settings["DEFINES_MODULE"] = "YES"
  config.build_settings["SWIFT_OBJC_BRIDGING_HEADER"] = "$(PROJECT_DIR)/Sources/MonitorBridge/MonitorBridge-Bridging-Header.h"
end

bridge_target.add_dependency(core_target)
fixtures_target.add_dependency(core_target)
app_target.add_dependency(core_target)
app_target.add_dependency(bridge_target)
app_target.add_dependency(fixtures_target)
tests_target.add_dependency(core_target)
tests_target.add_dependency(bridge_target)
tests_target.add_dependency(fixtures_target)
tests_target.add_dependency(app_target)

tests_target.build_configurations.each do |config|
  host_path = "$(BUILT_PRODUCTS_DIR)/MonitorApp.app/Contents/MacOS/MonitorApp"
  config.build_settings["TEST_HOST"] = host_path
  config.build_settings["BUNDLE_LOADER"] = host_path
end

add_source_files(core_target, core_sources, ["MonitorCore.swift"])
add_group_files(bridge_sources, [
  "MonitorBridge-Bridging-Header.h",
  "MonitorBridgeC.h"
])
add_source_files(bridge_target, bridge_sources, [
  "MonitorBridge.swift",
  "MonitorBridgeC.c",
  "ProcessBridgeModels.swift",
  "ProcessBridgeSampler.swift"
])
add_source_files(fixtures_target, fixtures_sources, ["MonitorFixtures.swift"])
add_source_files(app_target, app_sources, [
  "main.swift",
  "AppDelegate.swift",
  "PlaceholderWindowController.swift",
  "PlaceholderViewController.swift"
])
add_source_files(tests_target, test_sources, [
  "MonitorSkeletonTests.swift",
  "MonitorBridgeCollectionTests.swift",
  "WorkspaceAppMetadataCacheTests.swift",
  "MonitorSnapshotBuilderTests.swift"
])

app_target.frameworks_build_phase.add_file_reference(core_target.product_reference)
app_target.frameworks_build_phase.add_file_reference(bridge_target.product_reference)
app_target.frameworks_build_phase.add_file_reference(fixtures_target.product_reference)
tests_target.frameworks_build_phase.add_file_reference(core_target.product_reference)
tests_target.frameworks_build_phase.add_file_reference(bridge_target.product_reference)
tests_target.frameworks_build_phase.add_file_reference(fixtures_target.product_reference)

scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(app_target, tests_target, launch_target: true)
scheme.add_build_target(core_target)
scheme.add_build_target(bridge_target)
scheme.add_build_target(fixtures_target)
scheme.add_test_target(tests_target)
scheme.set_launch_target(app_target)
scheme.save_as(PROJECT_PATH.to_s, PROJECT_NAME, true)

project.save

puts "Generated #{PROJECT_PATH}"
