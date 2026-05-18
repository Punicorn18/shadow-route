import SwiftUI

struct SetupView: View {
    @AppStorage("shademapAPIKey") private var shadeMapKey = ""
    @AppStorage("mapboxAPIKey") private var mapboxKey = ""
    @State private var editingShadeMapKey = ""
    @State private var editingMapboxKey = ""

    var onComplete: () -> Void

    private var canSave: Bool {
        !editingShadeMapKey.trimmingCharacters(in: .whitespaces).isEmpty &&
        !editingMapboxKey.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                VStack(spacing: 12) {
                    Image(systemName: "key.2.on.ring.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(.green)

                    Text("API Keys Required")
                        .font(.title2.bold())

                    Text("Shadow Route needs two API keys to calculate shade along walking routes.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 40)

                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("ShadeMap API Key", systemImage: "sun.max")
                            .font(.subheadline.weight(.medium))
                        SecureField("Paste your ShadeMap key", text: $editingShadeMapKey)
                            .textFieldStyle(.roundedBorder)
                            .textContentType(.none)
                            .autocorrectionDisabled()
                        Link("Get key at shademap.app/about",
                             destination: URL(string: "https://shademap.app/about")!)
                            .font(.caption)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Label("Mapbox API Key", systemImage: "map")
                            .font(.subheadline.weight(.medium))
                        SecureField("Paste your Mapbox key", text: $editingMapboxKey)
                            .textFieldStyle(.roundedBorder)
                            .textContentType(.none)
                            .autocorrectionDisabled()
                        Link("Get key at mapbox.com",
                             destination: URL(string: "https://account.mapbox.com/access-tokens/")!)
                            .font(.caption)
                    }
                }
                .padding(.horizontal)

                Spacer()

                Button {
                    shadeMapKey = editingShadeMapKey.trimmingCharacters(in: .whitespaces)
                    mapboxKey = editingMapboxKey.trimmingCharacters(in: .whitespaces)
                    onComplete()
                } label: {
                    Text("Save & Continue")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            Color(red: 0.176, green: 0.416, blue: 0.310),
                            in: RoundedRectangle(cornerRadius: 16)
                        )
                }
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.5)
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
            .navigationTitle("Setup")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            editingShadeMapKey = shadeMapKey
            editingMapboxKey = mapboxKey
        }
    }
}
