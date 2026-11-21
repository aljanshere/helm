import Testing
import HelmCore

struct FormModelTests {
    private let empty = FormModel(fields: [
        .init(id: "name", title: "Name", kind: .text(placeholder: ""), isRequired: true),
        .init(id: "link", title: "Link", kind: .text(placeholder: ""), isRequired: true),
        .init(id: "openWith", title: "Open With", kind: .dropdown([.init(title: "Default", value: "")]))
    ])

    @Test func aCallersErrorShowsUntilItsFieldChanges() {
        var model = empty
        model.set("Helm Target", for: "name")
        model.set("x", for: "link")
        model.setError("Used by Sig", for: "link")
        #expect(model.errors == ["link": "Used by Sig"])
        model.set("y", for: "link")
        #expect(model.errors.isEmpty)
    }

    @Test func errorsShowOnlyAfterSubmit() {
        var model = empty
        model.set("", for: "name")
        #expect(model.errors.isEmpty)

        let passed = model.submit()
        #expect(!passed)
        #expect(model.errors == ["name": "Name is required", "link": "Link is required"])
    }

    @Test func aFilledFieldClearsItsErrorAndAnEmptiedOneGetsItBack() {
        var model = empty
        _ = model.submit()
        model.set("Helm Target", for: "name")
        #expect(model.errors == ["link": "Link is required"])
        model.set("  ", for: "name")
        #expect(model.errors["name"] == "Name is required")
        model.set(" \n\t\n ", for: "name")
        #expect(model.errors["name"] == "Name is required")
    }

    @Test func aValidSubmitPassesWithTheValues() {
        var model = empty
        model.set("Helm Target", for: "name")
        model.set("file:///tmp/helm-verify/target.txt", for: "link")
        let passed = model.submit()
        #expect(passed)
        #expect(model.errors.isEmpty)
        #expect(model["name"] == "Helm Target")
        #expect(model["openWith"] == "")
    }
}
