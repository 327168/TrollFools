//
//  SettingsView.swift
//  TrollFools
//
//  Created by Lessica on 2024/7/28.
//

import SwiftUI

struct SettingsView: View {
    let app: App

    init(_ app: App) {
        self.app = app
        _useWeakReference = AppStorage(wrappedValue: true, "UseWeakReference-\(app.bid)")
        _preferMainExecutable = AppStorage(wrappedValue: false, "PreferMainExecutable-\(app.bid)")
        _useFrameworkEnumerationFallback = AppStorage(wrappedValue: true, "UseFrameworkEnumerationFallback-\(app.bid)")
        _injectStrategy = AppStorage(wrappedValue: .lexicographic, "InjectStrategy-\(app.bid)")
        _forcedTarget = AppStorage(wrappedValue: "", "ForcedTarget-\(app.bid)")
    }

    @AppStorage var useWeakReference: Bool
    @AppStorage var preferMainExecutable: Bool
    @AppStorage var useFrameworkEnumerationFallback: Bool
    @AppStorage var injectStrategy: InjectorV3.Strategy

    @AppStorage var forcedTarget: String

    @StateObject var viewControllerHost = ViewControllerHost()

    var body: some View {
        NavigationView {
            Form {
                Section {
                    NavigationLink {
                        InjectionTargetPickerView(app)
                    } label: {
                        HStack {
                            Text(NSLocalizedString("Injection Target", comment: ""))
                            Spacer()
                            Text(forcedTarget.isEmpty
                                 ? NSLocalizedString("Automatic", comment: "")
                                 : URL(fileURLWithPath: forcedTarget).lastPathComponent)
                                .foregroundColor(.secondary)
                        }
                    }
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("Pin the plug-in to one Mach-O: the main executable, a framework, or a bare dylib. Keep it on Automatic unless you know which one to pick.", comment: ""))
                }

                Section {
                    Picker(NSLocalizedString("Injection Strategy", comment: ""), selection: $injectStrategy) {
                        ForEach(InjectorV3.Strategy.allCases, id: \.self) { strategy in
                            Text(strategy.localizedDescription).tag(strategy)
                        }
                    }
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("Choose how TrollFools tries possible targets. If the plug-in does not work as expected, try another option.", comment: ""))
                }

                Section {
                    Toggle(NSLocalizedString("Enable Compatibility Fallback", comment: ""), isOn: $useFrameworkEnumerationFallback)
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("If needed, TrollFools will use a compatibility mode to improve success rate. Keeping this on is recommended.", comment: ""))
                }

                Section {
                    Toggle(NSLocalizedString("Prefer Main Executable", comment: ""), isOn: $preferMainExecutable)
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("Try the app’s main file first. Turn this on when the plug-in does not seem active.", comment: ""))
                }

                Section {
                    Toggle(NSLocalizedString("Use Weak Reference", comment: ""), isOn: $useWeakReference)
                } footer: {
                    paddedHeaderFooterText(NSLocalizedString("Controls whether the app crashes when the plug-in cannot be found. Keeping this on can reduce unexpected crashes in some scenarios, but the plug-in will not work in those cases.", comment: ""))
                }
            }
            .navigationTitle(NSLocalizedString("Advanced Settings", comment: ""))
            .navigationBarTitleDisplayMode(.inline)
            .onViewWillAppear {
                viewControllerHost.viewController = $0
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        viewControllerHost.viewController?.dismiss(animated: true)
                    } label: {
                        Text(NSLocalizedString("Done", comment: ""))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func paddedHeaderFooterText(_ content: String) -> some View {
        if #available(iOS 15, *) {
            Text(content)
                .font(.footnote)
        } else {
            Text(content)
                .font(.footnote)
                .padding(.horizontal, 16)
        }
    }
}

struct InjectionTargetPickerView: View {
    struct Item: Hashable {
        let url: URL
        let loadedAtLaunch: Bool
    }

    struct Group {
        let title: String
        let items: [Item]
    }

