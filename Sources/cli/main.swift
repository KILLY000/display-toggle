// dispctl: command-line front end for display disconnect/reconnect.

import Foundation

func run(_ body: () throws -> Void) {
    do { try body() } catch {
        FileHandle.standardError.write("\(error); run: dispctl list\n".data(using: .utf8)!)
        exit(1)
    }
}

let usage = """
usage:
  dispctl list          displays numbered left to right, connected or not
  dispctl off <n>       disconnect display n
  dispctl on [n|all]    reconnect display n (default: all)
"""

let args = Array(CommandLine.arguments.dropFirst())
switch (args.first, args.count > 1 ? args[1] : nil) {
case ("list", nil), (nil, nil):
    for d in displays() {
        if let b = d.bounds {
            print("\(d.number)\tconnected\t\(Int(b.width))x\(Int(b.height)) at (\(Int(b.minX)),\(Int(b.minY)))\(d.isMain ? "\tmain" : "")")
        } else {
            print("\(d.number)\tdisconnected")
        }
    }
case ("off", let t?) where Int(t) != nil:
    run { let d = try disconnect(Int(t)!); print("disconnected \(d.number)") }
case ("on", nil), ("on", "all"):
    run { for d in try reconnect(nil) { print("reconnected \(d.number)") } }
case ("on", let t?) where Int(t) != nil:
    run { for d in try reconnect(Int(t)!) { print("reconnected \(d.number)") } }
default:
    print(usage)
    exit(2)
}
