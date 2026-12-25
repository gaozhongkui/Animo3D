import Combine
import SwiftUI
import UIKit

nonisolated enum ProfileSection: Int, CaseIterable { case header, pro, works }
nonisolated enum ProfileItem: Hashable, Sendable {
    case header
    case pro
    case empty
    case work(URL)
}

final class ProfileViewController: UIViewController {

    private typealias Section = ProfileSection
    private typealias Item = ProfileItem

    private var collectionView: UICollectionView!
    private var dataSource: UICollectionViewDiffableDataSource<Section, Item>!
    private var proObserver: AnyCancellable?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = LivoTheme.paperColor
        setupCollectionView()
        setupDataSource()
        reload()
        proObserver = ProStore.shared.$entitlement
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.reload() }

        NotificationCenter.default.addObserver(self, selector: #selector(reload),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
        WorksStore.shared.reload()
        reload()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    private func setupCollectionView() {
        let layout = UICollectionViewCompositionalLayout { index, env in
            guard let section = Section(rawValue: index) else { return nil }

            let containerWidth = env.container.effectiveContentSize.width
            let maxContentWidth: CGFloat = 720
            let sideInset: CGFloat = max(0, (containerWidth - maxContentWidth) / 2)

            switch section {
            case .header, .pro:
                return Self.singleColumn(
                    inset: sideInset + 18,
                    estimate: section == .header ? 270 : 84,
                    bottom: section == .header ? 14 : 18
                )
            case .works:
                if WorksStore.shared.works.isEmpty {
                    let empty = Self.singleColumn(inset: sideInset + 18, estimate: 238, bottom: 24)
                    empty.boundarySupplementaryItems = [Self.createHeader()]
                    return empty
                }

                let effectiveWidth = containerWidth - (sideInset * 2)
                let columns = effectiveWidth > 600 ? 4 : 3

                let itemSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1.0 / CGFloat(columns)), heightDimension: .fractionalHeight(1))
                let item = NSCollectionLayoutItem(layoutSize: itemSize)
                item.contentInsets = .init(top: 4, leading: 4, bottom: 4, trailing: 4)

                let rowHeight: CGFloat = effectiveWidth > 600 ? 180 : 150
                let groupSize = NSCollectionLayoutSize(widthDimension: .fractionalWidth(1), heightDimension: .absolute(rowHeight))
                let s = NSCollectionLayoutSection(group: NSCollectionLayoutGroup.horizontal(layoutSize: groupSize, repeatingSubitem: item, count: columns))
                s.contentInsets = .init(top: 4, leading: sideInset + 14, bottom: 32, trailing: sideInset + 14)
                s.boundarySupplementaryItems = [Self.createHeader()]
                return s
            }
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.backgroundColor = LivoTheme.paperColor
        collectionView.delegate = self
        view.addSubview(collectionView)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private static func singleColumn(
        inset: CGFloat,
        estimate: CGFloat,
        bottom: CGFloat
    ) -> NSCollectionLayoutSection {
        let size = NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1),
            heightDimension: .estimated(estimate)
        )
        let group = NSCollectionLayoutGroup.vertical(
            layoutSize: size,
            subitems: [NSCollectionLayoutItem(layoutSize: size)]
        )
        let section = NSCollectionLayoutSection(group: group)
        section.contentInsets = .init(top: 0, leading: inset, bottom: bottom, trailing: inset)
        return section
    }

    private static func createHeader() -> NSCollectionLayoutBoundarySupplementaryItem {
        NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(50)),
            elementKind: UICollectionView.elementKindSectionHeader,
            alignment: .top
        )
    }

    private func setupDataSource() {
        typealias Registration = UICollectionView.CellRegistration<UICollectionViewCell, Item>
        let headerReg = Registration { [weak self] cell, _, _ in
            cell.contentConfiguration = UIHostingConfiguration {
                CreatorHeader(
                    works: UsageStats.works,
                    viewed: UsageStats.communityViews,
                    days: UsageStats.daysActive,
                    settings: { [weak self] in self?.openSettings() }
                )
            }
            .margins(.all, 0)
        }
        let proReg = Registration { [weak self] cell, _, _ in
            cell.contentConfiguration = UIHostingConfiguration {
                ProBanner(plan: ProStore.shared.activeTier) { [weak self] in
                    self?.openPaywall()
                }
            }
            .margins(.all, 0)
        }
        let workReg = UICollectionView.CellRegistration<GalleryWorkCell, URL> { cell, _, url in
            cell.configure(url: url)
        }
        let emptyReg = Registration { [weak self] cell, _, _ in
            cell.contentConfiguration = UIHostingConfiguration {
                EmptyGallery { [weak self] in self?.openStudio() }
            }
            .margins(.all, 0)
        }

        dataSource = .init(collectionView: collectionView) { cv, indexPath, item in
            switch item {
            case .header: return cv.dequeueConfiguredReusableCell(using: headerReg, for: indexPath, item: item)
            case .pro:    return cv.dequeueConfiguredReusableCell(using: proReg, for: indexPath, item: item)
            case .empty:  return cv.dequeueConfiguredReusableCell(using: emptyReg, for: indexPath, item: item)
            case .work(let url): return cv.dequeueConfiguredReusableCell(using: workReg, for: indexPath, item: url)
            }
        }

        let titleReg = UICollectionView.SupplementaryRegistration<TitleHeader>(elementKind: UICollectionView.elementKindSectionHeader) { h, _, ip in
            let sec = Section(rawValue: ip.section)
            h.label.text = (sec == .works) ? L("My Creations") : ""
        }
        dataSource.supplementaryViewProvider = { cv, kind, ip in
            cv.dequeueConfiguredReusableSupplementary(using: titleReg, for: ip)
        }
    }

    @objc private func reload() {
        var snap = NSDiffableDataSourceSnapshot<Section, Item>()
        snap.appendSections([.header, .pro, .works])
        snap.appendItems([.header], toSection: .header)
        snap.appendItems([.pro], toSection: .pro)
        let works = WorksStore.shared.works
        snap.appendItems(works.isEmpty ? [.empty] : works.map { .work($0) }, toSection: .works)
        if dataSource.snapshot().indexOfItem(.pro) != nil {
            snap.reconfigureItems([.header, .pro])
        }
        dataSource.apply(snap, animatingDifferences: false)
    }

    private func openStudio() {
        let host = UIHostingController(rootView: StudioModal { [weak self] in self?.dismiss(animated: true) })
        host.modalPresentationStyle = .fullScreen
        present(host, animated: true)
    }
    private func openWork(_ url: URL) {
        let host = UIHostingController(rootView: WorkDetailView(url: url) { [weak self] in self?.dismiss(animated: true) })
        host.modalPresentationStyle = .fullScreen
        present(host, animated: true)
    }
    private func openPaywall() {
        let host = UIHostingController(rootView: PaywallView(
            onClose: { [weak self] in self?.dismiss(animated: true) },
            source: "profile"
        ))
        host.modalPresentationStyle = .fullScreen
        present(host, animated: true)
    }

    @objc private func openSettings() {
        HapticManager.light()
        let host = UIHostingController(rootView: SettingsView())
        host.modalPresentationStyle = .fullScreen
        present(host, animated: true)
    }

    static var versionString: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "v\(short) (\(build))"
    }
}

