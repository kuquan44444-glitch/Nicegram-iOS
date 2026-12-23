import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramCore
import SSignalKit
import SwiftSignalKit
import TelegramPresentationData
import LegacyComponents
import SolidRoundedButtonNode
import RMIntro
import AuthorizationUtils

public final class AuthorizationSequenceSplashController: ViewController {
    private var controllerNode: AuthorizationSequenceSplashControllerNode {
        return self.displayNode as! AuthorizationSequenceSplashControllerNode
    }
    
    private let accountManager: AccountManager<TelegramAccountManagerTypes>
    private let account: UnauthorizedAccount
    private let theme: PresentationTheme
    
    private let controller: RMIntroViewController
    
    private var validLayout: ContainerViewLayout?
    
    var nextPressed: ((PresentationStrings?) -> Void)?
    
    private let suggestedLocalization = Promise<SuggestedLocalizationInfo?>()
    private let activateLocalizationDisposable = MetaDisposable()
    private var isApplyingLocalization = false
    
    private let startButton: SolidRoundedButtonNode
    
    init(accountManager: AccountManager<TelegramAccountManagerTypes>, account: UnauthorizedAccount, theme: PresentationTheme) {
        self.accountManager = accountManager
        self.account = account
        self.theme = theme
        
        self.suggestedLocalization.set(.single(nil)
        |> then(TelegramEngineUnauthorized(account: self.account).localization.currentlySuggestedLocalization(extractKeys: ["Login.ContinueWithLocalization"])))
        let suggestedLocalization = self.suggestedLocalization
        
        let localizationSignal = SSignal(generator: { subscriber in
            let disposable = suggestedLocalization.get().start(next: { localization in
                guard let localization = localization else {
                    return
                }
                
                var continueWithLanguageString: String = "Continue"
                for entry in localization.extractedEntries {
                    switch entry {
                        case let .string(key, value):
                            if key == "Login.ContinueWithLocalization" {
                                continueWithLanguageString = value
                            }
                        default:
                            break
                    }
                }
                
                if let available = localization.availableLocalizations.first, available.languageCode != "en" {
                    let value = TGSuggestedLocalization(info: TGAvailableLocalization(title: available.title, localizedTitle: available.localizedTitle, code: available.languageCode), continueWithLanguageString: continueWithLanguageString, chooseLanguageString: "Choose Language", chooseLanguageOtherString: "Choose Language", englishLanguageNameString: "English")
                    subscriber.putNext(value)
                }
            }, completed: {
                subscriber.putCompletion()
            })
            
            return SBlockDisposable(block: {
                disposable.dispose()
            })
        })
        
        self.controller = RMIntroViewController(backgroundColor: theme.list.plainBackgroundColor, primaryColor: theme.list.itemPrimaryTextColor, buttonColor: theme.intro.startButtonColor, accentColor: theme.list.itemAccentColor, regularDotColor: theme.intro.dotColor, highlightedDotColor: theme.list.itemAccentColor, suggestedLocalizationSignal: localizationSignal)
        
        // The welcome tour has an offline Vietnamese table, independent of the remote Telegram pack.
        let introBundle = Self.preferredInitialLanguageCode() == "vi-raw"
            ? Bundle.main.path(forResource: "vi", ofType: "lproj").flatMap { Bundle(path: $0) }
            : nil
        self.controller.pageAccessibilityLabel = introBundle?.localizedString(forKey: "VoiceOver.Common.Page", value: defaultPresentationStrings.VoiceOver_Common_Page, table: "NGIntro") ?? defaultPresentationStrings.VoiceOver_Common_Page
        self.controller.pageAccessibilityValue = { page, count in
            if let format = introBundle?.localizedString(forKey: "Items.NOfM", value: "%1$@ of %2$@", table: "NGIntro") {
                return String(format: format, "\(page)", "\(count)")
            }
            return defaultPresentationStrings.Items_NOfM("\(page)", "\(count)").string
        }

        let startTitle = introBundle?.localizedString(forKey: "Tour.StartButton", value: "Start Messaging", table: "NGIntro") ?? "Start Messaging"
        self.startButton = SolidRoundedButtonNode(title: startTitle, theme: SolidRoundedButtonTheme(theme: theme), glass: false, height: 50.0, cornerRadius: 50.0 * 0.5, isShimmering: true)
        self.startButton.accessibilityIdentifier = "Auth.Welcome.StartButton"

        super.init(navigationBarPresentationData: nil)
        
        self._hasGlassStyle = true
        
        self.supportedOrientations = ViewControllerSupportedOrientations(regularSize: .all, compactSize: .portrait)
        
        self.statusBar.statusBarStyle = theme.intro.statusBarStyle.style
        
        self.controller.startMessaging = { [weak self] in
            self?.activateLocalization(nil)
        }
        self.controller.startMessagingInAlternativeLanguage = { [weak self] code in
            if let code = code {
                self?.activateLocalization(code)
            }
        }
        
        self.startButton.pressed = { [weak self] in
            self?.activateLocalization(nil)
        }
        
        self.controller.createStartButton = { [weak self] width in
            let _ = self?.startButton.updateLayout(width: width, transition: .immediate)
            return self?.startButton.view
        }
    }
    
    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    deinit {
        self.activateLocalizationDisposable.dispose()
    }
    
