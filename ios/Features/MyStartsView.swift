import UIKit

/// Shared start cards for Meine Starts, Gefolgt and profiles, driven by native schedule projections.
final class MeetStartsView: UIStackView {
  var onSearch: (() -> Void)?
  var onProfile: ((Projection) -> Void)?
  var onClub: ((String) -> Void)?
  var onUnfollowSwimmer: ((Projection) -> Void)?
  var onUnfollowClub: ((String) -> Void)?
  var onPreviewSwimmer: ((Projection) -> UIViewController?)?
  var onPreviewClub: ((String) -> UIViewController?)?
  var onShare: ((Projection, [Projection]) -> Void)?
  var onEvent: ((String) -> Void)?
  var onTotalResults: ((String) -> Void)?
  var onHeat: ((String, String) -> Void)?
  var onSwim: ((String, String) -> Void)?
  var onResize: (() -> Void)?
  var onFilterChange: (() -> Void)?

  private enum FollowScope: Hashable {
    case club(String)
    case swimmer(String)
  }

  private enum FeedPhase: String, Hashable {
    case upcoming, recent
  }

  private var lastRender: NSDictionary?
  private var followedSelection: Set<FollowScope> = []
  private var clubSwimmerIDs: Set<String> = []
  private var feedPhases: Set<FeedPhase> = []
  private var selectedDays: Set<String> = []
  private var railOffsets: [String: CGPoint] = [:]
  private var finalsOnly = false
  private var swimmerID: String?
  private var expanded: String?
  private var rows: [String: (trigger: UIButton, body: UIView)] = [:]
  private var ageGroupRows: Set<String> = []
  private static let clockFormat = formatter("yyyy-MM-dd'T'HH:mm", locale: "en_US_POSIX")
  private static let dateFormat = formatter("yyyy-MM-dd", locale: "en_US_POSIX")
  private static let dayFormat = formatter("EEE, dd.MM.", locale: "de_DE")
  private static let weekdayFormat = formatter("EEEE", locale: "de_DE")

  init() {
    super.init(frame: .zero)
    axis = .vertical
    spacing = 12
    isLayoutMarginsRelativeArrangement = true
    directionalLayoutMargins = .init(top: 14, leading: 16, bottom: 20, trailing: 16)
  }
  required init(coder: NSCoder) { fatalError() }

  func render(profileKey: String?, swimmer: Projection?, swims: [Projection], clock: String) {
    let ordered = swims.sorted { a, b in
      func order(_ swim: Projection) -> (String, String, Int, Int) {
        (swim["date"] as? String ?? "", swim["time"] as? String ?? "99:99",
         swim["session"] as? Int ?? 0, swim["eventNumber"] as? Int ?? 0)
      }
      return order(a) < order(b)
    }
    let now = Self.clockFormat.date(from: clock)
    let badges = ordered.map { badge($0, now: now) }
    let state: NSDictionary = [
      "profile": profileKey as Any? ?? NSNull(), "swimmer": swimmer as Any? ?? NSNull(),
      "swims": ordered, "badges": badges.map { [$0.value, $0.unit] },
      "typeSize": traitCollection.preferredContentSizeCategory.rawValue,
    ]
    guard state != lastRender else { return }
    lastRender = state
    let id = swimmer?["id"] as? String
    if swimmerID != id {
      swimmerID = id
      expanded = ordered.first { $0["phase"] as? String == "next" }.map(key)
    }
    if let expanded, !ordered.contains(where: { key($0) == expanded }) { self.expanded = nil }
    clearArrangedSubviews()
    rows.removeAll()

    let heading = text("Meine Starts", size: 28, weight: .heavy, style: .title1)
    heading.accessibilityTraits.insert(.header)
    let header = stack([heading], axis: .horizontal, spacing: 9)
    header.alignment = .center
    addArrangedSubview(header)
    guard let swimmer, let id else {
      let message = profileKey == nil
        ? "Suche dein Schwimmerprofil und markiere es als dein eigenes, um deine Starts hier zu sehen."
        : "Dein ausgewähltes Profil wurde bei diesem Wettkampf nicht gefunden."
      let body = stack([
        text(message, size: 15, color: .secondaryLabel),
        action("Suchen →", accent: true) { [weak self] in self?.onSearch?() },
      ], spacing: 10, padding: .init(top: 14, leading: 14, bottom: 14, trailing: 14))
      body.alignment = .leading
      card(body)
      addArrangedSubview(body)
      return
    }

    let first = swimmer["firstName"] as? String ?? ""
    let last = swimmer["lastName"] as? String ?? ""
    let name = "\(first) \(last)".trimmingCharacters(in: .whitespacesAndNewlines)
    heading.setContentHuggingPriority(.defaultLow, for: .horizontal)
    let share = circle(label: "Starts teilen", image: "square.and.arrow.up")
    share.addAction(UIAction { [weak self] _ in
      self?.onShare?(swimmer, ordered)
    }, for: .touchUpInside)
    let avatar = DS.swimmerAvatar(firstName: first, lastName: last, accessibilityLabel: "Profil: \(name)") { [weak self] in
      self?.onProfile?(swimmer)
    }
    header.addArrangedSubview(share)
    header.addArrangedSubview(avatar)

    guard !ordered.isEmpty else {
      addArrangedSubview(text("Keine Einzelstarts bei diesem Wettkampf.", size: 15, color: .secondaryLabel))
      return
    }
    addDays(ordered) { swim in
      self.row(swim, badge: self.badge(swim, now: now), swimmerID: id,
               showClub: (swimmer["clubs"] as? [String] ?? []).count > 1)
    }
  }

  func focusFollowedSwimmer(id: String) {
    followedSelection = [.swimmer(id)]
    clubSwimmerIDs.removeAll()
  }

