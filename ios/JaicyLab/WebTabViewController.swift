import SafariServices
import UIKit
import WebKit

/// 탭 하나 = 웹뷰 하나. jaicylab.com 안쪽은 앱 안에서, 바깥 링크는 사파리 시트로, 전화·메일은 시스템 앱으로 연다.
/// 머리는 네이티브 글래스(GlassNavigationController) — 웹의 머리 첫 줄은 앱 안에서 숨는다(globals.css html.jl-app).
final class WebTabViewController: UIViewController, Reselectable {
    enum Kind {
        case home    // 탭 첫 화면 + 로고 제목 + 언어 메뉴
        case tab     // 탭 첫 화면
        case pushed  // 마이 등에서 밀어 넣은 사이트 화면
        case admin   // 마이 › 팀원 어드민(로그인) — 앱 표시(jl-app) 없이 머리 아래에서 일반 모바일 웹으로
        case adminTab // 어드민 탭바 화면 — 앱 표시 html.jl-admin-app(웹의 모바일 상단 바·옆 메뉴 숨김)
    }

    private let path: String
    private let kind: Kind
    private var isAdmin: Bool { kind == .admin || kind == .adminTab }
    private var rootURL: URL { Site.url(path, localized: !isAdmin) }
    private var pendingURL: URL?
    private var failedURL: URL?
    private var webView: WKWebView!
    private let progressBar = UIProgressView(progressViewStyle: .bar)
    private let refreshControl = UIRefreshControl()
    private let errorView = OfflineView()
    private let placeholder = UIImageView(image: UIImage(named: "LaunchLogo"))
    private var progressObservation: NSKeyValueObservation?
    private var statusBarLight = false {
        didSet { if oldValue != statusBarLight { setNeedsStatusBarAppearanceUpdate() } }
    }
    /// 탭바 뒤에 깔린 웹 색이 밝은지(탭바 유리 톤을 맞춘다)
    private(set) var pageIsLight = false {
        didSet {
            guard oldValue != pageIsLight else { return }
            (tabBarController as? GlassTabBarController)?.pageToneChanged(in: self)
        }
    }
    private var downloadDestinations: [ObjectIdentifier: URL] = [:]

    private var backObservation: NSKeyValueObservation?
    private var urlObservation: NSKeyValueObservation?

