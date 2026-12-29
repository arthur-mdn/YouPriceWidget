# frozen_string_literal: true

# Exécuter avec ruby Tools/generate_project.rb (gem xcodeproj 1.27).
# Les réglages de signature locaux restent dans Config/Local.xcconfig.
require 'xcodeproj'

Dir.chdir(File.expand_path('..', __dir__))
project = Xcodeproj::Project.new('YouPriceWidget.xcodeproj', false, 60)
project.root_object.development_region = 'fr'
project.root_object.known_regions = %w[fr Base]

config = project.new_group('Config', 'Config')
signing = config.new_file('Signing.xcconfig')
Dir.glob('Config/*.{plist,entitlements}').sort.each { |path| config.new_file(File.basename(path)) }
project.build_configurations.each do |configuration|
  configuration.base_configuration_reference = signing
  configuration.build_settings.merge!(
    'CODE_SIGN_STYLE' => 'Automatic',
    'CURRENT_PROJECT_VERSION' => '1',
    'MARKETING_VERSION' => '1.0',
    'SDKROOT' => 'iphoneos',
    'SWIFT_STRICT_CONCURRENCY' => 'complete',
    'SWIFT_VERSION' => '6.0'
  )
end

def new_ios_target(project, type, name, suffix, settings)
  target = project.new_target(type, name, :ios, '17.0', nil, :swift)
  target.build_configurations.each do |configuration|
    build = configuration.build_settings
    build.delete('ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME')
    build.delete('CLANG_ENABLE_OBJC_WEAK')
    build['PRODUCT_BUNDLE_IDENTIFIER'] = '$(APP_BASE_ID)' + suffix
    build['TARGETED_DEVICE_FAMILY'] = '1'
    build['SUPPORTS_MACCATALYST'] = 'NO'
    build['SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD'] = 'NO'
    build.merge!(settings)
  end
  target
end

app = new_ios_target(project, :application, 'YouPriceWidget', '',
  'ASSETCATALOG_COMPILER_APPICON_NAME' => 'YouPrice',
  'CODE_SIGN_ENTITLEMENTS' => 'Config/App.entitlements',
  'INFOPLIST_FILE' => 'Config/App-Info.plist')
widget = new_ios_target(project, :app_extension, 'ConsoWidget', '.ConsoWidget',
  'APPLICATION_EXTENSION_API_ONLY' => 'YES',
  'CODE_SIGN_ENTITLEMENTS' => 'Config/Widget.entitlements',
  'INFOPLIST_FILE' => 'Config/Widget-Info.plist',
  'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @executable_path/Frameworks @executable_path/../../Frameworks',
  'SKIP_INSTALL' => 'YES')
tests = new_ios_target(project, :unit_test_bundle, 'YouPriceWidgetTests', '.Tests',
  'BUNDLE_LOADER' => '$(TEST_HOST)',
  'GENERATE_INFOPLIST_FILE' => 'YES',
  'LD_RUNPATH_SEARCH_PATHS' => '$(inherited) @executable_path/Frameworks @loader_path/Frameworks',
  'TEST_HOST' => '$(BUILT_PRODUCTS_DIR)/YouPriceWidget.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/YouPriceWidget')

# xcodeproj génère par défaut un chemin de SDK avec numéro de version.
foundation = project.files.find { |file| file.path.end_with?('/Foundation.framework') }
foundation.source_tree = 'SDKROOT'
foundation.path = 'System/Library/Frameworks/Foundation.framework'

project.root_object.attributes['TargetAttributes'] = {
  app.uuid => { 'ProvisioningStyle' => 'Automatic' },
  widget.uuid => { 'ProvisioningStyle' => 'Automatic' },
  tests.uuid => { 'TestTargetID' => app.uuid }
}
embed = app.new_copy_files_build_phase('Embed App Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
embed.add_file_reference(widget.product_reference).settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

# Une seule référence par source partagée, avec appartenance aux deux cibles.
{ 'App' => [app], 'Shared' => [app, widget], 'Widget' => [widget], 'Tests' => [tests] }.each do |folder, targets|
  group = project.new_group(folder, folder)
  paths = Dir.glob("#{folder}/**/*.swift")
  paths += Dir.glob("#{folder}/*.xcprivacy")
  paths += Dir.glob('App/{Assets.xcassets,*.js}') if folder == 'App'
  paths.sort.each do |path|
    reference = group.new_file(path.delete_prefix("#{folder}/"))
    targets.each do |target|
      phase = path.end_with?('.swift') ? target.source_build_phase : target.resources_build_phase
      phase.add_file_reference(reference)
    end
  end
end

icon = project.main_group.new_file('Design/IconComposer/YouPrice.icon')
icon.last_known_file_type = 'folder.iconcomposer.icon'
app.resources_build_phase.add_file_reference(icon)

# Stabiliser les identifiants des cibles avant de les référencer dans les dépendances.
project.predictabilize_uuids
app.add_dependency(widget)
tests.add_dependency(app)
project.predictabilize_uuids
project.save
scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(app, tests, launch_target: true)
scheme.save_as(project.path, app.name, true)
