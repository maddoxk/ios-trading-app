import UIKit

/// Floating Meridian Callout toast presented over the top safe area for live fills and alerts.
enum MeridianToastBanner {

    static func show(
        in window: UIWindow?,
        severity: MeridianCalloutView.Severity,
        title: String,
        message: String
    ) {
        guard let window else { return }
        let callout = MeridianCalloutView()
        callout.configure(severity: severity, title: title, message: message)
        callout.layer.borderWidth = Theme.Border.hairline
        callout.layer.borderColor = Theme.Color.borderDefault.resolvedColor(with: window.traitCollection).cgColor
        callout.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(callout)

        let topConstraint = callout.topAnchor.constraint(
            equalTo: window.safeAreaLayoutGuide.topAnchor,
            constant: -100
        )
        NSLayoutConstraint.activate([
            topConstraint,
            callout.leadingAnchor.constraint(equalTo: window.leadingAnchor, constant: Theme.Space.s4),
            callout.trailingAnchor.constraint(equalTo: window.trailingAnchor, constant: -Theme.Space.s4)
        ])
        window.layoutIfNeeded()

        TactileFeedback.notify(severity == .danger ? .error : .success)
        topConstraint.constant = Theme.Space.s2
        TactilePhysics.spring(duration: 0.38, dampingRatio: 0.80, animations: {
            window.layoutIfNeeded()
        })

        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            topConstraint.constant = -120
            TactilePhysics.spring(
                duration: 0.30,
                dampingRatio: 0.88,
                animations: {
                    callout.alpha = 0
                    window.layoutIfNeeded()
                },
                completion: { _ in
                    callout.removeFromSuperview()
                }
            )
        }
    }
}