    let app: App

    @AppStorage var forcedTarget: String
    @State var groups: [Group] = []
    @State var loadError: String?

    init(_ app: App) {
        self.app = app
        _forcedTarget = AppStorage(wrappedValue: "", "ForcedTarget-\(app.bid)")
    }

    var body: some View {
        Form {
            Section {
                Button {
                    forcedTarget = ""
                } label: {
                    selectionRow(NSLocalizedString("Automatic", comment: ""), detail: nil, selected: forcedTarget.isEmpty, enabled: true)
                }
            } footer: {
                Text(NSLocalizedString("When set to Automatic, TrollFools picks the target Mach-O by strategy and compatibility fallback.", comment: ""))
                    .font(.footnote)
            }

            if let loadError {
                Section {
                    Text(loadError)
                        .font(.footnote)
                        .foregroundColor(.red)
                }
            }

            ForEach(groups, id: \.title) { group in
                Section(header: Text(group.title)) {
                    ForEach(group.items, id: \.url) { item in
                        Button {
                            forcedTarget = relativePath(of: item.url)
                        } label: {
                            selectionRow(
                                item.url.lastPathComponent,
                                detail: detailText(for: item),
                                selected: forcedTarget == relativePath(of: item.url),
                                enabled: item.loadedAtLaunch
                            )
                        }
                        .disabled(!item.loadedAtLaunch)
                    }
                }
            }

            Section {
                Text(NSLocalizedString("Only Mach-Os that the app loads at launch can be chosen. Others would be loaded too late and may crash the app, so they are disabled.", comment: ""))
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
        }
        .navigationTitle(NSLocalizedString("Injection Target", comment: ""))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
    }

    @ViewBuilder
    private func selectionRow(_ title: String, detail: String?, selected: Bool, enabled: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundColor(enabled ? .primary : .secondary)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            if selected {
                Image(systemName: "checkmark")
                    .foregroundColor(.accentColor)
            }
        }
    }

    private func detailText(for item: Item) -> String? {
        let path = relativePath(of: item.url)
        if item.loadedAtLaunch {
            return path.contains("/") ? path : nil
        }
        return path + NSLocalizedString(" · not loaded at launch", comment: "")
    }

    private func relativePath(of url: URL) -> String {
        let base = app.url.standardizedFileURL.path
        let full = url.standardizedFileURL.path
        if full.hasPrefix(base + "/") {
            return String(full.dropFirst(base.count + 1))
        }
        return url.lastPathComponent
    }

    private func reload() {
        do {
            let injector = try InjectorV3(app.url)
            let all = try injector.frameworkMachOsInBundle(app.url)
            let mainPath = injector.executableURL.standardizedFileURL.path
            let chainPaths = Set(((try? injector.linkedDylibsRecursivelyOfMachO(injector.executableURL)) ?? [])
                .map { $0.standardizedFileURL.path })

            var mainItems: [Item] = []
            var frameworkItems: [Item] = []
            var otherItems: [Item] = []

            for url in all {
                let path = url.standardizedFileURL.path
                let loaded = path == mainPath || chainPaths.contains(path)
                let item = Item(url: url, loadedAtLaunch: loaded)
                if path == mainPath {
                    mainItems.append(item)
                } else if path.contains(".framework/") {
                    frameworkItems.append(item)
                } else {
                    otherItems.append(item)
                }
            }

            var result: [Group] = []
            if !mainItems.isEmpty {
                result.append(Group(title: NSLocalizedString("Main Executable", comment: ""), items: mainItems))
            }
            if !frameworkItems.isEmpty {
                result.append(Group(title: NSLocalizedString("Frameworks", comment: ""), items: frameworkItems))
            }
            if !otherItems.isEmpty {
                result.append(Group(title: NSLocalizedString("Other Mach-O", comment: ""), items: otherItems))
            }

            groups = result
            loadError = nil
        } catch {
            groups = []
            loadError = error.localizedDescription
        }
    }
}
