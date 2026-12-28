import SwiftUI

// CUSTOM: coda02-port — five-tab Explore cards use provider capabilities and Coda-17 routes, including installed script providers.
struct ExploreView: View {
    @ObservedObject private var aggregate = AggregateMode.shared
    private var phoneLayout = PhonePageLayout()

    private var providers: [MusicProvider] { aggregate.browsingProviders }

    var body: some View {
        ScenePreservingScrollView {
            LazyVStack(alignment: .leading, spacing: HomeLayout.sectionSpacing) {
                ForEach(providers) { provider in
                    providerSection(provider)
                }
                if providers.isEmpty {
                    EmptyStateView(
                        icon: "safari",
                        title: "没有可探索的平台",
                        subtitle: "启用平台后，这里会按平台展示推荐歌单和排行榜"
                    )
                    .frame(maxWidth: .infinity, minHeight: 280)
                }
                PlayerClearanceSpacer()
            }
            .padding(.horizontal, phoneLayout.contentInset)
        }
    }

    private func providerSection(_ provider: MusicProvider) -> some View {
        if provider.isBilibiliSearchProvider {
            return AnyView(bilibiliSection(provider))
        }
        let playlistSlots = provider.homeDiscoverySlots.filter {
            !provider.showsSongRows($0) && $0 != .radios
        }
        let recommendationTitle = playlistSlots.first.map {
            LocalizedStringKey(provider.homeTitle(for: $0))
        } ?? LocalizedStringKey("推荐歌单")
        let recommendationDestination: Destination
        if let slot = playlistSlots.first {
            recommendationDestination = .aggregate(AggregatePage.discovery(provider, slot))
        } else if let shelf = (provider.platform as? any PlatformExplore)?.exploreShelves.first(where: {
            $0.feed == .recommended || $0.tier == .recommended
        }) {
            recommendationDestination = .providerPlaylistCategory(provider, shelf.title, shelf.feed)
        } else {
            recommendationDestination = .providerPlaylistCategories(provider)
        }

        return AnyView(VStack(alignment: .leading, spacing: Theme.Spacing.control) {
            Text(provider.name)
                .font(Theme.Typography.sectionTitle)
                .lineLimit(1)

            HStack(spacing: Theme.Spacing.control) {
                browseCard(recommendationTitle, icon: "sparkles", destination: recommendationDestination)
                browseCard("其他歌单", icon: "music.note.list", destination: .providerPlaylistCategories(provider))
                if provider.supports(.toplists) {
                    browseCard("排行榜", icon: "chart.bar", destination: .providerToplists(provider))
                }
            }
        }
        .padding(Theme.Spacing.component)
        .foregroundStyle(.white)
        .background {
            GeometryReader { geometry in
                MusicAccountCardBackground(style: .flowing(provider), size: geometry.size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                .strokeBorder(.white.opacity(0.24), lineWidth: 0.5)
        }
        .accessibilityIdentifier("explore-provider-\(provider.rawValue)")
        )
    }

    private func bilibiliSection(_ provider: MusicProvider) -> some View {
        let canSearchVideos = provider.supports(.searchSongs)
        return AnyView(VStack(alignment: .leading, spacing: Theme.Spacing.control) {
            Text(provider.name)
                .font(Theme.Typography.sectionTitle)
                .lineLimit(1)

            HStack(spacing: Theme.Spacing.control) {
                if canSearchVideos {
                    browseCard(
                        "推荐歌单",
                        icon: "sparkles",
                        destination: .searchKind(SearchKindRoute(
                            query: "推荐歌单",
                            kind: .songs,
                            source: .platform(provider)
                        ))
                    )
                }
                browseCard(
                    "其他歌单",
                    icon: "music.note.list",
                    destination: .providerPlaylistCategories(provider)
                )
                if provider.supports(.toplists) {
                    browseCard("排行榜", icon: "chart.bar", destination: .providerToplists(provider))
                } else if canSearchVideos {
                    browseCard(
                        "排行榜",
                        icon: "chart.bar",
                        destination: .searchKind(SearchKindRoute(
                            query: "音乐排行榜",
                            kind: .songs,
                            source: .platform(provider)
                        ))
                    )
                }
            }
            if !canSearchVideos && !provider.supports(.toplists)
                && !provider.supports(.searchPlaylists) {
                Text("该插件尚未提供视频搜索或排行榜能力")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.white.opacity(0.82))
            }
        }
        .padding(Theme.Spacing.component)
        .foregroundStyle(.white)
        .background {
            GeometryReader { geometry in
                MusicAccountCardBackground(style: .flowing(provider), size: geometry.size)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                .strokeBorder(.white.opacity(0.24), lineWidth: 0.5)
        }
        .accessibilityIdentifier("explore-bilibili-\(provider.rawValue)"))
    }

    private func browseCard(_ title: LocalizedStringKey, icon: String, destination: Destination) -> some View {
        NavigationLink(value: destination) {
            VStack(alignment: .leading, spacing: Theme.Spacing.control) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                Text(title)
                    .font(Theme.Typography.secondary.weight(.medium))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .padding(.horizontal, Theme.Spacing.component)
            .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.cardPress)
    }
}

/// Every aggregated platform's charts, one two-row cover shelf per platform.
struct ToplistsView: View {
    @EnvironmentObject private var account: AccountStore
    @Environment(\.openDestination) private var openDestination
    @ObservedObject private var aggregate = AggregateMode.shared
    @ObservedObject private var model = HomeViewModel.aggregateToplists

    var body: some View {
        let providers = aggregate.browsingProviders
        ScenePreservingScrollView {
            VStack(alignment: .leading, spacing: HomeLayout.sectionSpacing) {
                ForEach(providers.filter { $0.supports(.toplists) }) { provider in
                    VStack(alignment: .leading, spacing: HomeLayout.headerSpacing) {
                        AggregateSectionHeader(provider: provider, title: provider.name) {
                            openDestination(.providerToplists(provider))
                        }
                        content(of: provider, providers: providers)
                    }
                }
                PlayerClearanceSpacer()
            }
            .padding(.top, Theme.Layout.contentInset)
        }
        .navigationTitle("排行榜")
        .panelRefresh(key: "aggregate-toplists:\(providers.map(\.rawValue).joined(separator: "|"))") { force in
            await model.loadToplists(of: providers, force: force)
        }
    }

    @ViewBuilder
    private func content(of provider: MusicProvider, providers: [MusicProvider]) -> some View {
        if let charts = model.toplistsByProvider[provider], !charts.isEmpty {
            HomeCoverShelf(items: charts, cardWidth: HomeLayout.coverSize) { toplist in
                NavigationLink(value: Destination.playlist(toplist.id)) {
                    ToplistCoverCard(toplist: toplist, size: HomeLayout.coverSize,
                                     cornerRadius: HomeLayout.coverCornerRadius)
                }
                .buttonStyle(.interactiveCard)
            }
        } else if model.failedToplistProviders.contains(provider) {
            ErrorStateView(message: String(localized: "网络连接失败")) {
                Task { await model.loadToplists(of: providers, force: true) }
            }
            .padding(.horizontal, Theme.Layout.contentInset)
        } else if model.toplistsByProvider[provider] == nil {
            ProgressView().frame(maxWidth: .infinity, minHeight: 120)
        } else {
            Text("暂无内容").foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 120)
        }
    }
}

/// A chart as a cover card, titled by its name and update schedule.
struct ToplistCoverCard: View {
    let toplist: ToplistItem
    var size: CGFloat = Theme.Layout.cardSize
    var cornerRadius: CGFloat = Theme.Radius.cover

