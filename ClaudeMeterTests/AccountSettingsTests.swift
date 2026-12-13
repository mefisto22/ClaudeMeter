import XCTest
@testable import ClaudeMeter

final class AccountSettingsTests: XCTestCase {
    private let work = ClaudeAccount(name: "Work", shortLabel: "W")
    private let personal = ClaudeAccount(name: "Personal", shortLabel: "P")

    func test_singleMode_showsSelectedAccountInMenuBar() {
        var settings = AppSettings.default
        settings.accounts = [work, personal]
        settings.menuBarDisplayMode = .single
        settings.menuBarAccountId = personal.id

        XCTAssertEqual(settings.menuBarAccounts, [personal])
        XCTAssertEqual(settings.primaryAccount, personal)
        XCTAssertEqual(settings.menuBarSelection, .account(personal.id))
    }

    func test_allMode_showsEveryAccountInOrder() {
        var settings = AppSettings.default
        settings.accounts = [work, personal]
        settings.menuBarSelection = .all

        XCTAssertEqual(settings.menuBarDisplayMode, .all)
        XCTAssertEqual(settings.menuBarAccounts, [work, personal])
        XCTAssertEqual(settings.menuBarSelection, .all)
    }

    func test_allModeWithOneAccount_behavesLikeSingle() {
        var settings = AppSettings.default
        settings.accounts = [work]
        settings.menuBarDisplayMode = .all

        XCTAssertEqual(settings.menuBarAccounts, [work])
        XCTAssertEqual(settings.menuBarSelection, .account(work.id))
    }

    func test_missingMenuBarAccount_fallsBackToFirstAccount() {
        var settings = AppSettings.default
        settings.accounts = [work, personal]
        settings.menuBarAccountId = UUID()

        XCTAssertEqual(settings.primaryAccount, work)
    }

    func test_choosingAccount_switchesBackToSingleMode() {
        var settings = AppSettings.default
        settings.accounts = [work, personal]
        settings.menuBarSelection = .all

        settings.menuBarSelection = .account(personal.id)

        XCTAssertEqual(settings.menuBarDisplayMode, .single)
        XCTAssertEqual(settings.menuBarAccounts, [personal])
    }

    func test_shortLabel_isTrimmedToTwoCharacters() {
        XCTAssertEqual(ClaudeAccount(name: "x", shortLabel: "  Work ").shortLabel, "Wo")
    }

    func test_singleAccountSettingsJSON_decodesWithoutAccounts() throws {
        let data = """
        {
          "refresh_interval": 300,
          "notifications_enabled": true,
          "is_first_launch": false,
          "cached_organization_id": "E4C9B3E0-7C4B-4C4B-A1E0-111111111111",
          "show_sonnet_usage": false,
          "icon_style": "battery",
          "is_colored_icon": true
        }
        """.data(using: .utf8)!

        let settings = try JSONDecoder().decode(AppSettings.self, from: data)

        XCTAssertTrue(settings.accounts.isEmpty)
        XCTAssertEqual(settings.menuBarDisplayMode, .single)
        XCTAssertNil(settings.menuBarAccountId)
        XCTAssertEqual(settings.cachedOrganizationId, UUID(uuidString: TestConstants.organizationUUIDString))
    }

    func test_accountsRoundTripThroughJSON() throws {
        var settings = AppSettings.default
        settings.accounts = [work, personal]
        settings.menuBarSelection = .all

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)

        XCTAssertEqual(decoded, settings)
    }
}
