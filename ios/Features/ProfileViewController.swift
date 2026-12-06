import UIKit

/// Native profile screen for a Swimmer or a Club / Nation.
/// Uses a Flighty-inspired hero header, compact summary KPI strip, native UINavigationItem
/// actions (Follow / Share / More menu), native UISegmentedControl / hairline filter rails,
/// and the shared Option D race cards with metallic placement badges.
final class ProfileViewController: UIViewController {
  typealias Fields = [String: Any]

  enum Subject {
    case swimmer(id: String)
    case club(name: String)
  }

  private let subject: Subject
  private let loadSwimmer: ((String) -> (swimmer: Fields, swims: [Fields], key: String, clock: String)?)?
  private let loadClub: ((String) -> (name: String, swimmerCount: Int, upcoming: [Fields], completed: [Fields], clock: String)?)?
  private let isFollowed: () -> Bool
  private let isMe: (() -> Bool)?
  private let onToggleFollow: () -> Void
  private let onToggleMe: (() -> Void)?
  private let onOpenClub: (String) -> Void
  private let onOpenSwimmer: (Fields) -> Void
  private let onPreviewSwimmer: (Fields) -> UIViewController?
  private let onPreviewClub: (String) -> UIViewController?
  private let onEvent: (String) -> Void
  private let onTotalResults: (String) -> Void
  private let onHeat: (String, String) -> Void
  private let onSwim: (String, String) -> Void
  private let makeSharePayload: ((Fields, String, [Fields]) -> SharePayloadV1?)?
  private var tick: Timer?

  private let scrollView = UIScrollView()
  private let content = UIStackView()
  private let startsView = MeetStartsView()
  private let heroContainer = UIStackView()

  init(swimmerID: String,
       load: @escaping (String) -> (swimmer: Fields, swims: [Fields], key: String, clock: String)?,
       isFollowed: @escaping () -> Bool,
       isMe: @escaping () -> Bool,
       onToggleFollow: @escaping () -> Void,
       onToggleMe: @escaping () -> Void,
       onOpenClub: @escaping (String) -> Void,
       onOpenSwimmer: @escaping (Fields) -> Void,
       onPreviewSwimmer: @escaping (Fields) -> UIViewController?,
       onPreviewClub: @escaping (String) -> UIViewController?,
       onEvent: @escaping (String) -> Void,
       onTotalResults: @escaping (String) -> Void,
       onHeat: @escaping (String, String) -> Void,
       onSwim: @escaping (String, String) -> Void,
       makeSharePayload: @escaping (Fields, String, [Fields]) -> SharePayloadV1?) {
    self.subject = .swimmer(id: swimmerID)
    self.loadSwimmer = load
    self.loadClub = nil
    self.isFollowed = isFollowed
    self.isMe = isMe
    self.onToggleFollow = onToggleFollow
    self.onToggleMe = onToggleMe
    self.onOpenClub = onOpenClub
    self.onOpenSwimmer = onOpenSwimmer
    self.onPreviewSwimmer = onPreviewSwimmer
    self.onPreviewClub = onPreviewClub
    self.onEvent = onEvent
    self.onTotalResults = onTotalResults
    self.onHeat = onHeat
    self.onSwim = onSwim
    self.makeSharePayload = makeSharePayload
    super.init(nibName: nil, bundle: nil)
  }

