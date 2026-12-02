// Moves the cursor to global screen coordinates (origin top-left of the main
// display, the same space as yabai frames) without emitting a mouse-move event.
// `--get` prints the current position instead, as {"x":..,"y":..}.
// Build: swiftc -O -o ~/.local/bin/warp-cursor warp-cursor.swift
import CoreGraphics
import Foundation

let arguments = CommandLine.arguments

if arguments.count == 2, arguments[1] == "--get" {
    let location = CGEvent(source: nil)?.location ?? .zero
    print("{\"x\":\(location.x),\"y\":\(location.y)}")
    exit(0)
}

guard arguments.count == 3, let x = Double(arguments[1]), let y = Double(arguments[2]) else {
    FileHandle.standardError.write("usage: warp-cursor X Y | warp-cursor --get\n".data(using: .utf8)!)
    exit(2)
}

CGWarpMouseCursorPosition(CGPoint(x: x, y: y))
CGAssociateMouseAndMouseCursorPosition(1)
