import SwiftUI
import SwiftData

struct CourseListView: View {

    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: CourseListViewModel?

    var body: some View {
        NavigationStack {
            Group {
                if let vm = viewModel {
                    content(vm: vm)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Courses")
            .toolbar {
                if let vm = viewModel, vm.isLoading {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        ProgressView()
                    }
                }
            }
        }
        .onAppear {
            if viewModel == nil {
                let repo = CourseRepository(context: context)
                let location = LocationService()
                let vm = CourseListViewModel(repository: repo, locationService: location)
                viewModel = vm
                vm.onAppear()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                viewModel?.appDidForeground()
            }
        }
    }

    @ViewBuilder
    private func content(vm: CourseListViewModel) -> some View {
        switch vm.loadState {

        case .idle, .locating, .loading where vm.courses.isEmpty:
            loadingView(vm: vm)

        case .error(let message):
            errorView(message: message, vm: vm)

        default:
            courseList(vm: vm)
        }
    }

    // MARK: - Sub-views

    private func loadingView(vm: CourseListViewModel) -> some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(vm.loadState.loadingMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func errorView(message: String, vm: CourseListViewModel) -> some View {
        ContentUnavailableView {
            Label("Couldn't Load Courses", systemImage: "wifi.slash")
        } description: {
            Text(message)
        } actions: {
            Button("Try Again") { vm.refresh() }
                .buttonStyle(.borderedProminent)
        }
    }

    private func courseList(vm: CourseListViewModel) -> some View {
        List {
            ForEach(vm.filteredCourses) { course in
                NavigationLink {
                    CourseDetailView(course: course)
                } label: {
                    CourseRowView(
                        course: course,
                        distance: vm.distance(to: course)
                    )
                }
            }
        }
        .searchable(text: Binding(
            get: { vm.searchText },
            set: { vm.searchText = $0 }
        ), prompt: "Search courses")
        .refreshable { vm.refresh() }
        .overlay {
            if vm.filteredCourses.isEmpty && !vm.isLoading {
                ContentUnavailableView.search(text: vm.searchText)
            }
        }
    }
}

// MARK: - LoadState helper

private extension CourseListViewModel.LoadState {
    var loadingMessage: String {
        switch self {
        case .locating: return "Finding your location…"
        case .loading:  return "Loading nearby courses…"
        default:        return "Loading…"
        }
    }
}