  init(clubName: String,
       load: @escaping (String) -> (name: String, swimmerCount: Int, upcoming: [Fields], completed: [Fields], clock: String)?,
       isFollowed: @escaping () -> Bool,
       onToggleFollow: @escaping () -> Void,
       onOpenClub: @escaping (String) -> Void,
       onOpenSwimmer: @escaping (Fields) -> Void,
       onPreviewSwimmer: @escaping (Fields) -> UIViewController?,
       onPreviewClub: @escaping (String) -> UIViewController?,
       onEvent: @escaping (String) -> Void,
       onTotalResults: @escaping (String) -> Void,
       onHeat: @escaping (String, String) -> Void,
       onSwim: @escaping (String, String) -> Void) {
    self.subject = .club(name: clubName)
    self.loadSwimmer = nil
    self.loadClub = load
    self.isFollowed = isFollowed
    self.isMe = nil
    self.onToggleFollow = onToggleFollow
    self.onToggleMe = nil
    self.onOpenClub = onOpenClub
    self.onOpenSwimmer = onOpenSwimmer
    self.onPreviewSwimmer = onPreviewSwimmer
    self.onPreviewClub = onPreviewClub
    self.onEvent = onEvent
    self.onTotalResults = onTotalResults
    self.onHeat = onHeat
    self.onSwim = onSwim
    self.makeSharePayload = nil
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = DS.Color.canvas
    navigationItem.largeTitleDisplayMode = .never

    scrollView.alwaysBounceVertical = true
    scrollView.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(scrollView)
    NSLayoutConstraint.activate([
      scrollView.topAnchor.constraint(equalTo: view.topAnchor),
      scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])

    content.axis = .vertical
    content.spacing = 0
    content.translatesAutoresizingMaskIntoConstraints = false
    scrollView.addSubview(content)
    NSLayoutConstraint.activate([
      content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
      content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
      content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
      content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
      content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
    ])

    heroContainer.axis = .vertical
    heroContainer.spacing = 12
    heroContainer.isLayoutMarginsRelativeArrangement = true
    heroContainer.directionalLayoutMargins = .init(top: 12, leading: 16, bottom: 4, trailing: 16)
    content.addArrangedSubview(heroContainer)

    startsView.directionalLayoutMargins = .init(top: 8, leading: 16, bottom: 24, trailing: 16)
    startsView.onClub = { [weak self] club in self?.onOpenClub(club) }
    startsView.onProfile = { [weak self] person in self?.onOpenSwimmer(person) }
    startsView.onPreviewSwimmer = { [weak self] person in self?.onPreviewSwimmer(person) }
    startsView.onPreviewClub = { [weak self] club in self?.onPreviewClub(club) }
    startsView.onEvent = { [weak self] event in self?.onEvent(event) }
    startsView.onTotalResults = { [weak self] event in self?.onTotalResults(event) }
    startsView.onHeat = { [weak self] event, heat in self?.onHeat(event, heat) }
    startsView.onSwim = { [weak self] swimmer, event in self?.onSwim(swimmer, event) }
    startsView.onFilterChange = { [weak self] in self?.render() }
    content.addArrangedSubview(startsView)

    registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitUserInterfaceStyle.self]) {
      (controller: ProfileViewController, _) in
      controller.render()
    }
    render()
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    render()
    tick?.invalidate()
    tick = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
      self?.render()
    }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    tick?.invalidate()
    tick = nil
  }

  deinit {
    tick?.invalidate()
  }

  func refresh() {
    render()
  }

  private func render() {
    switch subject {
    case .swimmer(let id):
      guard let data = loadSwimmer?(id) else { return }
      renderSwimmer(swimmer: data.swimmer, swims: data.swims, clock: data.clock)
    case .club(let name):
      guard let data = loadClub?(name) else { return }
      renderClub(name: data.name, swimmerCount: data.swimmerCount,
                 upcoming: data.upcoming, completed: data.completed, clock: data.clock)
    }
  }

  // MARK: - Swimmer Profile

  private func renderSwimmer(swimmer: Fields, swims: [Fields], clock: String) {
    let first = swimmer["firstName"] as? String ?? ""
    let last = swimmer["lastName"] as? String ?? ""
    let fullName = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
    let clubs = swimmer["clubs"] as? [String] ?? []
    let jahrgang = swimmer["jahrgang"] as? Int
    let followed = isFollowed()
    let mine = isMe?() ?? false

    navigationItem.title = fullName
    configureNavBar(followed: followed, isMe: mine, showMeOption: true) { controller in
      guard case .swimmer(let id) = controller.subject, let data = controller.loadSwimmer?(id),
        let payload = controller.makeSharePayload?(data.swimmer, data.key, data.swims) else { return }
      controller.present(ShareStartsSheetController(payload: payload), animated: true)
    }

    heroContainer.arrangedSubviews.forEach { $0.removeFromSuperview() }

    // Monogram avatar + Name + Jahrgang + tappable club badges
    let avatar = DS.swimmerAvatar(firstName: first, lastName: last)

    let nameLabel = DS.label(fullName, size: 24, weight: .heavy, style: .title2)
    nameLabel.accessibilityTraits.insert(.header)

    var subParts: [UIView] = []
    if let jahrgang {
      subParts.append(DS.label("Jg. \(jahrgang)", size: 13.5, weight: .semibold, style: .footnote,
                            color: .secondaryLabel, mono: true))
    }
    if mine {
      subParts.append(statusPill("Mein Profil", color: DS.Color.positive.ink))
    } else if followed {
      subParts.append(statusPill("Gefolgt", color: .systemBlue))
    }
    let metaLine = hStack(subParts + [UIView()], spacing: 6)
    metaLine.alignment = .center

    let titleCol = vStack([nameLabel, metaLine], spacing: 4)
    let identityRow = hStack([avatar, titleCol], spacing: 12)
    identityRow.alignment = .center

    var heroCardItems: [UIView] = [identityRow]

    // Tappable club chips (with long-press Peek & Pop!)
    if !clubs.isEmpty {
      let clubButtons: [UIButton] = clubs.map { club in
        var cfg = UIButton.Configuration.plain()
        cfg.buttonSize = .mini
        cfg.cornerStyle = .capsule
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 4.5, leading: 9, bottom: 4.5, trailing: 9)
        var t = AttributedString(club)
        t.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 12.5, weight: .semibold))
        t.foregroundColor = DS.Color.accent.ink
        cfg.attributedTitle = t
        cfg.image = UIImage(systemName: "person.3", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold))
        cfg.imagePadding = 5
        cfg.baseForegroundColor = DS.Color.accent.ink
        var bg = UIBackgroundConfiguration.clear()
        bg.backgroundColor = DS.Color.accent.softFill
        bg.strokeColor = DS.Color.accent.border
        bg.strokeWidth = 1 / max(traitCollection.displayScale, 1)
        bg.cornerRadius = 999
        cfg.background = bg
        let btn = UIButton(configuration: cfg, primaryAction: UIAction { [weak self] _ in
          self?.onOpenClub(club)
        })
        btn.setContentHuggingPriority(.required, for: .horizontal)
        btn.accessibilityIdentifier = "profile-club-\(club)"
        attachPreview(to: btn,
                      preview: { [weak self] in self?.onPreviewClub(club) },
                      openTitle: "Vereinsübersicht öffnen",
                      onOpen: { [weak self] in self?.onOpenClub(club) })
        return btn
      }
      let clubRail = DS.rail(clubButtons, identifier: "profile-club-rail", minHeight: 32, spacing: 6)
      heroCardItems.append(clubRail)
    }

    // Native primary action buttons: Follow + "Das bin ich"
    let followBtn = actionButton(
      title: followed ? "Gefolgt" : "Folgen",
      image: followed ? "checkmark" : "plus",
      prominent: !followed,
      tint: .systemBlue
    ) { [weak self] in
      UISelectionFeedbackGenerator().selectionChanged()
      self?.onToggleFollow()
      self?.render()
    }
    followBtn.accessibilityIdentifier = "profile-follow-button"

    let meBtn = actionButton(
      title: mine ? "Mein Profil" : "Das bin ich",
      image: mine ? "person.crop.circle.fill.badge.checkmark" : "person.crop.circle",
      prominent: false,
      tint: mine ? .systemGreen : .label
    ) { [weak self] in
      UISelectionFeedbackGenerator().selectionChanged()
      self?.onToggleMe?()
      self?.render()
    }
    meBtn.accessibilityIdentifier = "profile-me-button"

    let actionRow = hStack([followBtn, meBtn], spacing: 8)
    if traitCollection.preferredContentSizeCategory.isAccessibilityCategory {
      actionRow.axis = .vertical
      actionRow.distribution = .fill
    } else {
      actionRow.distribution = .fillEqually
    }
    heroCardItems.append(actionRow)

    let heroCard = vStack(heroCardItems, spacing: 12,
                          padding: .init(top: 14, leading: 14, bottom: 14, trailing: 14))
    styleCard(heroCard)
    heroContainer.addArrangedSubview(heroCard)

    // Compact KPI strip (Starts · Offen · Medaillen / Bestzeit-Verbesserungen)
    let kpis = buildMetricsStrip(swims: swims, swimmerCount: nil)
    if let kpis { heroContainer.addArrangedSubview(kpis) }

    // Render swimmer starts with full Option D cards + metallic badges + filters
    startsView.renderSwimmerProfile(swimmer: swimmer, swims: swims, clock: clock)
  }

  // MARK: - Club / Nation Profile

  private func renderClub(name: String, swimmerCount: Int, upcoming: [Fields], completed: [Fields], clock: String) {
    let followed = isFollowed()
    navigationItem.title = name
    configureNavBar(followed: followed, isMe: false, showMeOption: false) { controller in
      let text = controller.shareTextForClub(name: name, upcoming: upcoming, completed: completed)
      let share = UIActivityViewController(activityItems: [text], applicationActivities: nil)
      share.popoverPresentationController?.sourceView = controller.view
      share.popoverPresentationController?.sourceRect = controller.view.bounds
      controller.present(share, animated: true)
    }

    heroContainer.arrangedSubviews.forEach { $0.removeFromSuperview() }

    let avatar = DS.groupAvatar()

    let nameLabel = DS.label(name, size: 22, weight: .heavy, style: .title2)
    nameLabel.accessibilityTraits.insert(.header)

    let countText = swimmerCount == 1 ? "1 Schwimmer" : "\(swimmerCount) Schwimmer"
    var subParts: [UIView] = [
      DS.label(countText, size: 13.5, weight: .semibold, style: .footnote, color: .secondaryLabel, mono: true),
    ]
    if followed {
      subParts.append(statusPill("Gefolgt", color: .systemBlue))
    }
    let metaLine = hStack(subParts + [UIView()], spacing: 6)
    metaLine.alignment = .center

    let titleCol = vStack([nameLabel, metaLine], spacing: 4)
    let identityRow = hStack([avatar, titleCol], spacing: 12)
    identityRow.alignment = .center

    let followBtn = actionButton(
      title: followed ? "Verein gefolgt" : "Verein folgen",
      image: followed ? "checkmark" : "plus",
      prominent: !followed,
      tint: .systemBlue
    ) { [weak self] in
      UISelectionFeedbackGenerator().selectionChanged()
      self?.onToggleFollow()
      self?.render()
    }
    followBtn.accessibilityIdentifier = "profile-follow-button"

    let heroCard = vStack([identityRow, followBtn], spacing: 12,
                          padding: .init(top: 14, leading: 14, bottom: 14, trailing: 14))
    styleCard(heroCard)
    heroContainer.addArrangedSubview(heroCard)

    let kpis = buildMetricsStrip(swims: upcoming + completed, swimmerCount: swimmerCount)
    if let kpis { heroContainer.addArrangedSubview(kpis) }

    startsView.renderClubProfile(club: name, upcoming: upcoming, completed: completed, clock: clock)
  }

  // MARK: - Navigation Bar Actions

  private func configureNavBar(followed: Bool, isMe: Bool, showMeOption: Bool,
                               onShare: @escaping (ProfileViewController) -> Void) {
    let shareItem = UIBarButtonItem(
      image: UIImage(systemName: "square.and.arrow.up"),
      primaryAction: UIAction { [weak self] _ in
        guard let self else { return }
        onShare(self)
      })
    shareItem.accessibilityLabel = "Teilen"

    var menuActions: [UIAction] = [
      UIAction(
        title: followed ? "Nicht mehr folgen" : "Folgen",
        image: UIImage(systemName: followed ? "person.badge.minus" : "person.badge.plus"),
        attributes: followed ? .destructive : []
      ) { [weak self] _ in
        self?.onToggleFollow()
        self?.render()
      },
    ]
    if showMeOption {
      menuActions.append(UIAction(
        title: isMe ? "Eigenes Profil entfernen" : "Als mein Profil festlegen",
        image: UIImage(systemName: isMe ? "person.crop.circle.badge.xmark" : "person.crop.circle.badge.checkmark")
      ) { [weak self] _ in
        self?.onToggleMe?()
        self?.render()
      })
    }
    let moreItem = UIBarButtonItem(image: UIImage(systemName: "ellipsis.circle"),
                                   menu: UIMenu(children: menuActions))
    moreItem.accessibilityLabel = "Weitere Optionen"
    navigationItem.rightBarButtonItems = [moreItem, shareItem]
  }

  // MARK: - Metrics Strip

  private func buildMetricsStrip(swims: [Fields], swimmerCount: Int?) -> UIView? {
    guard !swims.isEmpty else { return nil }
    let total = swims.count
    let upcoming = swims.filter { ($0["phase"] as? String) != "done" }.count

    // Count Gold / Silver / Bronze across medal-awarding swims (best place per swim).
    var gold = 0, silver = 0, bronze = 0
    var improved = 0
    for swim in swims {
      if swim["awardsMedals"] as? Bool == true,
         let places = swim["places"] as? [Fields],
         let best = places.compactMap({ ($0["place"] as? NSNumber)?.intValue }).min() {
        switch best {
        case 1: gold += 1
        case 2: silver += 1
        case 3: bronze += 1
        default: break
        }
      }
      if swim["status"] == nil,
         let swimTime = (swim["swimTime"] as? NSNumber)?.intValue,
         let entryTime = (swim["entryTime"] as? NSNumber)?.intValue,
         swimTime < entryTime {
        improved += 1
      }
    }

    var tiles: [UIView] = [
      metricTile(value: "\(total)", label: "Starts", color: .label),
      metricTile(value: "\(upcoming)", label: "Offen", color: upcoming > 0 ? .systemBlue : .secondaryLabel),
    ]
    let totalMedals = gold + silver + bronze
    if totalMedals > 0 {
      let medalSummary = medalTile(gold: gold, silver: silver, bronze: bronze)
      tiles.append(medalSummary)
    } else if improved > 0 {
      tiles.append(metricTile(value: "\(improved)", label: "Verbessert", color: DS.Color.positive.ink))
    } else if let swimmerCount {
      tiles.append(metricTile(value: "\(swimmerCount)", label: "Aktive", color: .label))
    }

    let strip = hStack(tiles, spacing: 8)
    strip.distribution = .fillEqually
    return strip
  }

  private func metricTile(value: String, label text: String, color: UIColor) -> UIView {
    let v = DS.label(value, size: 18, weight: .heavy, style: .headline, color: color, mono: true)
    let k = DS.label(text, size: 11, weight: .semibold, style: .caption2, color: .secondaryLabel)
    let box = vStack([v, k], spacing: 2, padding: .init(top: 10, leading: 10, bottom: 10, trailing: 10))
    box.alignment = .center
    styleCard(box)
    return box
  }

  private func medalTile(gold: Int, silver: Int, bronze: Int) -> UIView {
    var parts: [UIView] = []
    if gold > 0 { parts.append(medalDot(count: gold, color: UIColor(red: 0.85, green: 0.65, blue: 0.13, alpha: 1))) }
    if silver > 0 { parts.append(medalDot(count: silver, color: UIColor(red: 0.56, green: 0.60, blue: 0.66, alpha: 1))) }
    if bronze > 0 { parts.append(medalDot(count: bronze, color: UIColor(red: 0.72, green: 0.45, blue: 0.24, alpha: 1))) }
    let row = hStack(parts, spacing: 6)
    row.alignment = .center
    let k = DS.label("Medaillen", size: 11, weight: .semibold, style: .caption2, color: .secondaryLabel)
    let box = vStack([row, k], spacing: 3, padding: .init(top: 10, leading: 8, bottom: 10, trailing: 8))
    box.alignment = .center
    styleCard(box)
    return box
  }

  private func medalDot(count: Int, color: UIColor) -> UIView {
    let dot = UIView()
    dot.backgroundColor = color
    dot.layer.cornerRadius = 4.5
    dot.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      dot.widthAnchor.constraint(equalToConstant: 9),
      dot.heightAnchor.constraint(equalToConstant: 9),
    ])
    let num = DS.label("\(count)", size: 15, weight: .heavy, style: .subheadline, color: .label, mono: true)
    let pair = hStack([dot, num], spacing: 3)
    pair.alignment = .center
    return pair
  }

  // MARK: - Share Text

  private func shareTextForClub(name: String, upcoming: [Fields], completed: [Fields]) -> String {
    let total = upcoming.count + completed.count
    return "\(name) · \(upcoming.count) anstehend, \(completed.count) beendet (\(total) Starts)"
  }

  // MARK: - UI Helpers

  private func statusPill(_ title: String, color: UIColor) -> UIView {
    let lbl = DS.label(title, size: 11, weight: .bold, style: .caption2, color: color)
    let box = UIView()
    box.backgroundColor = color.withAlphaComponent(0.13)
    box.layer.cornerRadius = 5
    box.layer.cornerCurve = .continuous
    box.addSubview(lbl)
    lbl.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      lbl.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 6),
      lbl.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -6),
      lbl.topAnchor.constraint(equalTo: box.topAnchor, constant: 2),
      lbl.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -2),
    ])
    return box
  }

  private func actionButton(title: String, image: String, prominent: Bool, tint: UIColor,
                            handler: @escaping () -> Void) -> UIButton {
    var cfg = prominent ? UIButton.Configuration.filled() : UIButton.Configuration.tinted()
    cfg.cornerStyle = .medium
    cfg.buttonSize = .small
    cfg.baseBackgroundColor = prominent ? tint : tint.withAlphaComponent(0.12)
    cfg.baseForegroundColor = prominent ? .white : tint
    cfg.image = UIImage(systemName: image, withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
    cfg.imagePadding = 6
    var attr = AttributedString(title)
    attr.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13.5, weight: .semibold))
    cfg.attributedTitle = attr
    let btn = UIButton(configuration: cfg, primaryAction: UIAction { _ in handler() })
    btn.heightAnchor.constraint(greaterThanOrEqualToConstant: 36).isActive = true
    return btn
  }

  private func styleCard(_ view: UIView) {
    DS.styleCard(view, traits: traitCollection)
  }

  private func hStack(_ views: [UIView], spacing: CGFloat = 0) -> UIStackView {
    DS.stack(views, axis: .horizontal, spacing: spacing)
  }

  private func vStack(_ views: [UIView], spacing: CGFloat = 0,
                      padding: NSDirectionalEdgeInsets = .zero) -> UIStackView {
    DS.stack(views, spacing: spacing, padding: padding)
  }

  private func attachPreview(to button: UIButton,
                             preview: @escaping () -> UIViewController?,
                             openTitle: String,
                             onOpen: @escaping () -> Void) {
    let delegate = PreviewContextMenuDelegate(previewProvider: preview, openTitle: openTitle, open: onOpen)
    button.addInteraction(UIContextMenuInteraction(delegate: delegate))
    objc_setAssociatedObject(button, &PreviewContextMenuDelegate.key, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
  }
}
