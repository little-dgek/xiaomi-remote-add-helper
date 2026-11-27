import CoreBluetooth
import Foundation
setbuf(stdout, nil)
let df = DateFormatter(); df.dateFormat = "HH:mm:ss"
class S: NSObject, CBCentralManagerDelegate {
  var m: CBCentralManager!
  var last = [UUID: String]()
  override init() { super.init(); m = CBCentralManager(delegate: self, queue: nil) }
  func centralManagerDidUpdateState(_ c: CBCentralManager) {
    if c.state == .poweredOn { c.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]); print("scan started", df.string(from: Date())) }
    else { print("state", c.state.rawValue) }
  }
  func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData a: [String: Any], rssi: NSNumber) {
    let n = (a[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
    let svc = ((a[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []).map { $0.uuidString }
    let mfg = (a[CBAdvertisementDataManufacturerDataKey] as? Data)?.map { String(format: "%02x", $0) }.joined() ?? ""
    let isRC = svc.contains("1812") || n.contains("小米") || n.lowercased().contains("xiaomi") || n.lowercased().contains("mi rc")
    guard isRC else { return }
    let key = "\(n)|\(svc)|\(mfg)"
    if last[p.identifier] != key {
      last[p.identifier] = key
      print("\(df.string(from: Date())) \(rssi) dBm | name=\(n) | svc=\(svc) | mfg=\(mfg) | \(p.identifier.uuidString.prefix(8))")
    }
  }
}
let s = S()
RunLoop.main.run(until: Date().addingTimeInterval(150))
print("end")
