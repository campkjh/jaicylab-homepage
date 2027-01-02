import UIKit

/// 팀 어드민 탭바(전부 네이티브). 홈 = 캘린더. 홈·워크스페이스(계약서·계정 폴더)·메모·견적함·마이페이지.
/// 데이터는 /api/admin/app/**(웹 어드민과 같은 DB·같은 규칙)라 앱에서 바꾸면 웹에, 웹에서 바꾸면 앱에(진입·당겨서·20초마다) 보인다.
/// 아이콘 = 흑백아이콘(토스 mono) 템플릿 이미지(Adm*).
final class AdminTabBarController: GlassTabBarController {
    private enum Tab: Int { case calendar, work, memo, quotes, my }

    private let calendar = AdminScheduleViewController()
    private let work = AdminWorkspaceViewController()
    private let phrases = AdminMemoViewController()
    private let quotes = AdminQuotesViewController()
    private let my = AdminMyViewController()

    override func viewDidLoad() {
        AdmThemes.reload()   // 계정별 테마·글꼴(탭 그리기 전에)
        AdmFonts.reload()
        AdmFonts.active = true
        super.viewDidLoad()
        AdmLive.start()   // 실시간 바뀜 보기(어드민 떠 있는 동안)
        makeTabs([
            (calendar, "홈", "AdmTabCalendar"),
            (work, "워크스페이스", "AdmTabFolder"),
            (phrases, "메모", "AdmTabMemo"),
            (quotes, "견적함", "AdmTabQuote"),
            (my, "마이", "AdmTabMy"),   // 탭 글씨는 짧게(사진 아이콘 옆 "마이…" 잘림) — 화면 제목은 마이페이지
        ])
        view.backgroundColor = AdmTheme.canvas
        tabBar.tintColor = AdmThemes.tab   // 기본 = 글자색, 테마 = 강조색
        tabBar.unselectedItemTintColor = AdmTheme.inkMuted
        NotificationCenter.default.addObserver(self, selector: #selector(followSystemStyle), name: UIApplication.didBecomeActiveNotification, object: nil)
        // 마이페이지 탭 = 등록된 프로필 사진(사장 261209) — 처음 열 때 바로 받아 둔다
        Task { [weak self] in
            guard let info = try? await AdminSession.me(), let url = AdmAPI.imageURL(info.avatarUrl),
                  let photo = await AdmImageCache.load(url) else { return }
            self?.setProfilePhoto(photo)
        }
    }

    // MARK: 마이페이지 탭 아이콘 = 프로필 사진(없으면 사람 아이콘)

    private var profilePhoto: UIImage?

    /// 마이페이지가 프로필을 다시 받을 때도 부른다(사진을 바꾸면 탭도 바뀜)
    func setProfilePhoto(_ photo: UIImage?) {
        profilePhoto = photo
        applyProfileTab()
    }

    private func applyProfileTab() {
        guard let item = viewControllers?[Tab.my.rawValue].tabBarItem else { return }
        guard let photo = profilePhoto else {
            item.image = UIImage(named: "AdmTabMyLine") ?? UIImage(named: "AdmTabMy")
            updateTabBarTone()
            return
        }
        let traits = overrideUserInterfaceStyle == .unspecified ? traitCollection : UITraitCollection(userInterfaceStyle: overrideUserInterfaceStyle)
        item.image = Self.avatarIcon(photo, ring: nil)
        item.selectedImage = Self.avatarIcon(photo, ring: AdmTheme.ink.resolvedColor(with: traits))
    }

    /// 28pt 동그란 사진. 고른 탭 = 바깥 1.6pt 고리 + 1.4pt 틈(인스타식), 안 고른 탭 = 사진만.
    private static func avatarIcon(_ photo: UIImage, ring: UIColor?) -> UIImage {
        let side: CGFloat = 28
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
            let outer = CGRect(x: 0, y: 0, width: side, height: side)
            var photoRect = outer.insetBy(dx: 1, dy: 1)
            if let ring {
                ring.setStroke()
                let path = UIBezierPath(ovalIn: outer.insetBy(dx: 0.8, dy: 0.8))
                path.lineWidth = 1.6
                path.stroke()
                photoRect = outer.insetBy(dx: 3, dy: 3)
            }
            UIBezierPath(ovalIn: photoRect).addClip()
            let w = photo.size.width, h = photo.size.height
            let scale = max(photoRect.width / max(w, 1), photoRect.height / max(h, 1))
            let draw = CGSize(width: w * scale, height: h * scale)
            photo.draw(in: CGRect(x: photoRect.midX - draw.width / 2, y: photoRect.midY - draw.height / 2, width: draw.width, height: draw.height))
        }.withRenderingMode(.alwaysOriginal)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        followSystemStyle()
    }