    public override func loadDisplayNode() {
        self.displayNode = AuthorizationSequenceSplashControllerNode(theme: self.theme)
        self.displayNodeDidLoad()
    }
    
    func animateIn() {
        self.controller.animateIn()
    }
    
    // The intro view may sit in a band (iPhone Duo's side strip, see introFrame(layout:)); these frames are
    // handed to the next screen's node, which fills the window, so they are offset out of the intro view.
    var buttonFrame: CGRect {
        return self.startButton.frame.offsetBy(dx: self.controller.defaultFrame.minX, dy: self.controller.defaultFrame.minY)
    }
    
    var buttonTitle: String {
        return self.startButton.title ?? ""
    }
    
    var animationSnapshot: UIView? {
        let snapshotView: UIView? = self.controller.createAnimationSnapshot()
        guard let snapshot = snapshotView else {
            return nil
        }
        snapshot.frame = snapshot.frame.offsetBy(dx: self.controller.defaultFrame.minX, dy: self.controller.defaultFrame.minY)
        return snapshot
    }
    
    var textSnaphot: UIView? {
        let snapshotView: UIView? = self.controller.createTextSnapshot()
        guard let snapshot = snapshotView else {
            return nil
        }
        snapshot.frame = snapshot.frame.offsetBy(dx: self.controller.defaultFrame.minX, dy: self.controller.defaultFrame.minY)
        return snapshot
    }
    
    // iPhone Duo: beside a side strip the intro (logo, pages, Start Messaging) keeps to the band between the
    // side insets, centered on the full width on the unfolded screen (authorizationContentBand). With equal insets
    // (every other phone) it fills the window as before.
    private func introFrame(layout: ContainerViewLayout) -> CGRect {
        let (bandMinX, bandWidth) = authorizationContentBand(layout: layout)
        return CGRect(origin: CGPoint(x: bandMinX, y: 0.0), size: CGSize(width: bandWidth, height: layout.size.height))
    }
    
