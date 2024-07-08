#
# Be sure to run `pod lib lint IAPManager.podspec' to ensure this is a
# valid spec before submitting.
#
# Any lines starting with a # are optional, but their use is encouraged
# To learn more about a Podspec see https://guides.cocoapods.org/syntax/podspec.html
#

Pod::Spec.new do |s|
  s.name             = 'IAPManager'
  s.version          = '11.4.0'
  s.summary          = 'A short description of IAPManager.'

# This description is used to generate tags and improve search results.
#   * Think: What does it do? Why did you write it? What is the focus?
#   * Try to keep it short, snappy and to the point.
#   * Write the description between the DESC delimiters below.
#   * Finally, don't worry about the indent, CocoaPods strips it!

  s.description      = <<-DESC
TODO: A IapManager component for internal use.
                       DESC

  s.homepage         = 'https://github.com/maningx/IAPManager'
  # s.screenshots     = 'www.example.com/screenshots_1', 'www.example.com/screenshots_2'
  s.license          = { :type => 'MIT', :file => 'LICENSE' }
  s.author           = { 'chaichai9323' => 'chailintao@laien.io' }
  s.source           = { :git => 'https://github.com/retro-labs/optional-ios-swift.git', :tag => s.version.to_s }
  # s.social_media_url = 'https://twitter.com/<TWITTER_USERNAME>'

  s.ios.deployment_target = '13.0'
  s.static_framework = true
  
  sourceDir = ""
  if ENV['IAPManager_LocalPath'] == 'true'
    sourceDir = 'IAPManager/Classes'
  else
    sourceDir = 'IAPManager/IAPManager/Classes'
  end
  
  s.subspec 'Core' do | core |
    core.source_files = "#{sourceDir}/Public/**/*"
  end

  s.subspec 'rc' do |rc|
      rc.source_files = "#{sourceDir}/RC/**/*"
      rc.dependency 'IAPManager/Core'
      rc.dependency 'RC', '~> 10.0.26'
  end
  
  s.subspec 'adpt' do |adpt|
    adpt.source_files = "#{sourceDir}/Adpt/**/*"
    adpt.dependency 'IAPManager/Core'
    adpt.dependency 'Adpt', '~> 21.0.21'
  end

  s.subspec 'superwall' do | sw |
    sw.source_files = "#{sourceDir}/Superwall/**/*"
    sw.dependency 'IAPManager/Core'
    sw.dependency 'SuperPaywall', '~> 8.2.6'
  end

  s.default_subspec = 'Core'
  s.dependency 'FIREvents', '>= 6.2.12'
end