extension ProfileViewController: UICollectionViewDelegate {
    func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        cv.deselectItem(at: ip, animated: true)
        guard let item = dataSource.itemIdentifier(for: ip) else { return }
        switch item {
        case .work(let url): openWork(url)
        default: break
        }
    }
}

private struct CreatorHeader: View {
    let works: Int
    let viewed: Int
    let days: Int
    let settings: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                LivoMark()
                Text("Me").font(.title.bold()).tracking(-0.8)
                Spacer()
                CircleButton(system: "gearshape", action: settings)
                    .accessibilityLabel("Settings")
                    .accessibilityIdentifier("profile.settings")
            }
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Livo Creator")
                            .font(.title.bold().italic())
                            .tracking(-0.8)
                        Text("Exploring the infinity of 3D motion ✨")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image("ProDanceHipHop")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 120, height: 125)
                        .scaleEffect(1.34)
                        .background {
                            Circle()
                                .fill(LivoTheme.accent.opacity(0.09))
                                .scaleEffect(1.22)
                                .offset(y: 12)
                        }
                        .accessibilityHidden(true)
                }
                .padding(16)
                .background {
                    LinearGradient(
                        colors: [.clear, LivoTheme.accent.opacity(0.06)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
                .clipped()

                HStack(alignment: .top, spacing: 4) {
                    stat("Works", value: works.formattedAbbreviated)
                    Divider()
                    stat("Viewed", value: viewed.formattedAbbreviated)
                    Divider()
                    stat("Days", value: String(days))
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 16)
            }
            .foregroundStyle(LivoTheme.ink)
            .profileCard()
        }
    }

    private func stat(_ label: LocalizedStringKey, value: String) -> some View {
        VStack(spacing: 3) {
            Text(verbatim: value).font(.title3.bold())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    func profileCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return background(LivoTheme.surface)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.055)))
    }
}