    private var observingScene = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        OLTouchSpy.attach(to: view.window)
        followSystemStyle()
        // 창은 고객 화면 때문에 다크로 고정돼 있어(SceneDelegate) 어드민은 장면(시스템) 설정을 직접 따라간다
        if #available(iOS 17.0, *), !observingScene, let scene = view.window?.windowScene {
            observingScene = true
            scene.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { [weak self] (_: UIWindowScene, _: UITraitCollection) in
                self?.followSystemStyle()
            }
        }
    }

    /// 다크/라이트 = 시스템 설정(어드민 전 화면 · 팝업 포함)
    @objc private func followSystemStyle() {
        let system = view.window?.windowScene?.traitCollection.userInterfaceStyle ?? UIScreen.main.traitCollection.userInterfaceStyle
        let style: UIUserInterfaceStyle = system == .light ? .light : .dark
        // 창까지 맞춘다 — 창이 다크 고정이면 어드민 위에 뜨는 시트·사진 고르기·메뉴가 라이트 모드에서도 검게 뜬다
        if let window = view.window, window.overrideUserInterfaceStyle != style { window.overrideUserInterfaceStyle = style }
        guard overrideUserInterfaceStyle != style else { return }
        overrideUserInterfaceStyle = style
        updateTabBarTone()
        applyProfileTab()   // 고리 색 = 라이트/다크 ink
    }

    override func updateTabBarTone() {
        let style: UIUserInterfaceStyle = overrideUserInterfaceStyle == .light ? .light : .dark
        tabBar.overrideUserInterfaceStyle = style
        // 고른 탭 그림은 강조색으로 직접 칠한다 — 듀오 세로 막대는 tintColor 를 안 쓰고 하얗게 그려 밝은 화면에서 안 보였다
        let color = AdmThemes.tab.resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        for (vc, icon) in zip(viewControllers ?? [], ["AdmTabCalendar", "AdmTabFolder", "AdmTabMemo", "AdmTabQuote", "AdmTabMy"]) where vc.tabBarItem.tag != Tab.my.rawValue || profilePhoto == nil {
            vc.tabBarItem.selectedImage = UIImage(named: icon)?.withTintColor(color, renderingMode: .alwaysOriginal)
        }
        setNeedsStatusBarAppearanceUpdate()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return overrideUserInterfaceStyle == .light ? .darkContent : .lightContent
    }

    override var childForStatusBarStyle: UIViewController? {
        nil
    }

    private func nav(_ tab: Tab) -> UINavigationController? { viewControllers?[tab.rawValue] as? UINavigationController }

    /// 밖에서 받은 카톡 파일 — 카톡 정리 칸에 올려 두고 보내기는 사람이 누른다
    func sortTalk(_ paper: AdmPaper) {
        select(.memo, push: AdminTalksViewController(paper: paper))
    }

    /// 테마·글꼴을 바꾼 뒤 새 탭바로 갈아끼울 때 — 마이 탭으로 돌아온다
    func openThemeSettings() {
        select(.my)
    }

    private func select(_ tab: Tab, push: UIViewController? = nil) {
        let navigation = nav(tab)
        navigation?.popToRootViewController(animated: false)
        selectedIndex = tab.rawValue
        updateTabBarTone()
        if let push { navigation?.pushViewController(push, animated: false) }
    }

    /// 바깥(푸시·링크)에서 들어온 어드민 경로를 알맞은 네이티브 화면으로 연다.
    func open(_ url: URL) {
        loadViewIfNeeded()
        let path = url.path.count > 1 && url.path.hasSuffix("/") ? String(url.path.dropLast()) : url.path
        let parts = path.split(separator: "/").map(String.init)  // ["admin", ...]
        let second = parts.count > 1 ? parts[1] : ""
        let third = parts.count > 2 ? parts[2] : nil
        switch second {
        case "": select(.my, push: AdminDashboardViewController())
        case "schedule":
            if third == "event", parts.count > 3, let id = Int(parts[3]) {
                select(.calendar)
                AdminEventComposer.present(eventId: id, date: nil, from: self, onChange: nil)
            } else {
                select(.calendar)
            }
        case "clients": select(.work)
        case "phrases": select(.memo)
        case "quotes": select(.quotes)
        case "projects":
            if let third, let id = Int(third) { select(.my, push: AdminProjectDetailViewController(projectId: id)) } else { select(.my, push: AdminProjectsViewController()) }
        case "contracts":
            if let third, let id = Int(third) { select(.work, push: AdminContractViewController(contractId: id)) } else { select(.work, push: AdminContractListViewController(scope: .all)) }
        case "collab": select(.my, push: AdminCollabViewController())
        case "settings": select(.my, push: AdminSettingsViewController())
        default: break   // 앱에 없는 주소면 보던 화면 그대로
        }
    }
}

