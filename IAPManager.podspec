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

  s.homepage         = 'https://github.com/retro-labs/iOS-IAPManager'
  # s.screenshots     = 'www.example.com/screenshots_1', 'www.example.com/screenshots_2'
  s.license          = { :type => 'MIT', :file => 'LICENSE' }
  s.author           = { 'chaichai9323' => 'chailintao@laien.io' }
  s.source           = { :git => 'https://github.com/retro-labs/iOS-IAPManager.git', :tag => s.version.to_s }
  # s.social_media_url = 'https://twitter.com/<TWITTER_USERNAME>'

  s.ios.deployment_target = '14.0'
  s.swift_version = '5.0'
  s.static_framework = true
  
  sourceDir = "Sources"
  
  s.subspec 'Core' do | core |
    core.source_files = "#{sourceDir}/Core/**/*"
  end

  s.subspec 'RC' do |rc|
      rc.source_files = "#{sourceDir}/RC/**/*"
      rc.dependency 'IAPManager/Core'
      rc.dependency 'RevenueCat', '~> 4.40.0'
  end
  
  s.subspec 'Adpt' do |adpt|
    adpt.source_files = "#{sourceDir}/Adpt/**/*"
    adpt.dependency 'IAPManager/Core'
    adpt.dependency 'Adapty', '~> 2.11.0'
  end

  s.subspec 'Superwall' do | sw |
    sw.source_files = "#{sourceDir}/Superwall/**/*", "#{sourceDir}/SW/**/*"
    sw.dependency 'IAPManager/Core'
    s.dependency 'SuperwallKit', '< 4.0.0'
  end

  s.default_subspec = 'Core'
  s.dependency 'FIREvents', '>= 6.2.12'
end
