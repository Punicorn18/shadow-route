import SwiftUI
import MapKit

@Observable
final class SearchCompleter: NSObject, MKLocalSearchCompleterDelegate {
    var query: String = "" {
        didSet {
            guard query != oldValue else { return }
            if query.isEmpty {
                results = []
            } else {
                completer.queryFragment = query
            }
        }
    }
    var results: [MKLocalSearchCompletion] = []

    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        Task { @MainActor in
            self.results = completer.results
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {}

    func resolve(_ completion: MKLocalSearchCompletion) async -> MKMapItem? {
        let request = MKLocalSearch.Request(completion: completion)
        let search = MKLocalSearch(request: request)
        let response = try? await search.start()
        return response?.mapItems.first
    }
}

struct SearchBarView: View {
    let placeholder: String
    @Binding var text: String
    var onSelect: ((MKMapItem) -> Void)?

    @State private var completer = SearchCompleter()
    @State private var showResults = false
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            // Text field
            HStack(spacing: 6) {
                TextField(placeholder, text: $text)
                    .font(.subheadline)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .focused($isFocused)
                    .onChange(of: text) { _, newValue in
                        completer.query = newValue
                        showResults = !newValue.isEmpty && isFocused
                    }

                if !text.isEmpty {
                    Button {
                        text = ""
                        showResults = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 4)

            // Dropdown results
            if showResults && !completer.results.isEmpty {
                VStack(spacing: 0) {
                    ForEach(completer.results.prefix(5), id: \.self) { result in
                        Button {
                            text = result.title
                            showResults = false
                            isFocused = false
                            Task {
                                if let mapItem = await completer.resolve(result) {
                                    onSelect?(mapItem)
                                }
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "mappin.circle.fill")
                                    .foregroundStyle(.secondary)
                                    .font(.callout)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(result.title)
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    if !result.subtitle.isEmpty {
                                        Text(result.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                        }
                        if result != completer.results.prefix(5).last {
                            Divider().padding(.leading, 40)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.regularMaterial)
                        .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                )
                .offset(y: 40)
                .zIndex(100)
            }
        }
    }
}
