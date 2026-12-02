import Foundation

// Opens the route in the maps app the user picks
enum Directions {
    static func appleMaps(to coordinate: Coordinate) -> URL {
        URL(string: "https://maps.apple.com/?daddr=\(coordinate.latitude),\(coordinate.longitude)&dirflg=d")!
    }

    static func googleMaps(to coordinate: Coordinate) -> URL {
        URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(coordinate.latitude),\(coordinate.longitude)&travelmode=driving")!
    }
}
