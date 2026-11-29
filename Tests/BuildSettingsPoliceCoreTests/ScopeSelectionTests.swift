import Testing
@testable import BuildSettingsPoliceCore

struct ScopeSelectionTests {
    @Test func allIncludesEveryScope() {
        let selection = ScopeSelection.all
        #expect(selection.includes(.project))
        #expect(selection.includes(.target(name: "App")))
        #expect(selection.includes(.target(name: "Tests")))
    }

    @Test func includeProjectOnlyAcceptsProjectScope() {
        let selection = ScopeSelection.include(project: true, targets: [])
        #expect(selection.includes(.project))
        #expect(!selection.includes(.target(name: "App")))
    }

    @Test func includeTargetsOnlyAcceptsListedTargets() {
        let selection = ScopeSelection.include(project: false, targets: ["App", "Widget"])
        #expect(!selection.includes(.project))
        #expect(selection.includes(.target(name: "App")))
        #expect(selection.includes(.target(name: "Widget")))
        #expect(!selection.includes(.target(name: "Tests")))
    }

    @Test func excludeProjectKeepsTargets() {
        let selection = ScopeSelection.exclude(project: true, targets: [])
        #expect(!selection.includes(.project))
        #expect(selection.includes(.target(name: "App")))
        #expect(selection.includes(.target(name: "Tests")))
    }

    @Test func excludeTargetsRejectsListedTargetsButKeepsProject() {
        let selection = ScopeSelection.exclude(project: false, targets: ["Tests"])
        #expect(selection.includes(.project))
        #expect(selection.includes(.target(name: "App")))
        #expect(!selection.includes(.target(name: "Tests")))
    }

    @Test func validatePassesWhenAllNamesAreKnown() throws {
        let project = LoadedProject(
            name: "App",
            projectConfigurations: [],
            targets: [
                LoadedTarget(name: "App", configurations: []),
                LoadedTarget(name: "Tests", configurations: []),
            ]
        )
        let selection = ScopeSelection.include(project: false, targets: ["App", "Tests"])
        try selection.validate(against: project)
    }

    @Test func validateThrowsForUnknownNamesSorted() {
        let project = LoadedProject(
            name: "App",
            projectConfigurations: [],
            targets: [LoadedTarget(name: "App", configurations: [])]
        )
        let selection = ScopeSelection.exclude(project: false, targets: ["Zeta", "Alpha"])

        #expect(throws: UnknownTargetNamesError(names: ["Alpha", "Zeta"])) {
            try selection.validate(against: project)
        }
    }

    @Test func noScopeFlagsSelectAll() throws {
        #expect(try ScopeSelection(all: false, project: nil, targets: [], excludedTargets: []) == .all)
        #expect(try ScopeSelection(all: true, project: nil, targets: [], excludedTargets: []) == .all)
    }

    @Test func includeFlagsSelectInclude() throws {
        #expect(try ScopeSelection(all: false, project: true, targets: [], excludedTargets: [])
            == .include(project: true, targets: []))
        #expect(try ScopeSelection(all: false, project: nil, targets: ["App", "App"], excludedTargets: [])
            == .include(project: false, targets: ["App"]))
    }

    @Test func excludeFlagsSelectExclude() throws {
        #expect(try ScopeSelection(all: false, project: false, targets: [], excludedTargets: [])
            == .exclude(project: true, targets: []))
        #expect(try ScopeSelection(all: false, project: nil, targets: [], excludedTargets: ["Tests"])
            == .exclude(project: false, targets: ["Tests"]))
    }

    @Test func allCannotBeCombinedWithScopeFlags() {
        #expect(throws: ScopeSelectionFlagsError.allCombinedWithScope) {
            try ScopeSelection(all: true, project: false, targets: [], excludedTargets: [])
        }
        #expect(throws: ScopeSelectionFlagsError.allCombinedWithScope) {
            try ScopeSelection(all: true, project: nil, targets: ["App"], excludedTargets: [])
        }
    }

    @Test func includeCannotBeCombinedWithExclude() {
        #expect(throws: ScopeSelectionFlagsError.includeCombinedWithExclude) {
            try ScopeSelection(all: false, project: true, targets: [], excludedTargets: ["App"])
        }
        #expect(throws: ScopeSelectionFlagsError.includeCombinedWithExclude) {
            try ScopeSelection(all: false, project: false, targets: ["App"], excludedTargets: [])
        }
    }

    @Test func filteredReportDropsViolationsOutsideSelection() {
        let report = CheckReport(violations: [
            InlineSettingViolation(scope: .project, configurationName: "Debug", settingKeys: ["A"]),
            InlineSettingViolation(scope: .target(name: "App"), configurationName: "Debug", settingKeys: ["B"]),
            InlineSettingViolation(scope: .target(name: "Tests"), configurationName: "Debug", settingKeys: ["C"]),
        ])

        let filtered = report.filtered(by: .exclude(project: false, targets: ["Tests"]))

        #expect(filtered.violations.count == 2)
        #expect(filtered.violations.map(\.scope).contains(.project))
        #expect(filtered.violations.map(\.scope).contains(.target(name: "App")))
        #expect(!filtered.violations.map(\.scope).contains(.target(name: "Tests")))
    }
}
