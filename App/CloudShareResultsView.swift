#if os(iOS)
import SwiftUI
import TVCore

/// The iPad first sees providers and unique share counts, then the original resource titles and
/// source-reported update times. The share URL and account credentials are never displayed or logged.
struct CloudShareResultsView: View {
    let title: String
    let result: CloudShareCatalogResult
    let client: CatalogClient

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(title).font(.title2.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("网盘资源").font(.headline).foregroundStyle(.secondary)
                CloudShareGroupsGrid(result: result, client: client)
            }
            .frame(maxWidth: 1100, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("share.providers")
    }
}

/// Shared provider cards for both direct share responses and nested catalog directories.
struct CloudShareGroupsGrid: View {
    let result: CloudShareCatalogResult
    let client: CatalogClient
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16) {
            ForEach(result.groups) { group in
                RouteLink {
                    CloudShareResourceList(group: group, result: result, client: client)
                } label: {
                    CloudShareProviderCard(title: group.provider.title, provider: group.provider, count: group.resources.count)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("share.provider.\(group.provider.rawValue)")
            }
        }
    }
}

private struct CloudShareProviderCard: View {
    let title: String
    let provider: CloudShareProvider?
    let count: Int?
    var body: some View {
        HStack(spacing: 14) {
            if let provider { CloudShareMark(provider: provider) }
            else {
                Image(systemName: "cloud").font(.title2.weight(.semibold))
                    .foregroundStyle(Color.secondary).frame(width: 50, height: 50)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                Text(count.map { "\($0) 个资源" } ?? "资源数量未知")
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .contentShape(Rectangle())
    }
}

/// Keep the directory's original source ID and category metadata; the next page loads through the same catalog.
struct CloudShareProviderFolderCards: View {
    let entries: [Video]
    let client: CatalogClient
    var onVisible: (Video) -> Void = { _ in }
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16) {
            ForEach(entries) { video in
                let label = CloudShareFolderLabel(video.name)
                RouteLink {
                    CatalogDestination(video: video, client: client)
                } label: {
                    CloudShareProviderCard(title: label.provider?.title ?? label.name, provider: label.provider, count: label.count)
                }
                .buttonStyle(.plain)
                .onAppear { onVisible(video) }
                .accessibilityIdentifier("share.provider.folder")
            }
        }
        .accessibilityIdentifier("share.providers")
    }
}

private struct CloudShareResourceRow: View {
    let title: String
    let updated: CloudShareTimestamp?
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.body.weight(.medium))
                    .fixedSize(horizontal: false, vertical: true)
                Text(updated.map { "更新于 " + $0.display } ?? "更新时间未知")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 15)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

struct CloudShareFolderResourceRows: View {
    let entries: [Video]
    let client: CatalogClient
    var onVisible: (Video) -> Void = { _ in }
    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(entries) { video in
                RouteLink {
                    if !video.episodes.isEmpty, video.action == nil {
                        VideoDetailView(video: video, client: client, allowsAutomaticPlayback: false,
                                        prefetchedResource: video, allowsShareGrouping: false)
                    } else {
                        CatalogDestination(video: video, client: client)
                    }
                } label: {
                    CloudShareResourceRow(title: video.name, updated: CloudShareTimestamp(video.updatedAt))
                }
                .buttonStyle(.plain)
                .onAppear { onVisible(video) }
                .accessibilityIdentifier("share.resource")
                if video.id != entries.last?.id { Divider().padding(.horizontal, 16) }
            }
        }
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityIdentifier("share.resources")
    }
}

struct CloudShareFolderPage: View {
    let title: String
    let entries: [Video]
    let client: CatalogClient
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(title).font(.title2.weight(.semibold))
                if CloudShareFolderLabel.isProviderList(entries) {
                    Text("网盘资源").font(.headline).foregroundStyle(.secondary)
                    CloudShareProviderFolderCards(entries: entries, client: client)
                } else if let shares = CloudShareCatalogResult(entries: entries) {
                    CloudShareGroupsGrid(result: shares, client: client)
                } else {
                    CloudShareFolderResourceRows(entries: entries, client: client)
                }
            }
            .frame(maxWidth: 1100, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct CloudShareMark: View {
    let provider: CloudShareProvider
    private var tint: Color {
        switch provider {
        case .quark: Color.indigo
        case .uc: Color.orange
        case .aliyun: Color.purple
        case .baidu: Color.blue
        case .pan115: Color.teal
        case .pan123: Color.green
        case .xunlei: Color.cyan
        case .tianyi: Color.red
        }
    }
    var body: some View {
        Text(provider.mark).font(.system(size: 17, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: 50, height: 50)
            .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityHidden(true)
    }
}

private struct CloudShareResourceList: View {
    let group: CloudShareGroup
    let result: CloudShareCatalogResult
    let client: CatalogClient

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    CloudShareMark(provider: group.provider)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(group.provider.title).font(.title2.weight(.semibold))
                        Text("\(group.resources.count) 个资源").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.bottom, 10)
                LazyVStack(spacing: 0) {
                    ForEach(group.resources) { resource in
                        if let video = result.video(for: resource) {
                            RouteLink {
                                if video.isFolder {
                                    SiteView(site: client.site, origin: client.origin, jarURL: client.jarURL, folder: video)
                                } else {
                                    // A returned detail entry with its own episodes is already loaded. Otherwise
                                    // open its original id only now, and don't interpret the same answer as a group again.
                                    VideoDetailView(video: video, client: client, allowsAutomaticPlayback: false,
                                                    prefetchedResource: video.episodes.isEmpty ? nil : video,
                                                    allowsShareGrouping: false)
                                }
                            } label: {
                                CloudShareResourceRow(title: resource.title, updated: resource.updated)
                            }
                            .buttonStyle(.plain)
                            // Use an ordinal marker rather than including possibly sensitive share IDs.
                            .accessibilityIdentifier("share.resource")
                            if resource.id != group.resources.last?.id { Divider().padding(.horizontal, 16) }
                        }
                    }
                }
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
            .frame(maxWidth: 980, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(group.provider.title)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("share.resources")
    }
}
#endif
