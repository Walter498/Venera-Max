import XCTest

final class GlassRegressionUITests: XCTestCase {
  let app=XCUIApplication(bundleIdentifier:"io.github.kyosee.venera")
  override func setUpWithError() throws {continueAfterFailure=false;app.launch()}
  func shot(_ name:String){let a=XCTAttachment(screenshot:XCUIScreen.main.screenshot());a.name=name;a.lifetime = .keepAlways;add(a)}
  func button(_ title:String)->XCUIElement {app.buttons.matching(NSPredicate(format:"label == %@",title)).firstMatch}
  func tap(_ title:String){let b=button(title);XCTAssertTrue(b.waitForExistence(timeout:20),app.debugDescription);b.tap()}
  func testNativeInputLifecycleRouteAndSourceControls() throws {
    let field=app.textFields["搜索回归"]
    XCTAssertTrue(field.waitForExistence(timeout:30),app.debugDescription)
    field.tap();field.typeText("Venera3012")
    XCTAssertEqual(field.value as? String,"Venera3012")
    shot("input-typed")
    if app.keyboards.buttons["Search"].firstMatch.exists {
      app.keyboards.buttons["Search"].firstMatch.tap()
    } else { field.typeText("\n") }
    XCTAssertTrue(app.staticTexts["SUBMIT Venera3012"].waitForExistence(timeout:10))
    tap("详情回归")
    XCTAssertTrue(button("保持可见").waitForExistence(timeout:10));shot("details-hud-over-comments")
    // Cancel a real edge-back drag; controls must remain mounted and visible.
    let start=app.coordinate(withNormalizedOffset:CGVector(dx:0.01,dy:0.42))
    let end=app.coordinate(withNormalizedOffset:CGVector(dx:0.12,dy:0.42))
    start.press(forDuration:0.2,thenDragTo:end,withVelocity:.slow,thenHoldForDuration:0.3)
    if !button("保持可见").exists {tap("详情回归")}
    XCTAssertTrue(button("保持可见").isHittable);shot("edge-return-controls-visible")
    XCUIDevice.shared.press(.home);app.activate()
    XCTAssertTrue(button("保持可见").waitForExistence(timeout:10));XCTAssertTrue(button("保持可见").isHittable)
    shot("background-resume")
    app.buttons.matching(NSPredicate(format:"label == %@ OR label == %@","Back","返回")).firstMatch.tap()
    tap("来源管理")
    XCTAssertTrue(app.staticTexts["栗子漫画"].waitForExistence(timeout:10));shot("source-order-before")
    let trash=app.buttons.matching(NSPredicate(format:"label CONTAINS %@ OR label CONTAINS %@","delete","删除")).firstMatch
    if trash.exists {trash.tap()}
    shot("source-order-after")
  }
  func testFontImportAndReset() throws {
    tap("导入测试字体")
    let success=app.staticTexts.matching(NSPredicate(format:"label BEGINSWITH %@","FONT OK")).firstMatch
    XCTAssertTrue(success.waitForExistence(timeout:15),app.debugDescription);shot("font-imported")
    tap("系统字体")
    XCTAssertTrue(app.staticTexts["SYSTEM OK"].waitForExistence(timeout:10));shot("font-system-restored")
  }
}
