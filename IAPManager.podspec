#
# Be sure to run `pod lib lint IAPManager.podspec' to ensure this is a
# valid spec before submitting.
#
# Any lines starting with a # are optional, but their use is encouraged
# To learn more about a Podspec see https://guides.cocoapods.org/syntax/podspec.html
#

Pod::Spec.new do |s|
  s.name             = 'IAPManager'
  s.version          = '11.2.21'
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
  s.author           = { 'maningx' => 'ning.ma@smalltreemedia.com' }
  s.source           = { :git => 'https://github.com/retro-labs/optional-ios-swift.git', :tag => s.version.to_s }
  # s.social_media_url = 'https://twitter.com/<TWITTER_USERNAME>'

  s.ios.deployment_target = '13.0'



  s.subspec 'rc' do |rc|
    if ENV['IAPManager_LocalPath'] == 'true'
      rc.source_files  = 'Sources/IAPManager/Classes/RC/**/*', 'Sources/IAPManager/Classes/IAPManager+Protocol.swift'
    else
      rc.source_files = 'Sources/IAPManager/Classes/RC/**/*', 'Sources/IAPManager/Classes/IAPManager+Protocol.swift'
    end
  end

  s.subspec 'all' do | all |
    if ENV['IAPManager_LocalPath'] == 'true'
      all.source_files = 'Sources/IAPManager/Classes/*.swift'
    else
      all.source_files = 'Sources/IAPManager/Classes/*.swift'
    end
    all.dependency 'SuperPaywall', '~> 8.2.4'
  end

  s.default_subspec = 'all'
  s.static_framework = true
  s.dependency 'RC', '~> 10.0.26'
  s.dependency 'FIREvents', '>= 6.2.0'
  
  # s.resource_bundles = {
  #   'IAPManager' => ['IAPManager/Assets/*.png']
  # }

  # s.public_header_files = 'Pod/Classes/**/*.h'
  # s.frameworks = 'UIKit', 'MapKit'
  # s.dependency 'AFNetworking', '~> 2.3'
end