private struct ProBanner: View {
    let plan: ProStore.Tier?
    let action: () -> Void

    private var subtitle: LocalizedStringKey {
        switch plan {
        case .lifetime: return "Lifetime Access"
        case .monthly: return "Monthly Subscription"
        case nil: return "Unlock All Characters"
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "crown")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(LivoTheme.charcoal, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan == nil ? "Upgrade Livo 3D Pro" : "Livo 3D Pro")
                        .font(.headline)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").accessibilityHidden(true)
            }
            .padding(16)
            .foregroundStyle(LivoTheme.ink)
            .profileCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("profile.pro")
    }
}

private struct GalleryIllustration: View {
    var body: some View {
        ZStack {
            poster("Armada", tint: 0xD6E4FA)
                .rotationEffect(.degrees(-14))
                .offset(x: -52, y: 5)
            poster("Belly_Dance", tint: 0xE7E8FF)
                .rotationEffect(.degrees(14))
                .offset(x: 52, y: 5)
            poster("Booty_Hip_Hop_Dance", tint: 0xC8DDFE)
                .scaleEffect(1.08)
            Image(systemName: "play.circle.fill")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.white, LivoTheme.cobalt)
                .offset(x: 26, y: 32)
        }
        .frame(height: 94)
        .accessibilityHidden(true)
    }

    private func poster(_ dance: String, tint: UInt) -> some View {
        DancePoster(id: dance)
            .frame(width: 60, height: 78)
            .background(Color(rgb: tint))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white, lineWidth: 2))
            .shadow(color: .black.opacity(0.12), radius: 5, y: 3)
    }
}

private struct EmptyGallery: View {
    let openStudio: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            GalleryIllustration()
            VStack(spacing: 5) {
                Text("No Creations Yet").font(.headline)
                Text("Pick a character and a dance to get started.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            Button(action: openStudio) {
                Label("Create", systemImage: "plus")
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .frame(minHeight: 44)
                    .background(LivoTheme.cobalt, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("profile.create")
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .profileCard()
    }
}

private final class TitleHeader: UICollectionReusableView {
    let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 21, weight: .bold)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4), label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)])
    }
    required init?(coder: NSCoder) { fatalError() }
}

// MARK: - SwiftUI mounting

struct ProfileView: View {
    var body: some View {
        ProfileNav()
            .background(LivoTheme.paper.ignoresSafeArea())
            .trackScreen("Me")
    }
}

private struct ProfileNav: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UINavigationController {
        return UINavigationController(rootViewController: ProfileViewController())
    }
    func updateUIViewController(_ vc: UINavigationController, context: Context) {}
}

private struct StudioModal: View {
    let onClose: () -> Void
    var body: some View {
        NavigationStack {
            DanceStudioView().toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: onClose) { Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(.primary) }
                }
            }
        }
    }
}
