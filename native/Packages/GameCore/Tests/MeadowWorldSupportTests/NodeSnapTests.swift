import XCTest
import ClassroomGameCore
@testable import MeadowWorldSupport

final class NodeSnapTests: XCTestCase {
    func testPlacesAreFartherApartThanTwiceTheSnapRadius() throws {
        for total in [8, 10, 14, 20, 30] {
            for seed: UInt64 in [1, 7, 31827, 99, 4242] {
                let layout = try MeadowMapGenerator.generate(.suggested(total: total, seed: seed))
                let h = layout.coordinateHeight, nodes = layout.map.nodes
                var nearest = Double.infinity
                for i in nodes.indices { for j in nodes.indices where j > i {
                    nearest = min(nearest, hypot((nodes[i].x - nodes[j].x) * 1280, (nodes[i].y - nodes[j].y) * h))
                } }
                XCTAssertGreaterThan(nearest, 2 * MeadowCampaignSession.nodeSnapRadius, "total \(total) seed \(seed)")
            }
        }
    }

    func testTapNearAPlaceWalksToThatPlace() throws {
        let layout = try MeadowMapGenerator.generate(.suggested(total: 10, seed: 31827))
        let s = try MeadowCampaignSession.new(layout: layout)
        let start = s.engine.state.units["p1"]!.nodeID
        let target = s.engine.state.map.neighbors(start)[0]
        let p = s.point(at: target)
        // 40 units to the side of the place, not on its picture.
        let (travel, _) = try s.plannedTravel(node: nil, point: .init(p.x + 28, p.y + 28), actor: "p1")
        XCTAssertEqual(travel.path.last, target)
        XCTAssertNil(travel.stopDistance)
    }
}
