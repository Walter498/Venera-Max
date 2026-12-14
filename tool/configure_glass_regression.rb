require 'xcodeproj'
require 'fileutils'
project_path='ios/Runner.xcodeproj'
project=Xcodeproj::Project.open(project_path)
app=project.targets.find{|t|t.name=='Runner'}
raise 'Runner target missing' unless app
name='GlassRegressionUITests'
test=project.targets.find{|t|t.name==name} || project.new_target(:ui_test_bundle,name,:ios,'15.1')
test.add_dependency(app) unless test.dependencies.any?{|d|d.target==app}
group=project.main_group.find_subpath(name,true)
group.set_source_tree('<group>')
FileUtils.mkdir_p("ios/#{name}")
FileUtils.cp('tool/GlassRegressionUITests.swift',"ios/#{name}/GlassRegressionUITests.swift")
ref=group.files.find{|f|f.path=='GlassRegressionUITests.swift'} || group.new_file('GlassRegressionUITests.swift')
test.source_build_phase.add_file_reference(ref) unless test.source_build_phase.files_references.include?(ref)
project.root_object.attributes['TargetAttributes'] ||= {}
project.root_object.attributes['TargetAttributes'][test.uuid]={'TestTargetID'=>app.uuid}
project.targets.each do |target|
  target.build_configurations.each do |config|
    config.build_settings['CODE_SIGNING_ALLOWED']='NO'
    config.build_settings['CODE_SIGNING_REQUIRED']='NO'
    config.build_settings['CODE_SIGN_IDENTITY']=''
    config.build_settings['CODE_SIGN_STYLE']='Manual'
  end
end
test.build_configurations.each do |config|
  config.build_settings.merge!({'GENERATE_INFOPLIST_FILE'=>'YES','PRODUCT_BUNDLE_IDENTIFIER'=>'io.github.kyosee.venera.GlassRegressionUITests','TEST_TARGET_NAME'=>'Runner','SWIFT_VERSION'=>'5.0','IPHONEOS_DEPLOYMENT_TARGET'=>'15.1','TARGETED_DEVICE_FAMILY'=>'1,2'})
end
project.save
scheme=Xcodeproj::XCScheme.new
scheme.add_build_target(app)
scheme.add_build_target(test)
scheme.set_launch_target(app)
scheme.add_test_target(test)
scheme.save_as(project_path,'GlassRegression',true)
puts 'Configured GlassRegression UI-test target'
