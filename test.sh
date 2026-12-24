#!/bin/zsh
# All tests that need no card and open no window. About ten seconds.
cd ${0:h}; mkdir -p build/obj; F=(-O -parse-as-library -swift-version 5 -target arm64-apple-macos14.0 -import-objc-header Sources/Core/Native.h)
clang -O3 -Wall -target arm64-apple-macos14.0 -c Sources/Core/Native.c -o build/obj/Native.o || exit 1
swiftc $F Sources/Core/{Cards,Pacer,Governor}.swift Tests/logic.swift build/obj/Native.o -o build/logic 2>&1 | grep error: & A=$!
swiftc $F Sources/Core/{Engine,Scene}.swift Tests/pixels.swift build/obj/Native.o -o build/pixels 2>&1 | grep error: & wait
./build/logic > build/logic.txt & L=$!; ./build/pixels > build/pixels.txt; P=$?; wait $L; Q=$?
cat build/logic.txt build/pixels.txt; exit $((P + Q))