  func renderFollowing(clubs: [String], swimmers: [Projection], hasFollows: Bool,
                       recent: [Projection], upcoming: [Projection], clock: String) {
    let now = Self.clockFormat.date(from: clock)
    let today = String(clock.prefix(10))
    let swimmerByID: [String: Projection] = Dictionary(uniqueKeysWithValues: swimmers.compactMap { person in
      guard let id = person["id"] as? String else { return nil }
      return (id, person)
    })
    followedSelection.formIntersection(clubs.map(FollowScope.club) + swimmerByID.keys.map(FollowScope.swimmer))

    // Keep the roster subfilter when just one club is selected.
    var clubMembers: [(id: String, person: Projection, count: Int)] = []
    if followedSelection.count == 1, case .club(let club)? = followedSelection.first {
      var people: [String: Projection] = [:]
      var counts: [String: Int] = [:]
      for swim in upcoming + recent where swim["club"] as? String == club {
        guard let person = swim["swimmer"] as? Projection, let id = person["id"] as? String else { continue }
        people[id] = people[id] ?? person
        counts[id, default: 0] += 1
      }
      clubMembers = people.map { (id: $0.key, person: $0.value, count: counts[$0.key] ?? 0) }
        .sorted { nameOf($0.person).localizedCaseInsensitiveCompare(nameOf($1.person)) == .orderedAscending }
      clubSwimmerIDs.formIntersection(people.keys)
    } else {
      clubSwimmerIDs.removeAll()
    }

    func matchesScope(_ swim: Projection) -> Bool {
      if followedSelection.isEmpty { return true }
      let id = (swim["swimmer"] as? Projection)?["id"] as? String ?? ""
      if followedSelection.contains(.swimmer(id)) { return true }
      let club = swim["club"] as? String ?? ""
      return followedSelection.contains(.club(club)) && (clubSwimmerIDs.isEmpty || clubSwimmerIDs.contains(id))
    }

    let scopedUpcoming = upcoming.filter(matchesScope)
    let scopedRecent = recent.filter(matchesScope)
    let scopedAll = scopedUpcoming + scopedRecent

    let availableDays = updateFeedFilters(scopedAll, upcoming: scopedUpcoming.count, recent: scopedRecent.count)
    let finalsCount = scopedAll.filter(isFinalRound).count
    let visibleUpcoming = scopedUpcoming.filter(matchesDayAndRound)
    let visibleRecent = scopedRecent.filter(matchesDayAndRound)
    let upcomingBadges = visibleUpcoming.map { badge($0, now: now) }

    let state: NSDictionary = [
      "clubs": clubs, "swimmers": swimmers, "hasFollows": hasFollows,
      "recent": recent, "upcoming": upcoming, "selectedClubs": clubs.filter { followedSelection.contains(.club($0)) },
      "selectedSwimmers": swimmerByID.keys.filter { followedSelection.contains(.swimmer($0)) }.sorted(),
      "clubSwimmer": clubSwimmerIDs.sorted(),
      "phase": feedPhases.map(\.rawValue).sorted(), "day": selectedDays.sorted(),
      "finalsOnly": finalsOnly, "today": today,
      "upcomingBadges": upcomingBadges.map { [$0.value, $0.unit] },
      "typeSize": traitCollection.preferredContentSizeCategory.rawValue,
    ]
    guard state != lastRender else { return }
    lastRender = state
    clearArrangedSubviews()
    rows.removeAll()

    // Header: "Gefolgt" + circular "+" button to follow more swimmers/clubs.
    let heading = text("Gefolgt", size: 28, weight: .heavy, style: .title1)
    heading.accessibilityTraits.insert(.header)
    heading.setContentHuggingPriority(.defaultLow, for: .horizontal)
    let addButton = circle(label: "Schwimmer oder Verein suchen", image: "plus")
    addButton.addAction(UIAction { [weak self] _ in self?.onSearch?() }, for: .touchUpInside)
    let header = stack([heading, addButton], axis: .horizontal, spacing: 9)
    header.alignment = .center
    addArrangedSubview(header)

    // 1. Unified People & Clubs scope rail (tap = filter, long-press = preview + profile/unfollow).
    if !clubs.isEmpty || !swimmers.isEmpty {
      var scopeButtons: [UIButton] = []
      if hasActiveFilters { scopeButtons.append(resetChip(identifier: "followed-reset")) }

      for club in clubs {
        let count = (upcoming + recent).filter { $0["club"] as? String == club }.count
        let btn = filterChip(club, count: count, selected: followedSelection.contains(.club(club)), image: "person.3") { [weak self] in
          guard let self else { return }
          Self.toggleFilter(.club(club), in: &followedSelection)
          clubSwimmerIDs.removeAll()
          onFilterChange?()
        }
        btn.accessibilityIdentifier = "followed-filter-club-\(club)"
        attachPreviewMenu(to: btn,
                          preview: { [weak self] in self?.onPreviewClub?(club) },
                          openTitle: "Vereinsübersicht öffnen",
                          onOpen: { [weak self] in self?.onClub?(club) },
                          onUnfollow: { [weak self] in self?.onUnfollowClub?(club) })
        scopeButtons.append(btn)
      }

      for person in swimmers {
        guard let id = person["id"] as? String else { continue }
        let count = (upcoming + recent).filter { ($0["swimmer"] as? Projection)?["id"] as? String == id }.count
        let btn = filterChip(nameOf(person), count: count, selected: followedSelection.contains(.swimmer(id))) { [weak self] in
          guard let self else { return }
          Self.toggleFilter(.swimmer(id), in: &followedSelection)
          clubSwimmerIDs.removeAll()
          onFilterChange?()
        }
        btn.accessibilityIdentifier = "followed-filter-\(id)"
        attachPreviewMenu(to: btn,
                          preview: { [weak self] in self?.onPreviewSwimmer?(person) },
                          openTitle: "Profil öffnen",
                          onOpen: { [weak self] in self?.onProfile?(person) },
                          onUnfollow: { [weak self] in self?.onUnfollowSwimmer?(person) })
        scopeButtons.append(btn)
      }
      let scopeRail = addRail(scopeButtons, identifier: "followed-filters", height: 32)
      setCustomSpacing(8, after: scopeRail)
    }

    // 1b. When a club is selected, show a row of its swimmers for quick sub-filtering.
    if clubMembers.count > 1 {
      let memberButtons: [UIButton] = clubMembers.map { member in
        let selected = clubSwimmerIDs.contains(member.id)
        let btn = filterChip(nameOf(member.person), count: member.count, selected: selected, secondary: false) { [weak self] in
          guard let self else { return }
          Self.toggleFilter(member.id, in: &clubSwimmerIDs)
          onFilterChange?()
        }
        btn.accessibilityIdentifier = "followed-club-swimmer-\(member.id)"
        let unfollow: (() -> Void)? = swimmerByID[member.id] != nil
          ? { [weak self] in self?.onUnfollowSwimmer?(member.person) }
          : nil
        attachPreviewMenu(to: btn,
                          preview: { [weak self] in self?.onPreviewSwimmer?(member.person) },
                          openTitle: "Profil öffnen",
                          onOpen: { [weak self] in self?.onProfile?(member.person) },
                          onUnfollow: unfollow)
        return btn
      }
      let membersRail = addRail(memberButtons, identifier: "followed-club-swimmers", height: 30)
      setCustomSpacing(8, after: membersRail)
    }

    addFeedFilters(identifier: "followed", upcoming: scopedUpcoming.count, recent: scopedRecent.count,
                   finals: finalsCount, days: availableDays, today: today)

    let singleExplicitSwimmer: Bool = {
      if followedSelection.count == 1, case .swimmer = followedSelection.first! { return true }
      if clubSwimmerIDs.count == 1 && !followedSelection.contains(where: { if case .swimmer = $0 { return true }; return false }) { return true }
      return false
    }()
    let showNames = !singleExplicitSwimmer

    func addFeedRows(_ swims: [Projection], feed: String) {
      addDays(swims) { swim in
        guard let person = swim["swimmer"] as? Projection, let id = person["id"] as? String else { return UIView() }
        let cap: Badge
        if feed == "recent" {
          cap = completed(swim) ? badge(swim, now: nil) : Badge(value: "✓", unit: "Fertig", fill: .tertiarySystemFill)
        } else {
          cap = badge(swim, now: now)
        }
        return row(swim, badge: cap, swimmerID: id, showClub: false,
                   showSwimmerName: showNames, profileTarget: person, feed: feed)
      }
    }

    let showUpcomingSection = showsPhase(.upcoming) && !visibleUpcoming.isEmpty
    let showRecentSection = showsPhase(.recent) && !visibleRecent.isEmpty

    // Live-first: Upcoming starts on top when present, followed by Recent results.
    if showUpcomingSection {
      if showRecentSection { addSection("Anstehend", count: visibleUpcoming.count) }
      addFeedRows(visibleUpcoming, feed: "upcoming")
    }
    if showRecentSection {
      if showUpcomingSection { addSection("Ergebnisse", count: visibleRecent.count) }
      addFeedRows(visibleRecent, feed: "recent")
    }

    if !showUpcomingSection && !showRecentSection {
      let message: String
      if recent.isEmpty && upcoming.isEmpty {
        message = hasFollows
          ? "Für die Schwimmer und Vereine, denen du folgst, gibt es hier keine Starts."
          : "Folge Schwimmern oder Vereinen, um ihre Starts und Ergebnisse hier zu sehen."
      } else {
        message = "Keine Starts für diese Auswahl."
      }
      var items: [UIView] = [text(message, size: 15, color: .secondaryLabel)]
      if recent.isEmpty && upcoming.isEmpty {
        items.append(action("Suchen →", accent: true) { [weak self] in self?.onSearch?() })
      }
      let hint = stack(items, spacing: 10, padding: .init(top: 14, leading: 14, bottom: 14, trailing: 14))
      hint.alignment = .leading
      card(hint)
      addArrangedSubview(hint)
    }
    if let expanded, rows[expanded] == nil { self.expanded = nil }
  }

  private func isFinalRound(_ swim: Projection) -> Bool {
    let round = swim["round"] as? String
    return round == "FIN" || round == "SEM"
  }

