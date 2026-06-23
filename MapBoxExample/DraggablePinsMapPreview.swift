//
//  CustomMapViewV2Preview.swift
//  MapBoxExample
//
//  Example showing how to render thousands of pins efficiently with
//  PointAnnotationGroup while keeping a selected pin draggable with
//  a SwiftUI MapViewAnnotation.
//

import MapboxMaps
import SwiftUI

struct DraggablePinsMapPreview: View {
    private enum Constants {
        static let madridCenter = CLLocationCoordinate2D(latitude: 40.4168, longitude: -3.7038)
        static let latitudeSpan = 0.08
        static let longitudeSpan = 0.12
    }
    let pinCount: Int

    @State private var pins: [MapPin]
    @State private var selectedPinID: MapPin.ID?

    private let initialViewport = Viewport.camera(
        center: Constants.madridCenter,
        zoom: 13,
        bearing: 0,
        pitch: 0
    )

    init(pinCount: Int = 50) {
        self.pinCount = pinCount
        _pins = State(initialValue: Self.makePins(count: pinCount))
    }

    var body: some View {
        OptimizedDraggablePinsMap(
            pins: $pins,
            selection: $selectedPinID,
            initialViewport: initialViewport
        )
    }

    private static func makePins(count: Int) -> [MapPin] {
        let center = Constants.madridCenter

        return (0..<count).map { index in
            let sequence = Double(index + 1)
            let latitudePosition = count == 1
                ? 0
                : (sequence * 0.754_877_666).truncatingRemainder(dividingBy: 1) - 0.5
            let longitudePosition = count == 1
                ? 0
                : (sequence * 0.569_840_291).truncatingRemainder(dividingBy: 1) - 0.5

            return MapPin(
                coordinate: CLLocationCoordinate2D(
                    latitude: center.latitude + latitudePosition * Constants.latitudeSpan,
                    longitude: center.longitude + longitudePosition * Constants.longitudeSpan
                )
            )
        }
    }
}

struct OptimizedDraggablePinsMap: View {
    private enum Constants {
        static let fitAllPinsPadding = EdgeInsets(top: 70, leading: 40, bottom: 100, trailing: 40)
        static let selectedPinViewPriority = 1
        static let initialFitDelay: UInt64 = 1_000_000_000
        static let maxOverviewZoom: CGFloat = 15
        static let minimumDragDistance: CGFloat = 4
    }

    @Binding var pins: [MapPin]
    @Binding var selection: MapPin.ID?

    private let pinImage = PointAnnotation.Image(
        image: UIImage(named: "marker_default")!,
        name: "marker-default"
    )

    @State private var viewport: Viewport
    @State private var draggedPinID: MapPin.ID?
    @State private var dragOrigin: CLLocationCoordinate2D?
    @State private var dragCoordinate: CLLocationCoordinate2D?

    init(
        pins: Binding<[MapPin]>,
        selection: Binding<MapPin.ID?>,
        initialViewport: Viewport
    ) {
        _pins = pins
        _selection = selection
        _viewport = State(initialValue: initialViewport)
    }