    init(path: String, title: String?, kind: Kind) {
        self.path = path
        self.kind = kind
        super.init(nibName: nil, bundle: nil)
        self.title = title
        navigationItem.largeTitleDisplayMode = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "jlPrint")
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "jlTone")
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { statusBarLight ? .darkContent : .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Site.background

        placeholder.translatesAutoresizingMaskIntoConstraints = false
        placeholder.contentMode = .scaleAspectFit
        placeholder.alpha = 0.9
        view.addSubview(placeholder)

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.applicationNameForUserAgent = "Mobile/15E148 Safari/604.1 JaicyLabApp/1.0"
        config.dataDetectorTypes = []
        // 견적서 'PDF 출력'(window.print)을 iOS 인쇄·PDF 저장 시트로 연결한다
        // 웹 인쇄 영역(.print-doc)은 position:fixed 라 iOS 인쇄 렌더러에서 빈 종이가 된다 →
        // 인쇄하는 동안만 body 바로 밑에 복제해 일반 흐름으로 두고, 나머지는 숨긴다(끝나면 cleanupPrint).
        let printShim = WKUserScript(
            source: #"""
            window.print = function () {
              try {
                var docs = [].slice.call(document.querySelectorAll('.print-doc:not(.jl-print-clone)'));
                var doc = null;
                for (var i = docs.length - 1; i >= 0; i--) {
                  var parent = docs[i].parentElement;
                  if (parent && parent.getClientRects().length) { doc = docs[i]; break; }
                }
                doc = doc || docs[docs.length - 1];
                [].slice.call(document.querySelectorAll('.jl-print-clone')).forEach(function (el) { el.remove(); });
                if (doc) {
                  var clone = doc.cloneNode(true);
                  clone.classList.add('jl-print-clone');
                  document.body.appendChild(clone);
                  document.documentElement.classList.add('jl-printing');
                }
                if (!document.getElementById('jl-print-style')) {
                  var style = document.createElement('style');
                  style.id = 'jl-print-style';
                  style.textContent = '@media print{html.jl-printing body>*:not(.jl-print-clone){display:none!important}' +
                    'html.jl-printing .jl-print-clone{position:static!important;inset:auto!important;display:block!important;visibility:visible!important}' +
                    'html.jl-printing .jl-print-clone *{visibility:visible!important}}';
                  document.head.appendChild(style);
                }
                window.webkit.messageHandlers.jlPrint.postMessage(document.title || '');
              } catch (e) {}
            };
            """#,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(printShim)
        // 앱 표시(html.jl-app / 어드민 탭은 html.jl-admin-app): 웹은 이 표시가 있을 때만
        // 상태바·탭바 높이(--jl-sat/--jl-sab, pushSafeArea)만큼 비켜 간다.
        let shimMode = kind == .admin ? "none" : kind == .adminTab ? "admin" : "app"
        let appShim = WKUserScript(
            source: #"""
            (function () {
              var root = document.documentElement;
              var mode = '__JL_MODE__';
              if (mode === 'none') return;
              if (mode === 'app' && location.pathname.indexOf('/admin') === 0) return;
              var cls = mode === 'admin' ? 'jl-admin-app' : 'jl-app';
              function apply() {
                if (root && !root.classList.contains(cls)) root.classList.add(cls);
              }
              apply();
              new MutationObserver(apply).observe(root, { attributes: true, attributeFilter: ['class'] });

              // 상태바 자리·탭바 자리에 깔린 웹 색을 앱에 알려 준다(상태바 글자색·탭바 유리 톤·바닥 여백 색)
              function rgba(text) {
                var m = text && text.match(/rgba?\(([^)]+)\)/);
                if (!m) return null;
                var p = m[1].split(/[ ,\/]+/).filter(Boolean).map(parseFloat);
                return [p[0], p[1], p[2], p.length > 3 ? p[3] : 1];
              }
              function colorAt(y) {
                var el = document.elementFromPoint(window.innerWidth / 2, y);
                while (el && el !== document.documentElement) {
                  var cs = getComputedStyle(el);
                  var c = rgba(cs.backgroundColor);
                  if (c && c[3] > 0.5) return c;
                  if ((cs.backgroundImage || '').indexOf('gradient') >= 0) { c = rgba(cs.backgroundImage); if (c) return c; }
                  el = el.parentElement;
                }
                return rgba(getComputedStyle(document.body || root).backgroundColor) || [5, 5, 5, 1];
              }
              var last = '', timer = 0;
              function report() {
                timer = 0;
                if (!document.body) return;
                var top = colorAt(4), bottom = colorAt(window.innerHeight - 4);
                var key = top.slice(0, 3).join(',') + '|' + bottom.slice(0, 3).join(',');
                if (key === last) return;
                last = key;
                try { window.webkit.messageHandlers.jlTone.postMessage({ top: top.slice(0, 3), bottom: bottom.slice(0, 3) }); } catch (e) {}
              }
              function soon() { if (!timer) timer = setTimeout(report, 120); }
              window.addEventListener('scroll', soon, { passive: true });
              window.addEventListener('load', soon);
              document.addEventListener('DOMContentLoaded', soon);
              new MutationObserver(soon).observe(document, { childList: true, subtree: true });
            })();
            """#.replacingOccurrences(of: "__JL_MODE__", with: shimMode),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(appShim)
        config.userContentController.add(WeakScriptHandler(self), name: "jlPrint")
        config.userContentController.add(WeakScriptHandler(self), name: "jlTone")

        webView = WKWebView(frame: .zero, configuration: config)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = false
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        // 웹뷰는 화면 끝까지(상태바·탭바 아래까지) 깐다. 위는 웹이 --jl-sat 로 비켜 가고,
        // 아래는 떠 있는 탭바 높이만큼 스크롤 여백(updateInsets)을 준다. (env(safe-area-inset-*)는 이 모드에서 0)
        webView.scrollView.contentInsetAdjustmentBehavior = kind == .admin ? .automatic : .never
        #if DEBUG
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        #endif
        view.addSubview(webView)

        refreshControl.tintColor = UIColor(white: 1, alpha: 0.7)
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        webView.scrollView.refreshControl = refreshControl

        progressBar.translatesAutoresizingMaskIntoConstraints = false
        progressBar.progressTintColor = UIColor(red: 0.42, green: 0.62, blue: 1, alpha: 1)
        progressBar.trackTintColor = .clear
        view.addSubview(progressBar)

        errorView.translatesAutoresizingMaskIntoConstraints = false
        errorView.isHidden = true
        errorView.onRetry = { [weak self] in self?.retry() }
        view.addSubview(errorView)

        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            // 어드민은 웹이 앱 여백을 모르므로 글래스 머리 아래에서 시작한다
            webView.topAnchor.constraint(equalTo: kind == .admin ? safe.topAnchor : view.topAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            placeholder.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            placeholder.widthAnchor.constraint(equalToConstant: 140),

            progressBar.topAnchor.constraint(equalTo: safe.topAnchor),
            progressBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 2),

            errorView.topAnchor.constraint(equalTo: safe.topAnchor),
            errorView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            errorView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            errorView.bottomAnchor.constraint(equalTo: safe.bottomAnchor),
        ])

        progressObservation = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] web, _ in
            DispatchQueue.main.async { self?.updateProgress(web.estimatedProgress) }
        }
        backObservation = webView.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.updateNavigationItems() }
        }
        if isAdmin {
            // 웹 안 이동(로그인 뒤 router 이동 등 pushState 포함)마다 어드민 로그인 상태를 본다
            urlObservation = webView.observe(\.url, options: [.new]) { [weak self] _, _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { self?.checkAdminRoute() }
            }
        }
        updateNavigationItems()

        webView.load(URLRequest(url: pendingURL ?? rootURL))
        pendingURL = nil
    }

    /// 마이 › 팀원 어드민에서 로그인이 끝나 어드민 화면에 들어오면 어드민 탭바로,
    /// 어드민 탭에서 로그인 화면으로 밀려나면(로그인 풀림) 고객 화면의 어드민 로그인으로.
    private func checkAdminRoute() {
        guard isAdmin, let webView, !webView.isLoading, view.window != nil,
              let url = webView.url, Site.isSite(url) else { return }
        let path = url.path
        if kind == .admin, path.hasPrefix("/admin"), path != "/admin/login" {
            sceneDelegate?.enterAdmin()
        } else if kind == .adminTab, path == "/admin/login" {
            sceneDelegate?.exitAdmin(openLogin: true)
        }
    }

    private static func isLight(_ rgb: [Double]) -> Bool {
        guard rgb.count >= 3 else { return false }
        return (0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]) / 255 > 0.6
    }

    /// 웹이 알려 준 위(상태바 자리)·아래(탭바 자리) 색
    fileprivate func applyTone(top: [Double], bottom: [Double]) {
        if bottom.count >= 3 {
            view.backgroundColor = UIColor(red: bottom[0] / 255, green: bottom[1] / 255, blue: bottom[2] / 255, alpha: 1)
        }
        statusBarLight = Self.isLight(top)
        pageIsLight = Self.isLight(bottom)
        applyBarTone()
    }

    /// 글래스 머리 글자·단추 색을 웹 위쪽 색에 맞춘다(밝은 페이지 = 어두운 글자)
    private func applyBarTone() {
        guard kind != .admin, navigationController?.topViewController === self else { return }
        navigationController?.navigationBar.overrideUserInterfaceStyle = statusBarLight ? .light : .dark
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyBarTone()
        if kind == .admin { navigationController?.navigationBar.overrideUserInterfaceStyle = .unspecified }
    }

    // MARK: - 네이티브 머리

    private func updateNavigationItems() {
        guard isViewLoaded else { return }
        if kind == .home, navigationItem.titleView == nil {
            let logo = UIImageView(image: UIImage(named: "LaunchLogo")?.withRenderingMode(.alwaysTemplate))
            logo.tintColor = .label
            logo.contentMode = .scaleAspectFit
            logo.translatesAutoresizingMaskIntoConstraints = false
            logo.heightAnchor.constraint(equalToConstant: 20).isActive = true
            logo.widthAnchor.constraint(equalToConstant: 78).isActive = true
            logo.accessibilityLabel = "제이씨랩"
            navigationItem.titleView = logo
        }
        var right: [UIBarButtonItem] = []
        if kind == .home || kind == .tab { right.append(languageItem()) }
        navigationItem.rightBarButtonItems = right
        // 탭 첫 화면에서 웹 안으로 들어가면 글래스 뒤로 단추(밀어 넣은 화면은 시스템 뒤로 단추가 있다)
        let isRoot = navigationController?.viewControllers.first === self
        if isRoot && webView?.canGoBack == true {
            let back = UIBarButtonItem(image: UIImage(systemName: "chevron.backward"), style: .plain, target: self, action: #selector(goBack))
            back.accessibilityLabel = "뒤로"
            navigationItem.leftBarButtonItem = back
        } else {
            navigationItem.leftBarButtonItem = nil
        }
    }

    private func languageItem() -> UIBarButtonItem {
        let actions = Site.locales.map { item in
            UIAction(title: item.label, state: Site.locale == item.code ? .on : .off) { [weak self] _ in
                guard Site.locale != item.code else { return }
                Site.locale = item.code
                (self?.tabBarController as? MainTabBarController)?.reloadWebTabsForLocale()
            }
        }
        let item = UIBarButtonItem(image: UIImage(systemName: "globe"), menu: UIMenu(title: "언어", children: actions))
        item.accessibilityLabel = "언어"
        return item
    }

    @objc private func goBack() {
        if webView.canGoBack { webView.goBack() }
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateInsets()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateInsets()
    }

    private func updateInsets() {
        guard let webView else { return }
        let safe = view.safeAreaInsets
        let scroll = webView.scrollView
        if scroll.contentInset.bottom != safe.bottom { scroll.contentInset.bottom = safe.bottom }
        scroll.verticalScrollIndicatorInsets = UIEdgeInsets(top: safe.top, left: 0, bottom: safe.bottom, right: 0)
        // 당겨서 새로고침 동그라미를 다이내믹 아일랜드 밑으로
        var bounds = refreshControl.bounds
        if bounds.origin.y != -safe.top / 2 { bounds.origin.y = -safe.top / 2; refreshControl.bounds = bounds }
        if safe != pushedSafeArea { pushSafeArea() }
    }

    private var pushedSafeArea: UIEdgeInsets = .zero

    /// 상태바·탭바 높이를 웹 CSS 변수로 넘긴다(html.jl-app 일 때만 웹이 쓴다).
    private func pushSafeArea() {
        guard let webView else { return }
        let safe = view.safeAreaInsets
        pushedSafeArea = safe
        let js = "(function(s){s.setProperty('--jl-sat','\(Int(safe.top))px');s.setProperty('--jl-sab','\(Int(safe.bottom))px')})(document.documentElement.style)"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    // MARK: - 바깥에서 부르는 동작

    func load(_ url: URL) {
        guard isViewLoaded else { pendingURL = url; return }
        hideError()
        webView.load(URLRequest(url: url))
    }

    func loadRoot() {
        guard isViewLoaded else { pendingURL = nil; return }
        load(rootURL)
        updateNavigationItems()
    }

    func reselect() {
        guard isViewLoaded else { return }
        let scroll = webView.scrollView
        let top = -scroll.adjustedContentInset.top
        if scroll.contentOffset.y > top + 8 {
            scroll.setContentOffset(CGPoint(x: 0, y: top), animated: true)
        } else if webView.url?.path != rootURL.path || webView.canGoBack || !errorView.isHidden {
            load(rootURL)
        }
    }

    // MARK: - 내부

    /// 첫 로드 때 #contact 같은 조각으로 내려간다(페이지가 클라이언트에서 그려져 브라우저 기본 이동이 안 먹음).
    /// 그림·글꼴이 늦게 와서 자리가 밀리면 한 번 더 맞추되, 손가락이 닿으면 멈춘다.
    private func scrollToFragment() {
        guard let fragment = webView.url?.fragment, !fragment.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: [fragment]),
              let arg = String(data: data, encoding: .utf8) else { return }
        let js = #"""
        (function(id){var stop=false;addEventListener('touchstart',function(){stop=true},{once:true,passive:true});
        function go(){if(stop)return;var e=document.getElementById(id);if(e)e.scrollIntoView({block:'start'})}
        go();setTimeout(go,350);setTimeout(go,1100)})(\#(arg)[0])
        """#
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    @objc private func pullToRefresh() {
        if !errorView.isHidden || webView.url == nil {
            retry()
        } else {
            webView.reload()
        }
    }

    private func retry() {
        hideError()
        webView.load(URLRequest(url: failedURL ?? webView.url ?? rootURL))
    }

    private func updateProgress(_ value: Double) {
        if value >= 1 {
            progressBar.setProgress(1, animated: true)
            UIView.animate(withDuration: 0.25, delay: 0.1, options: []) { self.progressBar.alpha = 0 }
        } else {
            if progressBar.alpha == 0 { progressBar.setProgress(0, animated: false) }
            progressBar.alpha = 1
            progressBar.setProgress(Float(max(value, 0.08)), animated: true)
        }
    }

    private func showError(for url: URL?) {
        failedURL = url ?? failedURL
        errorView.isHidden = false
        refreshControl.endRefreshing()
    }

    private func hideError() {
        errorView.isHidden = true
    }

    private func presentSafari(_ url: URL) {
        let safari = SFSafariViewController(url: url)
        safari.preferredControlTintColor = .white
        safari.preferredBarTintColor = Site.background
        safari.dismissButtonStyle = .close
        present(safari, animated: true)
    }

    private func openOutside(_ url: URL) {
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == "http" || scheme == "https" {
            presentSafari(url)
        } else {
            UIApplication.shared.open(url, options: [:]) { [weak self] ok in
                if !ok && (scheme == "tel" || scheme == "sms") {
                    let alert = UIAlertController(title: nil, message: "이 기기에서는 전화·문자를 걸 수 없어요.", preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "확인", style: .default))
                    self?.present(alert, animated: true)
                }
            }
        }
    }

    fileprivate func handlePrint(title: String) {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo.printInfo()
        info.outputType = .general
        info.jobName = title.isEmpty ? "JAICYLAB 견적서" : title
        controller.printInfo = info
        controller.printFormatter = webView.viewPrintFormatter()
        controller.present(animated: true) { [weak self] _, _, _ in self?.cleanupPrint() }
    }

    private func cleanupPrint() {
        webView.evaluateJavaScript("[].slice.call(document.querySelectorAll('.jl-print-clone')).forEach(function(e){e.remove()});document.documentElement.classList.remove('jl-printing')", completionHandler: nil)
    }

    private func share(fileURL: URL) {
        let sheet = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(sheet, animated: true)
    }

    private static let offlineCodes: Set<Int> = [
        NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorTimedOut,
        NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed,
        NSURLErrorInternationalRoamingOff, NSURLErrorDataNotAllowed, NSURLErrorSecureConnectionFailed,
    ]

    private func handleLoadError(_ error: Error, url: URL?) {
        refreshControl.endRefreshing()
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
        if ns.domain == NSURLErrorDomain && Self.offlineCodes.contains(ns.code) {
            let failing = (ns.userInfo[NSURLErrorFailingURLErrorKey] as? URL) ?? url
            showError(for: Site.isSite(failing) ? failing : nil)
        }
    }
}

// MARK: - 내비게이션

extension WebTabViewController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { return decisionHandler(.cancel) }
        if navigationAction.shouldPerformDownload { return decisionHandler(.download) }
        let scheme = url.scheme?.lowercased() ?? ""
        switch scheme {
        case "about", "blob", "data", "javascript":
            return decisionHandler(.allow)
        case "http", "https":
            // 문서 안의 iframe(지도·영상·3D 등)은 그대로 둔다
            if let frame = navigationAction.targetFrame, !frame.isMainFrame { return decisionHandler(.allow) }
            if Site.isSite(url) {
                // 정부지원·마이는 네이티브 탭으로
                let bare = Site.barePath(url)
                if !isAdmin, bare.hasPrefix("/gov") || bare == "/my" || bare.hasPrefix("/my/"),
                   let tabs = tabBarController as? MainTabBarController {
                    tabs.open(url)
                    return decisionHandler(.cancel)
                }
                return decisionHandler(.allow)
            }
            openOutside(url)
            return decisionHandler(.cancel)
        default:
            openOutside(url)
            return decisionHandler(.cancel)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if !navigationResponse.canShowMIMEType { return decisionHandler(.download) }
        if navigationResponse.isForMainFrame,
           let http = navigationResponse.response as? HTTPURLResponse,
           let disposition = http.value(forHTTPHeaderField: "Content-Disposition"),
           disposition.lowercased().hasPrefix("attachment") {
            return decisionHandler(.download)
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        hideError()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        pushSafeArea()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refreshControl.endRefreshing()
        failedURL = nil
        placeholder.isHidden = true
        scrollToFragment()
        checkAdminRoute()
        #if DEBUG
        // 개발용: … -JaicyLabDebugJS "<js>" 로 첫 탭에서 시험 스크립트 실행
        if let js = UserDefaults.standard.string(forKey: "JaicyLabDebugJS"), tabBarController?.selectedViewController === navigationController, navigationController?.topViewController === self {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { webView.evaluateJavaScript(js, completionHandler: nil) }
        }
        #endif
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleLoadError(error, url: webView.url)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleLoadError(error, url: webView.url)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }
}

// MARK: - 새 창·알림창

extension WebTabViewController: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url {
            if Site.isSite(url) { webView.load(navigationAction.request) } else { openOutside(url) }
        }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "확인", style: .default) { _ in completionHandler() })
        presentOrFinish(alert) { completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "취소", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "확인", style: .default) { _ in completionHandler(true) })
        presentOrFinish(alert) { completionHandler(false) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "취소", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "확인", style: .default) { [weak alert] _ in completionHandler(alert?.textFields?.first?.text) })
        presentOrFinish(alert) { completionHandler(nil) }
    }

    /// 다른 화면이 떠 있어 알림창을 못 띄우면 웹 쪽이 멈추지 않게 바로 끝낸다.
    private func presentOrFinish(_ alert: UIAlertController, fallback: () -> Void) {
        guard viewIfLoaded?.window != nil, presentedViewController == nil else { return fallback() }
        present(alert, animated: true)
    }
}

// MARK: - 파일 내려받기

extension WebTabViewController: WKDownloadDelegate {
    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = suggestedFilename.isEmpty ? "download" : suggestedFilename
        let dest = dir.appendingPathComponent(name)
        downloadDestinations[ObjectIdentifier(download)] = dest
        completionHandler(dest)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let dest = downloadDestinations.removeValue(forKey: ObjectIdentifier(download)) else { return }
        share(fileURL: dest)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloadDestinations.removeValue(forKey: ObjectIdentifier(download))
    }
}

// MARK: - 웹 → 앱 메시지

extension WebTabViewController: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, Site.isSite(webView.url) else { return }
        switch message.name {
        case "jlPrint":
            handlePrint(title: message.body as? String ?? "")
        case "jlTone":
            guard let body = message.body as? [String: Any] else { return }
            let top = (body["top"] as? [NSNumber])?.map(\.doubleValue) ?? []
            let bottom = (body["bottom"] as? [NSNumber])?.map(\.doubleValue) ?? []
            applyTone(top: top, bottom: bottom)
        default:
            break
        }
    }
}

/// WKUserContentController 가 핸들러를 강하게 잡아 생기는 순환 참조를 끊는다.
private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

// MARK: - 오프라인 화면

private final class OfflineView: UIView {
    var onRetry: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Site.background

        let icon = UIImageView(image: UIImage(systemName: "wifi.slash", withConfiguration: UIImage.SymbolConfiguration(pointSize: 34, weight: .regular)))
        icon.tintColor = UIColor(white: 1, alpha: 0.45)

        let title = UILabel()
        title.text = "인터넷에 연결할 수 없어요"
        title.font = .systemFont(ofSize: 18, weight: .bold)
        title.textColor = .white

        let body = UILabel()
        body.text = "Wi-Fi나 데이터 연결을 확인한 뒤\n다시 시도해 주세요."
        body.numberOfLines = 0
        body.textAlignment = .center
        body.font = .systemFont(ofSize: 15)
        body.textColor = UIColor(white: 1, alpha: 0.55)

        var buttonConfig = UIButton.Configuration.filled()
        buttonConfig.title = "다시 시도"
        buttonConfig.baseBackgroundColor = .white
        buttonConfig.baseForegroundColor = .black
        buttonConfig.cornerStyle = .capsule
        buttonConfig.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 28, bottom: 12, trailing: 28)
        let button = UIButton(configuration: buttonConfig, primaryAction: UIAction { [weak self] _ in self?.onRetry?() })

        let stack = UIStackView(arrangedSubviews: [icon, title, body, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.setCustomSpacing(24, after: body)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -20),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 24),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