/// 어드민 마이페이지(네이티브): 내 정보 / 어드민 메뉴(대시보드·프로젝트·설정 — 전부 네이티브) / Face ID / 고객 화면 보기 / 로그아웃.
final class AdminMyViewController: AdmTableController {
    private enum Row {
        case profile
        case link(String, String, String?, () -> Void)  // 이름, 아이콘, 오른쪽 글, 동작
        case biometric
        case signOut
    }

    private var sections: [(title: String?, footer: String?, rows: [Row])] = []
    private var me: AdminSession.Me?
    private var avatar: UIImage?
    private var pendingMembers = 0

    init() {
        super.init(title: "마이페이지")
        navigationItem.largeTitleDisplayMode = .always
        refreshInterval = 30
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.navigationBar.prefersLargeTitles = true
        rebuild()
    }

    override func reload() async throws {
        let info = try await AdminSession.me()
        me = info
        // 팀원 승인 대기 수(메인 API — 없거나 실패하면 0)
        if let members = try? await AdmAPI.call("GET", "/api/admin/members"), members["canApprove"].bool {
            pendingMembers = members["members"].array.filter { $0["status"].str == "pending" }.count
        } else {
            pendingMembers = 0
        }
        if let url = AdmAPI.imageURL(info.avatarUrl) { avatar = await AdmImageCache.load(url) } else { avatar = nil }
        (tabBarController as? AdminTabBarController)?.setProfilePhoto(avatar)
        rebuild()
    }

    private func rebuild() {
        sections = [
            (nil, nil, [.profile]),
            ("어드민", nil, [
                .link("대시보드", "AdmDashboard", nil, { [weak self] in self?.push(AdminDashboardViewController()) }),
                .link("프로젝트", "AdmProject", nil, { [weak self] in self?.push(AdminProjectsViewController()) }),
            ] + (me?.restricted == false ? [
                .link("협업", "AdmUserPlus", nil, { [weak self] in self?.push(AdminCollabViewController()) }),
            ] : []) + [
                .link("설정", "AdmSetting", pendingMembers > 0 ? "승인 대기 \(pendingMembers)" : nil, { [weak self] in self?.push(AdminSettingsViewController()) }),
            ]),
            ("화면", nil, [
                .link("테마·글꼴", "AdmPalette", "\(AdmThemes.current.name) · \(AdmFonts.current.name)", { [weak self] in
                    guard let self else { return }
                    AdminLookSheet.present(from: self)
                }),
            ]),
        ]
        if BiometricLogin.isAvailable {
            sections.append(("로그인", nil, [.biometric]))
        }
        sections += [
            (nil, nil, [
                .link("고객 화면 보기", "AdmSwitch", nil, { [weak self] in self?.sceneDelegate?.exitAdmin(openLogin: false) }),
            ]),
            (nil, versionText, [.signOut]),
        ]
        tableView.reloadData()
    }

