#!/bin/bash
# 运行 DJLightEngineCore 单元测试（Swift Testing）。
# 本机只装了 Command Line Tools：swiftbuild 生成的测试目标编译命令里缺少 Swift Testing 宏插件
# （TestingMacros）的加载参数，直接 swift test 会报 "plugin for module 'TestingMacros' not found"。
# 这里显式把 CLT 的 Testing 插件目录传给 swiftc，重复运行也能稳定通过。
set -euo pipefail
cd "$(dirname "$0")/.."

TESTING_PLUGIN_DIR="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing"
if [ -d "$TESTING_PLUGIN_DIR" ]; then
  exec swift test -Xswiftc -plugin-path -Xswiftc "$TESTING_PLUGIN_DIR" "$@"
fi
exec swift test "$@"
