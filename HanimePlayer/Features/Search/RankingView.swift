import SwiftUI

struct RankingView: View {
    @State private var vm = SearchViewModel()
    @State private var selectedSort = SearchOption.rankingSorts[0]
    let columns = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        VStack(spacing: 0) {
            Picker("排行", selection: $selectedSort) {
                ForEach(SearchOption.rankingSorts, id: \.self) { sort in
                    Text(Self.displayName(for: sort)).tag(sort)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            Group {
                switch vm.state {
                case .idle:
                    LoadingView()
                case .loading where vm.results.isEmpty:
                    LoadingView()
                case .noMoreData where vm.results.isEmpty:
                    EmptyStateView(message: "暂无排行数据", systemImage: "chart.bar")
                default:
                    resultsGrid
                }
            }
        }
        .navigationTitle(Self.displayName(for: selectedSort))
        .task { await vm.applySort(selectedSort) }
        .onChange(of: selectedSort) { _, newValue in
            Task { await vm.applySort(newValue) }
        }
        .refreshable { await vm.applySort(selectedSort) }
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

    private static func displayName(for sort: String) -> String {
        switch sort {
        case "本週排行": "本周排行"
        default: sort
        }
    }
}