  /// Renders a swimmer's full start list on their dedicated profile screen.
  func renderSwimmerProfile(swimmer: Projection, swims: [Projection], clock: String) {
    let now = Self.clockFormat.date(from: clock)
    let today = String(clock.prefix(10))
    let id = swimmer["id"] as? String ?? ""
    let showClub = (swimmer["clubs"] as? [String] ?? []).count > 1

    let ordered = swims.sorted { a, b in
      func order(_ swim: Projection) -> (String, String, Int, Int) {
        (swim["date"] as? String ?? "", swim["time"] as? String ?? "99:99",
         swim["session"] as? Int ?? 0, swim["eventNumber"] as? Int ?? 0)
      }
      return order(a) < order(b)
    }

    let upcomingAll = ordered.filter { ($0["phase"] as? String) != "done" }
    let doneAll = ordered.filter { ($0["phase"] as? String) == "done" }
    let availableDays = updateFeedFilters(ordered, upcoming: upcomingAll.count, recent: doneAll.count)
    let finalsCount = ordered.filter(isFinalRound).count
    let visible = ordered.filter {
      showsPhase(($0["phase"] as? String) == "done" ? .recent : .upcoming) && matchesDayAndRound($0)
    }
    let badges = visible.map { badge($0, now: now) }

    let state: NSDictionary = [
      "mode": "swimmer-profile", "id": id, "swims": ordered,
      "phase": feedPhases.map(\.rawValue).sorted(), "day": selectedDays.sorted(),
      "finalsOnly": finalsOnly, "today": today,
      "badges": badges.map { [$0.value, $0.unit] },
      "typeSize": traitCollection.preferredContentSizeCategory.rawValue,
    ]
    guard state != lastRender else { return }
    lastRender = state
    if swimmerID != id {
      swimmerID = id
      expanded = ordered.first { $0["phase"] as? String == "next" }.map(key)
    }
    if let expanded, !visible.contains(where: { key($0) == expanded }) { self.expanded = nil }
    clearArrangedSubviews()
    rows.removeAll()

    addFeedFilters(identifier: "profile", upcoming: upcomingAll.count, recent: doneAll.count,
                   finals: finalsCount, days: availableDays, today: today, includeReset: true)

    guard !visible.isEmpty else {
      let msg = ordered.isEmpty ? "Keine Einzelstarts bei diesem Wettkampf." : "Keine Starts für diese Auswahl."
      let hint = stack([text(msg, size: 15, color: .secondaryLabel)], spacing: 8,
                       padding: .init(top: 14, leading: 14, bottom: 14, trailing: 14))
      card(hint)
      addArrangedSubview(hint)
      return
    }

    addDays(visible) { swim in
      self.row(swim, badge: self.badge(swim, now: now), swimmerID: id, showClub: showClub)
    }
  }

  /// Renders a club/nation's swimmers rail, filters, and live-first feed on its profile screen.
  func renderClubProfile(club: String, upcoming: [Projection], completed: [Projection], clock: String) {
    let now = Self.clockFormat.date(from: clock)
    let today = String(clock.prefix(10))

    // Build club roster from all swims
    var people: [String: Projection] = [:]
    var counts: [String: Int] = [:]
    for swim in upcoming + completed {
      guard let person = swim["swimmer"] as? Projection, let id = person["id"] as? String else { continue }
      people[id] = people[id] ?? person
      counts[id, default: 0] += 1
    }
    let members = people.map { (id: $0.key, person: $0.value, count: counts[$0.key] ?? 0) }
      .sorted { nameOf($0.person).localizedCaseInsensitiveCompare(nameOf($1.person)) == .orderedAscending }
    clubSwimmerIDs.formIntersection(people.keys)

    func matchesMember(_ swim: Projection) -> Bool {
      let id = (swim["swimmer"] as? Projection)?["id"] as? String ?? ""
      return clubSwimmerIDs.isEmpty || clubSwimmerIDs.contains(id)
    }

    let scopedUpcoming = upcoming.filter(matchesMember)
    let scopedRecent = completed.filter(matchesMember)
    let scopedAll = scopedUpcoming + scopedRecent

    let availableDays = updateFeedFilters(scopedAll, upcoming: scopedUpcoming.count, recent: scopedRecent.count)
    let finalsCount = scopedAll.filter(isFinalRound).count
    let visibleUpcoming = scopedUpcoming.filter(matchesDayAndRound)
    let visibleRecent = scopedRecent.filter(matchesDayAndRound)
    let upcomingBadges = visibleUpcoming.map { badge($0, now: now) }

    let state: NSDictionary = [
      "mode": "club-profile", "club": club, "upcoming": upcoming, "completed": completed,
      "member": clubSwimmerIDs.sorted(),
      "phase": feedPhases.map(\.rawValue).sorted(), "day": selectedDays.sorted(),
      "finalsOnly": finalsOnly, "today": today,
      "upcomingBadges": upcomingBadges.map { [$0.value, $0.unit] },
      "typeSize": traitCollection.preferredContentSizeCategory.rawValue,
    ]
    guard state != lastRender else { return }
    lastRender = state
    clearArrangedSubviews()
    rows.removeAll()

    // 1. Club roster rail (tap to filter, long-press to peek & open swimmer profile)
    if members.count > 1 {
      var rosterButtons: [UIButton] = []
      for member in members {
        let btn = filterChip(nameOf(member.person), count: member.count,
                             selected: clubSwimmerIDs.contains(member.id), secondary: false) { [weak self] in
          guard let self else { return }
          Self.toggleFilter(member.id, in: &clubSwimmerIDs)
          onFilterChange?()
        }
        attachPreviewMenu(to: btn,
                          preview: { [weak self] in self?.onPreviewSwimmer?(member.person) },
                          openTitle: "Profil öffnen",
                          onOpen: { [weak self] in self?.onProfile?(member.person) },
                          onUnfollow: nil)
        rosterButtons.append(btn)
      }
      let rosterRail = addRail(rosterButtons, identifier: "club-roster-rail", height: 32)
      setCustomSpacing(8, after: rosterRail)
    }

    addFeedFilters(identifier: "club", upcoming: scopedUpcoming.count, recent: scopedRecent.count,
                   finals: finalsCount, days: availableDays, today: today, includeReset: true)

    let showNames = clubSwimmerIDs.count != 1
    func addFeed(_ swims: [Projection], feed: String) {
      addDays(swims) { swim in
        guard let person = swim["swimmer"] as? Projection, let id = person["id"] as? String else { return UIView() }
        let cap: Badge
        if feed == "recent" {
          cap = self.completed(swim) ? badge(swim, now: nil) : Badge(value: "✓", unit: "Fertig", fill: .tertiarySystemFill)
        } else {
          cap = badge(swim, now: now)
        }
        return row(swim, badge: cap, swimmerID: id, showClub: false,
                   showSwimmerName: showNames, profileTarget: person, feed: feed)
      }
    }

    let showUpcomingSection = showsPhase(.upcoming) && !visibleUpcoming.isEmpty
    let showRecentSection = showsPhase(.recent) && !visibleRecent.isEmpty

    if showUpcomingSection {
      if showRecentSection { addSection("Anstehend", count: visibleUpcoming.count) }
      addFeed(visibleUpcoming, feed: "upcoming")
    }
    if showRecentSection {
      if showUpcomingSection { addSection("Ergebnisse", count: visibleRecent.count) }
      addFeed(visibleRecent, feed: "recent")
    }

    if !showUpcomingSection && !showRecentSection {
      let msg = (upcoming.isEmpty && completed.isEmpty)
        ? "Keine Einzelstarts für diesen Verein."
        : "Keine Starts für diese Auswahl."
      let hint = stack([text(msg, size: 15, color: .secondaryLabel)], spacing: 8,
                       padding: .init(top: 14, leading: 14, bottom: 14, trailing: 14))
      card(hint)
      addArrangedSubview(hint)
    }
    if let expanded, rows[expanded] == nil { self.expanded = nil }
  }

  private func nameOf(_ person: Projection) -> String {
    [person["firstName"], person["lastName"]].compactMap { $0 as? String }.joined(separator: " ")
  }

  private func addSection(_ title: String, count: Int) {
    let label = text(title, size: 21, weight: .bold, style: .title2)
    label.accessibilityTraits.insert(.header)
    let line = stack([label, chip(String(count), color: .secondaryLabel), UIView()], axis: .horizontal,
                     spacing: 8, padding: .init(top: 8, leading: 0, bottom: 0, trailing: 0))
    line.alignment = .center
    addArrangedSubview(line)
  }

  private static func toggleFilter<Value>(_ value: Value, in selection: inout Set<Value>) {
    if !selection.insert(value).inserted { selection.remove(value) }
  }

