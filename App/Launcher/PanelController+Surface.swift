import AppKit
import HelmCore

extension PanelController {
    func makeSurface() {
        for view in [header, emptyState, results, footer, aboutPill, screenPill, toast] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            surface.addSubview(view)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: surface.topAnchor),
            header.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            emptyState.topAnchor.constraint(equalTo: header.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            emptyState.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
            results.topAnchor.constraint(equalTo: header.bottomAnchor),
            results.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: Tokens.listPadding),
            results.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            results.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
            footer.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -Tokens.footerInset),
            footer.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Tokens.footerInset),
            toast.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: Tokens.footerInset),
            toast.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Tokens.footerInset),
            aboutPill.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: Tokens.footerInset),
            aboutPill.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Tokens.footerInset),
            screenPill.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: Tokens.footerInset),
            screenPill.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Tokens.footerInset)
        ])
        // A form's pill shows ⌘↵, so a click runs what the pill's keys run.
        footer.onPrimary = { [unowned self] in
            if let shortcut = ShortcutTable.shortcut(for: footer.primaryKeys) { _ = handle(shortcut) }
        }
        footer.onActions = { [unowned self] in _ = handle(.toggleActionPanel) }
        results.onFallbackSettings = { [unowned self] in onOpenSettings(.commands) }
        aboutPill.onClick = { [unowned self] in _ = handle(.toggleAboutMenu) }
        header.favorites.onRun = { [unowned self] item in _ = run(ShortcutTable.keys(for: .primaryAction), on: item) }
    }
}
