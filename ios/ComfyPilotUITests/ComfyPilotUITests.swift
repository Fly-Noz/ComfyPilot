import XCTest

/// CI 的模拟器交互回归：CI 点不了屏幕，只能靠这里的用例把点击链路跑一遍。
/// 依赖 CI 环境：mock ComfyUI 已在 127.0.0.1:8188 起好，App 用 -uiBaseUrl 自动连接。
final class ComfyPilotUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(_ extraArgs: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiBaseUrl", "http://127.0.0.1:8188"] + extraArgs
        app.launch()
        return app
    }

    /// 连接链路：连上 mock → 点「选择工作流」→ 列表出现 demo 工作流 → 打开后看到「提交任务」。
    func testConnectAndOpenWorkflow() throws {
        let app = launch()

        let choose = app.buttons["选择工作流"]
        XCTAssertTrue(
            choose.waitForExistence(timeout: 30),
            "连接后没出现「选择工作流」按钮。界面树：\n\(app.debugDescription)"
        )
        choose.tap()

        openWorkflow(named: "demo_ui.json", in: app)

        XCTAssertTrue(
            app.buttons["提交任务"].waitForExistence(timeout: 30),
            "打开工作流后没有「提交任务」按钮。界面树：\n\(app.debugDescription)"
        )
    }

    /// 提交链路：直接打开 demo_upload → 点提交 → 任务页出现在执行或已完成状态。
    func testSubmitWorkflow() throws {
        let app = launch(["-uiOpenWorkflow", "demo_upload.json"])

        let submit = app.buttons["提交任务"]
        XCTAssertTrue(
            submit.waitForExistence(timeout: 40),
            "工作流页没有「提交任务」按钮。界面树：\n\(app.debugDescription)"
        )
        submit.tap()

        // 提交后 App 留在工作流页（不自动跳任务页）：点顶栏「任务」进去看状态。
        // mock 每 0.5s 一次进度、8 次完成；首次加载还要拉 history，给足余量。
        let tasksButton = app.buttons["任务"].firstMatch
        XCTAssertTrue(
            tasksButton.waitForExistence(timeout: 10),
            "工作流页没有「任务」入口。界面树：\n\(app.debugDescription)"
        )
        tasksButton.tap()

        let done = app.staticTexts["已完成"].firstMatch
        XCTAssertTrue(
            done.waitForExistence(timeout: 40),
            "任务页没有出现「已完成」。界面树：\n\(app.debugDescription)"
        )
        let failed = app.staticTexts["失败"].firstMatch
        XCTAssertFalse(failed.exists, "任务提交失败（mock 应成功）")
    }

    /// 无定义节点工作流：不阻断打开，显示「节点定义缺失」与「重试」，点击后给出进行中反馈。
    /// 不要在这里 resetMock：字母序上它排在蒙版上传用例之后，会清掉 CI 要核对的 lastUpload。
    func testMissingNodeShowsRetry() throws {
        let app = launch(["-uiOpenWorkflow", "demo_missing_node.json"])

        let missing = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "节点定义")
        ).firstMatch
        XCTAssertTrue(
            missing.waitForExistence(timeout: 40),
            "无定义节点没有显示节点定义缺失提示。界面树：\n\(app.debugDescription)"
        )
        let retry = app.buttons["重试"].firstMatch
        XCTAssertTrue(
            retry.waitForExistence(timeout: 10),
            "节点定义缺失时没有「重试」按钮。界面树：\n\(app.debugDescription)"
        )
        scrollToHittable(retry, in: app)
        retry.tap()
        XCTAssertTrue(
            app.buttons["重试中…"].firstMatch.waitForExistence(timeout: 3),
            "点重试后按钮没有变成「重试中…」。界面树：\n\(app.debugDescription)"
        )
    }

    /// 设置页有「关于」入口（只验证存在，不点击——入口是 fullScreenCover，
    /// 在 XCUITest 里 click 弹出不稳定，人工在 Appetize/真机点一次即可）。
    func testSettingsAboutEntryExists() throws {
        let app = launch()

        let settings = app.buttons["设置"].firstMatch
        XCTAssertTrue(
            settings.waitForExistence(timeout: 30),
            "连接页没有「设置」入口。界面树：\n\(app.debugDescription)"
        )
        settings.tap()

        let about = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "关于 ComfyPilot")
        ).firstMatch
        XCTAssertTrue(
            about.waitForExistence(timeout: 15),
            "设置页没有「关于 ComfyPilot」入口。界面树：\n\(app.debugDescription)"
        )
    }

    /// 关于页内部交互：许可证行存在、点开浮层、关闭、返回。
    /// 入口用 -uiScreen about 直达（与 CI 截图同一条已稳定的路径）。
    func testAboutPage() throws {
        let app = launch(["-uiScreen", "about"])

        // 页面标志：简介文案（关于页独有）
        let intro = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "ComfyUI 远程客户端")
        ).firstMatch
        XCTAssertTrue(
            intro.waitForExistence(timeout: 20),
            "没有进入关于页。界面树：\n\(app.debugDescription)"
        )

        let license = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "GPL-3.0")
        ).firstMatch
        XCTAssertTrue(
            license.waitForExistence(timeout: 10),
            "关于页缺少「开源许可证 GPL-3.0」行。界面树：\n\(app.debugDescription)"
        )
        license.tap()

        XCTAssertTrue(
            app.staticTexts["开源许可证"].waitForExistence(timeout: 10),
            "许可证浮层没有弹出。界面树：\n\(app.debugDescription)"
        )
        let close = app.buttons["关闭"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 8), "许可证浮层没有关闭按钮")
        close.tap()

        let back = app.buttons["返回"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10), "关于页没有返回按钮")
        // toolbar 里的按钮 tap 会先尝试 AXScrollToVisible 并失败（kAXErrorCannotComplete）：
        // 直接点中心坐标绕过这套 AX 动作。
        back.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// 重叠节点图：两个输出分组共享上游节点，共享节点只渲染一次并进「共享节点」分区，
    /// 各图头仍按原始成员数计数并标注「含 N 个共享」。对应安卓 GraphMembershipTest。
    func testOverlapFixtureShowsSharedNodesOnce() throws {
        let app = launch(["-uiOpenWorkflow", "demo_overlap_crash.json"])

        let shared = app.buttons["section-shared"]
        XCTAssertTrue(
            shared.waitForExistence(timeout: 40),
            "重叠节点图没有出现「共享节点」分区。界面树：\n\(app.debugDescription)"
        )
        let sharedLabel = shared.label
        XCTAssertTrue(
            sharedLabel.contains("3 个节点"),
            "共享节点数不对（应 3 个）。实际：\(sharedLabel)"
        )
        XCTAssertTrue(
            sharedLabel.contains("同时属于 输出 A、输出 B"),
            "共享分区没有标出所属分组。实际：\(sharedLabel)"
        )

        // 共享的 KSampler 只在共享分区出现一次，图分区里不能再重复渲染。
        XCTAssertEqual(
            app.buttons.matching(identifier: "node-expand-3").count,
            1,
            "共享节点 #3 被重复渲染了。界面树：\n\(app.debugDescription)"
        )
        XCTAssertTrue(
            app.staticTexts["7 个节点（含 3 个共享） · 7 个会提交"].firstMatch.waitForExistence(timeout: 8),
            "输出 A 头部的成员/共享统计不对。界面树：\n\(app.debugDescription)"
        )
        XCTAssertTrue(
            app.staticTexts["4 个节点（含 3 个共享） · 4 个会提交"].firstMatch.waitForExistence(timeout: 8),
            "输出 B 头部的成员/共享统计不对。界面树：\n\(app.debugDescription)"
        )
    }

    /// 底栏节点图入口：打开工作流 → 点底栏图标 → 节点图浮层出现。
    func testNodeGraphFromBottomBar() throws {
        let app = launch(["-uiOpenWorkflow", "demo_upload.json"])

        let graphButton = app.buttons["btnNodeGraph"].firstMatch
        XCTAssertTrue(
            graphButton.waitForExistence(timeout: 40),
            "底栏没有节点图入口。界面树：\n\(app.debugDescription)"
        )
        graphButton.tap()

        XCTAssertTrue(
            app.staticTexts["节点图"].waitForExistence(timeout: 15),
            "点底栏入口后节点图没有打开。界面树：\n\(app.debugDescription)"
        )
    }

    /// 任务历史持久化：提交完成 → 杀掉进程重开 → 任务仍在（本地快照恢复）。
    /// -uiResetTasks 先清空本机快照，避免前面用例残留的任务造成假通过。
    func testTaskSurvivesRelaunch() throws {
        let app = launch(["-uiResetTasks", "-uiOpenWorkflow", "demo_upload.json", "-uiAutoSubmit"])

        let done = app.staticTexts["已完成"].firstMatch
        XCTAssertTrue(
            done.waitForExistence(timeout: 45),
            "首次提交没有完成。界面树：\n\(app.debugDescription)"
        )

        // 终结态由 TaskPersistence 同步原子写盘，只留很小余量即可。
        Thread.sleep(forTimeInterval: 0.3)

        // 杀掉进程重开：不带 reset（否则会把刚存的清掉），直接进任务页看恢复。
        app.terminate()
        app.launchArguments = [
            "-uiBaseUrl", "http://127.0.0.1:8188",
            "-uiScreen", "tasks",
        ]
        app.launch()

        // 断言恢复的是「本 mock 的产物任务」，而不是随便一条旧任务：
        // 产物文件名形如 ComfyPilot_mock_xxxxxxxx.jpg。
        let restoredArtifact = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "ComfyPilot_mock_")
        ).firstMatch
        XCTAssertTrue(
            restoredArtifact.waitForExistence(timeout: 40),
            "重开后任务历史没有恢复。界面树：\n\(app.debugDescription)"
        )
        XCTAssertTrue(
            app.staticTexts["已完成"].firstMatch.exists,
            "恢复的任务不是完成态。界面树：\n\(app.debugDescription)"
        )
    }

    /// 运行中任务重启：shared 保留 Running 继续对账（Submitting 才是「结果未知」），
    /// 任务不能丢、也不能被重启误判成完成或未知。
    func testRunningTaskSurvivesRelaunch() throws {
        // slow 场景：每 10s 一帧，保证 terminate 时任务还在跑。
        setMockScenario("slow")
        defer { setMockScenario("normal") }

        let app = launch(["-uiResetTasks", "-uiOpenWorkflow", "demo_upload.json", "-uiAutoSubmit"])

        let running = app.staticTexts["执行中"].firstMatch
        XCTAssertTrue(
            running.waitForExistence(timeout: 30),
            "提交后任务没有进入执行中。界面树：\n\(app.debugDescription)"
        )
        // 状态跳变由 TaskPersistence 即时写盘，留一点余量再杀进程。
        Thread.sleep(forTimeInterval: 0.5)

        app.terminate()
        app.launchArguments = ["-uiBaseUrl", "http://127.0.0.1:8188", "-uiScreen", "tasks"]
        app.launch()

        // 恢复后可能是「执行中」（继续对账）或「已完成」（对账期间跑完了），
        // 但绝不能是「结果未知」——那是 Submitting 才有的状态。
        let restored = app.staticTexts.matching(
            NSPredicate(format: "label IN %@", ["执行中", "已完成"])
        ).firstMatch
        XCTAssertTrue(
            restored.waitForExistence(timeout: 40),
            "重开后运行中任务没有恢复。界面树：\n\(app.debugDescription)"
        )
        XCTAssertFalse(
            app.staticTexts["结果未知"].exists,
            "运行中任务被误判为结果未知。界面树：\n\(app.debugDescription)"
        )
    }


    /// 产物切换：一次产出两个文件时查看器才有「上一个/下一个」。
    /// 断言首项禁用、翻页后页码与禁用态对调、再翻回原位。
    func testArtifactSwitcher() throws {
        let app = launch([
            "-uiResetTasks",
            "-uiOpenWorkflow", "demo_multi.json",
            "-uiAutoSubmit",
            "-uiOpenArtifact",
        ])

        // 切换条只在 artifacts.count > 1 时出现：它存在就说明两个产物都被解析到了。
        let next = app.buttons["下一个产物"].firstMatch
        XCTAssertTrue(
            next.waitForExistence(timeout: 50),
            "产物查看器没有「下一个产物」按钮（可能只产出一个产物）。界面树：\n\(app.debugDescription)"
        )
        let prev = app.buttons["上一个产物"].firstMatch
        XCTAssertTrue(prev.exists, "切换条缺少「上一个产物」。界面树：\n\(app.debugDescription)")

        // 第一条：页码 1 / 2，往前翻禁用、往后翻可点
        XCTAssertTrue(
            app.staticTexts["1 / 2"].waitForExistence(timeout: 8),
            "首条产物的页码不是「1 / 2」。界面树：\n\(app.debugDescription)"
        )
        XCTAssertFalse(prev.isEnabled, "首条产物的「上一个」应当禁用")
        XCTAssertTrue(next.isEnabled, "首条产物的「下一个」应当可点")

        // 查看器是 fullScreenCover，弹出动画期间元素的坐标还在动，点早了会点空。
        Thread.sleep(forTimeInterval: 0.5)
        next.tap()
        XCTAssertTrue(
            app.staticTexts["2 / 2"].waitForExistence(timeout: 8),
            "点「下一个」后页码没有变成「2 / 2」。界面树：\n\(app.debugDescription)"
        )
        XCTAssertFalse(next.isEnabled, "末条产物的「下一个」应当禁用")
        XCTAssertTrue(prev.isEnabled, "末条产物的「上一个」应当可点")

        prev.tap()
        XCTAssertTrue(
            app.staticTexts["1 / 2"].waitForExistence(timeout: 8),
            "点「上一个」后页码没有回到「1 / 2」。界面树：\n\(app.debugDescription)"
        )
    }


    /// 设置页「数据」分区：导出 / 导入两个备份入口存在且可点
    /// （与安卓、鸿蒙同位置；入口被误删时这条会红）。
    func testSettingsBackupEntries() throws {
        let app = launch(["-uiScreen", "settings"])

        let exportButton = app.buttons["btnBackupExport"].firstMatch
        XCTAssertTrue(
            exportButton.waitForExistence(timeout: 20),
            "设置页没有「导出本地备份」入口。界面树：\n\(app.debugDescription)"
        )
        scrollToHittable(exportButton, in: app)
        XCTAssertTrue(
            exportButton.isHittable,
            "「导出本地备份」滚到可见后仍不可点。界面树：\n\(app.debugDescription)"
        )

        let importButton = app.buttons["btnBackupImport"].firstMatch
        XCTAssertTrue(
            importButton.exists,
            "设置页没有「导入本地备份」入口。界面树：\n\(app.debugDescription)"
        )
    }

    /// 蒙版编辑器：未上传原图时给出引导，不允许拿主机上的文件名硬编。
    func testMaskEditorRequiresUploadedSource() throws {
        let app = launch(["-uiOpenWorkflow", "demo_upload.json", "-uiExpandRest"])

        let edit = app.buttons["edit-mask-1.image"]
        XCTAssertTrue(
            edit.waitForExistence(timeout: 30),
            "LoadImage 节点没有「编辑蒙版」入口。界面树：\n\(app.debugDescription)"
        )
        scrollToHittable(edit, in: app)
        edit.tap()

        let alert = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "当前图片是直接使用主机上的文件名")
        ).firstMatch
        XCTAssertTrue(
            alert.waitForExistence(timeout: 10),
            "未上传原图时没有弹出引导。界面树：\n\(app.debugDescription)"
        )
    }

    /// 蒙版保存链路：画一笔后上传的必须是带 alpha 的 PNG（颜色类型 6），
    /// 且文件名带 _mask 并覆盖回 LoadImage.image。
    func testMaskEditorUploadsRGBAPNG() throws {
        resetMock()
        let app = launch(["-uiOpenWorkflow", "demo_upload.json", "-uiExpandRest", "-uiUploadImage"])

        let edit = app.buttons["edit-mask-1.image"]
        XCTAssertTrue(
            edit.waitForExistence(timeout: 30),
            "LoadImage 节点没有「编辑蒙版」入口。界面树：\n\(app.debugDescription)"
        )
        // shared 的 ImageUpload.uniqueFilename 会加时间戳+随机后缀，
        // 实际落到 mock 的名字是 preview-<随机>.png，只能用前缀匹配。
        XCTAssertNotNil(
            waitForUpload(timeout: 30) { $0.hasPrefix("preview-") && !$0.contains("_mask") },
            "内置夹具图没有上传成功。界面树：\n\(app.debugDescription)"
        )
        scrollToHittable(edit, in: app)
        edit.tap()

        let editorTitle = app.staticTexts["mask-editor-title"]
        XCTAssertTrue(
            editorTitle.waitForExistence(timeout: 15),
            "点「编辑蒙版」后编辑器没有出现。界面树：\n\(app.debugDescription)"
        )
        let canvas = app.otherElements["mask-canvas"]
        XCTAssertTrue(
            canvas.waitForExistence(timeout: 5),
            "蒙版画布不存在。界面树：\n\(app.debugDescription)"
        )

        canvas.swipeRight()
        Thread.sleep(forTimeInterval: 0.3)
        app.buttons["mask-save"].tap()

        let mask = waitForUpload(containing: "_mask")
        XCTAssertNotNil(mask, "蒙版没有上传到 mock")
        XCTAssertEqual(mask?["pngColorType"] as? Int ?? -1, 6, "蒙版 PNG 丢了 alpha 通道（不是 RGBA）")
        let fields = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "蒙版已上传：")
        )
        XCTAssertTrue(fields.count > 0, "节点卡片里没有显示蒙版上传结果")
    }

    /// -uiMaskEditor：上传后应自动展开蒙版编辑器，画笔色板与透明度滑杆都要可见。
    /// 这条同时守住 CI 的 mask-editor 截图——之前自动展开没触发，截图停留在详情页。
    func testMaskEditorAutoOpensWithBrushControls() throws {
        resetMock()
        let app = launch(["-uiOpenWorkflow", "demo_upload.json", "-uiExpandRest",
                          "-uiUploadImage", "-uiMaskEditor"])

        XCTAssertTrue(
            app.staticTexts["mask-editor-title"].waitForExistence(timeout: 40),
            "-uiMaskEditor 没有自动展开蒙版编辑器。界面树：\n\(app.debugDescription)"
        )
        XCTAssertTrue(
            app.otherElements["mask-canvas"].waitForExistence(timeout: 5),
            "蒙版画布不存在。界面树：\n\(app.debugDescription)"
        )
        // 6 色色板：白红绿蓝黄粉，与安卓/鸿蒙一致。
        for index in 0..<6 {
            XCTAssertTrue(
                app.buttons["mask-color-\(index)"].exists,
                "色板缺少第 \(index + 1) 个颜色。界面树：\n\(app.debugDescription)"
            )
        }
        XCTAssertTrue(
            app.sliders["mask-opacity-slider"].waitForExistence(timeout: 5),
            "透明度滑杆不存在。界面树：\n\(app.debugDescription)"
        )
    }

    /// 连接教程：入口存在 → 点击弹出浮层 → 5 步图文齐全 → 关闭后浮层消失。
    func testConnectTutorial() throws {
        let app = launch()

        let entry = app.buttons["btnConnectTutorial"]
        XCTAssertTrue(
            entry.waitForExistence(timeout: 20),
            "连接页没有教程入口。界面树：\n\(app.debugDescription)"
        )
        scrollToHittable(entry, in: app)
        entry.tap()

        let title = app.staticTexts["tutorial-title"]
        XCTAssertTrue(
            title.waitForExistence(timeout: 10),
            "点教程入口后浮层没弹出。界面树：\n\(app.debugDescription)"
        )
        // 教程 5 步标题：缺一步说明配图或文案被误删。
        for step in ["1. 下载启动脚本", "2. 放进 ComfyUI 根目录", "3. 双击运行",
                     "4. 手机填写地址", "5. 看到工作流列表"] {
            XCTAssertTrue(
                app.staticTexts[step].firstMatch.exists,
                "教程缺少步骤「\(step)」。界面树：\n\(app.debugDescription)"
            )
        }

        let close = app.buttons["关闭"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 8), "教程浮层没有关闭按钮")
        close.tap()
        XCTAssertFalse(title.exists, "点关闭后教程浮层还在")
    }

    /// 跨任务产物浏览：提交两个各带产物的任务，在查看器里越过第一条翻到第二条，
    /// 顶部出现「已切到下一任务」提示，且页码回到 1 / 1（新任务的第一条）。
    func testCrossTaskArtifactBrowsing() throws {
        let app = launch(["-uiResetTasks", "-uiResetDraft", "-uiOpenWorkflow", "demo_upload.json"])

        let submit = app.buttons["提交任务"]
        XCTAssertTrue(submit.waitForExistence(timeout: 40), "没有提交按钮")
        // 两次提交生成两个不同 promptId 的任务；mock 并发处理，各自落一份产物。
        // 第一次提交后按钮会进入「运行中」禁用态，必须等它重新可用再点第二次，
        // 只 sleep 1 秒第二次 tap 常落在禁用按钮上，导致只有一份产物。
        submit.tap()
        waitForEnabled(submit)
        Thread.sleep(forTimeInterval: 0.5)
        submit.tap()

        // 进任务页，等两条产物都出现（产物名带不同 promptId 前缀）。
        let tasksButton = app.buttons["任务"].firstMatch
        XCTAssertTrue(tasksButton.waitForExistence(timeout: 10), "没有任务入口")
        tasksButton.tap()

        let outputs = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "ComfyPilot_mock_")
        )
        XCTAssertTrue(
            outputs.firstMatch.waitForExistence(timeout: 50),
            "任务页没出现产物。界面树：\n\(app.debugDescription)"
        )
        // 等第二条任务的产物也到位（两条 promptId 不同 → 两个不同文件名）。
        var distinctOutputs = 0
        let deadline = Date().addingTimeInterval(30)
        while Date() < deadline && distinctOutputs < 2 {
            var names = Set<String>()
            for i in 0..<outputs.count {
                let label = outputs.element(boundBy: i).label
                if let range = label.range(of: "ComfyPilot_mock_") {
                    names.insert(String(label[range.lowerBound...].prefix(24)))
                }
            }
            distinctOutputs = names.count
            if distinctOutputs < 2 { Thread.sleep(forTimeInterval: 0.5) }
        }
        XCTAssertGreaterThanOrEqual(distinctOutputs, 2, "没有生成两份不同产物，跨任务浏览无从验证")

        // 点第一条任务的「查看产物」。
        let viewArtifact = app.buttons["查看产物"].firstMatch
        XCTAssertTrue(viewArtifact.waitForExistence(timeout: 10), "任务卡没有「查看产物」")
        scrollToHittable(viewArtifact, in: app)
        viewArtifact.tap()

        // 任务列表按旧→新排列（tasks = tasks + new），firstMatch 点的是旧任务；
        // 查看器的 groups 按 updatedAtMs 降序（新→旧），所以旧任务在末位——
        // 此时「下一个」禁用、「上一个」可跨到新任务。两个方向都要有切换条。
        let prev = app.buttons["上一个产物"].firstMatch
        let next = app.buttons["下一个产物"].firstMatch
        XCTAssertTrue(
            prev.waitForExistence(timeout: 10) && next.exists,
            "查看器没有切换条（两个任务各一份产物时应出现）。界面树：\n\(app.debugDescription)"
        )
        Thread.sleep(forTimeInterval: 0.5) // fullScreenCover 弹出动画期间坐标还在动

        // 哪个方向可点就跨哪个：不写死顺序，避免任务排序调整后误报。
        let forward = next.isEnabled
        let crossButton = forward ? next : prev
        crossButton.tap()

        let noticePrefix = forward ? "已切到下一任务" : "已切到上一任务"
        let crossNotice = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", noticePrefix)
        ).firstMatch
        XCTAssertTrue(
            crossNotice.waitForExistence(timeout: 8),
            "点切换后没有跨任务提示（\(noticePrefix)）。界面树：\n\(app.debugDescription)"
        )
    }

    /// Director 专用卡片：改时长、复制分镜都要写回 timeline_data；提示词写回
    /// 用 -uiDirectorAction 驱动（模拟器里 TextEditor 输入/保存点击极不稳定）。
    /// 最终以 /mock/state 的 lastPrompt 为准，不能只看界面上的数字变了。
    func testDirectorCardEditsTimeline() throws {
        resetMock()
        let app = launch(["-uiResetDraft", "-uiOpenWorkflow", "demo_director.json",
                          "-uiExpandRest", "-uiDirectorAction", "prompt"])

        XCTAssertTrue(
            app.staticTexts["Director"].waitForExistence(timeout: 40),
            "Director 卡片没有出现。界面树：\n\(app.debugDescription)"
        )
        XCTAssertTrue(app.staticTexts["2 个分镜"].exists, "夹具应有 2 个分镜")

        let plus = app.buttons["director-duration-plus-0"]
        scrollToHittable(plus, in: app)
        plus.tap()
        XCTAssertTrue(
            app.staticTexts["306 帧"].waitForExistence(timeout: 8),
            "+1s 后总帧数没有从 282 变成 306。界面树：\n\(app.debugDescription)"
        )

        let duplicate = app.buttons["director-duplicate-0"]
        scrollToHittable(duplicate, in: app)
        duplicate.tap()
        XCTAssertTrue(
            app.staticTexts["3 个分镜"].waitForExistence(timeout: 8),
            "复制分镜后没有变成 3 个。界面树：\n\(app.debugDescription)"
        )

        // 注：删除分镜的确认弹窗、TextEditor 输入/保存点击在 CI 模拟器上极不稳定，
        // 前者由 shared 单测覆盖，后者改由 -uiDirectorAction 驱动 App 内部编辑引擎。
        // 两者都走同一套 DirectorTimelineEditor，提交内容仍是真实结果。

        let submit = app.buttons["提交任务"]
        scrollToHittable(submit, in: app)
        waitForEnabled(submit)
        submit.tap()
        confirmSubmitIfNeeded(app)

        guard let timeline = waitForSubmittedTimeline() else {
            XCTFail("mock 没有收到带 MiniMaxH3Director 的提交。界面树：\n\(app.debugDescription)")
            return
        }
        let segments = timeline["segments"] as? [[String: Any]]
        XCTAssertEqual(segments?.count ?? -1, 3, "提交里的分镜数量不对（+1s、复制后应为 3 个）")
        let lengthSum = segments?.reduce(0) { total, item in
            total + ((item["length"] as? NSNumber)?.intValue ?? 0)
        } ?? 0
        XCTAssertEqual(
            (timeline["totalFrames"] as? NSNumber)?.intValue ?? -1,
            lengthSum,
            "提交里的 totalFrames 没有按剩余分镜重算"
        )
        let promptMirrored = segments?.contains { item in
            ((item["prompt"] as? String) ?? "").contains("CI_DIRECTOR_OK")
        } ?? false
        XCTAssertTrue(promptMirrored, "提示词没有写回 segments")
        let mirrored = (timeline["keyframes"] as? [[String: Any]] ?? []).contains { item in
            ((item["prompt"] as? String) ?? "").contains("CI_DIRECTOR_OK")
        } || (timeline["shots"] as? [[String: Any]] ?? []).contains { item in
            ((item["prompt"] as? String) ?? "").contains("CI_DIRECTOR_OK")
        }
        XCTAssertTrue(mirrored, "提示词没有同步到 keyframes/shots，服务端会读到旧文本")
    }

    /// 新建空白分镜：不能复制上一段的图片和提示词，时长按 5s 计算，
    /// 并且 keyframes/shots 都要有对应的空镜像，提交里能核对。
    func testDirectorBlankSegmentAndExactDuration() throws {
        resetMock()
        let app = launch(["-uiResetDraft", "-uiOpenWorkflow", "demo_director.json", "-uiExpandRest"])

        XCTAssertTrue(
            app.staticTexts["Director"].waitForExistence(timeout: 40),
            "Director 卡片没有出现。界面树：\n\(app.debugDescription)"
        )
        // 新增按钮在卡片最底部，紧贴可视区边缘，滚动惯性容易吞掉点击，重试几次。
        var added = false
        for _ in 0..<4 {
            let add = app.buttons["director-add-segment"]
            guard add.exists else { break }
            scrollToHittable(add, in: app)
            Thread.sleep(forTimeInterval: 0.3)
            add.tap()
            if app.staticTexts["3 个分镜"].waitForExistence(timeout: 3) {
                added = true
                break
            }
        }
        XCTAssertTrue(
            added,
            "新建空白分镜后没有变成 3 个。界面树：\n\(app.debugDescription)"
        )
        // 夹具是 24fps，新增分镜应为 5s = 120 帧，总帧数 282 + 120 = 402。
        XCTAssertTrue(
            app.staticTexts["402 帧"].waitForExistence(timeout: 8),
            "空白分镜时长没有按 5s/120 帧计算。界面树：\n\(app.debugDescription)"
        )
        XCTAssertTrue(
            app.textViews["director-prompt-2"].exists,
            "空白分镜没有出现。界面树：\n\(app.debugDescription)"
        )

        // 精确时长：首段 120 帧 = 5s，+1s 后应精确到 144 帧，总 426 帧。
        let plus = app.buttons["director-duration-plus-0"]
        scrollToHittable(plus, in: app)
        plus.tap()
        XCTAssertTrue(
            app.staticTexts["426 帧"].waitForExistence(timeout: 8),
            "精确时长没有按实际帧数计算（应 402 + 24 = 426）。界面树：\n\(app.debugDescription)"
        )

        let submit = app.buttons["提交任务"]
        scrollToHittable(submit, in: app)
        waitForEnabled(submit)
        submit.tap()
        confirmSubmitIfNeeded(app)

        guard let timeline = waitForSubmittedTimeline() else {
            XCTFail("mock 没有收到带 MiniMaxH3Director 的提交。界面树：\n\(app.debugDescription)")
            return
        }
        let segments = timeline["segments"] as? [[String: Any]] ?? []
        XCTAssertEqual(segments.count, 3, "提交里的分镜数量不对")
        let blank = segments[2]
        XCTAssertEqual(blank["prompt"] as? String ?? "", "", "空白分镜提示词不为空")
        let genImage = blank["genImage"] as? [String: Any]
        XCTAssertEqual(genImage?["imageFile"] as? String ?? "", "", "空白分镜不应继承首帧")
        let endImage = blank["endImage"] as? [String: Any]
        XCTAssertEqual(endImage?["imageFile"] as? String ?? "", "", "空白分镜不应继承尾帧")
        let first = segments[0]
        XCTAssertEqual(
            (first["frameCount"] as? NSNumber)?.intValue ?? -1,
            144,
            "+1s 应把 120 帧精确改成 144 帧"
        )
        let shotCount = (timeline["shots"] as? [[String: Any]] ?? []).count
        XCTAssertEqual(shotCount, 3, "shots 没有为空白分镜补镜像")
    }

    /// Director 首帧藏在内嵌 JSON 里：-uiUploadImage 必须只替换 imageFile 叶子，
    /// 其余引用（尾帧、第二段）保持原值。
    func testDirectorNestedImageUploadWritesBackToTimeline() throws {
        resetMock()
        let app = launch(["-uiResetDraft", "-uiOpenWorkflow", "demo_director.json", "-uiExpandRest", "-uiUploadImage"])

        guard let uploaded = waitForUpload(timeout: 30, matches: { $0.hasPrefix("preview-") }),
              let name = uploaded["name"] as? String else {
            XCTFail("内置夹具图没有上传到首帧字段。界面树：\n\(app.debugDescription)")
            return
        }

        let submit = app.buttons["提交任务"]
        scrollToHittable(submit, in: app)
        waitForEnabled(submit)
        submit.tap()
        confirmSubmitIfNeeded(app)

        guard let timeline = waitForSubmittedTimeline() else {
            XCTFail("mock 没有收到 Director 提交。界面树：\n\(app.debugDescription)")
            return
        }
        let segments = timeline["segments"] as? [[String: Any]]
        let first = segments?.first ?? [:]
        let start = first["genImage"] as? [String: Any]
        let end = first["endImage"] as? [String: Any]
        XCTAssertEqual(start?["imageFile"] as? String ?? "", name, "首帧没有写回 timeline_data")
        XCTAssertEqual(
            end?["imageFile"] as? String ?? "",
            "第三段尾帧.jpg",
            "换首帧不该动尾帧"
        )
        XCTAssertEqual(segments?.count ?? -1, 2, "上传图片后分镜数量不应变化")
    }

    // MARK: - 辅助

    /// 清空 mock 的上传记录；UI 测试之间不互相污染。
    private func resetMock() {
        guard let url = URL(string: "http://127.0.0.1:8188/mock/reset") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let done = expectation(description: "mock reset")
        URLSession.shared.dataTask(with: request) { _, _, _ in done.fulfill() }.resume()
        wait(for: [done], timeout: 10)
    }

    private func mockState() -> [String: Any]? {
        guard let url = URL(string: "http://127.0.0.1:8188/mock/state"),
              let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return json
    }

    private func waitForUpload(named name: String, timeout: TimeInterval = 30) -> [String: Any]? {
        waitForUpload(timeout: timeout) { $0 == name }
    }

    private func waitForUpload(containing fragment: String, timeout: TimeInterval = 20) -> [String: Any]? {
        waitForUpload(timeout: timeout) { $0.contains(fragment) }
    }

    private func waitForUpload(
        timeout: TimeInterval,
        matches: (String) -> Bool
    ) -> [String: Any]? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let last = mockState()?["lastUpload"] as? [String: Any],
               let name = last["name"] as? String,
               matches(name) {
                return last
            }
            Thread.sleep(forTimeInterval: 0.4)
        }
        return nil
    }

    /// 有非致命告警时 App 会弹「请确认」；测试仍要走到提交，否则 mock 侧拿不到 prompt。
    private func confirmSubmitIfNeeded(_ app: XCUIApplication) {
        let alert = app.alerts["请确认"]
        if alert.waitForExistence(timeout: 2), alert.buttons["仍然提交"].exists {
            alert.buttons["仍然提交"].tap()
        }
    }

    private func waitForEnabled(_ element: XCUIElement, timeout: TimeInterval = 30) {
        let deadline = Date().addingTimeInterval(timeout)
        while !element.isEnabled && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertTrue(element.isEnabled, "按钮一直没有启用。界面树：\n\(element.debugDescription)")
    }

    /// 从 mock 的最近一次提交里取出 Director 的 timeline_data（已解析成对象）。
    private func waitForSubmittedTimeline(timeout: TimeInterval = 45) -> [String: Any]? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let prompt = mockState()?["lastPrompt"] as? [String: Any],
               let node = prompt.values.compactMap({ $0 as? [String: Any] }).first(where: {
                   ($0["class_type"] as? String) == "MiniMaxH3Director"
               }),
               let inputs = node["inputs"] as? [String: Any],
               let text = inputs["timeline_data"] as? String,
               let data = text.data(using: .utf8),
               let timeline = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                return timeline
            }
            Thread.sleep(forTimeInterval: 0.4)
        }
        return nil
    }

    /// 切 mock 场景（XCUITest 进程与宿主共享网络栈，直接打 127.0.0.1:8188）。
    private func setMockScenario(_ name: String) {
        guard let url = URL(string: "http://127.0.0.1:8188/mock/scenario") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = "{\"scenario\":\"\(name)\"}".data(using: .utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let done = expectation(description: "mock scenario \(name)")
        URLSession.shared.dataTask(with: request) { _, _, _ in done.fulfill() }.resume()
        wait(for: [done], timeout: 10)
    }

    /// 元素存在但在滚动视图的可视区域外时，tap 会点空：先滚动直到可点击。
    /// 不能用 app.swipeUp()：手势落在提示词 TextView 上会被文本框消费，
    /// 底部按钮永远滚不出来。改在 ScrollView 左边缘（x≈20，所有按钮从 x≈43 起）
    /// 做拖拽，既避开文本框也不误触按钮。
    private func scrollToHittable(_ element: XCUIElement, in app: XCUIApplication) {
        let scroll = app.scrollViews.firstMatch
        guard scroll.exists else { return }
        var attempts = 0
        // 按钮中心落在 ScrollView 可视区（离边 15px）且可点就直接用。
        // 不能强求"滚到中部"：内容到底时再拖也滚不动，会来回震荡几十秒。
        // 纯 isHittable 也不行：露出 1px 就返回 true，tap 会点空。
        while attempts < 4 {
            let frame = scroll.frame
            let centerY = element.frame.midY
            let visible = centerY > frame.minY + 15 && centerY < frame.maxY - 15
            if visible && element.isHittable { break }
            let isBelow = centerY >= frame.midY
            let startY: CGFloat = isBelow ? 0.8 : 0.2
            let endY: CGFloat = isBelow ? 0.35 : 0.65
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: startY))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: endY))
            start.press(forDuration: 0.05, thenDragTo: end)
            attempts += 1
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    /// 点分镜删除并可靠确认。SwiftUI 的 alert 按钮在弹框出现瞬间可能还没就绪，
    /// 必须单独等按钮出现再点，否则确认框会残留并吞掉后续操作。
    private func deleteDirectorSegment(_ index: Int, in app: XCUIApplication) {
        let confirm = app.alerts["删除这个分镜？"]
        for _ in 0..<3 {
            let remove = app.buttons["director-delete-\(index)"]
            guard remove.exists else { return }
            scrollToHittable(remove, in: app)
            remove.tap()
            // 确认框没弹说明这次 tap 落在了安全区/边缘，重新滚动再点。
            guard confirm.waitForExistence(timeout: 2) else { continue }
            let confirmDelete = confirm.buttons["删除"]
            if confirmDelete.waitForExistence(timeout: 2) {
                confirmDelete.tap()
            }
            return
        }
    }

    private func openWorkflow(named name: String, in app: XCUIApplication) {
        let buttonRow = app.buttons[name].firstMatch
        if buttonRow.waitForExistence(timeout: 20) {
            buttonRow.tap()
            return
        }
        let textRow = app.staticTexts[name].firstMatch
        XCTAssertTrue(
            textRow.waitForExistence(timeout: 10),
            "工作流列表里没有 \(name)。界面树：\n\(app.debugDescription)"
        )
        textRow.tap()
    }
}