    private func addControllerIfNeeded() {
        if !self.controller.isViewLoaded || self.controller.view.superview == nil {
            self.displayNode.view.addSubview(self.controller.view)
            if let layout = self.validLayout {
                controller.view.frame = self.introFrame(layout: layout)
            }
            self.controller.viewDidAppear(false)
        }
    }
    
    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        self.addControllerIfNeeded()
        self.controller.viewWillAppear(false)
    }
    
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        
        controller.viewDidAppear(animated)
    }
    
    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        
        controller.viewWillDisappear(animated)
    }
    
    public override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        
        controller.viewDidDisappear(animated)
    }
    
    public override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        
        self.validLayout = layout
        let controllerFrame = self.introFrame(layout: layout)
        self.controller.defaultFrame = controllerFrame
        
        self.controllerNode.containerLayoutUpdated(layout, navigationBarHeight: 0.0, transition: transition)
        
        self.addControllerIfNeeded()
        if case .immediate = transition {
            self.controller.view.frame = controllerFrame
        } else {
            UIView.animate(withDuration: 0.3, animations: {
                self.controller.view.frame = controllerFrame
            })
        }
    }
    
    private static func preferredInitialLanguageCode() -> String {
        for identifier in Locale.preferredLanguages {
            let code = identifier.replacingOccurrences(of: "_", with: "-").lowercased().split(separator: "-").first
            if code == "vi" { return "vi-raw" }
            if code == "en" { return "en" }
        }
        return "en"
    }

    private func activateLocalization(_ requestedCode: String?) {
        guard !self.isApplyingLocalization else { return }
        self.isApplyingLocalization = true
        let currentCode = self.accountManager.transaction { transaction -> String? in
            if let current = transaction.getSharedData(SharedDataKeys.localizationSettings)?.get(LocalizationSettings.self) {
                return current.primaryComponent.languageCode
            } else {
                return nil
            }
        }
        let suggestedCode = self.suggestedLocalization.get()
        |> map { localization -> String? in
            return localization?.availableLocalizations.first?.languageCode
        }
        
        let _ = (combineLatest(currentCode, suggestedCode)
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] currentCode, suggestedCode in
            guard let strongSelf = self else {
                return
            }
            
            if let suggestedCode = suggestedCode {
                _ = TelegramEngineUnauthorized(account: strongSelf.account).localization.markSuggestedLocalizationAsSeenInteractively(languageCode: suggestedCode).start()
            }
            
            // Preserve an existing explicit language, including when adding another account.
            // The default welcome action picks the device language only on a fresh install.
            let code = requestedCode ?? currentCode ?? Self.preferredInitialLanguageCode()
            if (currentCode ?? "en") == code {
                strongSelf.isApplyingLocalization = false
                strongSelf.pressNext(strings: nil)
                return
            }
            
            strongSelf.controller.isEnabled = false
            strongSelf.startButton.alpha = 0.6
            let accountManager = strongSelf.accountManager
            
            let localization = TelegramEngineUnauthorized(account: strongSelf.account).localization.downloadAndApplyLocalization(accountManager: accountManager, languageCode: code)
            |> timeout(10.0, queue: .mainQueue(), alternate: .fail(.generic))
            |> deliverOnMainQueue
            strongSelf.activateLocalizationDisposable.set(localization.start(error: { [weak self] _ in
                // A missing or slow language pack must not prevent Telegram sign-in.
                if requestedCode == nil {
                    self?.finishLocalization()
                } else {
                    self?.resetLocalizationControls()
                }
            }, completed: { [weak self] in
                self?.finishLocalization()
            }))
        })
    }

    private func resetLocalizationControls() {
        self.isApplyingLocalization = false
        self.controller.isEnabled = true
        self.startButton.alpha = 1.0
    }

    private func finishLocalization() {
        let _ = (self.accountManager.transaction { transaction -> PresentationStrings in
            if let settings = transaction.getSharedData(SharedDataKeys.localizationSettings)?.get(LocalizationSettings.self) {
                return PresentationStrings(primaryComponent: PresentationStrings.Component(languageCode: settings.primaryComponent.languageCode, localizedName: settings.primaryComponent.localizedName, pluralizationRulesCode: settings.primaryComponent.customPluralizationCode, dict: dictFromLocalization(settings.primaryComponent.localization)), secondaryComponent: settings.secondaryComponent.flatMap({ PresentationStrings.Component(languageCode: $0.languageCode, localizedName: $0.localizedName, pluralizationRulesCode: $0.customPluralizationCode, dict: dictFromLocalization($0.localization)) }), groupingSeparator: "")
            }
            return defaultPresentationStrings
        }
        |> deliverOnMainQueue).start(next: { [weak self] strings in
            self?.resetLocalizationControls()
            self?.pressNext(strings: strings)
        })
    }

    private func pressNext(strings: PresentationStrings?) {
        if let navigationController = self.navigationController, navigationController.viewControllers.last === self {
            self.nextPressed?(strings)
        }
    }
}