    private var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        return "제이씨랩 \(v) (\(b))"
    }

    private func push(_ vc: UIViewController) {
        navigationController?.pushViewController(vc, animated: true)
    }

    @objc private func biometricSwitched(_ toggle: UISwitch) {
        guard toggle.isOn else {
            BiometricLogin.turnOff()
            OLToast.show("\(BiometricLogin.name) 로그인을 껐어요", kind: .info)
            return
        }
        // 켜려면 아이디·비밀번호를 한 번 확인해 그대로 보관한다(원라인식 아이디 로그인)
        OLPopup.prompt("\(BiometricLogin.name)로 로그인", message: "확인을 위해 아이디와 비밀번호를 한 번 입력해 주세요.", fields: [
            OLPopup.Field("아이디", contentType: .username),
            OLPopup.Field("비밀번호", secure: true, contentType: .password),
        ], confirm: "켜기", cancel: "취소", from: self, onCancel: {
            toggle.setOn(false, animated: true)
        }) { [weak self] values in
            let id = values.first?.trimmingCharacters(in: .whitespaces) ?? ""
            let password = values.count > 1 ? values[1].trimmingCharacters(in: .whitespaces) : ""
            Task { @MainActor in
                do {
                    guard !id.isEmpty, !password.isEmpty else { throw APIError.http(400, "아이디와 비밀번호를 입력해 주세요.") }
                    _ = try await AdminSession.login(id: id, password: password)
                    if !BiometricLogin.save(id: id, password: password) {
                        throw APIError.http(0, "\(BiometricLogin.name)를 켜지 못했어요. 기기 암호가 설정돼 있는지 확인해 주세요.")
                    }
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    OLToast.show("\(BiometricLogin.name) 로그인을 켰어요", kind: .success)
                } catch let pending as AdminSession.PendingApproval {
                    toggle.setOn(false, animated: true)
                    OLPopup.alert("승인을 기다리고 있어요", message: pending.localizedDescription, from: self)
                } catch {
                    toggle.setOn(false, animated: true)
                    OLPopup.alert("켜지 못했어요", message: error.localizedDescription, from: self)
                }
            }
        }
    }

    private func confirmSignOut() {
        OLPopup.confirm("로그아웃할까요?", message: "팀 어드민에서 로그아웃하고 고객 화면으로 돌아가요.", confirm: "로그아웃", cancel: "취소", destructive: true, from: self, onCancel: nil) { [weak self] in
            Task { @MainActor in
                await AdminSession.signOut()
                self?.sceneDelegate?.exitAdmin(openLogin: false)
            }
        }
    }

    // MARK: 표

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].rows.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { sections[section].title }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? { sections[section].footer }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = themed(tableView.dequeueReusableCell(withIdentifier: "cell", for: indexPath))
        var content: UIListContentConfiguration
        switch sections[indexPath.section].rows[indexPath.row] {
        case .profile:
            content = UIListContentConfiguration.subtitleCell()
            content.text = me.map { "\($0.name)님" } ?? "팀원"
            content.textProperties.font = AdmType.title
            content.textProperties.color = AdmTheme.ink
            content.secondaryText = [me?.position, "제이씨랩 팀 어드민"].compactMap { $0?.isEmpty == false ? $0 : nil }.joined(separator: " · ")
            content.secondaryTextProperties.color = AdmTheme.inkMuted
            if let avatar {
                content.image = avatar
                content.imageProperties.maximumSize = CGSize(width: 48, height: 48)
                content.imageProperties.reservedLayoutSize = CGSize(width: 48, height: 48)
                content.imageProperties.cornerRadius = 24
            } else {
                content.image = AdmTheme.icon("AdmUser")
                content.imageProperties.tintColor = AdmTheme.brand
                content.imageProperties.maximumSize = CGSize(width: 36, height: 36)
                content.imageProperties.reservedLayoutSize = CGSize(width: 48, height: 48)
            }
            content.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 0, bottom: 14, trailing: 0)
            cell.accessoryView = AdmTheme.chevron()
        case .link(let title, let icon, let detail, _):
            content = UIListContentConfiguration.valueCell()
            content.text = title
            content.textProperties.color = AdmTheme.ink
            content.textProperties.font = AdmType.headline
            content.secondaryText = detail
            content.secondaryTextProperties.color = AdmTheme.tone("amber").text
            content.secondaryTextProperties.font = AdmType.chip
            content.image = AdmTheme.icon(icon)
            content.imageProperties.tintColor = AdmTheme.inkSoft
            content.imageProperties.maximumSize = CGSize(width: AdmMetric.icon, height: AdmMetric.icon)
            content.imageProperties.reservedLayoutSize = CGSize(width: 24, height: 24)
            cell.accessoryView = AdmTheme.chevron()
        case .biometric:
            content = UIListContentConfiguration.cell()
            content.text = "\(BiometricLogin.name)로 로그인"
            content.textProperties.color = AdmTheme.ink
            content.textProperties.font = AdmType.headline
            content.image = AdmTheme.icon("AdmFaceID")
            content.imageProperties.tintColor = AdmTheme.inkSoft
            content.imageProperties.maximumSize = CGSize(width: AdmMetric.icon, height: AdmMetric.icon)
            content.imageProperties.reservedLayoutSize = CGSize(width: 24, height: 24)
            let toggle = UISwitch()
            toggle.onTintColor = AdmTheme.brand
            toggle.isOn = BiometricLogin.isEnabled
            toggle.addTarget(self, action: #selector(biometricSwitched(_:)), for: .valueChanged)
            cell.accessoryView = toggle
            cell.selectionStyle = .none
        case .signOut:
            content = UIListContentConfiguration.cell()
            content.text = "로그아웃"
            content.textProperties.color = AdmTheme.danger
            content.textProperties.font = AdmType.headline
            content.image = AdmTheme.icon("AdmExit")
            content.imageProperties.tintColor = AdmTheme.danger
            content.imageProperties.maximumSize = CGSize(width: AdmMetric.icon, height: AdmMetric.icon)
            content.imageProperties.reservedLayoutSize = CGSize(width: 24, height: 24)
        }
        cell.contentConfiguration = content
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switch sections[indexPath.section].rows[indexPath.row] {
        case .profile: push(AdminSettingsViewController())
        case .link(_, _, _, let action): action()
        case .signOut: confirmSignOut()
        case .biometric: break
        }
    }
}