  private var hasActiveFilters: Bool {
    !followedSelection.isEmpty || !clubSwimmerIDs.isEmpty || !feedPhases.isEmpty || !selectedDays.isEmpty || finalsOnly
  }

  private func showsPhase(_ phase: FeedPhase) -> Bool {
    feedPhases.isEmpty || feedPhases.contains(phase)
  }

  private func matchesDayAndRound(_ swim: Projection) -> Bool {
    (!finalsOnly || isFinalRound(swim)) && (selectedDays.isEmpty || selectedDays.contains(swim["date"] as? String ?? ""))
  }

  private func updateFeedFilters(_ swims: [Projection], upcoming: Int, recent: Int) -> [String] {
    if upcoming == 0 { feedPhases.remove(.upcoming) }
    if recent == 0 { feedPhases.remove(.recent) }
    if !swims.contains(where: isFinalRound) { finalsOnly = false }
    let days = Set(swims.compactMap { $0["date"] as? String }.filter { !$0.isEmpty })
    selectedDays.formIntersection(days.count > 1 ? days : [])
    return days.sorted()
  }

  private func resetChip(identifier: String) -> UIButton {
    DS.filterResetChip(traits: traitCollection, identifier: identifier) { [weak self] in
      guard let self else { return }
      followedSelection.removeAll()
      clubSwimmerIDs.removeAll()
      feedPhases.removeAll()
      selectedDays.removeAll()
      finalsOnly = false
      onFilterChange?()
    }
  }

  private func addFeedFilters(identifier: String, upcoming: Int, recent: Int, finals: Int,
                              days: [String], today: String, includeReset: Bool = false) {
    var buttons: [UIButton] = []
    if includeReset && hasActiveFilters { buttons.append(resetChip(identifier: "\(identifier)-reset")) }
    if (upcoming > 0 && recent > 0) || !feedPhases.isEmpty {
      let phases: [(FeedPhase, String, Int)] = [(.upcoming, "Anstehend", upcoming), (.recent, "Ergebnisse", recent)]
      for (phase, title, count) in phases where count > 0 || feedPhases.contains(phase) {
        let button = filterChip(title, count: count, selected: feedPhases.contains(phase), secondary: true) { [weak self] in
          guard let self else { return }
          Self.toggleFilter(phase, in: &feedPhases)
          onFilterChange?()
        }
        button.accessibilityIdentifier = "\(identifier)-phase-\(phase.rawValue)"
        buttons.append(button)
      }
    }
    if days.count > 1 {
      for day in days {
        let formatter = days.count > 7 ? Self.dayFormat : Self.weekdayFormat
        let label = day == today ? "Heute" : (Self.dateFormat.date(from: day).map(formatter.string(from:)) ?? day)
        let button = filterChip(label, count: nil, selected: selectedDays.contains(day), secondary: true) { [weak self] in
          guard let self else { return }
          Self.toggleFilter(day, in: &selectedDays)
          onFilterChange?()
        }
        button.accessibilityIdentifier = "\(identifier)-day-\(day)"
        buttons.append(button)
      }
    }
    if finals > 0 && (finals < upcoming + recent || finalsOnly) {
      let button = filterChip("Finals", count: finals, selected: finalsOnly, secondary: true) { [weak self] in
        guard let self else { return }
        finalsOnly.toggle()
        onFilterChange?()
      }
      button.accessibilityIdentifier = "\(identifier)-finals"
      buttons.append(button)
    }
    if !buttons.isEmpty { addRail(buttons, identifier: "\(identifier)-view-filters", height: 28) }
  }

  private func clearArrangedSubviews() {
    railOffsets.removeAll()
    for view in arrangedSubviews {
      if let rail = view as? UIScrollView, let id = rail.accessibilityIdentifier { railOffsets[id] = rail.contentOffset }
      view.removeFromSuperview()
    }
  }

  @discardableResult
  private func addRail(_ buttons: [UIButton], identifier: String, height: CGFloat) -> UIScrollView {
    let rail = DS.rail(buttons, identifier: identifier, minHeight: height, spacing: 6)
    addArrangedSubview(rail)
    rail.contentOffset = railOffsets[identifier] ?? .zero
    return rail
  }

