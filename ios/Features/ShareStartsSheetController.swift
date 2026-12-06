import CoreImage.CIFilterBuiltins
import UIKit

final class ShareStartsSheetController: UIViewController {
  private let payload: SharePayloadV1
  private let snapshot: Bool
  private let qrPanel = UIStackView()

  init(payload: SharePayloadV1, snapshot: Bool = false) {
    self.payload = payload
    self.snapshot = snapshot
    super.init(nibName: nil, bundle: nil)
    modalPresentationStyle = .pageSheet
    sheetPresentationController?.detents = [.large()]
    sheetPresentationController?.prefersGrabberVisible = true
  }

  required init?(coder: NSCoder) { fatalError() }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = DS.Color.canvas
    let title = DS.label(snapshot ? "Geteilte Starts" : "Starts teilen", style: .title2, weight: .bold)
    title.accessibilityTraits.insert(.header)
    let close = UIButton(type: .close, primaryAction: UIAction { [weak self] _ in
      self?.dismiss(animated: true)
    })
    close.accessibilityLabel = "Schließen"
    close.setContentHuggingPriority(.required, for: .horizontal)
    let heading = DS.stack([title, close], axis: .horizontal, spacing: 12, alignment: .center)
    let content = DS.stack([heading], axis: .vertical, spacing: 14,
                           padding: .init(top: 18, leading: 16, bottom: 20, trailing: 16))
    if snapshot {
      let note = payload.g.map { "Stand: \(Self.displayDay($0)). Keine Live-Aktualisierung." }
        ?? "Momentaufnahme ohne Live-Aktualisierung."
      content.addArrangedSubview(DS.label(note, style: .footnote, color: DS.Color.inkSecondary))
    } else {
      addShareActions(to: content)
    }
    content.addArrangedSubview(makeCard(limit: snapshot ? nil : 6, traits: traitCollection))