    var body: some View {
        MapReader { proxy in
            ZStack(alignment: .bottom) {
                Map(viewport: $viewport) {
                    // PointAnnotationGroup is the efficient layer. It renders the full collection
                    // of pins without creating one SwiftUI view per marker.
                    PointAnnotationGroup(pins) { pin in
                        PointAnnotation(coordinate: pin.coordinate)
                            .image(pinImage)
                            .iconAnchor(.bottom)
                            // Hide the selected symbol while the SwiftUI annotation below is shown.
                            .iconOpacity(selection == pin.id ? 0 : 1)
                            .onTapGesture {_ in
                                selection = pin.id
                                return true
                            }
                    }

                    // Only the selected pin is rendered as a SwiftUI MapViewAnnotation.
                    // This keeps dragging simple while preserving PointAnnotationGroup performance
                    // for every non-selected pin.
                    if let selectedPin = pins.first(where: { $0.id == selection }) {
                        MapViewAnnotation(coordinate: dragCoordinate ?? selectedPin.coordinate) {
                            MapPinView(isSelected: true)
                                .gesture(
                                    DragGesture(minimumDistance: Constants.minimumDragDistance, coordinateSpace: .global)
                                        .onChanged { value in
                                            move(selectedPin, by: value.translation, on: proxy.map)
                                        }
                                        .onEnded { _ in
                                            commitDrag(for: selectedPin)
                                        }
                                )
                                .accessibilityElement()
                                .accessibilityAddTraits(.isButton)
                                .accessibilityLabel("Pin seleccionado")
                                .accessibilityHint("Arrastra para mover")
                                .accessibilityIdentifier("map-pin-\(selectedPin.id.uuidString)")
                        }
                        .allowOverlap(true)
                        .priority(Constants.selectedPinViewPriority)
                        .variableAnchors([ViewAnnotationAnchorConfig(anchor: .bottom)])
                    }

                    // Tap on the map to add a pin. Tap on the map again while a pin is selected
                    // to clear the selection.
                    TapInteraction { context in
                        guard context.isOnSurface else { return false }
                        guard selection == nil else {
                            endDrag()
                            selection = nil
                            return true
                        }
                        addPin(at: context.coordinate)
                        return true
                    }
                }
                .ignoresSafeArea()

                VStack {
                    HStack {
                        Spacer()

                        Button(action: fitAllPins) {
                            Label("Show all pins", systemImage: "arrow.up.left.and.arrow.down.right")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(pins.isEmpty)
                        .accessibilityIdentifier("fit-all-pins")
                    }

                    Spacer()

                    if selection != nil {
                        Button(role: .destructive, action: deleteSelectedPin) {
                            Label("Remove pin", systemImage: "trash")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .accessibilityIdentifier("delete-selected-pin")
                    }
                }
                .padding()
                .task {
                    try? await Task.sleep(nanoseconds: Constants.initialFitDelay)
                    fitAllPins()
                }
            }
        }
    }

    private func fitAllPins() {
        guard !pins.isEmpty else { return }

        let geometry = MultiPoint(pins.map(\.coordinate))
        withViewportAnimation(.easeInOut(duration: 0.7)) {
            viewport = .overview(
                geometry: geometry,
                geometryPadding: Constants.fitAllPinsPadding,
                maxZoom: Constants.maxOverviewZoom
            )
        }
    }

    private func addPin(at coordinate: CLLocationCoordinate2D) {
        endDrag()
        let pin = MapPin(coordinate: coordinate)
        pins.append(pin)
        selection = pin.id
    }

    private func move(
        _ pin: MapPin,
        by translation: CGSize,
        on map: MapboxMap?
    ) {
        guard let map else { return }

        if draggedPinID != pin.id {
            draggedPinID = pin.id
            dragOrigin = pin.coordinate
            dragCoordinate = pin.coordinate
            selection = pin.id
        }

        guard let dragOrigin else { return }

        // Convert the original coordinate to screen space, apply the drag translation,
        // then convert back to a geographic coordinate.
        var point = map.point(for: dragOrigin)
        point.x += translation.width
        point.y += translation.height

        let coordinate = map.coordinate(for: point)
        guard CLLocationCoordinate2DIsValid(coordinate) else { return }
        dragCoordinate = coordinate
    }

    private func commitDrag(for pin: MapPin) {
        guard
            let dragCoordinate,
            let index = pins.firstIndex(where: { $0.id == pin.id })
        else {
            endDrag()
            return
        }

        pins[index].coordinate = dragCoordinate
        endDrag()
    }

    private func endDrag() {
        draggedPinID = nil
        dragOrigin = nil
        dragCoordinate = nil
    }

    private func deleteSelectedPin() {
        guard let selection else { return }
        pins.removeAll { $0.id == selection }
        self.selection = nil
        endDrag()
    }
}

/// Lightweight model used by both PointAnnotationGroup and the selected draggable annotation.
struct MapPin: Identifiable {
    let id: UUID
    var coordinate: CLLocationCoordinate2D

    init(id: UUID = UUID(), coordinate: CLLocationCoordinate2D) {
        self.id = id
        self.coordinate = coordinate
    }
}

/// SwiftUI marker used only for the currently selected pin.
private struct MapPinView: View {
    let isSelected: Bool

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image("marker_default")
                .resizable()
                .scaledToFit()
                .frame(width: 33, height: 40)

            if isSelected {
                Circle()
                    .fill(.blue)
                    .stroke(.white, lineWidth: 2)
                    .frame(width: 12, height: 12)
            }
        }
        .frame(width: 44, height: 50, alignment: .bottom)
        .contentShape(Rectangle())
        .scaleEffect(isSelected ? 1.12 : 1, anchor: .bottom)
        .animation(.easeOut(duration: 0.15), value: isSelected)
    }
}

#Preview("50 pins") {
    DraggablePinsMapPreview(pinCount: 50)
}

#Preview("1.000 pins") {
    DraggablePinsMapPreview(pinCount: 1_000)
}

#Preview("10.000 pins") {
    DraggablePinsMapPreview(pinCount: 10_000)
}
