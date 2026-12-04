import UIKit

@MainActor final class MeetSearchPage: NSObject, UITableViewDataSource, UITableViewDelegate {
  enum Scope: Int, CaseIterable {
    case all, swimmers, clubs, events

    var title: String {
      switch self {
      case .all: "Alle"
      case .swimmers: "Schwimmer"
      case .clubs: "Vereine"
      case .events: "Wettkämpfe"
      }
    }
  }

  struct Item {
    var title: String
    var detail: String
    var avatar: (() -> UIView)? = nil
    var followed: Bool? = nil
    var toggle: (() -> Void)? = nil
    var open: (() -> Void)? = nil
    var preview: (() -> UIViewController?)? = nil
  }

  struct Group {
    var title: String?
    var items: [Item]
  }

  var groups: [Group] = []
  var onCommitPreview: ((UIViewController) -> Void)?

  func numberOfSections(in tableView: UITableView) -> Int { groups.count }

  func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { groups[section].items.count }

  func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { groups[section].title }

  func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    let item = groups[indexPath.section].items[indexPath.row]
    let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
    cell.backgroundColor = DS.Color.surface
    cell.selectionStyle = item.open == nil ? .none : .default
    cell.accessoryType = item.open == nil ? .none : .disclosureIndicator

    let title = DS.label(item.title, style: .body, weight: .semibold)
    let detail = DS.label(item.detail, style: .footnote, color: DS.Color.inkSecondary)
    let identity = SearchIdentityStack(arrangedSubviews: item.detail.isEmpty ? [title] : [title, detail])
    identity.axis = .vertical
    identity.spacing = 3
    identity.isAccessibilityElement = true
    identity.accessibilityLabel = [item.title, item.detail].filter { !$0.isEmpty }.joined(separator: ", ")
    if let open = item.open {
      identity.accessibilityTraits = .button
      identity.activate = open
    }
    var contents = item.avatar.map { [$0()] } ?? []
    contents.append(identity)
    if let followed = item.followed, let toggle = item.toggle {
      let icon = UIImage(systemName: followed ? "checkmark" : "plus",
                         withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold))
      let button = DS.chip("", tier: .secondary, selected: followed, icon: icon, traits: tableView.traitCollection) {
        UISelectionFeedbackGenerator().selectionChanged()
        toggle()
      }
      button.accessibilityLabel = followed ? "\(item.title) entfolgen" : "\(item.title) folgen"
      button.widthAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
      button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
      contents.append(button)
    }
    let row = DS.stack(contents, axis: .horizontal, spacing: 10, alignment: .center)
    row.translatesAutoresizingMaskIntoConstraints = false
    cell.contentView.addSubview(row)
    let margins = cell.contentView.layoutMarginsGuide
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
      row.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
      row.topAnchor.constraint(equalTo: margins.topAnchor),
      row.bottomAnchor.constraint(equalTo: margins.bottomAnchor),
    ])
    cell.isAccessibilityElement = false
    cell.accessibilityElements = [identity] + contents.compactMap { $0 as? UIButton }.filter(\.isAccessibilityElement)
    return cell
  }

  func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: true)
    groups[indexPath.section].items[indexPath.row].open?()
  }

  func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath,
                 point: CGPoint) -> UIContextMenuConfiguration? {
    let item = groups[indexPath.section].items[indexPath.row]
    guard let preview = item.preview, let open = item.open else { return nil }
    return UIContextMenuConfiguration(identifier: nil, previewProvider: preview) { _ in
      UIMenu(children: [UIAction(title: "Öffnen", image: UIImage(systemName: "arrow.up.forward.app")) { _ in open() }])
    }
  }

  func tableView(_ tableView: UITableView, willPerformPreviewActionForMenuWith configuration: UIContextMenuConfiguration,
                 animator: UIContextMenuInteractionCommitAnimating) {
    guard let destination = animator.previewViewController else { return }
    animator.addCompletion { [weak self] in self?.onCommitPreview?(destination) }
  }
}

private final class SearchIdentityStack: UIStackView {
  var activate: (() -> Void)?
  override func accessibilityActivate() -> Bool {
    guard let activate else { return super.accessibilityActivate() }
    activate()
    return true
  }
}