    let scroll = UIScrollView()
    view.addSubview(scroll)
    scroll.addSubview(content)
    scroll.translatesAutoresizingMaskIntoConstraints = false
    content.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
      scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
      content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
      content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
      content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
      content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
      content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
    ])
  }

  private func addShareActions(to content: UIStackView) {
    let base = UserDefaults.standard.string(forKey: "liveBackendBaseURL").flatMap { URL(string: $0) }
    do {
      let url = try ShareLinkCodec.encode(payload, baseURL: base)
      content.addArrangedSubview(action("Link teilen", symbol: "link") { [weak self] button in
        guard let self else { return }
        let count = payload.e.count == 1 ? "1 Start" : "\(payload.e.count) Starts"
        share(["\(count): \(payload.s) – \(payload.m)", url], from: button)
      })
      content.addArrangedSubview(action("QR-Code", symbol: "qrcode") { [weak self] _ in
        guard let self else { return }
        if qrPanel.arrangedSubviews.isEmpty { addQRCode(for: url) }
        qrPanel.isHidden.toggle()
      })
      qrPanel.axis = .vertical
      qrPanel.alignment = .center
      qrPanel.spacing = 8
      qrPanel.isHidden = true
      content.addArrangedSubview(qrPanel)
    } catch {
      content.addArrangedSubview(DS.label(error.localizedDescription, style: .footnote, color: DS.Color.inkSecondary))
    }
    content.addArrangedSubview(action("Als Bild teilen", symbol: "photo") { [weak self] button in
      guard let self else { return }
      share([renderCardImage()], from: button)
    })
  }

  private func action(_ title: String, symbol: String, handler: @escaping (UIButton) -> Void) -> UIButton {
    weak var source: UIButton?
    let button = DS.chip(title, selected: false, icon: UIImage(systemName: symbol), traits: traitCollection) {
      if let source { handler(source) }
    }
    source = button
    button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
    return button
  }

  private func share(_ items: [Any], from source: UIView) {
    let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
    controller.popoverPresentationController?.sourceView = source
    controller.popoverPresentationController?.sourceRect = source.bounds
    present(controller, animated: true)
  }

  private func addQRCode(for url: URL) {
    if let image = Self.qrImage(for: url, displayScale: max(traitCollection.displayScale, 1)) {
      let imageView = UIImageView(image: image)
      imageView.layer.magnificationFilter = .nearest
      imageView.layer.minificationFilter = .nearest
      imageView.isAccessibilityElement = true
      imageView.accessibilityLabel = "QR-Code für den Link zu den geteilten Starts"
      qrPanel.addArrangedSubview(imageView)
    } else {
      qrPanel.addArrangedSubview(DS.label("Der Link ist zu lang für einen QR-Code.", style: .footnote,
                                         color: DS.Color.inkSecondary))
    }
    qrPanel.addArrangedSubview(action("Link kopieren", symbol: "doc.on.doc") { _ in
      UIPasteboard.general.url = url
      UIAccessibility.post(notification: .announcement, argument: "Link kopiert")
    })
  }

  private static func qrImage(for url: URL, displayScale: CGFloat) -> UIImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(url.absoluteString.utf8)
    filter.correctionLevel = "M"
    guard let output = filter.outputImage,
      let code = CIContext().createCGImage(output, from: output.extent)
    else { return nil }
    // Integer pixels per module plus a four-module white quiet zone on every side.
    let side = CGFloat(code.width + 8)
    let pixelsPerModule = max(1, floor(260 * displayScale / side))
    let module = pixelsPerModule / displayScale
    let size = CGSize(width: side * module, height: side * module)
    let format = UIGraphicsImageRendererFormat()
    format.scale = displayScale
    format.opaque = true
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: size))
      context.cgContext.interpolationQuality = .none
      UIImage(cgImage: code).draw(in: CGRect(x: 4 * module, y: 4 * module,
                                            width: CGFloat(code.width) * module, height: CGFloat(code.height) * module))
    }
  }

  private func makeCard(limit: Int?, traits: UITraitCollection) -> UIStackView {
    let card = DS.card()
    card.spacing = 8
    card.isLayoutMarginsRelativeArrangement = true
    card.directionalLayoutMargins = .init(top: 14, leading: 14, bottom: 14, trailing: 14)
    card.addArrangedSubview(DS.label(payload.m, style: .subheadline, color: DS.Color.inkSecondary))
    let name = DS.label(payload.s, style: .title2, weight: .heavy)
    name.accessibilityTraits.insert(.header)
    card.addArrangedSubview(name)
    if let club = payload.c, !club.isEmpty {
      card.addArrangedSubview(DS.label(club, style: .subheadline, color: DS.Color.inkSecondary))
    }
    let swims = payload.e.sorted { ($0.d, $0.t ?? "24:00") < ($1.d, $1.t ?? "24:00") }
    var day: String?
    for swim in swims.prefix(limit ?? swims.count) {
      let line = UIView()
      line.backgroundColor = DS.Color.borderSubtle
      line.heightAnchor.constraint(equalToConstant: DS.hairline(for: traits)).isActive = true
      card.addArrangedSubview(line)
      if day != swim.d {
        day = swim.d
        card.addArrangedSubview(DS.label(Self.displayDay(swim.d), style: .caption1, weight: .semibold,
                                         color: DS.Color.inkSecondary, mono: true))
      }
      card.addArrangedSubview(swimRow(swim))
    }
    let remaining = swims.count - (limit ?? swims.count)
    if swims.isEmpty || remaining > 0 {
      let note = swims.isEmpty ? "Keine Starts in dieser Übersicht." : "+ \(remaining) weitere \(remaining == 1 ? "Start" : "Starts")"
      card.addArrangedSubview(DS.label(note, style: .footnote, color: DS.Color.inkSecondary))
    }
    return card
  }

  private func swimRow(_ swim: ShareSwimV1) -> UIView {
    let event = swim.r == nil ? swim.n : DisplayFormat.cleanEventName(swim.n)
    let name = DS.label(event.isEmpty ? swim.n : event, style: .subheadline, weight: .semibold)
    func formatTime(_ milliseconds: Int) -> String { DisplayFormat.time((milliseconds + 5) / 10) }
    let schedule = [swim.t, swim.wk.map { "WK \($0)" }, swim.r, swim.h.map { "Lauf \($0)" }, swim.l.map { "Bahn \($0)" }]
      .compactMap { $0 }.joined(separator: "  ")
    let result = [swim.et.map { "MZ \(formatTime($0))" }, swim.st.map { "Zeit \(formatTime($0))" },
                  DisplayFormat.statusDisplay(swim.q), swim.p.map { "Platz \($0)" }]
      .compactMap { $0 }.joined(separator: "  ")
    let details = [schedule, result].filter { !$0.isEmpty }.map {
      DS.label($0, style: .caption1, color: DS.Color.inkSecondary, mono: true)
    }
    return DS.stack([name] + details, spacing: 3)
  }

  private static func displayDay(_ day: String) -> String {
    day.split(separator: "-").reversed().joined(separator: ".")
  }

  private func renderCardImage() -> UIImage {
    // Render the same card on a light, self-contained canvas, independent of the sheet viewport.
    let traits = UITraitCollection { traits in
      traits.userInterfaceStyle = .light
      traits.preferredContentSizeCategory = .large
      traits.displayScale = 3
    }
    let format = UIGraphicsImageRendererFormat()
    format.scale = 3
    format.opaque = true
    var image: UIImage!
    traits.performAsCurrent {
      let card = makeCard(limit: 6, traits: traits)
      card.traitOverrides.userInterfaceStyle = .light
      card.traitOverrides.preferredContentSizeCategory = .large
      let width: CGFloat = 360
      let fit = card.systemLayoutSizeFitting(CGSize(width: width, height: 0),
                                             withHorizontalFittingPriority: .required,
                                             verticalFittingPriority: .fittingSizeLevel)
      card.bounds = CGRect(x: 0, y: 0, width: width, height: ceil(fit.height))
      DS.applyBorder(to: card, tint: DS.Color.borderSubtle, traits: traits)
      card.layoutIfNeeded()
      let inset: CGFloat = 12
      let size = CGSize(width: width + 2 * inset, height: card.bounds.height + 2 * inset)
      image = UIGraphicsImageRenderer(size: size, format: format).image { context in
        DS.Color.canvas.resolvedColor(with: traits).setFill()
        context.fill(CGRect(origin: .zero, size: size))
        context.cgContext.translateBy(x: inset, y: inset)
        card.layer.render(in: context.cgContext)
      }
    }
    return image
  }
}
