import SwiftUI

#if canImport(MapKit)
import MapKit

/// The route map. Strava draws your ride; this draws the trail of poor decisions
/// between one venue and the next.
@MainActor
struct CrawlMap: View {
    var stops: [VenueStop]

    private var located: [VenueStop] {
        stops.filter { $0.lat != nil && $0.lng != nil }
    }

    private var coordinates: [CLLocationCoordinate2D] {
        located.compactMap { stop in
            guard let lat = stop.lat, let lng = stop.lng else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lng)
        }
    }

    private var region: MKCoordinateRegion {
        guard !coordinates.isEmpty else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 51.5074, longitude: -0.1278),
                span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
            )
        }
        let lats = coordinates.map(\.latitude)
        let lngs = coordinates.map(\.longitude)
        let center = CLLocationCoordinate2D(
            latitude: (lats.min()! + lats.max()!) / 2,
            longitude: (lngs.min()! + lngs.max()!) / 2
        )
        // A single stop has no span, so give it a sensible city-block zoom.
        let span = MKCoordinateSpan(
            latitudeDelta: max((lats.max()! - lats.min()!) * 1.9, 0.012),
            longitudeDelta: max((lngs.max()! - lngs.min()!) * 1.9, 0.012)
        )
        return MKCoordinateRegion(center: center, span: span)
    }

    var body: some View {
        if located.isEmpty {
            noMapPlaceholder
        } else {
            Map(initialPosition: .region(region), interactionModes: [.pan, .zoom]) {
                MapPolyline(coordinates: coordinates)
                    .stroke(
                        LinearGradient(colors: [Ink.acid, Ink.cyan, Ink.magenta],
                                       startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
                    )

                ForEach(located, id: \.identity) { stop in
                    if let lat = stop.lat, let lng = stop.lng {
                        Annotation(
                            stop.name,
                            coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lng)
                        ) {
                            Text("\(stop.order)")
                                .font(.system(size: 12, weight: .black, design: .rounded))
                                .foregroundStyle(Ink.void)
                                .frame(width: 26, height: 26)
                                .background(Circle().fill(Ink.acid))
                                .overlay(Circle().strokeBorder(Ink.void, lineWidth: 2))
                                .glow(Ink.acid, radius: 10)
                        }
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
            .colorScheme(.dark)
            .allowsHitTesting(false)
        }
    }

    private var noMapPlaceholder: some View {
        ZStack {
            Ink.voidLift
            VStack(spacing: 6) {
                Image(systemName: "mappin.slash")
                    .font(.system(size: 20))
                    .foregroundStyle(Ink.ghost)
                Text("No coordinates for these venues")
                    .font(.body(12))
                    .foregroundStyle(Ink.ghost)
            }
        }
    }
}

#else

/// MapKit is not available on this platform; the list of stops still is.
@MainActor
struct CrawlMap: View {
    var stops: [VenueStop]

    var body: some View {
        ZStack {
            Ink.voidLift
            Text("Map unavailable here")
                .font(.body(12))
                .foregroundStyle(Ink.ghost)
        }
    }
}

#endif
