#!/bin/bash
set -e
OUT_DIR="build"
mkdir -p "$OUT_DIR"
swiftc -O -framework AppKit -framework ImageIO -framework Security \
    Core.swift Control.swift Overlay.swift App.swift main.swift -o "$OUT_DIR/SnapOverlay"
echo "Built $OUT_DIR/SnapOverlay"
