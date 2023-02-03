#!/bin/bash
filepath=$(cd "$(dirname "$0")"; pwd)

cd "$filepath"
file="Podfile.lock"
if [ -f $file ] ; then
rm $file
fi

if [ -d "Pods" ]; then
  echo "pod exist"
  rm -rf "Pods"
fi

find ./ -name "*.xcworkspace" -exec rm -rf {} \;

pod install