    var body: some View {
        CoverCardBody(coverURL: toplist.coverImgUrl?.resizedImageURL(384), playlistID: toplist.id,
                      title: toplist.name, subtitle: toplist.updateFrequency,
                      size: size, cornerRadius: cornerRadius, reservesTitleSpace: true)
    }
}

/// All charts of one platform, opened from its shelf header on the charts page.
struct ProviderToplistsView: View {
    let provider: MusicProvider
    @ObservedObject private var aggregate = AggregateMode.shared
    @ObservedObject private var model = HomeViewModel.aggregateToplists

    var body: some View {
        let providers = aggregate.browsingProviders
        ScenePreservingScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.component) {
                HStack(spacing: Theme.Spacing.control) {
                    PlatformMark(provider: provider, size: 32)
                    Text(provider.name).font(Theme.Typography.detailTitle).lineLimit(1)
                }
                if let charts = model.toplistsByProvider[provider], !charts.isEmpty {
                    CardGrid {
                        ForEach(charts) { toplist in
                            NavigationLink(value: Destination.playlist(toplist.id)) {
                                ToplistCoverCard(toplist: toplist)
                            }
                            .buttonStyle(.cardPress)
                        }
                    }
                } else if model.failedToplistProviders.contains(provider) {
                    ErrorStateView(message: String(localized: "网络连接失败")) {
                        Task { await model.loadToplists(of: providers, force: true) }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                }
                PlayerClearanceSpacer()
            }
            .padding(.horizontal, Theme.Layout.contentInset)
            .padding(.top, Theme.Layout.contentInset)
        }
        .navigationTitle(provider.name)
        .panelRefresh(key: "aggregate-toplists:\(providers.map(\.rawValue).joined(separator: "|"))") { force in
            await model.loadToplists(of: providers, force: force)
        }
    }
}
