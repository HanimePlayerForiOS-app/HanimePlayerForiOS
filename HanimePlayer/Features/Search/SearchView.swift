import SwiftUI

struct SearchView: View {
    @State private var vm: SearchViewModel
    @State private var showFilters = false
    @State private var searchText = ""

    let columns = [GridItem(.flexible()), GridItem(.flexible())]

    init(vm: SearchViewModel) {
        _vm = State(initialValue: vm)
    }

    var body: some View {
        Group {
            switch vm.state {
            case .idle:
                EmptyStateView(message: "搜索动画", systemImage: "magnifyingglass")
            case .loading where vm.results.isEmpty:
                LoadingView()
            case .noMoreData where vm.results.isEmpty:
                EmptyStateView(message: "没有结果", systemImage: "tray")
            default:
                resultsGrid
            }
        }
        .navigationTitle("搜索")
        .searchable(text: $searchText, prompt: "搜索动画...")
        .onSubmit(of: .search) {
            vm.filters.query = searchText
            Task { await vm.search() }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showFilters = true
                } label: {
                    Label("筛选", systemImage: "slider.horizontal.3")
                }
            }
        }
        .sheet(isPresented: $showFilters) {
            SearchFiltersView(filters: $vm.filters) {
                showFilters = false
                Task { await vm.search() }
            }
        }
    }

    private var resultsGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(vm.results) { info in
                    HanimeCardView(info: info, width: (UIScreen.main.bounds.width - 48) / 2)
                        .onAppear {
                            if info.id == vm.results.last?.id {
                                Task { await vm.loadNextPage() }
                            }
                        }
                }
            }
            .padding(.horizontal)
            if case .loading = vm.state {
                ProgressView().padding()
            }
        }
    }
}

struct SearchFiltersView: View {
    @Binding var filters: SearchFilters
    let onApply: () -> Void

    @State private var tempFilters: SearchFilters

    init(filters: Binding<SearchFilters>, onApply: @escaping () -> Void) {
        self._filters = filters
        self.onApply = onApply
        self._tempFilters = State(initialValue: filters.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("类型") {
                    Picker("类型", selection: $tempFilters.genre) {
                        Text("全部").tag("")
                        ForEach(SearchOption.genres.dropFirst(), id: \.self) { g in
                            Text(g).tag(g)
                        }
                    }
                    .pickerStyle(.menu)
                }
                Section("排序") {
                    Picker("排序", selection: $tempFilters.sort) {
                        Text("默认").tag("")
                        ForEach(SearchOption.sorts.dropFirst(), id: \.self) { s in
                            Text(s).tag(s)
                        }
                    }
                    .pickerStyle(.menu)
                }
                Section("时长") {
                    Picker("时长", selection: $tempFilters.duration) {
                        ForEach(Array(zip(SearchOption.durations, SearchOption.durationLabels)), id: \.0) { dur, label in
                            Text(label).tag(dur)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section("宽松匹配") {
                    Toggle("宽松匹配", isOn: $tempFilters.broadMatch)
                }
            }
            .navigationTitle("筛选条件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { onApply() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("应用") {
                        filters = tempFilters
                        onApply()
                    }
                }
            }
        }
    }
}