  private func filterChip(_ title: String, count: Int?, selected: Bool = false, secondary: Bool = false,
                          image: String? = nil, handler: @escaping () -> Void) -> UIButton {
    let label = count.map { "\(title) \($0)" } ?? title
    let icon = image.flatMap { UIImage(systemName: $0, withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)) }
    return DS.chip(label, tier: secondary ? .secondary : .primary, selected: selected,
                   icon: icon, traits: traitCollection, action: handler)
  }

  private func attachPreviewMenu(to button: UIButton,
                                 preview: @escaping () -> UIViewController?,
                                 openTitle: String,
                                 onOpen: @escaping () -> Void,
                                 onUnfollow: (() -> Void)?) {
    let delegate = PreviewContextMenuDelegate(previewProvider: preview, openTitle: openTitle,
                                              open: onOpen,
                                              secondaryTitle: onUnfollow == nil ? nil : "Nicht mehr folgen",
                                              secondary: onUnfollow)
    let interaction = UIContextMenuInteraction(delegate: delegate)
    button.addInteraction(interaction)
    objc_setAssociatedObject(button, &PreviewContextMenuDelegate.key, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
  }

  private func addDays(_ swims: [Projection], makeRow: (Projection) -> UIView) {
    var date: String?
    var day: UIStackView?
    for swim in swims {
      let swimDate = swim["date"] as? String ?? ""
      if date != swimDate || day == nil {
        date = swimDate
        let title = Self.dateFormat.date(from: swimDate).map(Self.dayFormat.string(from:)) ?? swimDate
        let dayLabel = text(title.uppercased(with: Locale(identifier: "de_DE")), size: 11,
                            weight: .bold, style: .caption1, color: .secondaryLabel)
        dayLabel.accessibilityTraits.insert(.header)
        let bar = stack([dayLabel], padding: .init(top: 8, leading: 14, bottom: 8, trailing: 14))
        bar.backgroundColor = DS.Color.surfaceSubtle
        let group = stack([bar])
        card(group)
        addArrangedSubview(group)
        day = group
      }
      day?.addArrangedSubview(rule())
      day?.addArrangedSubview(makeRow(swim))
    }
  }

  private struct Badge {
    let value: String
    let unit: String
    var color: UIColor = .label
    var unitColor: UIColor = .secondaryLabel
    var fill: UIColor = .clear
    var tier: PlacementTier? = nil
    var isStatus: Bool = false
  }

  private func badge(_ swim: Projection, now: Date?) -> Badge {
    if let code = status(swim) {
      return Badge(value: code, unit: "Status", color: DS.Color.danger.ink, unitColor: DS.Color.danger.ink,
                   fill: DS.Color.danger.softFill, isStatus: true)
    }
    if completed(swim) {
      if let place = (swim["places"] as? [Projection])?.first, let rank = place["place"] as? Int {
        let medals = swim["awardsMedals"] as? Bool == true
        let tier = PlacementTier(place: rank, awardsMedals: medals)
        return Badge(value: "\(rank)", unit: medals ? shortPlacementGroup(place["group"] as? String ?? "") : "Platz",
                     color: tier.numeralColor, unitColor: tier.scopeColor,
                     fill: .tertiarySystemFill, tier: tier)
      }
      return Badge(value: "✓", unit: "Fertig", color: .secondaryLabel, unitColor: .secondaryLabel, fill: .tertiarySystemFill)
    }
    if swim["ifQualified"] as? Bool == true {
      let estimate = swim["qualificationEstimate"] as? Projection
      if let seed = estimate?["seedRank"] as? Int, let cutoff = estimate?["cutoffRank"] as? Int {
        let inRange = seed >= (estimate?["minRank"] as? Int ?? 1) && seed <= cutoff
        return Badge(value: "\(seed)/\(cutoff)", unit: "Platz", color: inRange ? .systemBlue : .secondaryLabel)
      }
      return Badge(value: "?", unit: "Quali", color: .secondaryLabel)
    }
    let next = swim["phase"] as? String == "next"
    let fill: UIColor = next ? DS.Color.accent.softFill : .clear
    guard let now, let time = swim["time"] as? String,
          let date = Self.clockFormat.date(from: "\(swim["date"] ?? "")T\(time)") else {
      return Badge(value: "–", unit: "Offen", color: .secondaryLabel, fill: fill)
    }
    let minutes = Int(date.timeIntervalSince(now) / 60)
    if minutes <= 0 { return Badge(value: "●", unit: "Jetzt", color: .systemBlue, fill: fill) }
    if minutes < 60 { return Badge(value: "\(minutes)", unit: "Min", color: next ? .systemBlue : .label, fill: fill) }
    let hours = Int((Double(minutes) / 60).rounded())
    if hours < 24 { return Badge(value: "\(hours)", unit: "Std", fill: fill) }
    let days = Int((Double(minutes) / 1440).rounded())
    return Badge(value: "\(days)", unit: days == 1 ? "Tag" : "Tage", fill: fill)
  }

  private func row(_ swim: Projection, badge: Badge?, swimmerID: String, showClub: Bool,
                   showSwimmerName: Bool = false, profileTarget: Projection? = nil, feed: String? = nil) -> UIView {
    let next = swim["phase"] as? String == "next"
    let possible = swim["ifQualified"] as? Bool == true
    let final = swim["round"] as? String == "FIN"
    let event = swim["eventId"] as? String ?? ""
    let eventNumber = "WK \(swim["eventNumber"] ?? "–")"
    let heatLane = possible ? "bei Quali" : (swim["heat"] as? Int).map {
      "Lauf \($0), Bahn \(swim["lane"] ?? "–")"
    } ?? "Lauf offen"
    let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
    let cap: UIView
    if let tier = badge?.tier, tier.isMetallic {
      cap = MetallicPlateView(tier: tier, angle145: true)
    } else {
      let plain = UIView()
      plain.backgroundColor = badge?.fill
      cap = plain
    }
    let rightHairline = UIView()
    rightHairline.backgroundColor = .separator
    rightHairline.translatesAutoresizingMaskIntoConstraints = false
    cap.addSubview(rightHairline)
    if next && badge != nil {
      cap.layer.borderWidth = 1
      DS.applyBorder(to: cap, tint: DS.Color.accent.ink, traits: traitCollection)
    }
    let isMetallic = badge?.tier?.isMetallic == true
    let unit = text(badge?.unit.uppercased() ?? "", size: 8.5, weight: .heavy, style: .caption2,
                    color: badge?.unitColor ?? .secondaryLabel)
    let numberSize: CGFloat = badge?.isStatus == true ? 12.5 : ((badge?.value.count ?? 0) > 2 ? 14 : 20)
    let number = text(badge?.value ?? "", size: numberSize,
                      weight: isMetallic ? .black : .bold, style: .title3, color: badge?.color ?? .label, mono: true)
    if isMetallic {
      number.shadowColor = UIColor.white.withAlphaComponent(0.52)
      number.shadowOffset = CGSize(width: 0, height: 1)
    }
    for label in [unit, number] {
      label.textAlignment = .center
      if !large {
        label.numberOfLines = 1
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.8
      }
    }
    let badgeLabels = stack([number, unit], spacing: 2)
    cap.addSubview(badgeLabels)
    badgeLabels.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      cap.widthAnchor.constraint(equalToConstant: large ? 62 : 50),
      rightHairline.trailingAnchor.constraint(equalTo: cap.trailingAnchor),
      rightHairline.topAnchor.constraint(equalTo: cap.topAnchor),
      rightHairline.bottomAnchor.constraint(equalTo: cap.bottomAnchor),
      rightHairline.widthAnchor.constraint(equalToConstant: 1 / max(traitCollection.displayScale, 1)),
      badgeLabels.leadingAnchor.constraint(equalTo: cap.leadingAnchor, constant: 3),
      badgeLabels.trailingAnchor.constraint(equalTo: cap.trailingAnchor, constant: -3),
      badgeLabels.centerYAnchor.constraint(equalTo: cap.centerYAnchor),
      badgeLabels.topAnchor.constraint(greaterThanOrEqualTo: cap.topAnchor, constant: 6),
      badgeLabels.bottomAnchor.constraint(lessThanOrEqualTo: cap.bottomAnchor, constant: -6),
    ])

    var lines: [UIView] = []
    let displayedSwimmer = showSwimmerName ? swim["swimmer"] as? Projection : nil
    if let displayedSwimmer {
      let personText = NSMutableAttributedString(
        string: nameOf(displayedSwimmer),
        attributes: [
          .font: scaledFont(size: 12.5, weight: .semibold, style: .caption1),
          .foregroundColor: UIColor.secondaryLabel,
        ])
      if let jg = displayedSwimmer["jahrgang"] as? Int {
        personText.append(NSAttributedString(
          string: ", \(jg)",
          attributes: [
            .font: scaledFont(size: 12, weight: .regular, style: .caption1, mono: true),
            .foregroundColor: UIColor.tertiaryLabel,
          ]))
      }
      let personLabel = UILabel()
      personLabel.attributedText = personText
      personLabel.adjustsFontForContentSizeCategory = true
      personLabel.numberOfLines = large ? 0 : 1
      personLabel.lineBreakMode = .byTruncatingTail
      lines.append(personLabel)
    }

    let roundText = roundLabel(swim)
    let badgeColor = final ? DS.Color.live.ink : (next ? DS.Color.accent.ink : DS.Color.inkSecondary)
    let roundChip = chip(roundText, color: badgeColor)
    let displayEvent = eventName(swim, stripSpecificFinal: roundText.contains("Finale"))
    let eventLabel = singleLine(displayEvent, size: 15, weight: .bold, style: .subheadline, large: large, minScale: 0.84)
    eventLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
    eventLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    let wkLabel = singleLine(eventNumber, size: 11, weight: .semibold, style: .caption1,
                             color: .secondaryLabel, mono: true, large: large)
    wkLabel.textAlignment = .right
    wkLabel.setContentHuggingPriority(.required, for: .horizontal)
    wkLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
    let leftEvent = stack([roundChip, eventLabel], axis: .horizontal, spacing: 6)
    leftEvent.alignment = .center
    let line1 = stack(large ? [leftEvent, wkLabel] : [leftEvent, flexibleSpacer(minWidth: 8), wkLabel],
                      axis: large ? .vertical : .horizontal, spacing: large ? 3 : 0)
    line1.alignment = large ? .leading : .center
    lines.append(line1)

    let scheduleAttr = NSMutableAttributedString(
      string: startTime(swim),
      attributes: [
        .font: scaledFont(size: 12, weight: .semibold, style: .caption1, mono: true),
        .foregroundColor: next ? UIColor.systemBlue : UIColor.secondaryLabel,
      ])
    scheduleAttr.append(NSAttributedString(
      string: " \(heatLane)",
      attributes: [
        .font: scaledFont(size: 12, weight: .regular, style: .caption1),
        .foregroundColor: UIColor.secondaryLabel,
      ]))
    let scheduleLabel = UILabel()
    scheduleLabel.attributedText = scheduleAttr
    scheduleLabel.adjustsFontForContentSizeCategory = true
    scheduleLabel.numberOfLines = large ? 0 : 1
    scheduleLabel.lineBreakMode = .byTruncatingTail
    if !large {
      scheduleLabel.adjustsFontSizeToFitWidth = true
      scheduleLabel.minimumScaleFactor = 0.85
    }
    scheduleLabel.setContentHuggingPriority(.defaultHigh, for: .horizontal)
    scheduleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

    let times = timeGroup(swim, large: large)
    let line2 = stack(large ? [scheduleLabel, times] : [scheduleLabel, flexibleSpacer(minWidth: 8), times],
                      axis: large ? .vertical : .horizontal, spacing: large ? 3 : 0)
    line2.alignment = large ? .leading : .firstBaseline
    lines.append(line2)

    if feed == "recent", let places = swim["places"] as? [Projection], places.count > 1 {
      let medals = swim["awardsMedals"] as? Bool == true
      let extraBadges: [UIView] = places.dropFirst().compactMap { place in
        guard let rank = place["place"] as? Int else { return nil }
        return PlacementSplitBadgeView(place: rank, group: place["group"] as? String ?? "",
                                       awardsMedals: medals, compact: true)
      }
      if !extraBadges.isEmpty {
        let strip = stack(extraBadges + [UIView()], axis: .horizontal, spacing: 5)
        strip.alignment = .center
        lines.append(strip)
      }
    }

    let center = stack(lines, spacing: 4, padding: .init(top: 10, leading: 10, bottom: 10, trailing: 12))
    let content = stack(badge == nil ? [center] : [cap, center], axis: .horizontal)
    let trigger = UIButton(type: .custom)
    trigger.accessibilityIdentifier = feed.map { "followed-\($0)-\(swimmerID)-\(event)" } ?? "my-start-\(event)"
    trigger.accessibilityLabel = [displayedSwimmer.map(nameOf), displayEvent, eventNumber, roundText,
                                  startTime(swim), heatLane,
                                  badge.map { $0.unit == "Meld." ? "Vorlaufplatz \($0.value)" : "\($0.value) \($0.unit)" }, times.accessibilityLabel]
      .compactMap { $0 }.joined(separator: ", ")
    trigger.addSubview(content)
    content.isUserInteractionEnabled = false
    content.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: trigger.leadingAnchor),
      content.trailingAnchor.constraint(equalTo: trigger.trailingAnchor),
      content.topAnchor.constraint(equalTo: trigger.topAnchor),
      content.bottomAnchor.constraint(equalTo: trigger.bottomAnchor),
    ])
    let id = feed.map { "\($0):\(swimmerID):\(key(swim))" } ?? key(swim)
    let body = details(swim, swimmerID: swimmerID, showClub: showClub, profileTarget: profileTarget,
                       scopeID: "\(swimmerID):\(id)")
    let group = stack([trigger, body])
    rows[id] = (trigger, body)
    setExpanded(id, expanded == id)
    trigger.addAction(UIAction { [weak self] _ in
      guard let self else { return }
      let previous = expanded
      self.superview?.layoutIfNeeded()
      let resize = {
        if let previous { self.setExpanded(previous, false) }
        self.expanded = previous == id ? nil : id
        if self.expanded != nil { self.setExpanded(id, true) }
        self.onResize?()
        self.superview?.layoutIfNeeded()
      }
      if UIAccessibility.isReduceMotionEnabled {
        resize()
      } else {
        UIView.animate(withDuration: 0.2, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction], animations: resize)
      }
    }, for: .touchUpInside)
    return group
  }

  private func setExpanded(_ id: String, _ open: Bool) {
    guard let (trigger, body) = rows[id] else { return }
    body.isHidden = !open
    body.alpha = open ? 1 : 0
    trigger.accessibilityValue = open ? "Ausgeklappt" : "Eingeklappt"
    if open { trigger.accessibilityTraits.insert(.selected) }
    else { trigger.accessibilityTraits.remove(.selected) }
  }

  private func timeGroup(_ swim: Projection, large: Bool) -> UIStackView {
    let entry = swimTime(swim["entryTime"])
    let code = status(swim)
    var value = entry
    var prefix = "MZ"
    var color: UIColor = .secondaryLabel
    var prefixColor: UIColor = .tertiaryLabel
    var a11yPrefix = "Meldezeit"
    let done = completed(swim)
    if done {
      value = code ?? swimTime(swim["swimTime"])
      color = code == nil ? DS.Color.inkPrimary : DS.Color.danger.ink
      prefix = entry
      prefixColor = .secondaryLabel
      a11yPrefix = "Ergebnis"
      if let result = swim["swimTime"] as? Int, let entryVal = swim["entryTime"] as? Int,
         let delta = DisplayFormat.delta(result - entryVal, status: swim["status"] as? String) {
        prefix = delta.text.replacingOccurrences(of: " s", with: "")
        prefixColor = delta.isFaster ? DS.Color.positive.ink : (delta.isSlower ? DS.Color.danger.ink : DS.Color.inkSecondary)
      }
    } else if let cutoff = cutoffTime(swim) {
      value = cutoff
      prefix = "Quali"
      a11yPrefix = "Qualifikation"
    }
    let prefixLabel = singleLine(prefix, size: done ? 11.5 : 10.5, weight: done ? .semibold : .medium,
                                 style: .caption2, color: prefixColor, mono: done, large: large)
    let valueLabel = singleLine(value, size: done ? 15 : 13.5, weight: .bold, style: .subheadline,
                                color: color, mono: true, large: large)
    for label in [prefixLabel, valueLabel] {
      label.textAlignment = .right
      label.setContentHuggingPriority(.required, for: .horizontal)
      label.setContentCompressionResistancePriority(.required, for: .horizontal)
    }
    let group = stack([prefixLabel, valueLabel], axis: .horizontal, spacing: 5)
    group.alignment = .firstBaseline
    group.accessibilityLabel = "\(a11yPrefix) \(value)"
    return group
  }

  private func details(_ swim: Projection, swimmerID: String, showClub: Bool, profileTarget: Projection?,
                       scopeID: String) -> UIView {
    let large = traitCollection.preferredContentSizeCategory.isAccessibilityCategory
    let progression = swim["progression"] as? [Projection] ?? [swim]
    let entry = progression.first { $0["ifQualified"] as? Bool != true } ?? swim
    let entryTime = entry["entryTime"] as? Int
    let possible = swim["ifQualified"] as? Bool == true
    var content: [UIView] = []
    if showClub, let club = swim["club"] as? String, !club.isEmpty {
      let label = DS.label(club, style: .caption1, color: DS.Color.inkSecondary)
      label.accessibilityLabel = "Verein \(club)"
      content.append(label)
    }

    let entryRanks = entry["entryRank"] as? Projection
    let yearRank = entryRanks?["jahrgang"] as? Projection
    let groupNames = progression.flatMap { $0["places"] as? [Projection] ?? [] }
      .compactMap { $0["group"] as? String }.filter { !EventResultRanking.isOpen($0) }
    let ageGroup = groupNames.first
    let year = yearRank?["jahrgang"] as? Int
    let ageTitle = ageGroup.map(shortPlacementGroup) ?? year.map { String(format: "Jg. %02d", $0 % 100) }
    let openTitle = EventResultRanking.open
    var useAgeGroup = ageTitle != nil && ageGroupRows.contains(scopeID)

    let table = stack([], spacing: 5)
    var deltaTrack: UIView?
    var timeTrack: UIView?
    var placeTrack: UIView?
    var updatePlacements: [(Bool) -> Void] = []
    typealias Placement = (text: String, description: String)
    func addRow(_ stage: String, identifier: String, time: String?, current: Bool = false, swum: Bool = false,
                status: String? = nil, delta: (text: String, isFaster: Bool, isSlower: Bool)? = nil,
                open: Placement? = nil, age: Placement? = nil) {
      let stageLabel = DS.label(stage, style: .footnote, weight: current ? .semibold : .medium, lines: large ? 0 : 1)
      if !large {
        stageLabel.adjustsFontSizeToFitWidth = true
        stageLabel.minimumScaleFactor = 0.8
        stageLabel.setContentHuggingPriority(.defaultLow - 1, for: .horizontal)
      }
      let recordSlot = UIView()
      recordSlot.widthAnchor.constraint(equalToConstant: 30).isActive = true
      let timeLabel = DS.label(time ?? "", style: .footnote, weight: .medium,
                               color: current || swum ? DS.Color.inkPrimary : DS.Color.inkSecondary,
                               mono: true, lines: large ? 0 : 1)
      timeLabel.textAlignment = .right
      let deltaText = delta?.text.replacingOccurrences(of: " s", with: "") ?? ""
      let deltaColor = delta?.isFaster == true ? DS.Color.positive.ink
        : (delta?.isSlower == true ? DS.Color.danger.ink : DS.Color.inkSecondary)
      let deltaLabel = DS.label(deltaText, style: .caption2, color: deltaColor, mono: true, lines: large ? 0 : 1)
      deltaLabel.textAlignment = .right
      let timing = stack([recordSlot, timeLabel, deltaLabel], axis: .horizontal, spacing: 4)
      timing.alignment = .firstBaseline
      for label in [timeLabel, deltaLabel] {
        label.setContentCompressionResistancePriority(large ? .defaultHigh : .required, for: .horizontal)
      }

      let placement = stack([], spacing: 0)
      placement.alignment = .trailing
      let rankLabel = DS.label("", style: .caption1, weight: .semibold, color: DS.Color.inkSecondary, mono: true)
      rankLabel.textAlignment = .right
      let statusDescription = status.map {
        ["DQ": "Disqualifiziert", "DNS": "Nicht angetreten", "WDR": "Abgemeldet", "DNF": "Nicht beendet"][$0] ?? $0
      }
      if let status {
        placement.addArrangedSubview(DS.badge(status, tone: .red, mono: true))
      } else {
        // Reserve room for either scope so toggling never moves the timing rail.
        rankLabel.text = open?.text
        let openWidth = rankLabel.intrinsicContentSize.width
        rankLabel.text = age?.text
        rankLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: max(0, openWidth, rankLabel.intrinsicContentSize.width)).isActive = true
        placement.addArrangedSubview(rankLabel)
      }
      let row = large ? stack([stageLabel, timing, placement], spacing: 3)
        : stack([stageLabel, timing, placement], axis: .horizontal, spacing: 6)
      if !large { row.alignment = .center }
      row.isAccessibilityElement = true
      row.accessibilityTraits = .staticText
      row.accessibilityIdentifier = identifier
      let updatePlacement: (Bool) -> Void = { useAgeGroup in
        let rank = useAgeGroup ? age : open
        rankLabel.text = rank?.text
        row.accessibilityLabel = [stage, time, delta.map { "Zur Meldezeit \($0.text)" }, statusDescription ?? rank?.description]
          .compactMap { $0 }.joined(separator: ", ")
      }
      updatePlacement(useAgeGroup)
      updatePlacements.append(updatePlacement)
      table.addArrangedSubview(row)
      if let track = deltaTrack { deltaLabel.widthAnchor.constraint(equalTo: track.widthAnchor).isActive = true }
      if let track = timeTrack { timeLabel.widthAnchor.constraint(equalTo: track.widthAnchor).isActive = true }
      deltaTrack = deltaLabel
      timeTrack = timeLabel
      if !large {
        if let track = placeTrack { placement.widthAnchor.constraint(equalTo: track.widthAnchor).isActive = true }
        placeTrack = placement
      }
    }

    func entryPlacement(_ group: Projection?, scope: String) -> Placement? {
      guard let number = group?["rank"] as? Int, let count = group?["of"] as? Int else { return nil }
      return ("\(number) / \(count)", "Meldeliste, Rang \(number) von \(count), \(scope)")
    }
    var openEntry = entryPlacement(entryRanks?["overall"] as? Projection, scope: openTitle)
    var ageEntry = entryPlacement(yearRank, scope: ageTitle ?? "")
    if possible, let estimate = swim["qualificationEstimate"] as? Projection,
       let rank = estimate["seedRank"] as? Int, let cutoff = estimate["cutoffRank"] as? Int {
      openEntry = ("Quali \(rank) / \(cutoff)", "Vorlaufplatz \(rank), Qualifikationsgrenze \(cutoff)")
      ageEntry = openEntry
    }
    addRow("Meldung", identifier: "swim-progression-entry", time: DisplayFormat.time(entryTime),
           open: openEntry, age: ageEntry)
    for round in progression {
      let current = key(round) == key(swim)
      let code = status(round)
      let result = completed(round) ? round["swimTime"] as? Int : nil
      let delta = result.flatMap { value in entryTime.flatMap { DisplayFormat.delta(value - $0, status: code) } }
      let time: String?
      if let result, code == nil {
        time = DisplayFormat.time(result)
      } else if code != nil || round["phase"] as? String == "done" {
        time = nil
      } else {
        time = round["ifQualified"] as? Bool == true ? "ca. Quali" : startTime(round)
      }
      let places = round["places"] as? [Projection] ?? []
      func placement(where matches: (String) -> Bool) -> Placement? {
        for place in places {
          guard let group = place["group"] as? String, matches(group),
                let number = place["place"] as? Int, let count = place["of"] as? Int else { continue }
          return ("\(number) / \(count)", "Platz \(number) von \(count), \(group)")
        }
        return nil
      }
      addRow(roundLabel(round), identifier: "swim-progression-round-\(round["eventId"] ?? "")", time: time,
             current: current, swum: result != nil, status: code, delta: delta,
             open: placement(where: EventResultRanking.isOpen) ?? placement { _ in true },
             age: placement { group in
               if let ageGroup, group == ageGroup { return true }
               guard !EventResultRanking.isOpen(group) else { return false }
               if let year, let groupYear = progressionYear(group) { return year % 100 == groupYear % 100 }
               return true
             })
    }
    if let ageTitle {
      var config = UIButton.Configuration.plain()
      config.image = UIImage(systemName: "chevron.up.chevron.down",
                             withConfiguration: UIImage.SymbolConfiguration(pointSize: 8, weight: .medium))
      config.imagePlacement = .trailing
      config.imagePadding = 3
      config.contentInsets = .zero
      config.baseForegroundColor = DS.Color.inkSecondary
      let scope = UIButton(configuration: config)
      scope.accessibilityIdentifier = "swim-progression-scope"
      scope.accessibilityLabel = "Wertungsgruppe"
      let scopeFont = scaledFont(size: 11, style: .caption2)
      func updateScope(_ button: UIButton) {
        let title = useAgeGroup ? ageTitle : openTitle
        var text = AttributedString(title)
        text.font = scopeFont
        button.configuration?.attributedTitle = text
        button.accessibilityValue = title
      }
      updateScope(scope)
      scope.addAction(UIAction { [weak self, weak scope] _ in
        guard let self, let scope else { return }
        useAgeGroup.toggle()
        if useAgeGroup { ageGroupRows.insert(scopeID) } else { ageGroupRows.remove(scopeID) }
        updateScope(scope)
        for update in updatePlacements { update(useAgeGroup) }
      }, for: .touchUpInside)
      let header = stack([scope])
      header.alignment = .trailing
      content.append(header)
    }
    content.append(table)
    if let event = swim["eventId"] as? String {
      var eventActions: [UIView] = []
      // Event drill-downs can expose entrants that are not knowable for a speculative final.
      if !possible {
        if swim["heatCount"] as? Int != 1 {
          eventActions.append(drawerAction("WK", icon: "rectangle.grid.1x2", id: "event", label: "Wettkampf öffnen") { [weak self] in
            self?.onEvent?(event)
          })
        }
        if let heat = swim["heatId"] as? String {
          eventActions.append(drawerAction("Lauf", icon: "rectangle.split.3x1", id: "heat", label: "Lauf \(swim["heat"] ?? "") öffnen") { [weak self] in
            self?.onHeat?(event, heat)
          })
        }
        if swim["heatCount"] as? Int == 1, swim["heatId"] as? String == nil {
          eventActions.append(drawerAction("Lauf", icon: "rectangle.split.3x1", id: "heat", label: "Lauf öffnen") { [weak self] in
            self?.onEvent?(event)
          })
        }
        eventActions.append(drawerAction("Platzierung", icon: "list.number", id: "total-results", label: "Platzierung, Gesamtergebnis öffnen") { [weak self] in
          self?.onTotalResults?(event)
        })
      }
      var personActions: [UIView] = []
      if completed(swim) {
        personActions.append(drawerAction("Startdetails", icon: "stopwatch", id: "swim", label: "Startdetails öffnen") { [weak self] in
          self?.onSwim?(swimmerID, event)
        })
      }
      if let profileTarget {
        personActions.append(drawerAction("Profil", icon: "person.crop.circle", id: "profile", label: "Profil von \(nameOf(profileTarget)) öffnen") { [weak self] in
          self?.onProfile?(profileTarget)
        })
      }
      let actions = [eventActions, personActions].filter { !$0.isEmpty }.map {
        let row = stack($0, axis: large ? .vertical : .horizontal, spacing: large ? 0 : 6)
        if !large { row.distribution = .fillProportionally }
        return row
      }
      if !actions.isEmpty { content.append(stack(actions)) }
    }
    let body = stack(content, spacing: 9, padding: .init(top: 8, leading: 14, bottom: 10, trailing: 14))
    let drawer = stack([rule(), body])
    drawer.backgroundColor = DS.Color.surfaceSubtle
    let clip = UIView()
    clip.clipsToBounds = true
    drawer.translatesAutoresizingMaskIntoConstraints = false
    clip.addSubview(drawer)
    // Collapse the wrapper, keeping the drawer laid out at the card's full width underneath.
    let bottom = drawer.bottomAnchor.constraint(equalTo: clip.bottomAnchor)
    bottom.priority = .defaultHigh
    NSLayoutConstraint.activate([
      drawer.topAnchor.constraint(equalTo: clip.topAnchor),
      drawer.leadingAnchor.constraint(equalTo: clip.leadingAnchor),
      drawer.trailingAnchor.constraint(equalTo: clip.trailingAnchor), bottom,
    ])
    return clip
  }

  private func drawerAction(_ title: String, icon: String, id: String, label: String,
                            handler: @escaping () -> Void) -> UIButton {
    var config = UIButton.Configuration.plain()
    config.image = UIImage(systemName: icon, withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
    config.imagePadding = 5
    config.contentInsets = .init(top: 7, leading: 9, bottom: 7, trailing: 9)
    config.baseForegroundColor = DS.Color.inkPrimary
    config.titleLineBreakMode = .byWordWrapping
    config.cornerStyle = .fixed
    config.background.backgroundColor = DS.Color.surface
    config.background.strokeColor = DS.Color.borderStrong
    config.background.strokeWidth = DS.hairline(for: traitCollection)
    config.background.cornerRadius = DS.Radius.cube
    // Keep the visual chip at 34 pt without shrinking the actual touch target.
    config.background.backgroundInsets = .init(top: 5, leading: 0, bottom: 5, trailing: 0)
    var text = AttributedString(title)
    text.font = scaledFont(size: 13, weight: .semibold, style: .footnote)
    config.attributedTitle = text
    let button = UIButton(configuration: config, primaryAction: UIAction { _ in handler() })
    button.titleLabel?.numberOfLines = 0
    button.titleLabel?.textAlignment = .center
    button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    button.setContentHuggingPriority(.required, for: .horizontal)
    button.accessibilityLabel = label
    button.accessibilityIdentifier = "swim-drawer-\(id)"
    return button
  }

  private func progressionYear(_ group: String) -> Int? {
    let name = group.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if name.hasPrefix("jg. ") { return Int(name.dropFirst(4)) }
    if name.hasPrefix("jg ") { return Int(name.dropFirst(3)) }
    return EventResultRanking.birthYear(name)
  }

  private func key(_ swim: Projection) -> String { "\(swim["eventId"] ?? ""):\(swim["ifQualified"] as? Bool == true)" }
  private func completed(_ swim: Projection) -> Bool {
    swim["phase"] as? String == "done" && (swim["status"] is String || swim["swimTime"] is Int)
  }
  private func cutoffTime(_ swim: Projection) -> String? {
    guard let estimate = swim["qualificationEstimate"] as? Projection, let cutoff = estimate["cutoffTime"] as? Int else { return nil }
    return "~\(swimTime(cutoff))"
  }
  private func roundLabel(_ swim: Projection) -> String {
    DisplayFormat.extractFinalLabel(eventName: swim["eventName"] as? String ?? "",
                                    round: swim["round"] as? String ?? "")
      ?? DisplayFormat.roundName(swim["round"] as? String ?? "")
  }
  private static func formatter(_ format: String, locale: String) -> DateFormatter {
    let result = DateFormatter()
    result.locale = Locale(identifier: locale)
    result.timeZone = TimeZone(secondsFromGMT: 0)
    result.dateFormat = format
    return result
  }
  private func card(_ view: UIView) {
    view.backgroundColor = DS.Color.surface
    view.layer.cornerRadius = 16
    view.layer.cornerCurve = .continuous
    view.clipsToBounds = true
    DS.applyBorder(to: view, tint: DS.Color.borderSubtle, traits: traitCollection)
  }
  private func rule() -> UIView {
    let view = UIView()
    view.backgroundColor = DS.Color.borderSubtle
    view.heightAnchor.constraint(equalToConstant: DS.hairline(for: traitCollection)).isActive = true
    return view
  }
  private func scaledFont(size: CGFloat, weight: UIFont.Weight = .regular,
                          style: UIFont.TextStyle = .body, mono: Bool = false) -> UIFont {
    let font = mono ? UIFont.monospacedDigitSystemFont(ofSize: size, weight: weight) : .systemFont(ofSize: size, weight: weight)
    return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
  }
  private func text(_ value: String, size: CGFloat, weight: UIFont.Weight = .regular,
                    style: UIFont.TextStyle = .body, color: UIColor = .label, mono: Bool = false) -> UILabel {
    let result = UILabel()
    result.text = value
    result.textColor = color
    result.numberOfLines = 0
    result.font = scaledFont(size: size, weight: weight, style: style, mono: mono)
    result.adjustsFontForContentSizeCategory = true
    result.setContentCompressionResistancePriority(.required, for: .vertical)
    return result
  }
  private func singleLine(_ value: String, size: CGFloat, weight: UIFont.Weight = .regular,
                          style: UIFont.TextStyle = .body, color: UIColor = .label,
                          mono: Bool = false, large: Bool = false, minScale: CGFloat = 1) -> UILabel {
    let label = text(value, size: size, weight: weight, style: style, color: color, mono: mono)
    if !large {
      label.numberOfLines = 1
      label.lineBreakMode = .byTruncatingTail
      if minScale < 1 {
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = minScale
      }
    }
    return label
  }
  private func flexibleSpacer(minWidth: CGFloat) -> UIView {
    let spacer = UIView()
    spacer.widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth).isActive = true
    spacer.setContentHuggingPriority(.init(1), for: .horizontal)
    spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
    return spacer
  }
  private func stack(_ views: [UIView], axis: NSLayoutConstraint.Axis = .vertical, spacing: CGFloat = 0,
                     padding: NSDirectionalEdgeInsets = .zero) -> UIStackView {
    let stack = UIStackView(arrangedSubviews: views)
    stack.axis = axis
    stack.spacing = spacing
    stack.isLayoutMarginsRelativeArrangement = true
    stack.insetsLayoutMarginsFromSafeArea = false
    stack.directionalLayoutMargins = padding
    return stack
  }
  private func chip(_ value: String, color: UIColor) -> UIView {
    let label = text(value, size: 10, weight: .bold, style: .caption2, color: color)
    label.numberOfLines = 1
    label.setContentHuggingPriority(.required, for: .horizontal)
    label.setContentCompressionResistancePriority(.required, for: .horizontal)
    let view = stack([label], padding: .init(top: 2, leading: 5, bottom: 2, trailing: 5))
    view.backgroundColor = color.withAlphaComponent(0.12)
    view.layer.cornerRadius = 5
    return view
  }
  private func action(_ title: String, accent: Bool = false, handler: @escaping () -> Void) -> UIButton {
    var config: UIButton.Configuration = accent ? .tinted() : .gray()
    config.title = title
    config.cornerStyle = .medium
    config.buttonSize = .small
    let button = UIButton(configuration: config, primaryAction: UIAction { _ in handler() })
    button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    return button
  }
  private func circle(label: String, image: String) -> UIButton {
    var config = UIButton.Configuration.plain()
    config.image = UIImage(systemName: image)
    config.contentInsets = .zero
    let button = UIButton(configuration: config)
    button.accessibilityLabel = label
    button.tintColor = .label
    button.backgroundColor = .tertiarySystemFill
    button.layer.cornerRadius = 22
    button.widthAnchor.constraint(equalToConstant: 44).isActive = true
    button.heightAnchor.constraint(equalToConstant: 44).isActive = true
    return button
  }
}

private func status(_ swim: Projection) -> String? {
  DisplayFormat.statusDisplay(swim["status"] as? String)
}
private func startTime(_ swim: Projection) -> String {
  guard let time = swim["time"] as? String else { return "--:--" }
  return (swim["timeApproximate"] as? Bool == true ? "~" : "") + time
}
private func eventName(_ swim: Projection, stripSpecificFinal: Bool = false) -> String {
  var result = DisplayFormat.cleanEventName(swim["eventName"] as? String ?? "")
  if stripSpecificFinal, let final = DisplayFormat.extractFinalLabel(eventName: swim["eventName"] as? String ?? "", round: "") {
    result = result.replacingOccurrences(of: " (\(final))", with: "")
  }
  return result
}
private func swimTime(_ value: Any?) -> String {
  DisplayFormat.time(value as? Int)
}
