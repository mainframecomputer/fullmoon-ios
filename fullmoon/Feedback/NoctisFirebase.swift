// Created by Sébastien DAGUIN

import DeviceCheck
import FirebaseAnalytics
import FirebaseAppCheck
import FirebaseCore
import FirebaseCrashlytics
#if os(iOS)
import FirebasePerformance
#endif
import Foundation

private final class AttestationFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        if DCAppAttestService.shared.isSupported { return AppAttestProvider(app: app) }
        return DeviceCheckProvider(app: app)
    }
}

@MainActor
enum NoctisFirebase {
    static func configure() -> NoctisDiagnostics? {
        let environment = ProcessInfo.processInfo.environment
        #if DEBUG
        if environment["NOCTIS_FEEDBACK_UI_TEST"] == "1" { return nil }
        #endif
        guard environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1", environment["XCTestConfigurationFilePath"] == nil,
              let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let options = FirebaseOptions(contentsOfFile: path), options.bundleID == Bundle.main.bundleIdentifier
        else { return nil }
        if FirebaseApp.app() == nil {
            #if DEBUG && targetEnvironment(simulator)
            AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
            #else
            AppCheck.setAppCheckProviderFactory(AttestationFactory())
            #endif
            FirebaseApp.configure(options: options)
        }
        AppCheck.appCheck().isTokenAutoRefreshEnabled = false
        let diagnostics = NoctisDiagnostics(apply: apply, recordFailure: {
            Crashlytics.crashlytics().record(error: NSError(domain: "Noctis.Feedback.Submission", code: 1))
        }, record: { Analytics.logEvent($0.rawValue, parameters: nil) })
        for option in [NoctisDiagnostics.Option.usage, .crashes, .performance] {
            apply(option, diagnostics.enabled.contains(option))
        }
        return diagnostics
    }

    #if os(iOS)
    nonisolated static func submissionTrace() -> Trace? {
        guard UserDefaults.standard.bool(forKey: "privacy.performance") else { return nil }
        return Performance.startTrace(name: "feedback_submission")
    }
    #endif

    private static func apply(_ option: NoctisDiagnostics.Option, _ enabled: Bool) {
        switch option {
        case .usage:
            Analytics.setConsent([.analyticsStorage: enabled ? .granted : .denied, .adStorage: .denied,
                                  .adUserData: .denied, .adPersonalization: .denied])
            Analytics.setAnalyticsCollectionEnabled(enabled)
        case .crashes:
            Crashlytics.crashlytics().setCrashlyticsCollectionEnabled(enabled)
            if !enabled { Crashlytics.crashlytics().deleteUnsentReports() }
        case .performance:
            #if os(iOS)
            Performance.sharedInstance().isDataCollectionEnabled = enabled
            #endif
        }
    }
}
