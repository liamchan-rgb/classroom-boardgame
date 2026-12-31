## 装备图标/穿戴与氛围高光精修 + 旋转飞入动画 + 战后复活/加奖答题 + 破盾累计积分与 10s 倒计时（2026-12-31，基于 `16c736d` WIP，仅面向 `exp/voxel-3d`，未改版本号、未存档）

基于最新 `exp/voxel-3d` WIP 一次完成全部 4 项需求（第 3、4 项同步至主分支 `claude/meadowjourney-visual-refactor-kh0zpr` 纯净 HD2D 版）：
- **共享核心 `GameCore`**（`AutoChessModels.swift`、`AutoChessEngine.swift`、`AutoChessTests.swift`）：新增 `shieldQuizTargetScore`/`postBattleQuizTargetScore`/`quizQuestionSeconds`（默认 `12 / 12 / 10`，带预设档位与旧存档 `decodeIfPresent` 兼容）；`AutoChessPrepEvent` 增补结构化掉落字段并符合 `Sendable`；破盾改为累计多题积分（`shieldQuizScore`/`shieldQuizTarget`、部分裂盾与团灭判负）；新增战后复活/加奖 challenge（`AutoChessPostBattleChallenge`、`resolvePostBattleQuiz`、`abandonFailedBattle` 与 `.revive`/`.bonusReward` 奖励恢复）；补齐 `AutoChessTests` 用例 23–26（并将 2 条旧单题破盾用例显式指定目标分 `6`/`9`）。
- **精修 3D 装备图标、英雄穿戴、氛围高光与主题武器光环**（`VoxelSculptedLibrary.swift`、`VoxelSpriteBaker.swift`、`VoxelShaders.metal`、`VoxelPainterlyCreatures.swift`、`VoxelArtReviewBench.swift`、`AutoChessVoxelWorldMap.swift`、`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift`）：新增 `VoxelGearTheme`（10 套绘本配色）与 22 套微体素装备图标（`192×192`，覆盖 59 件装备）；`buildSculptedHero(style:)` 实时渲染已穿戴武器/护甲/披风/饰品与锻造符文（网格缓存上限 `48`）；`voxelEvalMainLinear` 将单调白条扫光替换为环境+元素色融合斜向 Fresnel 光泽、双频丝光波纹与量化微星闪点（零 uniform 结构变更）；`VoxelHeroWeaponAura.particles(style:...)` 输出主题匹配微粒子与迷你符文环（`castsShadow: false`）。
- **旋转飞入槽位动画替代冗长文案**（`AutoChessCoordinator.swift`、`AutoChessWorldMapView.swift`、`AutoChessStageView.swift`）：新增 `AutoChessLootFlyItem` 与 `AutoChessLootFlyOverlay`（弹窗放大 + 发光徽章底盘 + 略微倾斜 3D Y 轴旋转 + 贝塞尔弧线飞入目标英雄对应装备/跟班槽位 + 落地金色脉冲回弹），提亮已装备槽位底井（`0.32` 底色+径向柔光），以紧凑图标+数值反馈取代长文本 toast。
- **战后复活/加奖进度条、破盾进度条与 10s 自定义倒计时**（`AutoChessCoordinator.swift`、`AutoChessBattleChoreographer.swift`、`AutoChessSetupSheet.swift`、`AutoChessStageView.swift`、`MeadowTeacherCoordinator.swift`、`MeadowPublicOutput.swift`、`Views.swift`）：开局设置与教师控制条加入破盾目标、战后目标（预设 `6/12/18/24`）及单题倒计时（预设 `5/10/15/20/30s`）快捷档与步进器；Boss 铭牌与电视答题卡显示 `破盾 cur/target`；自动抽题启用倒计时并在答对切换下一题时重置；手动选题（`manual: true`）严格不启动计时器并显示 `手动选题 · 不计时`；结算卡支持败北复活（`.revive`）与胜利加奖（`.bonusReward`）双模式进度条。
- **验证与隔离检查（`v24`/`v42`/`v43`）**：`validate_xcode_project.py` PASS（120 Swift 源码），`scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`GameCore` 73/73，含 `AutoChessTests` 27/27）；Mac Catalyst Release 与 `generic/platform=iOS` Release 均 `BUILD SUCCEEDED`；已同步并严格签名 `artifacts/AutoChessTest.app`、`artifacts/VoxelDemo.app`、`artifacts/ClassroomProbe-AutoChessTest.app`、`artifacts/ClassroomProbe-VoxelDemo.app`（`artifacts/ClassroomProbe.app` 仅由主分支 worktree 单独更新并保持 `HD2D_VOXEL_SYMS=0`）。已逐张目视审查 `/tmp/art_bench_v24/`（`02`/`05`/`14`）、`/tmp/ac_visual_v42/`（`04`/`09`/`22`/`23`）与 `/tmp/ac_visual_v43/`（`01`/`21`/`16`/`17`）。**未实测边界**：尚未在 iPad 真机或可见桌面窗口实际交互实测触控手感、连续 3D 飞入动画观感、持续 60fps 与双屏 `isMirror` 内存峰值；`v43` 未单独复采稳态 `[VoxelPerfWarm]`（`v24` 审核台冷帧日志为 `9.51–16.50 ms`）；检测到本机原有 `PID 48617`（`ClassroomProbe-AutoChessTest.app`）仍在运行，未擅自终止，重启后可加载新版。

## 绘本胡桃木 + 青铜羊皮纸 UI 全面重塑（战斗 HUD / 答题卡 / 结算榜 / 大地图底栏 / 审核台指标）（2026-12-30，基于 `16c736d` WIP，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户要求（「按你说的改」），零改动 `MeadowPostProcess.swift`/`MeadowPostProcess.metal`、`GameCore`、`ProbeCore`、旧存档、`claude/meadowjourney-visual-refactor-kh0zpr` 及纯净 HD2D 版 `artifacts/ClassroomProbe.app`（仍保持 120 Swift 源码）：
- **共享绘本视觉令牌与 3D 渲染控件**（`native/ClassroomProbe/AutoChessStageView.swift`）：新增 `enum StorybookUI`（深胡桃木+古铜边框 HUD 令牌、暖阳羊皮纸令牌、以及基于 Unicode 非 ASCII emoji 属性的通用 `stripLeadingEmoji(_:)` 前导清理函数）与复用组件 `StorybookVoxelGlyph`（接入 `VoxelSpriteBaker.shared.uiIconImage`）、`StorybookTeamCrest`（纹章盾替代原始队伍圆点 emoji）、`StorybookHeroAvatar`（接入 `VoxelSpriteBaker.shared.heroPortraitImage`）。
- **战斗 HUD、Boss 破盾铭牌、答题卡与结算榜重塑**（`native/ClassroomProbe/AutoChessStageView.swift`）：将 `topHUD` 与 `teamRaceHeaderStrip` 合一为紧凑单栏计分板（3 队模式下稳居 `1280px` 内无溢出），进度条内嵌于各队牌匾；重绘 `recentToast`、`activeInterTeamBanner`、`frontlineStatusPill`、`synergyRail`、`finalBossTugOfWarBar`、`battleTimerPill` 并统一改用 SF Symbols + `StorybookVoxelGlyph` + `StorybookTeamCrest`；`groundCombatEntities` 新增 Y 轴防重叠预排并放大英雄脚底名牌（`13pt` / 3 队 `11pt`），精简跟班标签为 `[队色点] ★★ ×N`；合并 `bossVitalsBadge` 与 `答题破盾` 为一体铭牌（保留 `wingHeadroom`/`bossHeadShiftX`/`max(142, ...)` 与 45° 金菱血量节点）；`AutoChessQuizTVCard` 升级暗暖晕影遮罩、羊皮纸双层古铜框、胡桃木顶栏、四角菱饰与翠绿 `已揭晓` 选项态；`AutoChessBattleSummaryOverlay` 升级羊皮纸奖状卷轴、鎏金评级徽章与全员 3D 头像 MVP 行。
- **大地图底栏、节点渐隐、行进路径与审核台真实网格指标**（`native/ClassroomProbe/AutoChessWorldMapView.swift`、`native/ClassroomProbe/Voxel/VoxelArtReviewBench.swift`）：`AutoChessHeroRosterStrip` 改版为胡桃木青铜卡（嵌入 3D 英雄半身像、放大姓名/积分、3 格 `bolt.fill` 充能条、内嵌装备/跟班槽；复检 `v39` 后修复 `0/3–3/3` 跟班数折行并将 `→2★` 合成角标移至右上角悬浮徽章保持 4 卡等高）；重绘里程碑条、行军横幅与羊皮纸掷骰事件横幅（`v40→v41` 确认通用 `stripLeadingEmoji` + 深琥珀 `sparkles` 彻底消除 `观星奇亭` 残影 `🔭`）；`AutoChessExpeditionNodeBadges` 增加安全边距平滑淡入淡出消除顶边裁切并脉冲高亮 `cur.nextIDs` 可达节点；`AutoChessMapWalkTrail` 底层增加深浓缩咖啡色描边衬托金色虚线；`VoxelArtReviewBenchView` 新增 `auditMetrics` 参数并在 `08_bench_ui_layout.png` 展示真实顶点数与三角面（`遗迹魔龙` `272,976 顶点 · 90,992 三角面`）。
- **验证与隔离检查（`v39`→`v40`→`v41` / `v23`）**：`validate_xcode_project.py` PASS（120 Swift 源码），`scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`GameCore` 73/73）；Mac Catalyst Release 与 `generic/platform=iOS` Release 均 `BUILD SUCCEEDED`；已同步并严格签名 `artifacts/AutoChessTest.app`、`artifacts/VoxelDemo.app`、`artifacts/ClassroomProbe-AutoChessTest.app`、`artifacts/ClassroomProbe-VoxelDemo.app`（`artifacts/ClassroomProbe.app` 未触碰且 `HD2D_VOXEL_SYMS=0`），并确认 `NO_APP_RUNNING`。已逐张目视审查 `v39` 全部 14 张 UI 关键图与 `v23/08_bench_ui_layout.png`，复检 `v40`（`01`/`02`/`18`）确认底栏 4 卡等高与单行 `x/3`，复检 `v41`（`18`/`06`/`14`）确认 `观星奇亭` 无 `🔭` 残影且战斗横幅零缺字。**未实测边界**：尚未在 iPad 真机、可见桌面窗口实时交互及双屏 `isMirror` 场景下实测触控手感、字体缩放、持续帧率与内存峰值。

## 全套战斗 VFX/护盾/环境粒子精雕升级 + 刀锋扫光收窄 + 英雄高星进化 + 粒子实例化合批（2026-12-30，基于 `16c736d` WIP，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户要求（「按你说的都做」），零改动 `MeadowPostProcess.swift`/`MeadowPostProcess.metal`、`GameCore`、`ProbeCore`、旧存档、`claude/meadowjourney-visual-refactor-kh0zpr` 及纯净 HD2D 版 `artifacts/ClassroomProbe.app`（仍保持 120 Swift 源码）：
- **着色器半透三路分流与纯刀锋金属扫光**（`native/ClassroomProbe/Voxel/VoxelShaders.metal`）：在 `.translucent` 分支按 `draw.params.y` 分为 `< -1.5` 发光镂空 VFX、`< -0.5` 中性柔暗接触阴影/扬尘（零发光）与默认更通透的 Boss 琉璃护盾球壳；金属扫光限制在武器刃部（`Mode 2` `boneID==5`、`Mode 3` `boneID==5`、`Mode 11` `boneID==4/5`）及柔和冠饰（`boneID==14`），彻底消除蚀星古巨像护腕/肩甲与哥布林战酋香炉/肩甲短暂冲白现象。
- **精雕微体素战斗特效、细丝护盾、瀑布/云朵与英雄 3★/4★ 外观进化**（`native/ClassroomProbe/Voxel/VoxelSculptedLibrary.swift`）：重构 `buildCombatShieldShell`（`56×56×56` 薄透晶格球壳）、`buildCombatShieldRing`（`72×72×5` 双层镂空细环 + 12 颗立体发光星钉）、8 套通用战斗特效网格（`fxBolt`/`fxOrb`/`fxSpark`/`fxShockRing`/`fxPillar`/`fxBarrierRing`/`fxSlashArc`/`fxShieldWall`，其中 `fxShockRing` 精修窄边 skirt 降低过曝与过绘）；新增 `buildContactShadowDisc` 柔和脚底接触阴影；`VoxelCreatureProfile` 新增 `bossShieldMultiplier`（魔龙/霜凰 `1.34`、重型 Boss `1.22`、默认 `1.06`）；升级 `buildWaterfallGorge`（`40×32×44`）、`buildSkyWaterfallRibbon`（`12×8×38`）及 `buildCloudCluster`（`34×24×14` 7 团蓬松绘本积云）；为英雄增加 3★（发光斗篷滚边与徽章、翼状肩甲冠饰、强化头饰）与 4★（背翼星耀披饰、黄铜冠冕与浮空双星晶）进阶视觉。
- **动态粒子硬件实例化合批、场景氛围与 Boss 血条/站位精修**（`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift`、`AutoChessStageView.swift`、`AutoChessVoxelWorldMap.swift`、`VoxelArtReviewBench.swift`）：战斗与小游戏双渲染器新增双缓冲 `fxStagingBuffers` 与 `addDynFX` 实例化合批（35–173 颗动态粒子/光环/阴影压至 `fx=2+1..8+9` draw calls）；全场景环境粒子与火盆火焰替换为主题匹配精雕网格（`fxFlameWisp`/`fxPetalLeaf`/`fxStarCross`/`fxFrostPlume`），补齐瀑布落水飞沫、英雄/怪物柔和接触阴影、近战挥砍同步弧光与克制奔跑微尘；调整试炼塔第 9 层霜凰站位避开右侧火盆并完整入盾；为高大翼类 Boss 增加 `wingHeadroom`、`bossHeadShiftX` 与 `max(142, ...)` 竖向钳制及加深 `bossVitalsBadge` 底框，解决 `灭世古龙` 血条被火翼与顶部提示条遮挡；大地图补齐瀑布水雾、天空微尘、英雄接触阴影与全景缩放（`distance > 86.0`）微草木及小物件阴影剔除；审核台 `05_sheet_icons_vfx.png` 扩至 37 项（补入 6 套精雕 FX 并修复 `shieldRing` 双缓冲与 `translucentVFX` 路由）。
- **验证与 Apple M1 8 核 GPU 表现（`v38`/`v19`/`v22`）**：`validate_xcode_project.py` PASS（120 Swift 源码），`scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`GameCore` 73/73）；Mac Catalyst Release 与 `generic/platform=iOS` Release 均 `BUILD SUCCEEDED`；已同步并严格签名 `artifacts/AutoChessTest.app`、`artifacts/VoxelDemo.app`、`artifacts/ClassroomProbe-AutoChessTest.app`、`artifacts/ClassroomProbe-VoxelDemo.app`（`artifacts/ClassroomProbe.app` 未触碰且 `HD2D_VOXEL_SYMS=0`），并确认 `NO_APP_RUNNING`。稳态 `[VoxelPerfWarm]`：`WorldMap(meadow)` `5.20–7.54 ms`（全景 **`8.85 ms`**，较 `10.19 ms` 下降）、`WorldMap(sky)` **`3.25–4.94 ms`**（原 `3.89–6.70 ms`）、`CombatStage(v38)` `5.03–15.03 ms`（`meadowRiverside` `6.30–12.17 ms`、`meadowObsidianSanctum` `5.03–8.09 ms`、`skyBastionSanctum` `7.24–9.58 ms`；`meadowAutumnOutpost` 双队镜像单次抖动至 `15.03 ms`，`v36`/`v37` 同场为 `11.61–12.46 ms`）、`MiniGame(v19)` `5.03–9.68 ms`（`boss` `5.71 ms`、`brawl` `5.04 ms`、`frost` `5.78 ms`、`memory` `5.03 ms`）。已逐张复核 `v36→v37→v38` 关键图确认无过曝、无穿盾、无挡血条、无武器扫光冲白、无发光脚底阴影。**未实测边界**：尚未在可见桌面窗口或 iPad 真机上实际交互实测持续 60fps 帧率、发热表现与双屏 `isMirror` 内存峰值。

## 二级动态飘动（斗篷/双战旗/紫藤/霜凰尾羽/星盘旋转）+ 高阶武器流光与星级附魔特效（2026-12-28，基于 `16c736d` WIP，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户反馈（「下一步把这些身上的东西做得更有动态感，高阶武器的光效，斗篷一类的随风舞动之类的」），零改动 `MeadowPostProcess.swift`/`MeadowPostProcess.metal`、`GameCore`、`ProbeCore`、旧存档、`claude/meadowjourney-visual-refactor-kh0zpr` 及纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **GPU 二次方根部锁定飘动与刚性联动**（`VoxelShaders.metal`）：新增 `boneID` 插值（仅 `animParams.x >= 1.5` 写入，避免干扰静态树叶风权）与 `voxelApplyClothWave(...)`（领口/旗杆根部 `w²` 零位移零撕裂）；英雄（`Mode 2`）斗篷随跑动/挥砍翻涌且高冠羽饰微风轻摆；重型 Boss（`Mode 3`）区分树精 9 条紫藤垂帘（迁入 `.cape` 骨骼，轻柔钟摆摇曳）、哥布林战酋双战旗旗面猎猎翻飞与披风波浪、蚀星古巨像后背星盘环面内持续旋转（`voxelRigRotY`）、晶核魔像背晶共振起伏与巨冠菇王伞沿呼吸；四足（`Mode 4`）与魔龙（`Mode 10`）加入长尾行波摆动与翼尖滞后微弯；双足精英（`Mode 11`）拆分披风波浪与橡果盗贼鼠灵动尾摆；冰晶霜凰（`Mode 12`）加入翼尖滞后弹性、5 束丝带尾羽逐波飘逸与三束冰晶羽冠迎风律动。
- **高阶武器逐像素流光与附魔粒子系统**（`VoxelShaders.metal`、`VoxelSculptedLibrary.swift`、`VoxelPainterlyCreatures.swift`）：为 `boneID ∈ {4, 5, 14}` 的 `.emissive`/`.metal`/`.crystal` 体素加入向上行进的符文能量波、刀身扫光高光带与攻击期 `atkSurge` 闪耀爆发；升级 4 职业英雄高星武器建模（骑士 2★/3★/4★ 符文槽/附魔刃/盾心发光、圣骑士 3★ 圣光血槽与护手晶核、法师 2★ 法杖环绕双晶核、游侠 2★/3★/4★ 附魔箭簇与反曲弓梢）；为 `eclipseBehemoth`、`goblinWarlord`、`runeKnight`、`mushroomKing`、`goblinShaman`、`caveTroll` 补齐刀锋/法杖/香炉锚点动态粒子，并新增随英雄 `Mode 2` 右臂枢轴旋转的 `VoxelHeroWeaponAura`（1★ 克制、2★ 3 颗、3★+ 5 颗并带棱晶/叶风/圣盾辉光）。
- **三端接入与时序动态验证表**（`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift`、`VoxelArtReviewBench.swift`）：全量接入 `VoxelHeroWeaponAura`（`castsShadow: false` 保护 M1 性能），在审核台新增 4×3 时序验证表 **`14_sheet_dynamic_motion_weapons.png`**（`t=0.00/0.55/1.10s`，覆盖蚀星古巨像、冰晶霜凰、哥布林战酋与 3★ 圣骑士）。
- **验证与 Apple M1 8 核 GPU 表现（`v35`/`v17`/`v20`）**：`validate_xcode_project.py`（120 Swift 源码）与 `scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`GameCore` 73/73）；Mac Catalyst Release 与 `generic/platform=iOS` Release 均 `BUILD SUCCEEDED`；已刷新 `artifacts/AutoChessTest.app`、`artifacts/VoxelDemo.app`、`artifacts/ClassroomProbe-AutoChessTest.app`、`artifacts/ClassroomProbe-VoxelDemo.app`（严格 `codesign` 通过，`artifacts/ClassroomProbe.app` 未触碰且 `HD2D_VOXEL_SYMS=0`）；稳态 `[VoxelPerfWarm]`：`WorldMap(meadow)` `5.84–6.44 ms`（全景 `10.19 ms`）、`WorldMap(sky)` `3.89–6.70 ms`、`CombatStage(v35)` `5.31–10.85 ms`、`MiniGame(v17)` `5.39–9.66 ms`（`ArtBench v20` `4.73s` 含 12 卡时序图）；已逐张复核 10 张关键图确认星盘旋转、战旗/斗篷/尾羽/紫藤流畅摆动、英雄星级附魔清晰且零断腿/零撕裂；并确认 `NO_APP_RUNNING`。**细节与未实测边界**：`14_sheet` 的 `t=0.55s` 帧中扫光波峰掠过蚀星古巨像护腕与哥布林战酋香炉时短暂偏亮（后续如需更内敛可仅收窄金属扫光至武器 Z 区间）；尚未在可见桌面窗口或 iPad 真机上实际交互实测连续 30fps/60fps 动态观感与双屏 `isMirror` 内存峰值。

## 精雕微体素粒子特效（6 套定制网格）+ 13 位强力怪物夸张体型与标志部位升级（2026-12-28，基于 `16c736d` WIP，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户反馈（「粒子特效过于粗糙随便，强力怪物体型和身体的特殊部位可以更夸张」），零改动 `MeadowPostProcess.swift`/`MeadowPostProcess.metal`、`GameCore`、`ProbeCore`、旧存档、`claude/meadowjourney-visual-refactor-kh0zpr` 及纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **6 套精雕多色阶微体素 FX 网格**（`VoxelSculptedLibrary.swift`，保留原有战斗投射物网格零破坏）：新增 `buildFXFlameWisp()`（`10×10×22` S 曲火焰舌，白金芯+暖色外壳）、`buildFXFrostPlume()`（`14×6×24` 晶羽冰翎）、`buildFXStarCross()`（`13×13×13` 六芒星芒结晶）、`buildFXRuneRing()`（`48×48×3` 超细双层虚线魔法阵 + 四向立体星钉，仅 `translucentBuffer` 承载细环）、`buildFXPetalLeaf()`（`12×8×6` 卷曲杏仁花瓣/叶片，非自发光柔色）与 `buildFXPrismShard()`（`8×8×22` 不对称六棱晶柱+内芯能量脉）；并更新 13 位强力怪物的 `heightVoxels` 以匹配更高护盾居中。
- **重写 `VoxelCreatureAura` 有机编排**（`VoxelPainterlyCreatures.swift`）：引入 `lifeEnv` 平滑淡入淡出曲线并将 `emissive` 收敛至 `0.30–1.15` 保留立体阶面光影；冰晶霜凰（尾下细环+双翼拖尾冰翎+极光星芒）、遗迹魔龙（S 曲火焰舌+细火星）、蚀星古巨像（肩后反向旋转双层细线星盘环+星芒+紫棱晶）、晶核魔像（六棱紫晶/海蓝晶柱+尖端星闪）、千年古树精（飘落花瓣叶片+金萤星芒）、巨冠菇王/暗霜狼王/哥布林战酋/洞穴巨魔及 7 位精英均定制专属形态，全部 `castsShadow: false` 保护 M1 性能；同步接入 `AutoChessVoxelCombatStage`、`MiniGameVoxelStage` 与 `VoxelArtReviewBench`（保留双缓冲路由，并将 `13_sheet_phoenix_boss_showcase.png` 扩为 `3×3` 九卡特写展示表）。
- **13 位强力怪物夸张廓形与标志部位升级**（`VoxelPainterlyCreatures.swift`，严格锁定全部骨骼枢轴相对 `originOffset` 偏移与零腰部切片）：`frostPhoenix`（`114×104×102`，大翼展+9 主飞羽+长羽冠+超长 5 束尾羽）、`ruinDragon`（`112×102×98`，宽蝠翼+帝王长角+熔岩胸炉+长尾矛尖）、`eclipseBehemoth`（`96×84×104`，大教堂巨肩甲+大星环+月牙巨戟+星核）、`crystalGolem`（`96×82×102`，超巨石拳带晶刺+9 根狂放背晶柱+外凸胸晶）、`thornTreant`（`96×86×104`，宽幅花冠+高耸鹿角+9 垂藤+五爪根臂）、`caveTroll`（`94×82×100`，驼背骨刺+巨刺肩甲+猛犸象獠牙+巨树干钉锤）、`goblinWarlord`（`94×84×102`，高双战旗+牛角战盔+巨香炉炸弹+双刃处刑巨斧）、`mushroomKing`（`92×84×98`，超大波浪伞盖+5 子菇+高王冠+权杖）、`frostAlphaWolf`（`68×108×80`，巨狮鬃+高冰晶背脊+剑齿+霜尾），以及 `runeKnight`/`stoneGuardian`/`shadowOwl`/`goblinShaman` 四位精英武器/角饰/拳翼夸张放大。
- **验证与 Apple M1 8 核 GPU 表现（`v34`/`v16`/`v19`）**：`validate_xcode_project.py`（120 Swift 源码）与 `scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`GameCore` 73/73）；Mac Catalyst Release 与 `generic/platform=iOS` Release 均 `BUILD SUCCEEDED`；已刷新 `artifacts/AutoChessTest.app`、`artifacts/VoxelDemo.app`、`artifacts/ClassroomProbe-AutoChessTest.app`、`artifacts/ClassroomProbe-VoxelDemo.app`（严格 `codesign` 通过，`artifacts/ClassroomProbe.app` 未触碰且 `HD2D_VOXEL_SYMS=0`）；稳态 `[VoxelPerfWarm]`：`WorldMap(meadow)` `5.23–7.42 ms`（全景 `10.22 ms`）、`WorldMap(sky)` `4.44–4.83 ms`、`CombatStage(v34)` `5.17–12.25 ms`、`MiniGame(v16)` `3.71–8.58 ms`，`ArtBench(v19)` 全量耗时 **`4.45s`**（含 9 卡展示表）；逐张复检 11 张关键渲染图确认全角色零断腿/断臂/枢轴漂移、粒子精细立体零方块感、强力怪物压迫感十足（实战中部分超大翼梢/根爪略探出护盾球壳外缘，主体与面部仍在盾内清晰可见）。**未实测边界**：尚未在可见桌面窗口（检测到用户 15:19 启动的旧进程 `PID 17281` `ClassroomProbe-AutoChessTest.app` 仍在运行，重启即可加载新版）或 iPad 真机上实际交互实测动态粒子流畅度、持续 30fps/60fps 帧率与双屏 `isMirror` 内存峰值。

## 22 种怪物/Boss 雕塑级大改 + 直立腿部无缝连接 + 冰晶霜凰重塑 + 3D 元素粒子光环（2026-12-28，基于 `16c736d` WIP，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户反馈（「所有怪物模型需要进一步强化视觉效果，有的直立怪物甚至腿都没接好，需要大改，增加更多的体素勾画细节，那个凤凰做得像个鸡一样，比较有强度的怪物考虑用匹配风格的粒子特效进行强化」），零改动 `MeadowPostProcess.swift`/`MeadowPostProcess.metal`、`GameCore`、`ProbeCore`、旧存档、`claude/meadowjourney-visual-refactor-kh0zpr` 及纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **直立怪物断腿根因修复**（`VoxelShaders.metal`、`VoxelPainterlyCreatures.swift`）：修复 `Mode 3`（重型双足 Boss）与 `Mode 11`（双足小怪）仅对上半身骨骼施加行走上下起伏/蓄力/浮空位移导致腰部撕裂的 Bug（统一移至全身根位移，仅保留微幅呼吸）；移除 `acornBandit`、`runeKnight`、`crystalGolem`、`mushroomKing`、`caveTroll`、`goblinWarlord`、`eclipseBehemoth` 腰胯高度的 `carveEllipsoid` 镂空切片，并将全部腿臂深入衔接进骨盆、护裙、腰带与肩窝。
- **冰晶霜凰（`frostPhoenix`）神话级重做**（`VoxelPainterlyCreatures.swift`、`VoxelShaders.metal`、`VoxelSculptedLibrary.swift`）：由原先站立白黄矮胖鸟彻底重构为 `96×88×86` 悬空冰海神凰（`voxelScale: 0.3125`，`heightVoxels: 24→26`），采用午夜蓝宝石→极光冰晶→银金勾边色带，配鹰钩喙、发光冰青眼眸、3 根长流线冰晶羽冠、三层展翼与 7 根水晶主飞羽、5 条 S 曲菱形眼尾羽飘带、收拢利爪及胸前星晶核心，同步重设 `Mode 12` 悬空骨骼枢轴与振翅律动。
- **全 22 种怪物/Boss 细节升级与 3D 元素粒子光环**（`VoxelPainterlyCreatures.swift`、`VoxelSculptedLibrary.swift`、`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift`、`VoxelArtReviewBench.swift`）：为其余 21 种怪物增补熔岩裂纹/背甲、星盘浮环、双色紫晶海蓝尖簇、心灯胸腔与垂藤花瀑、战旗双刃符文斧与香炉余烬、子菇与花冠等大量体素勾画细节；新增 `buildFXCrystalShard()` 与共享 `VoxelCreatureAura`（9 位 Boss 8–12 颗、7 位高阶/法系小怪 5–6 颗，普通小怪晋升 Boss 时附加 6 颗金色冠军火花），全部设为 `castsShadow: false` 保护 M1 性能；复检 `v17` 后修复两处粒子光环缺陷（`fxOrb` 为纯不透明网格此前被 `translucent: true` 跳过、`fxShockRing` 需同时输出外圈不透明亮环与内圈半透柔光，且将 Boss 轨道半径外推至肩翼之外并增强尺寸与色相饱和度），并在审核台新增 `13_sheet_phoenix_boss_showcase.png`（霜凰使用 `.moonlit` 与 `zoom: 1.22` 突出蓝宝石与极光冰晶）。
- **验证与 Apple M1 8 核 GPU 表现（`v33`/`v15`/`v18`）**：`validate_xcode_project.py`（120 Swift 源码）与 `scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`GameCore` 73/73）；Mac Catalyst Release 与 `generic/platform=iOS` Release 均 `BUILD SUCCEEDED`；已刷新 `artifacts/AutoChessTest.app`、`artifacts/VoxelDemo.app`、`artifacts/ClassroomProbe-AutoChessTest.app`、`artifacts/ClassroomProbe-VoxelDemo.app`（严格 `codesign` 通过，`artifacts/ClassroomProbe.app` 仍为 `HD2D_VOXEL_SYMS=0`）；稳态 `[VoxelPerfWarm]` 保持 `WorldMap(meadow)` `5.30–7.29 ms`（全景 `9.75 ms`）、`WorldMap(sky)` `3.08–6.52 ms`、`CombatStage(v33)` `4.09–10.79 ms`、`MiniGame(v15)` `2.75–8.63 ms`，`ArtBench(v18)` 全量耗时 **`4.27s`**（原 `4.34s`）；逐张目视复核 `13_sheet_phoenix_boss_showcase.png`、`01_sheet_monsters_bosses.png`、`09_sheet_articulation_poses.png`、`10_sheet_weapon_attack_styles.png`、`20_bestiary_all_22_monsters.png` 及实战舞台（`04`/`05`/`08`/`09`），确认全角色零断腿断臂、霜凰造型脱胎换骨、粒子光环清晰均衡且无后台残留 GPU 进程。**未实测边界**：尚未在可见桌面窗口或 iPad 真机上实际交互实测连续战斗粒子光环动态观感、30fps/60fps 帧率与双屏 `isMirror` 内存峰值。

## 3D 体素 GPU 深度优化（3 轮迭代：稳态 Apple M1 8 核 GPU 2.5–10.3 ms，零画质回归）（2026-12-28，基于 `16c736d` WIP，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户反馈（「GPU直接吃满了，要做优化」），在 Apple M1（8 核 GPU）上围绕减少带宽、剔除多余 Pass、合并树冠几何、缓存静态阴影与自适应降帧完成 3 轮优化，零改动 `MeadowPostProcess.swift`/`MeadowPostProcess.metal`（HD2D 完全隔离）、`GameCore`、`ProbeCore`、旧存档、`claude/meadowjourney-visual-refactor-kh0zpr` 及纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **第 1 轮（实例化 + 视锥剔除 + 降分辨率 GI + 自适应帧率）**：`VoxelHybridGIPass`/`VoxelHybridGIShaders.metal` 将 GI/体积光降至 `1/3` 分辨率、SSGI `32→12` 采样、神光 `10→6` 步、À-Trous 3 遍 `5×5` 改为 2 遍 `3×3`（复用 `shafts.a` 深度）并加 4-tap 双边上采样；`VoxelShaders.metal` 引入预计算 `kVoxelVogel8`/`kVoxelVogel4` 与硬件实例化入口；`AutoChessVoxelWorldMap` 增加 6 平面视锥剔除、双缓冲实例化（~1500→~25–41 次 draw）、阴影贴图缓存与闲置自适应帧率（30fps 移动 / 20fps 闲置）；`AutoChessVoxelCombatStage`/`MiniGameVoxelStage` 预建静态实例化批次并统一 `30fps`；`VoxelArtReviewBench`/`VoxelLabView` 锁定 `contentScaleFactor=1.0`、`30fps` 与静态暂停 0% GPU 休眠；`VoxelStorybookMetal` 调至 `maxSamples=48` 与 `20/30fps`。
- **第 2 轮（树冠贪心合并 + 紧凑 G-Buffer + 内置 4-Pass 后处理 + 静态阴影 Blit + 共享四边面索引池）**：`VoxelModel.swift` 开启 `.foliage` 贪心合并（通道差 ≤16）并用世界坐标连续风摆防止接缝裂开；`VoxelShaders.metal` 静态网格早退、背面阴影早退（`rawNdl < -0.18`）且树叶改用 4-tap PCF；`VoxelHybridGIPass` 切换紧凑格式（`gColor` `.rg11b10Float`、`gNormalMat` `.rgba8Unorm`，带宽减半）、GI/后处理降至 `1/4` 分辨率，新增内置 4-Pass 快速 `encodeFastPostComposite`（1/4 下采样亮提取 + 单次合并 H/V 移轴/泛光模糊 + 单遍 ACES/移轴/泛光/雾效/调色/暗角直出 drawable，取代 13-Pass `MeadowPostProcess` 链），并新增共享 `VoxelQuadPacker`/`VoxelQuadIndexPool`（6→4 顶点/四边面）；`AutoChessVoxelCombatStage`/`MiniGameVoxelStage` 阴影降至 `1024` 并引入 `staticShadowMap` Blit 缓存（仅重绘动态角色）；`AutoChessVoxelWorldMap` 阴影降至 `1280`、适度收敛林下隐藏灌木重叠并补齐小道具距离 LOD（`renderScale=0.85`）；`VoxelArtReviewBench`/`VoxelLabRenderer` 阴影降至 `1024`。
- **第 3 轮（均匀 AO 树冠合并 + 4-tap 游戏阴影 + Stride-2 索引地形 + `0.75×` 内部分辨率 + 焦点微锐化）**：`VoxelModel.swift` `.foliage` 量化为 2 阶均匀面 AO（差值容限 24）以释放曲面树冠贪心合并；`VoxelShaders.metal` 区分游戏态 4-tap PCF（`options.x<1.5`）与审核台 8-tap PCF（`options.x>=1.5`），黑曜裂谷 `vtVoronoi` 增加 `outer > 0.001` 早退；`VoxelHybridGIShaders.metal` 精简体积光 `6→4` 步、SSGI `6×2→4×2`、À-Trous 2 遍 5-tap 十字核，并在 `voxel_final_post_fragment` 焦点带内加入轻度钳制 4-tap 微锐化保障 `0.75×` 锐度；`AutoChessVoxelWorldMap` 渲染地形升级为 stride-2 索引网格（~8,701 唯一顶点替代 204,288），三大游戏渲染器 `renderScale` 降至 `0.75`（`960×540→1280×720`，严格 16:9 零偏移），并加入 `VOXEL_PERF_WARM=1` 稳态探针。
- **Apple M1 8 核 GPU 实测对比（Round 1 冷态 `sh=1` → Round 3 冷态 / 稳态 `[VoxelPerfWarm]`）**：
  - `WorldMap(meadow)` 正常视角：`27.07–39.28 ms` → 冷态 `12.12–19.42 ms` / 稳态 **`6.05–7.15 ms`**（~18–21% GPU @ 30fps）
  - `WorldMap(meadow)` 全景（`vis=1000`）：`64.74 ms` → 冷态 `29.90 ms` / 稳态 **`10.03 ms`**（−84.5%）
  - `WorldMap(sky)`：`17.81–20.38 ms` → 冷态 `11.17–12.33 ms` / 稳态 **`4.51–6.37 ms`**
  - `CombatStage`（7 舞台）：`9.23–23.39 ms` → 冷态 `9.98–16.47 ms` / 稳态 **`5.43–10.34 ms`**（`meadowRiverside` `6.55–9.09 ms`，`skyBastionSanctum` `7.76–9.22 ms`，`meadowObsidianSanctum` `5.43–5.55 ms`）
  - `MiniGame`（全部预设与试炼塔）：`9.30–28.14 ms` → 冷态 `7.43–15.05 ms` / 稳态 **`2.52–7.63 ms`**（`arena` `2.52 ms`、`frostSanctum` `3.05 ms`、`emberSanctum` `4.21 ms`、`memory` `4.57 ms`、`boss` `4.62 ms`、`brawl` `7.11 ms`、`camp` `7.17 ms`、`race` `7.63 ms`）
  - `ArtReviewBench` 离屏全量耗时：`7.34s`（`v13`）→ `5.44s`（`v14`）→ `5.02s`（`v15`）→ **`4.34s`**（`v16`，−41%）
- **验证与产物**：`validate_xcode_project.py`（120 Swift 源码）与 `scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`GameCore` 73/73）；Mac Catalyst Release 与 `generic/platform=iOS` Release 均 `BUILD SUCCEEDED`；已刷新 `artifacts/AutoChessTest.app`、`artifacts/VoxelDemo.app`、`artifacts/ClassroomProbe-AutoChessTest.app` 与 `artifacts/ClassroomProbe-VoxelDemo.app`（严格 `codesign` 通过，`artifacts/ClassroomProbe.app` 未触碰且 `HD2D_VOXEL_SYMS=0`）；复检 `v31`/`v13`/`v16` 全部代表性截图确认零色带、零树冠裂缝、零微锐化振铃、零对齐漂移，且无残留后台 GPU 进程。**未实测边界**：尚未在可见桌面窗口或 iPad 真机上实际交互实测连续战斗 30fps/60fps 体感与双屏 `isMirror` 内存峰值。

## 植被氛围感与地形错落有致升级（紫藤/鲁冰花/繁花绿篱/垂藤/石阶 + 双层阶地 + 空岛群岛生态）（2026-12-27，基于 `16c736d` WIP，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户反馈（「植被还是过于稀疏不够氛围感，地形也是不够错落有致」），零改动 `GameCore`、`ProbeCore`、旧存档、`claude/meadowjourney-visual-refactor-kh0zpr` 与纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **2× 绘本植被与阶地新资产**（`native/ClassroomProbe/Voxel/VoxelSculptedLibrary.swift`、`VoxelArtReviewBench.swift`）：新增 `VoxelTreeKind.wisteria`（垂藤紫藤树）、`VoxelFloraKind.lupineSpires`（粉/珊瑚/薰衣草/奶油鲁冰花穗簇）、`.hedgerowMound`（绣球/玫瑰/毛茛繁花绿篱丛）、`.hangingVines`（悬崖垂藤花瀑）与 `buildStoneTerraceStairs(isSky:)`；重做 `buildLushGrassFlowerTuft(variant:)` 为 52 叶片多彩野花草垫；优化 `buildVoxelCliffBluff` 为自然起伏苔藓花顶，优化 `buildSkyWaterfallRibbon` 底缘羽化水雾渐隐云层；全部新资产已注册进审核台。
- **大地图阶地高差与林地/空岛生态**（`AutoChessVoxelWorldMap.swift`）：林地 `nodeZ` 拉开至 `0.0..6.6`，加入软量化体素阶地（`qStep=1.65`）、收紧平台坡缘（`7.8→4.3`）并加深河谷（`-1.45*wDepth-0.14`），触发 `VoxelShaders.metal` 层状岩壁着色；空岛 `nodeZ` 拉开至 `-2.6..+6.6` 并新增 14 座漂浮植被卫星小岛、全岛北向防遮挡樱/金/紫藤树与悬垂花藤（营地英雄 100% 无遮挡）；林地增至 22 座带树冠花簇的岩台 + 3 座瀑布岩峡 + `targetTrees=520` / 88 滨水 / 120 路缘花带 / 320 林下 / 280 多色草垫（修复原循环过早 `break` bug 并提高上限至 3600）。
- **7 大战斗舞台与小游戏/试炼塔错落阶地**（`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift`）：严格锁定可操作中心区 `z = 0.0`（0.00px HUD/铭牌对齐），将地形网格升至 `96×72` / `72×48` 并计算解析法线；外围构造清晰双层后方台地与侧翼高坡、加深溪流与莲池、接入瀑布岩峡与石阶梯、空岛错落卫星岛与爬升天桥（西 `+2.0`/东 `+3.0`/北 `+3.8`）；每舞台扩至 30–40 棵多高度叠层树木、中景花带与前景虚化鲁冰花/绿篱（避开英雄铭牌与踩石）；同步升级 `VoxelStorybookMetal`（`MeadowRealmPrefabs.swift`、`SceneManifest.swift`）阶地高差、石阶、瀑布与花簇密度。
- **验证与两轮审图精修**：`v27/v9/v12 → v28/v10/v13` 消除 5 项细节（秃顶岩台、飞瀑白方块底缘、空岛营地树遮挡、平坡悬垂藤绿条、前景花略近铭牌及小游戏中景空隙）；`validate_xcode_project.py`（120 Swift 源码）与 `scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`GameCore` 73/73）；Mac Catalyst Release 与 `generic/platform=iOS` Release 编译均通过，仅刷新 `artifacts/ClassroomProbe-AutoChessTest.app` 与 `artifacts/ClassroomProbe-VoxelDemo.app`（严格 `codesign` 通过，`artifacts/ClassroomProbe.app` 仍为 `VoxelSculptedLibrary` 符号数 `0`）；`VoxelStorybookMetal` 64-spp 快照（1,223,727 体素 / 5.95s）验证通过；确认无残留后台 GPU 进程。**未实测边界**：尚未在可见桌面窗口或 iPad 真机上实际交互实测 60fps 连续战斗帧率、高密度大地图拖拽手感及双屏 `isMirror` 内存峰值。

## 双端绘本微体素重构：VoxelStorybookMetal 林地标杆 + exp/voxel-3d 实时混合 GI / 64-spp 审核台光追 / 2× 地标精雕（2026-12-27，基于 `16c736d` WIP，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户要求（「两边都接：先在 VoxelStorybookMetal 里定好新画风路径追踪标杆，再同步把实时混合 GI 管线与重构资产完整接回 exp/voxel-3d 游戏本体」「实时混合体素 GI + 保留移轴」），零改动 `GameCore`、`ProbeCore`、旧存档、`claude/meadowjourney-visual-refactor-kh0zpr` 与纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **Phase 1 路径追踪标杆**（`/Users/liam/.gemini/antigravity/scratch/VoxelStorybookMetal`）：新增 `Tilt-Shift`（移轴）9 采样圆形散景虚化与顶部 `📷 移轴` 开关，新增 `SceneTheme.meadowRealm`（「林地战场」）及 10 套重构绘本预制体（`MeadowRealmPrefabs.swift`），64-spp 快照（`meadow_pt_day.png`、`meadow_pt_combat.png`、`meadow_pt_dusk.png`）与 3 个 `.vox` 往返校验全部通过。
- **Phase 2 实时混合体素 GI 引擎**（新增 `native/ClassroomProbe/Voxel/VoxelHybridGIPass.swift` 与 `VoxelHybridGIShaders.metal`，已注册进 `generate_xcode_project.py` / `project.pbxproj`）：MRT 线性 HDR G-Buffer（`gColor` `.rgba16Float`、`gNormalMat` `.rgba16Float`、`gAlbedo` `.rgba8Unorm`）→ 半分辨率 8 方向×4 步多半径 SSGI + 半球 AO + 10 步阴影遮挡 Henyey-Greenstein 体积神光 → 3 遍保边 À-Trous 小波降噪 → 间接光叠加 → 透明 HDR 通道 → ACES Filmic 色调映射与 Linear→sRGB 合成（无缝衔接 `MeadowPostProcess.Settings.voxelPainterly` 清晰移轴景深，允许 `.shaderWrite` 且保留 `HD2D` 路径零回归）；全量接入 `AutoChessVoxelWorldMap.swift`、`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift` 与 `VoxelArtReviewBench.swift`。
- **Linear HDR PBR + 16-tap 软阴影 + 琉璃护盾 + 微体素地表**（`native/ClassroomProbe/Voxel/VoxelShaders.metal`）：升级 16-tap 旋转 Vogel-disk 软阴影、8 套线性 HDR 绘本光照情绪、GGX 金属高光、树叶背光 SSS、HDR 自发光、通透琉璃晶格 Boss 护盾及 `3.0/unit` 微体素草地/错缝砂岩石砖，同时保留单目标旧版入口兼容 `VoxelSpriteBaker` 与 `VoxelLabRenderer`。
- **美术审核台 Sparse-Brick 64-spp 光追精渲模式**（新增 `VoxelBenchPathTracer.swift` 与 `VoxelBenchPathTracer.metal`）：Z-up `128×128×96` 稀疏砖块路径追踪器（收敛后自动 0% GPU 休眠），审核台新增 `✨ 光追精渲` 切换与离屏校验页 `12_sheet_pathtraced_showcase.png`。
- **2× 地标建筑与明快绘本色板升级**（`VoxelModel.swift`、`VoxelSculptedLibrary.swift`、`VoxelPainterlyCreatures.swift`）：收轻过度灰化的 `harmonizeStorybookHex` 与 `applyPainterlySurfaceShading`，升级 5 座核心地标/桥梁至 **`2×` 微体素（`voxelScale: 0.50`）**（皇家条纹营地帐篷、花窗常春藤守望箭塔、孔雀青圆顶神龛亭、花箱翡翠瓦奖励小屋、鎏金灯柱木拱桥），并提亮树冠与史莱姆/菇灵色带。
- **验证与产物**：`validate_xcode_project.py`（120 Swift 源码）与 `scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`GameCore` 73/73）；Mac Catalyst Release 与 `generic/platform=iOS` Release 编译全通过，仅刷新 `artifacts/ClassroomProbe-AutoChessTest.app` 与 `artifacts/ClassroomProbe-VoxelDemo.app`（严格 `codesign` 通过，纯净 HD2D `artifacts/ClassroomProbe.app` 仍为 `VoxelSculptedLibrary` 符号数 `0`）；两轮离屏审图（`v25→v26`、`v7→v8`、`v10→v11`）完成白天曝光收敛、铺石砖缝与光追底座调暗精修，逐张复核 `01`/`02`/`04`/`05`/`08`/`12` 及 `03_sheet_landmarks.png`、`02_minigame_camp_defense.png` 确认画风通透温暖、移轴清晰、无过曝泛白。**未实测边界**：尚未在可见桌面窗口或 iPad 真机上实际交互实测 60fps 连续战斗多角色帧率、审核台交互切换光追模式及双屏 `isMirror` 内存峰值。

## Iryliaworks 绘本微体素全画风重构（22 怪 + 英雄 + 古树花海 + 光影地貌，保留清晰轴移）（2026-12-26，基于 `16c736d`，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户反馈（「a路线，同时也要保持轴移的画面感」「还是不行，怪物整体的观感太儿童画了，再给你参考一下这个」「你需要重构整个画风，和我发你的东西对齐」），对照两张 `iryliaworks` 参考图（`FERMATA` 玫瑰花窗庭院与天鹅船/釉蓝海浪/苔藓古树/粉紫花海），零改动 `GameCore`、旧存档、`claude/meadowjourney-visual-refactor-kh0zpr`（当前 `c9ff9bc`）与纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **绘本级微体素着色引擎与贪婪合并优化**（`native/ClassroomProbe/Voxel/VoxelModel.swift`）：新增 `VoxelMaterial.metal`/`crystal`、`carveEllipsoid`、`fillSpireBlade`、AO/骨骼安全 `Greedy Meshing`、多段平滑 `fillSweptCurve`（Catmull-Rom S 曲线）、叠层羽翼/肋膜 `fillFeatheredWing`、5–7 阶矿物/天鹅绒/瓷器色带 `PainterlyRamp`、`harmonizeStorybookHex`、3D 笔触噪声 `valueNoise3D` 以及单遍法线与空腔 AO 烘焙器 `applyPainterlySurfaceShading`（8 阶 RGB 量化，保留 `bone`/`material` 不变）。
- **全 22 种怪物与 Boss 微体素雕塑级重做**（新增 `native/ClassroomProbe/Voxel/VoxelPainterlyCreatures.swift`，已注册进 `generate_xcode_project.py` / `project.pbxproj`；`VoxelSculptedLibrary.buildSculptedCreature` 路由至此并带线程安全静态缓存）：8 大 Boss 升级至 **`3.2×`**（`voxelScale: 0.3125`），14 小怪升级至 **`4.0×`**（`voxelScale: 0.25`），精准对齐 `Mode 3/4/7/10/11/12/13` 全部骨骼枢轴与 `-Y` 刀刃朝向；彻底移除发光 LED 方块眼与儿童画高饱和原色，重塑为瓷蓝金冠天鹅颈 `frostPhoenix`、星盘黄铜月牙 `eclipseBehemoth`、S 颈仿瓷赭铜肋膜 `ruinDragon`、云冠苔藓古树精 `thornTreant`、紫晶海蓝石像 `crystalGolem`、玫瑰花冠藤蔓妖 `brambleSprite`、釉蓝海玻璃露珠精灵 `slime`、瓷釉珊瑚泡泡蟹 `bubbleCrab`、褶皱粉棕伞菇王 `mushroomKing`/`hopShroom` 等全 22 物种。
- **英雄、古树、花海、地标与光影全线对齐**（`VoxelSculptedLibrary.swift`、`VoxelShaders.metal`、`MeadowPostProcess.swift`、`AutoChessVoxelWorldMap.swift`、`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift`、`VoxelArtReviewBench.swift`）：英雄升级 **`3×`** 绘本微雕人偶（古典鸢盾、柔和瓷肌、复古黄铜与低饱和丝绒队服）；树木升级 **`2×`** 苔藓扭曲古树与柔雾云冠（`voxelScale: 0.50`）；花簇 `tuft:0..5` 升级高茎飞燕草/紫罗兰/玫瑰花海并柔化 `tuft:5` 为非发光翡翠苔草；地标/桥/拱门/火山斗兽场全线转向低饱和矿物陶土、青铜、鼠尾草绿与暖米灰石；柔化体素接缝（`0.010/0.014`）、启用柔和包裹漫反射（`0.22`/`0.42`）与 `voxelLightingMood` 8 套绘本光影（含天空 `8.0`、极寒 `4.0` 防过曝调校与 `Style 2` 稀疏极细裂纹）；`MeadowPostProcess.Settings.voxelPainterly` 按场景动态设定 `bloomThreshold`（`0.62–0.80`）并保持清晰轴移景深（`sCurve: 0.18`、`saturation: 1.02`、`clearHalfBand: 0.20–0.21`）。
- **多轮视觉审图与验证**：`v6/v21 → v7/v22` 修复天空/极寒过曝、暗黑圣殿霓虹蛛网裂纹与斗兽场橙斑；`v8/v23`（8s / 15s）完成全画风重塑初审；`v9/v24` 微修史莱姆海玻璃深度、晶核魔像紫晶饱和度、魔龙额头顶光烘焙、霜凰翼展、古树精鹿角外扩及英雄鸢盾廓形。`validate_xcode_project.py`（118 Swift 源码）与 `scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`GameCore` 73/73）；直接 `xcodebuild` Mac Catalyst Release 构建成功并仅刷新 `artifacts/ClassroomProbe-AutoChessTest.app` 与 `artifacts/ClassroomProbe-VoxelDemo.app`（严格 `codesign` 通过，纯净 HD2D `artifacts/ClassroomProbe.app` 仍为 `VoxelSculptedLibrary` 符号数 `0`）；已在隔离 `HOME=/tmp/art-review-bench-live-home` 后台重启美术审核台。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上实际交互实测 60fps 连续战斗多角色动画流畅度、高密度场景双屏 `isMirror` 帧率及内存峰值。

## 答题速度顺序（首答加分加资源 / 共答统一归类）与报告去年度命名（2026-12-23，基于 `305802f`，已同步正式分枝，未改版本号、未存档）

响应用户要求（「点按学生或者输入的顺序是他们整体来说答题的快慢速度的体现，尤其是第一名答对学生要多给积分资源和在学习报告里面体现出来，标出这个学生第一个答出的问题有哪些，并在后面标记出次数，其余答对但不是第一的或者说按了全选进行选择的，统一归纳为跟答以及齐答的分类，不要搞成两类了；学习报告的输出格式换成故事名称+答题报告加日期，不要加上年份」）：
- **统一两类名称**：独立最先答对记为 **`首答`**（`QuizResponseKind.first`）；其余答对及通过「全选 / 全班对 / 全员对 / 都对」批量选中的正确答案统一归入单一分类 **`共答`**（`QuizResponseKind.together`），不拆成两类。
- **底层模型、向后兼容与额外奖励**（`Quiz.swift`、`QuizBank.swift`、`QuizReport.swift`、`AutoChessModels.swift`、`AutoChessEngine.swift`）：`QuizAttempt` 新增可选字段 `responseKind` / `responseOrder`，`QuizRecord` 新增可选 `bonusCoins` / `bonusPoints`，`QuizRewards` 定义首答额外奖励 **`+5 金币、+1 积分`**（`firstCorrectBonusCoins` / `firstCorrectBonusPoints`）；`editQuizRecord` 改错时清空速度分类；旧存档 `shared == true` 的正确记录在报告中统一归为 `共答`（不虚构 `首答`）。自走棋 `AutoChessFirstCorrectBonus` 额外奖励 **`+1 积分、+1⚡ 充能、+1 经验`**，`AutoChessHero` 新增可选 `firstCorrectCount` / `firstCorrectPrompts`，并修正 `resolveShieldQuiz` 此前在批量「全员对」时把首答加分错发给 1 号座的问题。
- **全部答题面板按点按/输入顺序实时标记**（`ClassroomQuiz.swift`、`MeadowTeacherCoordinator.swift`、`AutoChessCoordinator.swift`、`AutoChessStageView.swift`、`ClassroomQuizRecords.swift`）：覆盖 `ClassChoiceGrid`、`ClassFlashcardGrid`、多空/阅读 `QuizPlayerChips`、全班闪卡 `PracticePanel` 及自走棋 `AutoChessQuizDock`（含鼠标点选与 `1–7`/`A–H`/`D`/`C` 键盘输入），实时显示 **`首答`**（橙金）/ **`共答`**（青蓝）角标并在底栏预告首位奖励。
- **学习报告、完整报告与导出命名**（`QuizReport.swift`、`QuizReportView.swift`）：总览表增加 **`首答`** / **`共答`** 列与图例；个人报告页与家长版 `StudentReportPage` 均展示 `首答` / `共答` 统计、独立 **`第一个答出的题目` / `首答题目`** 板块（每题后附 `×次数`，如 `apple ×2`，按频次降序并纳入分页高度预算）；作答记录与「修改作答」标签带 `·首答` / `·共答`；`QuizReportExport.baseName` 统一输出 **`<故事名称>-答题报告-<M月d日>`**（不含年份，`QuizReportPageView.dateRange()` 同步去除年份）。
- **验证与产物**：新增 `QuizTests.testFirstCorrectBonusAndUnifiedTogetherClassificationInReport` 与 `AutoChessTests.testFirstCorrectBonusAwardsOnlyToRankedFirstAndDecodesLegacyHero`；`scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`MeadowWorldSupportTests` 326/326、`MeadowBattleSupportTests` 110/110、`ClassroomGameCoreTests` 73/73）；`xcodebuild` Mac Catalyst Release 构建成功并仅刷新 `artifacts/ClassroomProbe-AutoChessTest.app` 与 `artifacts/ClassroomProbe-VoxelDemo.app`（均通过 `codesign --verify --deep --strict`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上实际点击连续多轮抢答/全选、目视复核 PDF 排版与导出文件名。

## 英雄全刚性骨骼消除变形 + 全武器刀刃朝前(-Y)修正 + 13 套分武器攻击动作模组（2026-12-23，基于 `b2c3043`，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户反馈（「英雄人物的动作模组也有方块变形的情况，有些怪物武器刃的方向不对，根据武器种类不同为人形怪物和英雄设计不同的攻击动作模组」），零改动 `GameCore`、`claude/meadowjourney-visual-refactor-kh0zpr`（保持 `897dbe6`）与纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **英雄 100% 刚性骨骼与零方块变形**（`native/ClassroomProbe/Voxel/VoxelSculptedLibrary.swift`、`native/ClassroomProbe/Voxel/VoxelShaders.metal`）：`buildSculptedHero` 全量接入 `withBone`（`leftLeg`/`rightLeg`/`torso`/`cape`/`leftArm`/`rightArm`/`head`）；移除 `Mode 2` 旧坐标切片与 `upperW` 纵向拉伸，全部动作（待机/移动/攻击/受击/欢呼/倒地）改为刚性层级旋转（零方块变扁、斜切或拉长）。
- **全部武器刃面朝向修正（Y-Z 纵向挥砍面、锋刃朝前 `-Y`）**（`native/ClassroomProbe/Voxel/VoxelSculptedLibrary.swift`）：统一修正英雄（骑士长剑、圣骑士阔身圣剑、游侠反曲弓与箭矢）、`runeKnight`（符文大剑）、`goblinWarlord`（双刃战斧前后钢刃）、`eclipseBehemoth`（虚空裂隙巨刃 `riftEdge`）以及 `acornBandit`（主手弯刀 + 新增副手格挡匕首），全部垂直对齐于 Y-Z 挥砍平面且主刃朝向 `-Y`；同时升级 `paladin` 镶金塔盾。
- **按武器种类设计 13 套独立攻击动作模组**（`VoxelShaders.metal`、`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift`、`VoxelSpriteBaker.swift`、`VoxelArtReviewBench.swift`）：通过 `animParams.y`（`speed`）精确路由，并修正直立武器（`+Z`）蓄力旋转角方向与三段式相位曲线（对齐 `0.22` 蓄力 / `0.40` 击发 / `0.56` 收势，避免武器向后翻转倒置及躯干过度前倾）——**英雄 `Mode 2`（4 套）**：法师举杖施法浮空（`8.5`）、圣骑士塔盾冲撞+双手圣剑下劈（`9.8`）、骑士对角斜斩+盾牌格挡（`11.0`）、游侠侧身拉弓平射（`12.5`）；**人形怪 `Mode 11`（5 套）**：石像守卫双拳砸地（`6.2`）、哥布林萨满图腾法杖施法（`7.4`）、符文铠甲兵盾防重剑劈砍（`9.0`）、橡果盗贼鼠双匕交叉快斩（`11.2`）、哥布林弓手侧身平射（`12.2`）；**重型 Boss `Mode 3`（4 套）**：千年古树精/晶核魔像双臂高举砸地（`1.8`/`1.9`）、蚀星古巨像/洞穴巨魔举过头顶垂直重劈（`2.1`/`2.3`）、哥布林战酋宽幅战斧横扫+掷弹（`2.8`）、巨冠菇王权杖施法震击（`3.2`）；在 `VoxelArtReviewBenchAudit` 新增 **`10_sheet_weapon_attack_styles.png`**（全部 4 英雄 + 9 种持械怪/Boss 的蓄力/击发/收势三态核验）。
- **验证与产物**：`validate_xcode_project.py`（117 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）全绿；**未运行 `scripts/local-build.sh mac`**，直接通过 `xcodebuild` 构建并仅刷新 `artifacts/ClassroomProbe-AutoChessTest.app` 与 `artifacts/ClassroomProbe-VoxelDemo.app`（均通过 `codesign --verify --deep --strict`），校验纯净 HD2D `artifacts/ClassroomProbe.app` 仍为 `VoxelSculptedLibrary` 符号数 `0`；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `v4→v5` `-artReviewBenchAudit`，在 `v4` 发现直立武器蓄力向后倒置与相位偏移问题，于 `v5` 修复后逐帧复检 `01`/`02`/`09`/`10`，确认全部武器刃面朝前、英雄与怪物零方块变形且 13 套动作模组辨识度鲜明；已在隔离 `HOME=/tmp/art-review-bench-live-home` 后台重启 `artifacts/ClassroomProbe-VoxelDemo.app -artReviewBench`。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上实际交互实测 60fps 连续战斗多角色挥砍流畅度、小游戏全流程与双屏 `isMirror` 帧率/内存峰值。

## 22 种怪物/Boss 刚性骨骼多部位动作重构 + 4 足遗迹魔龙 + 去玩具感暗黑精雕（2026-12-22，基于 `78629dc`，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户反馈（「怪物的各种动作没有充分利用肢体部位，全是整体弯曲，还有死亡骑士和带翅膀的怪物都会出现一些方块运动时变扁的情况，魔龙要四条腿，整体的怪物还需要再打磨一轮变酷一点，现在玩具感有点重」），零改动 `GameCore`、`claude/meadowjourney-visual-refactor-kh0zpr`（保持 `897dbe6`）与纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **刚性逐体素骨骼系统**（`native/ClassroomProbe/Voxel/VoxelModel.swift`）：新增 `VoxelBone` 枚举（`root`/`torso`/`head`/`jaw`/`leftArm`/`rightArm`/`leftLeg`/`rightLeg`/`hindLeft`/`hindRight`/`leftWing`/`rightWing`/`tail`/`cape`/`crest`）、`VoxelCell.bone` 与 `VoxelGrid.withBone(_:_:)`；`VoxelMesher.mesh` 跨骨骼保留密封接缝面且角 AO 仅统计同骨骼体素（防止肢体/双翼/下颚旋转时出现黑缝），并将骨骼 ID 编码至 `uvExtra.z`（静态网格零额外开销）。
- **GPU 刚性层级动画（零方块压扁/斜切）**（`native/ClassroomProbe/Voxel/VoxelShaders.metal`）：重构 `voxelApplyLocalMotion` 同步旋转位置与法线（`voxelRigRotX/Y/Z`），彻底移除跨体素空间渐变弯曲，解决符文/死亡骑士剑盾及全部带翼怪运动时方块变扁问题；重做/新增 6 套刚性骨骼模式——`Mode 3`（重型双足 Boss：独立双腿踏步、右臂武器高举重劈、左臂副手协同、头部咆哮、披风翻涌与腰部扭转）、`Mode 4`（四足掠食者：对角奔跑、前扑撕咬、独立下颚张合与甩尾）、`Mode 10`（**4 足双翼遗迹魔龙**：四腿对角潜行+前爪挥击抬身、双翼 100% 刚性扇动、独立下颚张口喷火、长尾甩鞭）、`Mode 11`（双足战士/法师/盗贼：刚性剑盾/法杖/长弓挥击格挡）、`Mode 12`（新增，冰晶霜凰/影翼夜枭/毒刺大黄蜂：刚性振翅、利爪前扑与毒刺腹针前弯刺击）、`Mode 13`（新增，溪畔泡泡蟹/荆棘藤蔓妖：独立双螯夹击/藤鞭抽打与六足/三根交替行进）。
- **全物种暗黑奇幻去玩具感重塑与 4 足魔龙**（`native/ClassroomProbe/Voxel/VoxelSculptedLibrary.swift`）：全量 22 种怪物/Boss 接入 `withBone` 绑定并压深金属/玄武岩/暗甲/树皮材质对比度；重塑 **4 足遗迹魔龙**（`56×54×50`，黑曜赤鳞+熔岩翼膜裂纹+弯角+独立喷火下颚+四爪稳固着地）、**符文/死亡骑士**（`30×28×36`，黑铁尖角冠盔+冰蓝符文胸甲/大剑/鸢盾+残破披风）、**蚀星古巨像**（新增虚空裂隙巨斧）、**捣蛋史莱姆/蹦跳菇灵**（移除腮红/微笑等萌系元素，改为晶核尖刺战斗史莱姆与荧光绿菌褶凶猛菇灵）。
- **动态权重接入与审核台扩展**（`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift`、`VoxelArtReviewBench.swift`）：全战斗/小游戏舞台为 `Mode 3/4/10/11/12/13` 传入动态 `moveIntensity`；审核台转台支持全刚性模式姿态切换、修复 `08_bench_ui_layout.png` 静态审图 `auditPreviewImage` 撑宽侧栏问题，并新增 `09_sheet_articulation_poses.png` 校验表（8 种代表怪物 待机/移动/攻击 三态并排检查）。
- **验证与产物**：`validate_xcode_project.py`（117 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）全绿；**未运行 `scripts/local-build.sh mac`**，直接通过 `xcodebuild` 构建并仅刷新 `artifacts/ClassroomProbe-AutoChessTest.app` 与 `artifacts/ClassroomProbe-VoxelDemo.app`（均通过 `codesign --verify --deep --strict`），校验纯净 HD2D `artifacts/ClassroomProbe.app` 仍为 `VoxelSculptedLibrary` 符号数 `0`；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `-artReviewBenchAudit /tmp/art-review-bench-audit-v3` 与 `-autoChessVisualReview /tmp/autochess-voxel-audit-v20`，逐帧复检 `01`/`07`/`08`/`09` 与战斗 `04`/`08`/`12`/`20`，确认 4 足魔龙稳健威猛、全带翼怪与符文骑士零方块压扁变形、各部位动作鲜明且 `08_bench_ui_layout.png` 侧栏零裁切。已在隔离 `HOME=/tmp/art-review-bench-live-home` 后台启动 `artifacts/ClassroomProbe-VoxelDemo.app -artReviewBench`。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上实际交互实测 60fps 连续战斗/转台多肢体动画流畅度、小游戏全流程与双屏 `isMirror` 帧率/内存峰值。

## 3D 体素美术审核台（167 项全资产 + 23 套实时舞台）（2026-12-21，基于 `7eb8b1b`，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户要求（「出一个审核台，方便我查看所有美术资源」），零改动 `GameCore`、`claude/meadowjourney-visual-refactor-kh0zpr`（保持 `897dbe6`）与纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **新建统一 3D 体素美术审核台**（新增 `native/ClassroomProbe/Voxel/VoxelArtReviewBench.swift`，已注册进 `native/tools/generate_xcode_project.py` / `project.pbxproj`）：完整收录 **7 大类 167 项真实 3D 美术资产**——怪物/Boss（22 全物种）、英雄职业（4 职业×1★–4★/6 配色）、场景舞台（7 自走棋 + 6 小游戏 + 10 试炼之塔生物群系共 23 套，复用 `AutoChessCombatStageController` / `MiniGameVoxelStageController` 实时渲染，支持「含演示角色 / 纯空场地」切换）、地标建筑（32）、树木植被与生态动物（27）、战斗道具/小游戏强化物（28）、3D 装备图标/UI 徽章/特效（31）；内置 60fps 纯 Metal 转台检视器 `VoxelArtTurntableRenderer`（复用 `VoxelShaders.metal` + `MeadowPostProcess` + 2048 阴影，自动包围盒居中取景、展示底座、Boss 护盾预览、7 套光照情绪、6 种动画姿态、360° 拖拽/缩放/视角预设、阴影/AO/倒角/移轴开关）、异步缩略图缓存、`精检 3D` / `总览画廊` 双模式、中英标签搜索及 `.vox 导入` 快捷入口。
- **多入口接入**：教师主页与设置菜单新增「美术审核台」按钮（`MeadowTeacherDashboard.swift`）、自走棋战斗工具栏新增「审核台」按钮（`AutoChessStageView.swift`）、协调器新增 `openArtReviewBench(initialCategory:)`（`MeadowTeacherCoordinator.swift`），并在 `App.swift` 接入 `-artReviewBench` 直启独立审核台与 `-artReviewBenchAudit <dir>` 离屏审图。
- **验证与产物**：`validate_xcode_project.py`（117 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）全绿；**未运行 `scripts/local-build.sh mac`**，直接通过 `xcodebuild` 增量构建并仅刷新 `artifacts/ClassroomProbe-AutoChessTest.app` 与 `artifacts/ClassroomProbe-VoxelDemo.app`（均通过 `codesign --verify --deep --strict`），校验纯净 HD2D `artifacts/ClassroomProbe.app` 仍为 `VoxelSculptedLibrary` 符号数 `0`；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `v1→v2` `-artReviewBenchAudit`，`v2` 优化了 Boss 护盾紧贴比例（`radius/20.5`）、飞行生态去底座、英雄攻击定格帧 `0.24`、怪物图鉴统一亮光棚拍及 `08_bench_ui_layout.png` 静态侧栏/分类栏预览，复检 `v1`/`v2` 全部 8 张审图（`01`–`08`）确认资产齐全、比例自然、舞台光影鲜明；注：`08_bench_ui_layout.png` 因静态 `auditPreviewImage` `scaledToFill` 固有宽度导致侧栏最左缘约 30pt 裁切（运行时 `MTKView` 可自由压缩不受影响）。已在隔离 `HOME=/tmp/art-review-bench-live-home` 后台启动 `artifacts/ClassroomProbe-VoxelDemo.app -artReviewBench`。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上实际交互实测 360° 拖拽/缩放手感、60fps 连续切场景内存峰值及 `.vox` 实时覆盖联动。

## 战斗场地去圆台化重构 + 全角色/怪物/Boss 真 360° 锁定目标动态朝向（2026-12-21，基于 `ab8dccd`，仅面向 `exp/voxel-3d`，未改版本号、未存档）

响应用户反馈（「场地不要拘束于竞技圆台这种形式，角色怪物的朝向要随锁定目标变动」），零改动 `GameCore`、`claude/meadowjourney-visual-refactor-kh0zpr`（保持 `897dbe6`）与纯净 HD2D 版 `artifacts/ClassroomProbe.app`：
- **着色器地面风格解耦**（`native/ClassroomProbe/Voxel/VoxelShaders.metal`）：移除无条件绘制的椭圆角斗场石环与放射线，改由 `tu.bossPoints[2].x` 驱动 4 种地面模式——`0`（开放林地/乡野古道/浮空群岛，零圆环）、`1`（方形石砌庭院/神殿露台/要塞前庭/白玉方庭，直边嵌线）、`2`（黑曜长阶+分叉发光裂隙，随 `frame.skyHorizon.w` 光照情绪自适应为熔岩橙/月夜与星穹紫/翡翠绿）、`3`（仅显式保留给 PvP 竞技台 `arenaTournament` 与试炼之塔 `sunlitArena`）。
- **7 套自走棋非圆台实景重构与小游戏/试炼之塔去圆台化**（`native/ClassroomProbe/Voxel/AutoChessVoxelCombatStage.swift`、`native/ClassroomProbe/Voxel/MiniGameVoxelStage.swift`）：`AutoChessVoxelCombatStage` 预载木栅栏 `campPalisade` 与石阶 `campPlinth`，重构全部 7 套场景——`meadowRiverside`（林间溪畔与 S 型乡间土石路+木桥+木栅营地）、`meadowAutumnOutpost`（秋枫古道+折角木栅哨站与瞭望塔）、`meadowBlossomShrine`（方形樱花庭院+荷花池+石灯柱）、`meadowHighlandTower`（高地直墙双塔要塞前庭）、`meadowObsidianSanctum`（直道黑曜裂谷神殿长阶）、`skyCelestialDais`（非对称浮空群岛+白玉十字长廊）、`skyBastionSanctum`（白玉方庭苍穹堡垒）；同步改造小游戏与试炼之塔 10 层（营地保卫横贯土路、嘉年华直道赛道、记忆庭院方台、圣殿裂隙长阶、林间弯道），仅保留 `arenaTournament` 与 `sunlitArena` 圆台。
- **真 360° 锁定目标动态朝向与二维扑击**（`AutoChessBattleChoreographer.swift`、`AutoChessStageView.swift`、`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift`、`MonsterBrawlViews.swift`）：在编排器为 `AutoChessMobActor` 新增 `lockedUnitID` 与 `mobTargetPos`，将 `unitTargetPos`/`mobTargetPos`/`bossFocusPos` 统一改为真实地面脚底坐标（修复胸高 `y-34`/`y-72` 投影偏移），近战/远程单位与小怪每帧锁定目标更新朝向，Boss 随周围攻击者平滑轮换焦点（每 ~2.2s 或受近战击中）；`computeCombatYaw` 移除夹角钳制与权重稀释，实现全 360° 世界空间 `atan2` 对准，近战与 Boss 扑击升级为二维定向突进，并将 `smoothActor` 转向响应收紧至 `13.5`；小游戏/大乱斗接入 `targetScreenPos`/`yawAngle` 与 `smoothedYaws` 平滑 360° 追踪（大乱斗三方混战互锁对视）。
- **验证与产物**：`validate_xcode_project.py`（116 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）全绿；**未运行 `scripts/local-build.sh mac`**，直接通过 `xcodebuild` 增量构建并仅刷新 `artifacts/ClassroomProbe-AutoChessTest.app` 与 `artifacts/ClassroomProbe-VoxelDemo.app`（均通过 `codesign --verify --deep --strict`），校验纯净 HD2D `artifacts/ClassroomProbe.app` 仍为 `VoxelSculptedLibrary` 符号数 `0`；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `v18→v19` `-autoChessVisualReview` 与 `v5→v6` `-miniGameVisualReview`，复检 `v18` `04`/`05`/`06`/`07`/`08`/`10`/`11`/`12`/`14`/`15`、`v19` `08` 及 `v5`/`v6` `01`/`02`/`03`/`04`/`05`/`06`/`08`/`10`/`12`，确认 7 套场地与小游戏非圆台风貌鲜明、裂隙色温契合光照情绪且全角色/怪物/Boss 朝向自然精准；已在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（PID `45482`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上实际交互实测全 360° 快速转身手感、60fps 团战及双屏 `isMirror` 帧率/内存峰值。

## 主分支无损恢复与 `exp/voxel-3d` 隔离 + 全部 22 种怪物/Boss 有机 2× 微体素精雕重塑（2026-12-20，基于 `4155ba9`，未改版本号、未存档）

响应用户反馈（「你把我要常用的主分支改了干嘛，只动实验分枝啊」「而且怪物观感不好尤其是异形怪物，太局限于方块造型」），零改动 `GameCore` 与旧存档：
- **分支无损恢复与隔离**：新建并推送实验分支 `exp/voxel-3d`（保留全部 13 个 3D 体素提交至 `4155ba9`），将常用分支 `claude/meadowjourney-visual-refactor-kh0zpr`（本地与远端 `--force-with-lease`）无损回退至体素改动前的 `897dbe6`；后续所有 3D 体素提交与推送**仅**面向 `exp/voxel-3d`，不再改动 `claude/meadowjourney-visual-refactor-kh0zpr`。
- **有机 3D 雕塑原语**（`native/ClassroomProbe/Voxel/VoxelModel.swift`）：在 `VoxelGrid` 新增 4 个紧凑包围盒光栅化原语——`fillCapsule`（渐变锥形胶囊）、`fillBezierTube`（二次贝塞尔曲线管状体）、`fillRotatedEllipsoid`（三轴旋转椭球）与 `fillTrianglePlate`（薄片三角翼膜/斧刃/盾面），打破纯 `fillBox` 方块轮廓限制。
- **全部 22 种怪物/Boss 升级为 2× 微体素有机精雕**（`native/ClassroomProbe/Voxel/VoxelSculptedLibrary.swift`、`native/ClassroomProbe/Voxel/VoxelShaders.metal`）：网格分辨率翻倍（Boss `44×38×48` / `52×44×48`、小怪 `24..34`）并配合 `voxelScale: 0.50` 保持局部坐标与着色器枢轴零偏差（体积细节提升 8×）；重点重塑全部异形与非人生物——`ruinDragon`（S 型龙颈/张口吐火/弯角/指骨翼膜+爪/长棘尾）、`frostPhoenix`（天鹅弧颈/冰冠翎/扇形层叠晶羽双翼/三股冰尾羽）、`bubbleCrab`（圆穹扇贝壳/6 条拱形蟹腿/弯月双螯/半透肥皂泡）、`stingWasp`（蜂腰弯腹/绿毒刺/触角/半透斜掠双翼）、`shadowOwl`（圆润羽胸/耳簇/弯喙/弧形层叠翼）、`brambleSprite`（三股盘绕藤根/荆棘冠/多瓣玫瑰花苞）、`emberLizard`（低伏蜥躯/熔岩背刺/火焰S尾）、`wolf` & `frostAlphaWolf`（修长犬系比例/尖吻/冰晶辐射鬃毛与獠牙）、`crystalGolem`（圆凿玄武岩体+28°–52° 斜向紫青晶簇）、`caveTroll`（驼背绿躯/下颚弯獠牙/铁钉树干棒）、`thornTreant`（扭曲树根/多簇有机树冠）、`mushroomKing`（波纹伞褶巨冠/歪斜金冠/披风）、`hopShroom` & `slime`（水滴果冻光泽内核），并同步升级 7 种人形/半人形怪；`creatureProfile` 调整 `stingWasp`/`shadowOwl` 翼根铰链至 `2.2`/`2.5`。
- **修复 Mode 3 大型 Boss 挥臂切裂并平滑蒙皮**（`native/ClassroomProbe/Voxel/VoxelShaders.metal`）：针对 `v15` 审图中 `caveTroll`/`thornTreant` 因硬边界 `abs(p.x) > 5.8 && p.z < 18.5` 导致肩部与木棒顶部撕裂、`v16` 局部扭曲仍会拉歪树冠的问题，在 Mode 3 移除肩部局部切片旋转，改为整体上半身后仰蓄力→扑身砸地（保持雕塑刚劲完整），并在 Mode 10/11 引入平滑过渡权重；同时在 `v16` 提亮了 `crystalGolem`/`frostAlphaWolf`/`shadowOwl`/`acornBandit`/`brambleSprite`/`ruinDragon` 暗部对比度。
- **验证与测试副本**：`validate_xcode_project.py`（116 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `v15→v16→v17` `-autoChessVisualReview` 与 `v4` `-miniGameVisualReview`，复检 `20_bestiary_all_22_monsters.png` 及 `04`/`05`/`06`/`08`/`10`/`12`/`14`/`15` 确认 22 种生物曲线自然、色彩清晰且 Mode 3 大型 Boss 零撕裂；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（PID `10837`，同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见 Mac 桌面窗口或真机 iPad 上实际交互实测 2× 微体素网格（8× 细节体素）在连续 60fps 团战、7 款小游戏/试炼之塔及双屏 `isMirror` 下的帧率、启动耗时与内存峰值，亦未在 `v17` 之后重跑 `-miniGameVisualReview`（`v17` 仅调整 `VoxelShaders.metal` Mode 3 动画）。

## 全部 22 种怪物/Boss 专属 3D 体素精雕补齐、阵型拉开防重叠与统一 3D 头顶血条（2026-12-20，基于 `1cd3248`，未改版本号、未存档）

响应用户反馈（「人物站位分开点，血条统一放在头上怪物形象确实要和名称相匹配，无论boss还是小怪，检查一下是否有缺失，如有就补上」），零改动 `GameCore` 与旧存档：
- **全物种 3D 体素排查与 11+ 套新精雕补齐**（`VoxelSculptedLibrary.swift`、`AutoChessVoxelCombatStage.swift`、`MiniGameVoxelStage.swift`、`VoxelSpriteBaker.swift`、`AutoChessStageView.swift`）：核查 `GameCore` / `AutoChessModels` / `MiniGameModel.monsterName` 全部 **22 种**怪物与 Boss，新增统一 `VoxelCreatureProfile`（驱动动画模式/速度/朝向 `+Y`/`-Y`/头顶高度与大小缩放自适应）；补齐此前误用替代/史莱姆兜底的全部物种专属精雕——`acornBandit`（橡果盗贼鼠：橡果帽+眼罩+匕首+蓬松尾）、`bubbleCrab`（溪畔泡泡蟹：珊瑚壳+6 蟹脚+双螯+悬浮半透泡泡）、`brambleSprite`（荆棘藤蔓妖：藤蔓棘冠+红花苞）、`goblinShaman`（哥布林萨满：紫袍+骨羽头饰+紫晶法杖）、`emberLizard`（灰烬火蜥蜴：熔岩背刺+火焰尾）、`runeKnight`（符文铠甲兵：符文板甲+巨盾+符文剑）、`crystalGolem`（晶核魔像：紫晶/青晶双肩矿簇+玄武岩身）、`frostAlphaWolf`（暗霜狼王：冰晶鬃毛+獠牙+冰蓝眼）、`mushroomKing`（巨冠菇王：红白大伞帽+金冠+披风）、`caveTroll`（洞穴巨魔：橄榄绿巨躯+獠牙+铁钉狼牙棒）、`goblinWarlord`（哥布林战酋：角盔尖耳+巨斧+引信炸弹）、`frostPhoenix`（冰晶霜凰：冰晶双翼+金喙羽冠+冰尾羽），并强化其余 10 种原有造型；`AutoChessVoxelCombatStage` / `MiniGameVoxelStage` / `VoxelSpriteBaker` 全量接入 `creatureProfile`。
- **人物阵型拉开与软排斥防重叠**（`AutoChessBattleChoreographer.swift`）：扩宽战场纵深（单人 `(384,564)→(344,598)`、2/3 队 `(392,566)→(354,590)`），增大前后排横向错位与行带偏移（`staggerAmp` 单人 `38→54`、2 队 `24→32`、3 队 `18→20`），扩大近战围攻 Boss 半径与扇形散布（`bossRadius` `90→126` / `112→146` / `72→90` / `54→66`，`bossSpreadY` `76→124`）及小怪接触间距，并在 `tickStandardLanes` / `tickShowdownBrawl` / `snapUnitsToEngineForAudit` 接入 2 轮椭圆软排斥（`separateLaneUnits`），避免英雄/随从/名牌堆叠。
- **统一全部角色 3D 头顶血条**（`AutoChessStageView.swift`）：英雄（绿/橙血条+青色护盾+状态徽章）、随从（常驻薄荷绿/橙血条+状态/皇冠）、小怪（橙血条+空降标）及 Boss（`答题破盾`+血条）全部经 `camera.projectLogical(..., worldZ: headZ)` 统一锚定于真实 3D 头顶（Boss 随进场坠落同步移动并限制 `y ≥ 124` 不遮挡顶栏），英雄与随从精简名牌移至脚下。
- **验证与测试副本**：`validate_xcode_project.py`（116 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；在 `-autoChessVisualReview` 新增 6×4 全物种图鉴页 `20_bestiary_all_22_monsters.png`，隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `v13→v14` 审图，确认 22 种怪物/Boss 形象与名称 100% 吻合（含 `06` 洞穴巨魔、`04`/`05`/`08`/`10`/`11`/`12`/`14`/`15` 站位舒展），并于 `v14` 收紧头顶血条贴合高度（`headZ` 微调 `-1.5` 体素、偏移 `-12/-10 → -6/-5`）；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（PID `34730`，同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上实际交互实测 7 款小游戏/试炼之塔/经典模式中全部新补齐 11+ 种怪物的动态动画、高密度 6 英雄+多随从团战排斥手感及双屏 `isMirror` 帧率/内存峰值。

## 自走棋 3D 战斗表现力大升级：动态 3/4 目标追踪转身、60fps 平滑位移、三段式职业重击/施法、全套 3D 战斗特效与动态电影镜头（2026-12-19，基于 `7275780`，未改版本号、未存档）

响应用户反馈（「这个战斗场景依旧感觉boss的方向很呆板，没有交互感，人物行动的动画也有所缺失，感觉像在瞬移，攻击施法动作太过轻微」「而且特效和镜头感也没有」），零改动 `GameCore` 与旧存档：
- **GPU 三段式职业动作与符号修正**（`native/ClassroomProbe/Voxel/VoxelShaders.metal`）：修正右手系 `voxelRotX` 符号（上方躯干 `+angle` 前倾、肩下垂臂 `-angle` 前摆/高举），重写 Mode 2/3/10 攻击为蓄力→击发→收势三段非对称曲线，并放大 Mode 4/11 步态与扑咬：骑士高举重劈+前冲跃起、游侠拉弓后坐转身、法师浮空举杖+斗篷外扩、Boss 双臂高举蓄力砸地与受击震颤后仰、巨龙展翼前扑咆哮。
- **动态目标追踪、零瞬移 60fps 插值与 Boss 自主交互节奏**（`AutoChessBattleChoreographer.swift`、`AutoChessVoxelCombatStage.swift`、`AutoChessStageView.swift`）：`MTKView` 升至 60fps，渲染端新增 `smoothedActors` 位置/最短角 `yaw` 平滑插值（离屏审图 `useSmoothing: false` 直出精确帧）；英雄与 Boss 实时追踪目标并保持 3/4 正面可读夹角（Boss `[-1.08, -0.46]` / `[0.46, 1.08]`，英雄 `[-1.22, -0.52]` / `[0.52, 1.22]`）；新增 Boss 自主施法/蓄力/砸地节奏（护盾锁定时亦持续响应）、进场高空坠落阴影与方向性受击击退/前扑；拓宽后排横向错位防止重叠，拉长攻击前摇与突进（近战 `0.46s` 后拉再前冲、远程 `0.48s` 施法踏步/后坐）。
- **全套高存在感 3D 战斗特效与动态电影镜头**（`AutoChessCoordinator.swift`、`AutoChessBattleChoreographer.swift`、`AutoChessVoxelCombatStage.swift`、`AutoChessStageView.swift`）：`AutoChessStageFX` 新增可选 `target`，提高特效上限（`maxProjectiles: 36`, `maxFX: 44`），预载 `fxSlashArc`/`fxShieldWall`/`fxVineErupt`；全面接入 3D 弯月斩击弧光（`melee_slash_arc`）、法师旋转脚下符文阵（`mage_cast_circle`）、游侠弓口闪光（`ranger_muzzle_flash`）、护盾外表面受击波纹与弹反火花（`boss_shield_hit`）、Boss 砸地双层冲击波（`boss_slam_wave`）、吐息/藤蔓扇形光柱（`breathCone`）、奔跑扬尘（`dustPuff`）、暴击复合斩击波纹及 5 颗彗星尾迹飞弹；新增 `VoxelCombatCamera` 动态电影镜头（Boss 战英雄对决取景、轻微呼吸微摆、进场/破盾/暴击/重击推进冲拳与真 3D 镜头震动，移除旧 2D `.offset`），所有 SwiftUI 血条/名牌/飘字/盲盒条均经 `camera.projectLogical` 保持 0.00px 投影锁定。
- **验证与测试副本**：`validate_xcode_project.py`（116 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `v11→v12` `-autoChessVisualReview`（`autochess-voxel-audit-v12`），经 `v11` 审图修复 4 项问题（Boss 3/4 朝向过偏、火花体素块过粗、审图 `warmSync()` 提前导致瞬态特效过期、单人 Boss 镜头略近）并在 `v12` 复检确认 `04`/`05`/`06`/`08`/`12` Boss 朝向自然互动、动作鲜明、特效通透精致、0.00px HUD 对齐；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（PID `30787`，同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上实际交互实测 60fps 连续团战帧率、平滑插值手感、破盾/暴击镜头冲拳体感与双屏 `isMirror` 内存峰值。

## 7 款小游戏实时纯 Metal 3D 体素舞台引擎重建 & 自走棋残留 2D 图标全清除（2026-12-19，基于 `339bbb1`，未改版本号、未存档）

响应用户反馈（「小游戏的搭建还差得远，光照和场景乱七八糟的，还有老素材的残留，动作也是缺失的，只有简单的碰撞感」「包括自走棋也是有老素材的icon残留，和当前画风完全不匹配」），零改动 `GameCore` 与旧存档：
- **统一 7 套 3D 光照情绪与全物种阵亡倒地动作**（`VoxelShaders.metal`）：新增 `voxelLightingMood`（经 `frame.skyHorizon.w` 在主通道与地形通道同步驱动：默认 `1.0` 晴空保持自走棋零变化，`2.0` 月夜圣殿、`3.0` 熔岩赤光、`4.0` 冰川冷蓝、`5.0` 黄昏琥珀、`6.0` 星穹紫光、`7.0` 翡翠微光）；地形模式支持 `tu.bossPoints[1]` 地表色调融合；Mode 3/4/7/10/11 补全 `act > 1.5` 阵亡倒地/压缩动作。
- **新建 26+ 套 3D 体素图标、小游戏建筑与战斗特效资产**（`VoxelSculptedLibrary.swift`、`VoxelSpriteBaker.swift`、`MeadowItemIcon.swift`）：新增 15 种装备/道具形状 `buildItemIcon`、5 枚 3D UI 徽章（皇冠/星/锻锤/电池/祝福水晶）、`heroPortraitImage` 3D 英雄头像、营地木栅栏与石阶踏台、赛跑方格终点拱门、擂台白大理石圆台、大乱斗浮空斗技场/陨石/6 种 3D 强化道具，以及 3D 斩击弧光/护盾光墙/藤蔓喷涌特效；全面替换自走棋底栏装备/随从槽、奖励转盘、掉落卡、全应用 `MeadowItemIcon`（`.high` 插值），并清理 `AutoChessStageView` 中旧 2D 背景与无用 `AutoChessBossShield3DView`。
- **新建实时纯 Metal 3D 小游戏引擎并全量接入 7 款小游戏与试炼之塔**（新增 `native/ClassroomProbe/Voxel/MiniGameVoxelStage.swift`，已注册进 `generate_xcode_project.py` / `project.pbxproj`；重构 `ClassroomMiniGames.swift`、`TrialTowerViews.swift`、`MonsterBrawlViews.swift`、`MeadowPublicOutput.swift`、`ClassroomTools.swift`、`App.swift`）：为 `boss`/`camp`/`race`/`memory`/`arena`/`tower`（10 层生态）/`brawl` 构建专属 3D 场景、统一光影、真实 3D 火盆火焰/飘雪/余烬/花瓣、活体 3D 英雄/怪物/Boss 动作（奔跑/挥击/受击/施法/欢呼/倒地/出界翻滚）、3D 飞弹/斩击/护盾墙/藤蔓/吐息/陨石/出界光束，删除 711 行 `BrawlArt` 等旧 2D 绘制代码及全部 `MiniGameChest*/Crown/SteppingStone/FinishArch/ArenaRing` / `PixelHeroAtlas` 头像残留，支持双屏 `isMirror`。
- **验证与测试副本**：`validate_xcode_project.py`（116 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `v1→v2→v3` `-miniGameVisualReview`（12 张全量小游戏/试炼之塔/3D 图标清单截图）与 `v9→v10` `-autoChessVisualReview`，经首轮审图修复 `MiniGameVoxelRenderer` `.rgba16Float → .bgra8Unorm` 格式错误、提亮小尺寸 3D 装备/随从图标、并将赛跑终点拱门完整入镜、降低冰晶圣殿地面曝光、调整大乱斗悬崖火盆与陨石倾角，复检确认光影统一、无旧 2D 残留且图标画风 100% 一致；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（PID `26864`，同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见 Mac 桌面窗口或真机 iPad 上实际交互实测 7 款小游戏完整对局流程、双屏 `isMirror` 帧率/内存峰值及 `v3` 最新构建后的 iPad Release IPA 侧载安装。

## 全应用 3D 体素画风统一（经典模式 + 7 款小游戏 + 试炼之塔 + 职业动作/.vox 外观 + iPad IPA，2026-12-19，基于 `e485edb`，未改版本号、未存档）

响应用户要求（「都做」），零改动 `GameCore` 与旧存档，完成全工程 3D 体素收官并打包未签名 iPad Release IPA：
- **共享纯 Metal 烘焙器与 `.vox` 自定义外观库**（新增 `native/ClassroomProbe/Voxel/VoxelSpriteBaker.swift`，已注册进 `generate_xcode_project.py` / `project.pbxproj`）：新增线程安全 `VoxelCustomAppearanceStore`（全局 `.vox` 英雄/Boss 网格覆盖及版本号同步）与 `VoxelSpriteBaker`（透明背景、`512×512` 柔和自阴影、GPU `animParams`、`NSCache` 缓存 3D 英雄/怪物/Boss 精灵、经典大地图地标与生态资产及 7 套 3D 竞技场舞台背景）。
- **职业细分攻击、胜利欢呼与 `.vox` 角色/Boss 绑定**（`VoxelShaders.metal`、`VoxelSculptedLibrary.swift`、`AutoChessStageView.swift`、`AutoChessVoxelCombatStage.swift`、`AutoChessVoxelWorldMap.swift`、`VoxelLabRenderer.swift`、`VoxelLabView.swift`）：Mode 2 英雄新增 **胜利欢呼跳跃 (`act ∈ (1.22, 1.48]`)** 与三类职业攻击动作（骑士/圣骑双手重劈、游侠拉弓放箭后坐、法师举杖聚能施法）；`VoxelLabView` 导入 `.vox` 后新增一键「设为英雄 / 设为 Boss / 恢复默认外观」按钮，实时同步自走棋大地图、战斗舞台、小游戏与经典模式。
- **7 款课堂小游戏、无尽试炼塔与经典模式全接入**（`ClassroomMiniGames.swift`、`MeadowLoader.swift`、`MeadowShadowRenderer.swift`、`MeadowPartyStageView.swift`、`MeadowBattleActorView.swift`）：全部 7 款小游戏与 `TrialTowerBiome` 10 层舞台切换为 3D 体素竞技场底图，并升级 `HD2DBattleHero` / `HD2DMonster` 渲染 3D 体素角色；经典模式大地图优先从 `VoxelSpriteBaker.worldAssetImage` 加载精雕地标/树木/植被/小动物（未映射的道路/水面/UI 无缝回退），经典回合战斗同步切换为 3D 体素底图、3D 英雄与 3D 怪物/Boss。
- **验证与产物**：`generate_xcode_project.py` + `validate_xcode_project.py`（115 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `v8` `-autoChessVisualReview` 与 `-voxelVisualReview`（`autochess-voxel-audit-v8` / `voxel-lab-audit-v8`）；`scripts/local-build.sh ipa` 成功生成供 SideStore 侧载 iPad 真机实测的未签名 Release IPA：`artifacts/ClassroomStage2-v0.32.4-e485edbc-dirty-unsigned.ipa`（SHA256 `adb05a1f0980675aab8e54338d3b17b1aacac0f04ed0e071698958c6c9d8e5c0`）；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上实际安装 IPA 并交互实测经典模式大地图/回合战、7 款小游戏、试炼之塔及 `.vox` 角色替换在连续运行下的首帧耗时、30/60fps 帧率与内存峰值。

## 全战斗美术 100% 纯 Metal 3D 体素化与 7 套实地环境动态匹配舞台升级（2026-12-19，基于 `10b7f22`，未改版本号、未存档）

响应用户反馈（「怪物被打飞的时候还有战斗的各种美术没有替换到位，战斗舞台根据实地环境进行一定的匹配搭建，减少重复感」），零改动 `GameCore` 与旧存档：
- **13 套新 3D 体素战斗资产，彻底清除残留 2D 战斗贴图**（`VoxelSculptedLibrary.swift`、`AutoChessVoxelCombatStage.swift`、`AutoChessStageView.swift`）：新增 5 套精雕捣蛋盲盒道具（炸弹/霜晶/巨化药水/疾风鼓/糖果）、焦黑发光砸坑、掀盖发光开箱及 6 套 3D 战斗特效构件（箭弹/光球/星屑块/地面冲击波环/符文光柱/低腰透明护盾光环）；全面替换拍飞翻滚怪物（复用 3D 怪物翻滚+动态阴影+5 颗发光彗星尾迹）、飞出道具、砸坑、开箱金星、开战空降/三合一合体随从、全部飞弹与受击/法术特效，并把原遮挡英雄脸部的 2D 紫色圆圈替换为贴合腰际旋转的精致 3D 护盾环；SwiftUI 层仅保留 0px 投影对齐的气泡标签与数值条。
- **7 套大地图实地环境智能匹配战斗舞台**（`VoxelShaders.metal`、`AutoChessVoxelCombatStage.swift`、`AutoChessStageView.swift`）：`resolveCombatEnvironment` 读取队伍当前 3D 地图节点的真实海拔、临水度、生物群系噪声及地标类型，自动匹配搭建并叠加关卡种子——`meadowRiverside`（林间溪畔古桥+游鸭+营地）、`meadowAutumnOutpost`（暖金秋草+黄昏+红顶哨塔+红枫林）、`meadowBlossomShrine`（春樱草坪+蓝顶凉亭+界石水晶+右翼荷花池+粉符文）、`meadowHighlandTower`（抬高陡峭岩台+双哨塔+高山松林+冷峻石环）、`meadowObsidianSanctum`（黑曜熔岩古龙圣殿）、`skyCelestialDais`（云端白石浮岛坛）与 `skyBastionSanctum`（苍穹堡垒/圣殿云台）；战斗模式草地与符文色温经 `tu.bossPoints[0]` 切换，对大地图零影响。
- **验证与测试副本**：`validate_xcode_project.py`（114 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通两轮 `v7` `-autoChessVisualReview`（`autochess-voxel-audit-v7`），经首轮审图微调拍飞怪物（`0.29→0.23`）与炸弹（`0.28→0.21`）比例并微调天空堡垒/秋原哨塔位置，复检确认 `04` 溪畔/`05` 苍穹堡垒/`06` 金秋哨站/`07` 粉樱祭坛/`08` 黑曜古龙圣殿差异鲜明，`14`/`15` 拍飞翻滚 3D 蘑菇/狼、3D 炸弹、3D 砸坑、3D 霜弹与低腰 3D 护盾环全部清晰精致；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上连续实测高强度团战 30/60fps 帧率、开战空降/合体完整动画过程及双屏镜像内存峰值。

## 3D 体素战斗舞台建筑化重塑与全物种 GPU 实时骨骼/顶点动画升级（2026-12-19，基于 `523a874`，未改版本号、未存档）

响应用户反馈（「战斗舞台太简陋，而且这个demo里面所有的生物都没用相应的动画动作」），零改动 `GameCore` 与旧存档：
- **GPU 全物种顶点动画引擎与实时阴影联动**（`native/ClassroomProbe/Voxel/VoxelShaders.metal`，同步更新 `VoxelLabRenderer.swift`、`AutoChessVoxelWorldMap.swift`、`AutoChessWorldMapView.swift`、`AutoChessVoxelCombatStage.swift`、`AutoChessStageView.swift`）：在 `VoxelDrawUniforms` 新增 `float4 animParams`（`params.w` 为个体相位），于 `voxelApplyLocalMotion`（同时服务主通道与 `voxelShadowVertex` 阴影通道）实现 11 种程序化动作：振翅飞行（飞鸟/海鸥/彩蝶/猫头鹰/黄蜂铰链扑翼+滑翔节奏）、双足英雄（呼吸/奔跑摆腿摆臂/披风飘动/攻击劈砍/受击后仰/KO 倒地）、双足 Boss（沉重呼吸/蓄力砸地/受击）、四足猛兽（狼/野猪前后腿交替奔跑/摇尾/扑咬）、小兔蹦跳与耳朵抖动、绵羊低头吃草咀嚼、史莱姆/蘑菇保体积弹性挤压跳动、小鸭划水摆尾点水、战旗布面双谐波飘扬、巨龙 Boss 展翼咆哮与小型双足怪步态挥击。
- **战斗舞台建筑化重塑与 6 套新精雕道具**（`VoxelSculptedLibrary.swift`、`AutoChessVoxelCombatStage.swift`）：新增阶梯矮城垛护墙、苔藓/大理石/黑曜古迹拱门、燕尾飘扬战旗（含 3 队 `红/蓝/黄` 配色）、兵器架、围石篝火与连体符文分队隔墙段；`voxelTerrainFragment` 启用竞技场同心石环与脉动魔法符文（终局战为黑曜石外缘+熔岩裂纹）。林地舞台后方雕凿弯曲小溪+动态 `waterPipeline`+3D 木拱桥+芦苇荷花与游鸭，左翼布置无遮挡英雄营地帐篷/篝火/兵器架；天空浮岛增设 3 座错落卫星浮岛、倾斜白大理石天桥、瀑布与青晶柱廊；2/3 队以连体发光符文隔墙与队色战旗划分阵地，并敞开中央桥景视野。
- **验证与测试副本**：`validate_xcode_project.py`（114 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通两轮 `-autoChessVisualReview`（`autochess-voxel-audit-v6`）与 `-voxelVisualReview`（`voxel-lab-audit-v6`），经首轮审图敞开中央木拱桥/天桥视野、将 3 队第 3 队旗帜统一为 `黄队`、抬高飞鸟/彩蝶航道避免贴墙、微调终局炎龙比例（`0.56→0.50`）留出拔河条呼吸空间并露全营地帐篷，复检确认单人/2 队/3 队/终局炎龙战斗舞台、大地图生物与 `VoxelLab` 均清晰协调；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上观察连续 30/60fps 播放下的全部动作过渡手感、双屏镜像及内存峰值。

## 自走棋纯 Metal 3D 体素战斗舞台、环境生物生态、HD-2D 大地图手势对齐与直接点击控场升级（2026-12-19，基于 `f9c8053`，未改版本号、未存档）

响应用户反馈（「下一步接入到战斗画面之中，同时大地图的操作逻辑要和之前hd2d地图一样能够拖拽移动视角，选人和队伍做一下优化，能够直接点击地图任务进行控制」「还要加一些环境生物」），零改动 `GameCore` 与旧存档：
- **纯 Metal 3D 体素战斗舞台**（新增 `native/ClassroomProbe/Voxel/AutoChessVoxelCombatStage.swift`，更新 `generate_xcode_project.py` / `project.pbxproj`、`VoxelSculptedLibrary.swift`、`AutoChessStageView.swift`、`AutoChessCoordinator.swift`）：新增 `AutoChessVoxelCombatRenderer`（`25°` 长焦透视 `pitch = 0.56 rad`、林地/天空浮岛双主题战斗台、真实 `2048×2048` 柔和阴影、昼夜/黄昏/月夜/最终战氛围光、2/3 队 3D 石砌/大理石分队隔墙与火盆、宝箱/抢盲盒），并按物种精雕 Boss（荆棘树王/寒霜晶像/炎龙/黑曜魔王）、小怪/随从（狼/哥布林/石像/猫头鹰/蘑菇/史莱姆）与双层微体素球形能量护盾（`.back` 剔除 + 反向旋转符文星环）；`AutoChessStageView` 保留原有 0 像素对齐的 HP/护盾条、名牌、PixelFX 飞弹/特效、飘字、抢盲盒竞速条与终局拔河条，并通过 `AutoChessMetalCombatHost/Mirror` 兼容双屏。
- **动态 3D 体素环境生物**（`VoxelSculptedLibrary.swift`、`AutoChessVoxelWorldMap.swift`、`AutoChessVoxelCombatStage.swift`）：新增 6 类程序化 3D 体素生物——飞鸟/海鸥、彩蝶、蹦跳小兔、吃草绵羊、湖面游鸭与发光萤火虫/天空精灵，分布于林地大地图（约 43 只）、天空浮岛（约 28 只）及战斗舞台外围（13 只），随时间做盘旋/翩飞/跳跃/游水动画并按视距裁剪。
- **HD-2D 级大地图手势、直接点击控制与选人/队伍优化**（`MeadowTeacherDashboard.swift`、`AutoChessCoordinator.swift`、`AutoChessWorldMapView.swift`、`TeacherBookGrantBar.swift`、`AutoChessSetupSheet.swift`）：教师端预览挂载 `MeadowTeacherMapInput`（支持 1:1 拖拽平移、双指捏合与滚轮缩放、点击命中，且拖拽发放图标时不冲突）；支持直接点击岔路选路、点击 3D 英雄或底栏卡片选中并显示金色 3D 选中环 + 浮动快捷控场卡（`⭐+1 / ⚡+1 / 🎲 / 全队`）、点击地标掷骰/开战；`TeacherBookGrantBar` 新增内联一键队伍/座号学生标签（点击联动镜头聚焦）；`AutoChessSetupSheet` 新增一键 `随机分队`。
- **验证与测试副本**：`generate_xcode_project.py` + `validate_xcode_project.py`（114 Swift 源码）、`scripts/local-build.sh test`（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通两轮 `-autoChessVisualReview`（`autochess-voxel-audit-v5`，自动渲染真实 GPU 3D 战斗快照），经首轮审图将战斗 Boss/英雄/狼类修正为 `3/4` 斜向面向敌方与镜头、收紧 Boss 球形护盾（`0.96×`、`alpha 0.78`）并缩小抬高飞鸟（`0.18`），复检确认林地/天空岛单人/2 队/3 队/终局炎龙战斗舞台、双层球形护盾、3D 分队隔墙、环境生物与 HUD 对齐均清晰精致；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上手势实测 `MeadowTeacherMapInput` 拖拽/滚轮/捏合缩放手感、点击 3D 英雄快捷卡与双屏镜像战斗帧率峰值。

## 自走棋 3D 大地图去扭曲三平面悬崖、体素护壁岩台与 1.95× 漫游跟随镜头升级（2026-12-19，基于 `f1b2ec8`，未改版本号、未存档）

响应用户反馈（「高低差边缘的纹理太扭曲了，地图整体太挤太局促，不要追求一屏显示所有的内容」），零改动 `GameCore` 与旧存档：
- **三平面岩石投影与平滑沙岸、零扭曲悬崖**（`VoxelShaders.metal`、`VoxelSculptedLibrary.swift`）：将陡坡悬崖纹理改为世界空间三平面投影（`XZ` / `YZ` 各向同性采样），消除垂直拉伸；抑制河岸/湖岸陡崖遮罩并改铺平滑沙砾浅滩与鹅卵石河床；新增 `buildPlateauRetainingPlinth`（八角斜切石砌/金边白大理石护壁基座）与 `buildVoxelCliffBluff`（分层体素崖壁岩台），并在 `buildSkyMarbleBridge` 两端补齐实体石墩桥台。
- **1.95× 宽广世界空间 + 共享高程场与无重叠天空浮岛**（`AutoChessVoxelWorldMap.swift`）：抽离 `AutoChessVoxelElevationMap`（`worldPerPixel = 0.095`、`224×152` 宽缓坡高程场、`1024×768` 高清距离场遮罩），林地采用平顶台地 + 宽缓坡脚（`4.3 → 13.5`）与自然宽河道 + 3D 木拱桥；天空岛为每座浮岛计算自适应不重叠半径（`5.2–7.6`）、移除空中地形桥带，严格保持各岛平顶错落并由等长斜接 3D 白大理石天桥跨越悬空云隙。
- **动态 3D 自动跟随、拖拽漫游与全景总览镜头**（`AutoChessVoxelWorldMap.swift`、`AutoChessCoordinator.swift`、`AutoChessWorldMapView.swift`）：新增 `AutoChessVoxelCamera`（默认近景 `84`、分叉框景 `92`、行进跟随 `82`、开战原生 3D 拉近 `64`、全景总览 `152`）及视距裁剪与阴影贴图 texel-snap 居中跟随；支持鼠标/触控 `DragGesture` 自由平移及右上角纯图标「总览 / 回中」按钮（不持久化）；所有地标徽章、弯曲虚线轨迹、岔路黄圈与英雄名牌统一经共享 3D 世界坐标与 `camera.worldToScreen` 投影，出屏自然裁切不堆边、跨平移缩放保持 **0 像素对齐**。
- **验证与测试副本**：`validate_xcode_project.py`（113 Swift 源码）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通两轮 `-autoChessVisualReview`（`autochess-voxel-audit-v4`，新增林地/天空岛全景总览快照），经首轮审图收窄归正 `plinthMeadow`、控制 `cliffBluffMeadow` 为 `12` 座并微沉天空岛 `islandBase`（`-0.30`），复检确认河岸零扭曲、天空岛与斜接大理石天桥完全干净、近景舒展通透且 UI 0 像素对齐；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上手势实测拖拽漫游/总览切换帧率、双屏镜像开销与内存峰值；`03_world_meadow_2team_march.png` 极近开战视角下 `plinthMeadow` 前沿石板仍微露于草坡交界（不影响可读性）；实时战斗舞台（`AutoChessStageView`）尚未迁至纯 Metal 3D 体素引擎。

## 自走棋 3D 大地图多层级错落地形、自动分层断崖阴影与现实比例植物升级（2026-12-19，基于 `ad81ece`，未改版本号、未存档）

响应用户反馈（「植物也可以适当搞到现实尺寸，现在地形的高低现在更好实现了，把错落感搞出来」），零改动 `GameCore` 与旧存档：
- **自动 3D 分层断崖与地形真实阴影投射**（`VoxelShaders.metal`）：`VoxelTerrainVertexIn` 新增 3D 几何单位法线 `normalExtra`，新增 `voxelTerrainShadowVertex` 让林地高地、阶地台地与 Boss 圣殿高台在 `2048×2048` 阴影通道投射真实方向阴影；`voxelTerrainFragment` 在陡坡（`geomN.z < 0.90`，避开道路/广场）自动合成横向地层纹理 + 纵向岩缝 + 朝向冷暖 + 顶部青苔崖沿（林地花岗岩 / 天空岛石灰岩），并赋予高台轻微暖阳提亮。
- **多层级 `160×120` 错落阶地地形与天空岛高低错落浮岛**（`AutoChessVoxelWorldMap.swift`、`VoxelSculptedLibrary.swift`）：为所有节点分配确定性景观高程 `nodeZ`（林地营地 `0.0`、河岸奇遇 `0.0–0.55`、中段台地 `1.4–2.4`、北侧精英 `2.1–3.1`、Boss 圣殿 `3.2–4.0`；天空岛跨 `-1.2` 至 `+3.2` 明显高低错落）；林地构建软阶地山丘、平坦节点台地、平滑坡道走廊与下沉河床（`-0.82` 位于 `-0.08` 水面下）；天空岛配倾斜 3D 金边大理石天桥（`rotationZ(yaw) * rotationY(-slope)`）、下沉收窄并改石灰岩顶缘的浮岛岩根（`z = nw.z - 0.65`、`0xB8B09D`）及多海拔悬崖瀑布。
- **现实比例植物与高程 0 像素对齐**（`AutoChessVoxelWorldMap.swift`）：将 11 种树木（古橡 `0.36–0.44`、冷杉/柏 `0.34–0.44`、其余 `0.28–0.37` 含少量幼树 `0.23`）、9 种林下/水岸植物（灌木 `0.22–0.28`、芦苇/蕨/原木/溪石 `0.22–0.30`、野花 `0.20–0.25`、荷花睡莲 `0.28–0.34`）及灯柱（`0.18`）调至贴近建筑与英雄的现实比例，并避让地标南侧遮挡走廊；`screenToWorld(_:z:)` 支持任意平面求交，渲染器保存 `heightGrid` 并在绘制英雄时做 3 次迭代射线-高度场求交，保证地标徽章、弯曲虚线轨迹、岔路黄圈与英雄名牌跨高台仍 **0 像素对齐**。
- **验证与测试副本**：`validate_xcode_project.py`（113 Swift 源码）、`MAC_OPEN=0 scripts/local-build.sh mac`（30s）+ `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通两轮 `-autoChessVisualReview`（`autochess-voxel-audit-v3`），经首轮审图修复天空岛 `islandBase` 顶盖与坡道穿模、放宽林地木拱桥与天空岛天桥触发并压低北侧雪峰比例，复检确认单人/双队林地与天空岛错落高差、花岗岩/石灰岩断崖阴影、无平地自阴影噪点、跨河木拱桥与倾斜大理石天桥、现实尺寸植物及 0 像素 UI 对齐；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上交互实测 3D 阶地连续掷骰行走帧率、双屏镜像开销与内存峰值；林地北缘雪顶山峰在顶边移轴虚化带内偏柔；实时战斗舞台（`AutoChessStageView`）尚未迁至纯 Metal 3D 体素引擎。

## 自走棋 3D 大地图质感大升级：丝滑道路水体着色器、真长焦透视移轴镜头、写实建筑比例与 4 生物群系高密度植被（2026-12-19，基于 `ddab790`，未改版本号、未存档）

响应用户反馈（「大地图的水和道路太粗糙，建筑大小不合适，尽量贴近现实尺寸」「轴移镜头的空间感不够强，环境植物太摆烂了，想点办法复刻一下之前那一版的生物群系」），零改动 `GameCore` 与旧存档：
- **平滑道路/动态水体着色器与 `512×384` 距离场遮罩**（`VoxelShaders.metal`、`AutoChessVoxelWorldMap.swift`）：新增 `voxelTerrainVertex/Fragment` 与 `voxelWaterFragment`，用平滑 `terrainMask`（`R` 弯曲道路、`G` 地标石砖广场、`B` 河湖水深、`A` 天空浮岛轮廓）彻底替换粗方块路面与水体；林地渲染交错暖沙石板路 + Voronoi 鹅卵石河床 + 多层波浪/岸边浪花/菲涅尔反光动态水体；天空岛渲染金边白大理石地砖与翠金高地草坪，并接收 `2048×2048` 9-tap PCF 柔和阴影。
- **真长焦 26° 3D 透视移轴镜头与 0 像素对齐**（`AutoChessVoxelWorldMap.swift`、`AutoChessWorldMapView.swift`）：由正交视角升级为 `fovY = 26°`、`pitch = 0.68 rad`（~39°）低角度真透视微缩镜头，通过 `invViewProj` 射线-地面求交保持 SwiftUI 地标徽章、弯曲虚线轨迹、黄圈与英雄名牌 **0 像素对齐**；强化 `MeadowPostProcess` 移轴虚化带与暖光光柱/远雾，纵深感大幅提升。
- **写实建筑比例与 3D 拱桥/雪顶群山**（`VoxelSculptedLibrary.swift`、`AutoChessVoxelWorldMap.swift`）：拉大建筑与人物高差（圣殿 `0.38` > 哨塔 `0.34` > 小屋/凉亭 `0.31` > 营地 `0.29` > 灯柱 `0.13` > 英雄 `0.110–0.122`），并同步上调徽章高度（`-66 / -58 / -46`）与紧凑营地站位；新增 3D 弧形木拱桥/金边大理石天桥、北侧雪顶群山、瀑布峡谷、天空岛倒锥岩根与悬崖瀑布丝带。
- **复刻 `LivingWorld` 四大生物群系与 20 种精雕生态植物**（`VoxelSculptedLibrary.swift`、`AutoChessVoxelWorldMap.swift`）：树种扩至 **11 种**（古橡、橡树、白桦、垂柳、秋橡、红枫、樱花、高山松、柏树、金叶天树、天樱），林下/水岸植物扩至 **9 种**（绣球花丛、秋灌木、浆果丛、蕨类、芦苇香蒲、野花床、苔藓原木蘑菇、荷花睡莲、溪石）；按圣殿冷杉柏、金秋红枫白桦、粉樱垂柳、繁花林地与天空岛分群系多层排布（大树根部伴生灌木/蕨类/野花，水岸垂柳/香蒲/荷花睡莲，开阔地补齐林下花草）。
- **验证与测试副本**：`validate_xcode_project.py`（113 Swift 源码）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `-autoChessVisualReview`（`autochess-voxel-audit-v2`），经审图修复 `smoothstep` 反向区间钳位 bug 并提升森林密度/山峰入画后，目视确认单人/双队林地与天空岛道路水体丝滑、透视移轴空间感鲜明、建筑与英雄比例写实、四群系植被丰富且 UI 0 像素对齐；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上交互实测 3D 透视下连续掷骰行走帧率、双屏镜像开销与内存峰值；实时战斗舞台（`AutoChessStageView`）尚未迁至纯 Metal 3D 体素引擎。

## 自走棋大地图正式接入纯 Metal 3D 体素引擎与全场景/角色 2× 精雕升级（2026-12-19，基于 `0dd6621`，未改版本号、未存档）

响应用户反馈（「接到大地图，但是场景和其他人物也要按 boss 这种感觉进行精雕」），零改动 `GameCore` 与旧存档：
- **2× 微体素精雕资产库**（`native/ClassroomProbe/Voxel/VoxelSculptedLibrary.swift`）：对标 Boss 的 `22×18×24` 精雕工艺，构建共享的 2× 精雕英雄（`18×14×22`，按骑士/法师/游侠/圣骑区分铠甲、披风、高光眼瞳、职业头饰与武器盾牌，联动 `appearance.hairColor` 与星级金冠光环）、精雕史莱姆（`14×14×12`）、全套林地与天空岛 2× 精雕地标（营地帐篷/天空港、哨塔/苍穹堡、黑曜圣殿/祭坛、秘境木屋/商队马车、蓝顶凉亭/界石水晶）、`16×16×22` 多层树冠四季树木、岩簇、灯柱、晶簇与浮云；并同步升级 `VoxelProceduralAssets.swift` 中 `VoxelLab` 的英雄与史莱姆。
- **自走棋 3D 体素大地图渲染器**（`native/ClassroomProbe/Voxel/AutoChessVoxelWorldMap.swift`、`AutoChessWorldMapView.swift`、`generate_xcode_project.py`）：`AutoChessWorldMapController` 正式切换至纯 Metal `AutoChessVoxelMapRenderer`，采用 `1 world unit = 16 px`、`pitch = 0.88 rad` 正交移轴镜头实现与 1280×720 SwiftUI 地标徽章、`①②③` 岔路脉冲环、弯曲虚线轨迹和英雄名牌 **0 像素精确对齐**；基于 `176×132×10`（`0.50` 单位细格）地形实时生成起伏北侧山脊、弯流河道与池塘、沿 `topology.roads` 铺设石板路与跨河木桥（天空岛主题为浮空石灰岩群岛 + 金边大理石天桥 + 漂浮体素云），并复用 `MeadowPostProcess` 移轴景深/Bloom/光柱/调色；`AutoChessWorldSquadOverlay` 移除重复 2D 人物精灵，仅保留脚下简洁名牌，`AutoChessVisualAudit` 同步改为导出 3D 英雄实景大地图。
- **验证与测试副本**：`generate_xcode_project.py`、`validate_xcode_project.py`（113 Swift 源码）、`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 全绿；隔离 `HOME=/tmp/voxel-demo-audit-home` 跑通 `-autoChessVisualReview` 与 `-voxelVisualReview`，目视确认单人/双队林地与天空岛 3D 体素大地图、自然起伏山脊、柔和天空岛大理石路面、0 像素对齐的虚线轨迹与地标徽章以及营地 4 人站位（含 `VoxelLab` 精雕人物对照）全部清晰精致；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上交互体验连续掷骰沿路行走、双屏镜像性能与内存峰值，也尚未把实时战斗舞台（`AutoChessStageView`）迁移为纯 Metal 3D 体素场景。

## 自走棋测试版接入 3D 体素入口与 Boss 双层微体素球形护盾精修（2026-12-19，基于 `2a0fa09`，未改版本号、未存档）

响应用户反馈（「做到 autochess test 里面」「这个护盾够通透但形状不够圆，这个还能弄的更精致一点吗」）：
- **Boss 与双层球形微体素能量护盾精修**（`VoxelProceduralAssets.swift`、`VoxelShaders.metal`、`VoxelLabRenderer.swift`）：Boss 升级为 2× 精雕 `22×18×24`（黑曜紫分层胸甲、青色发光胸口菱形符文、红宝石腰扣与皇冠、弯曲金角、高光洋红双眼、多层护肩与重甲护腕）；粗颗粒 `11×11×10` 护盾替换为 `33×33×33` 微体素球壳（半透明通道改 `.back` 剔除防止内壁叠加）+ 两组反向倾斜旋转的 `37×37×3` 发光符文星环（青色符文段 + 金白节点），并将中央 divider 火盆南移至 `y=11` 让位视角；着色器叠加径向球面法线混合的 Fresnel 边缘发光与极清透中心（`alpha` 中心约 `0.07`、外缘约 `0.68`），轮廓圆润通透且 Boss 细节清晰锐利。
- **直接接入自走棋测试版工具栏**（`AutoChessStageView.swift`、`VoxelLabView.swift`、`MeadowTeacherCoordinator.swift`）：`VoxelLabView` 与 `openVoxelLab(initialPreset:)` 支持按场景预设直达；在 `AutoChessTeacherBattleBar` 新增青色 `cube.transparent.fill` 快捷按钮（战斗中直开 `3D 演武场`，探索时按主题直开 `林地秘境` / `天空浮岛`）。
- **验证与测试副本**：`validate_xcode_project.py` 通过、`MAC_OPEN=0 scripts/local-build.sh mac`（83s）+ `codesign --verify --deep --strict` 通过；隔离 `HOME=/tmp/voxel-demo-audit-home` 复跑 `-voxelVisualReview`（新增 `05_boss_shield_closeup.png` 特写），目视确认球形护盾圆润通透、星环与 Boss 细节锐利且 `01_meadow_diorama.png` 水体渲染正常；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`（同步更新 `artifacts/ClassroomProbe-VoxelDemo.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上点击自走棋工具栏按钮交互体验 3D 体素窗口与手势缩放，也尚未把 3D 护盾/Boss 直接替换进 `AutoChessStageView` 实时战斗层。

## 纯 Metal 3D 体素实验室与 .vox 导入/导出 Demo（2026-12-19，基于 `897dbe6`，未改版本号、未存档）

响应用户决策（经典模式与自走棋一起逐步转 3D 体素、保留移轴镜头感与光影氛围、采用纯 Metal、纯代码为主并提供可导入 `.vox` demo），完成第 1 步纯 Metal 3D 体素底座与可交互实验室 `VoxelLab`（零改动 `GameCore` 与旧档）：
- **体素内核与 `.vox` 往返解析**（`native/ClassroomProbe/Voxel/VoxelModel.swift`）：新增 `VoxelMaterial`（`solid / foliage / water / emissive / translucent`）、`VoxelGrid`（右手系 Z-up + 盒/球/柱/圆锥程序化建模）、`VoxelMesher`（6 面剔除 + 4 邻角顶点 AO + 各向异性对角翻转）、`VoxImporter` 与 `VoxExporter`（兼容标准 MagicaVoxel RIFF `VOX ` v150 `MAIN/SIZE/XYZI/RGBA` 与 256 色默认调色板）。
- **三套微缩场景与程序化体素角色**（`native/ClassroomProbe/Voxel/VoxelProceduralAssets.swift`）：内置 `林地秘境`（`15619` 体素：河道池塘、拱桥、营地篝火、瞭望塔飘旗、瀑布悬崖、界石水晶、四季树木、巡逻骑士/法师/史莱姆）、`天空浮岛`（`4514` 体素：浮空石灰岩底、大理石穹顶凉亭、天空桥、晶簇、浮云）与 `3D 演武场`（`7219` 体素：红蓝双阵营、符文隔墙、火盆、带半透明能量罩的 3D 体素 Boss），以及可导出示例宝箱 `buildSampleTreasureChestVox()`（`14×12×13`，`1307` 体素 / `1640` 三角面）。
- **纯 Metal 着色器与 `MeadowPostProcess` 移轴光影复用**（`native/ClassroomProbe/Voxel/VoxelShaders.metal`、`VoxelLabRenderer.swift`、`VoxelLabView.swift`）：独立 `2048×2048` 9-tap PCF 柔和阴影贴图、冷暖半球环境光、微倒角高光、植被微风与次表面透光、水体波纹菲涅尔、自发光 Bloom 与半透明能量护盾，并直接复用 `MeadowPostProcess` 输出移轴景深、暖光光柱、S 曲线调色与暗角；支持拖拽环绕/捏合缩放、场景切换、参数实时开关及 `.vox` 文件导入（自动居中缩放至中央广场）/导出示例宝箱；入口位于欢迎页 `3D 体素` 与 `更多 → 设置 → 3D 体素实验室 (Metal)`，离屏审图入口为 `-voxelVisualReview <dir>`。
- **验证与未实测边界**：`python3 native/tools/generate_xcode_project.py`、`scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`ClassroomGameCoreTests` 73/73）；`MAC_OPEN=0 scripts/local-build.sh mac` + `codesign --verify --deep --strict` 通过；在隔离 `HOME=/tmp/voxel-demo-audit-home` 完成 `-voxelVisualReview` Apple M1 离屏审图（含两轮光照/Bloom/护盾通透度与宝箱遮挡调优），确认 4 张 `1280×720` PNG 与 `sample_treasure_chest.vox` 往返导入均清晰无穿模；已复制独立运行副本 `artifacts/ClassroomProbe-VoxelDemo.app` 与 `artifacts/sample_treasure_chest.vox`。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上手拖拽/捏合体验帧率与文件选择器导入导出交互，也尚未替换主流程 `GameScene` 与 `AutoChessStageView`（待下一步迁移）。

## 绘本选词保留原形（不自动改原型）与题库已存在单词醒目标注（2026-12-19，基于 `1c4a1ca` 与 `cc0a5f8` 双版本，未改版本号、未存档）

响应用户反馈（「给我两个版本的app选词功能做一个修正：点词选择的时候涉及到单词的变位直接照原样贴上去，不要自动改成原型进行考察」「同时题库里面存在的题在绘本注释里面以醒目的方式进行标注」），同步修补主线版（含自走棋 `claude/meadowjourney-visual-refactor-kh0zpr`）与出自走棋前版（`pre-autochess`，基于 `cc0a5f8`）：
- **点词与框选保留单词原形、不再自动转原型**（`ClassroomDictionary.swift`、`ClassroomNotesWords.swift`）：`WordCardModel.init(pick:dictionary:)` 与 `WordCardModel.init(selection:dictionary:)` 均改为将原词/选中文本置于首位（`base` 与 `entry?.word` 退为次选回退，且句首大写保护 `"I"` 与全大写缩写）；中文释义仍通过 `entry(_:)` 查词典（如 `went` 照原样考 `"went"`，释义自动取 `"去"`）。`matchingFlashcard(tokens:at:cards:dictionary:)` 的单词匹配分支与 `matchingFlashcard(selection:cards:dictionary:)` 移除单字 `base(of:)` 折叠，使题库仅含 `"go"` 时双击/框选 `"went"` 不会误换出 `"go"`；保留 `ice creams` → `ice cream`、`Pick it up` → `pick up` 等复合/短语匹配。同时修正主线版 `autoChess.active` 且无经典行程时 `existingNoteCard` / `existingSelectionCard` / `addNoteCard` 依赖 `campaign` 的问题。
- **绘本注释醒目标注题库已存在词条**（`ClassroomDictionary.swift`、`ClassroomNotesWords.swift`、`Views.swift`）：在 `ClassroomDictionary` 新增纯 `Foundation` 的 `flashcardRanges(in:cards:dictionary:)`（单词严格精确匹配且不跨句/跨行/跨逗号，复合词/短语最长优先、可分短语仅高亮动词与介词）；在 `NotesTextView` 底层新增不触碰 `textStorage`、`typingAttributes`、撤销栈与 `NotesMarkup` 序列化的 `NotesBankHighlightView`，以暖金琥珀色圆角底纹 + 橙金描边（`rgba(255,209,41,0.48)` / `rgba(224,122,5,0.90)`）醒目标注当前活跃题库中的闪卡词条，并在 `备注` 标题栏同步展示 `题库 N` 徽标；`NotesDictionary` 升级为 `ObservableObject` 并在词典加载、题库/课程变化、输入编辑及 `UITextView` 重排时自动刷新高亮。
- **验证与未实测边界**：新增 `DictionaryTests.testSingleWordMatchingDoesNotLemmatizeInflections` 与 `testFlashcardRangesHighlightsExactWordsCompoundsAndSeparablePhrases`；主线版 `scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`MeadowWorldSupportTests` 324/324 含 `DictionaryTests` 7/7、`MeadowBattleSupportTests` 110/110、`ClassroomGameCoreTests` 73/73），`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过（产出 `artifacts/ClassroomProbe.app`）。**未实测边界**：尚未在可见桌面窗口或真机 iPad 上目视点击验证高亮底纹与粗体/下划线/选中蓝框叠加效果，且 `陈陈陈的iPad` 当前未插线（仅 `iPad 🐑` 局域网在线），未自动覆盖安装到真机。

## 课堂自走棋全界面精简与图标化（去说明文字，2026-12-18，基于 `411756d`，未改版本号、未存档）

响应用户反馈（「精简文字描述，尽量用 icon 表示，不然界面太杂乱了不够简洁，后台的也是，去掉说明性文字」），纯视图层精简，零改动 `GameCore` 与 `MeadowCampaignSave`：
- **大地图与战斗舞台图标化**（`AutoChessWorldMapView.swift`、`AutoChessStageView.swift`）：大地图地标去掉文字标签，改为 24pt 圆形纯图标徽章（`🎁 / ⚒️ / 🚐 / ⛩️ / 🔭 / 🗿 / ⚔️ / 👑 / ✓`），岔路高亮改为 `① 🎁` 简洁胶囊；顶栏精简为 `⚔️ 1/6`、`🎲 1/4`、`🔴 🦶5 🏅3/4`、增益仅留 `🔥/🧊/🌀` 纯图标；底边骰子结果压成单行胶囊，英雄底栏合星提示简为 `✨→2★`；战后个人战报移除长标题、底部操作提示句与评级副标题，行内统一用 `⚔️ / 🛡️ / 💠 / 💚 / ✓ / 🐾 / ⭐` 图标 + 数字。
- **教师工具栏、发放条与后台全面去说明文字**（`AutoChessStageView.swift`、`TeacherBookGrantBar.swift`、`TeacherGMConsole.swift`、`AutoChessSetupSheet.swift`、`AutoChessBookAndWheelViews.swift`）：底部工具栏去掉重复 emoji+SF Symbol 叠加与长按钮文案（掷骰改为色点 + 骰子 + `🦶N` 与 `+1`，开战改为火焰 + `X/Y`，换图/荣誉榜/退出/随机抽题/口头判题改为简洁图标按钮）；自走棋发放条去掉 `积分 / 充能` 冗余字样，仅留拖拽图标 + 数字框 + `G` / `M`；`AutoChessGMConsole` 删除顶部整段 4 行「资源体系说明」与所有 Section 括号说明、属性公式解释及空态长句；`AutoChessSetupSheet` 删除顶部测试通道说明与 4 行「实时自适应节奏预览」说明卡；转盘页精简为学生名 + 图标数值 + 抽中结果。
- **验证、离屏审图与测试副本**：`python3 native/tools/validate_xcode_project.py` 通过、`MAC_OPEN=0 scripts/local-build.sh mac`（61s）+ `codesign --verify --deep --strict` 通过（未修改 `GameCore`，未重跑 `swift test`）；经 `audit-v19` 离屏审图确认单人/双队林地与天空岛大地图纯图标徽标、顶栏蓄力/行动点条、底栏和战后个人战报简洁清晰无遮挡；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`，同步更新 `/Users/liam/Desktop/课堂自走棋玩法完整说明手册.docx`。**未实测边界**：未在可见桌面窗口或真机 iPad 点击展开 `AutoChessGMConsole`、`AutoChessSetupSheet`、`TeacherBookGrantBar` 与底部工具栏逐项核对按钮宽度与交互体验，待用户在独立测试副本实机验收。

## 课堂自走棋沿用原版随机地图、红蓝行动点掷骰、合计数触发全体开战与去「听牌」化（2026-12-18，基于 `da84abe`，未改版本号、未存档）

响应用户实机反馈（「听牌的描述太抽象了」「整个地图看起来不太好，沿用之前的随机地图」「红蓝依旧靠行动点作为支撑来选择掷骰」「双方掷骰数量合计达到一定程度就全体进入战斗阶段」），零修改 `MeadowCampaignSave` 且旧档 JSON 100% 兼容：
- **彻底沿用原版 `MeadowMapGenerator` 随机大地图与像素级投影对齐**（`AutoChessModels.swift`、`AutoChessEngine.swift`、`AutoChessWorldMapView.swift`、`GameScene.swift`）：`AutoChessMapBoard` 新增向后兼容 `generatedMap: GeneratedMeadowMap?`，`ensureMapBoard` 直接调用原版 `MeadowMapGenerator.generate` 生成 9/10/12 节点随机地图（含各队独立营地、`extraRoads = 2` 有机环路、100+ 池塘/悬崖/瀑布/四季树林/浮岛雕塑等程序化装饰）并由 `AutoChessWorldTopology.makeSceneDefinition()` 直接输出 `SceneDefinition.generated(gMap)`；`GameScene`（`autoChessSandboxMode` 下垂直镜头微调 `+28` 世界单位）与 `AutoChessWorldTopology.projectWorldPoint` 共享同一精确投影公式，使英雄、弯曲道路轨迹 `AutoChessMapWalkTrail`、`①/②/③` 岔路脉冲环与地标徽标 0 像素漂移，且跨关保留同一张随机探索地图（探索度 ≥85% 自动换新，教师端同步提供「🗺️ 换图」按钮）；进入战斗改为 1.25s 原地集结变焦，彻底杜绝跨河乱飞。
- **红蓝行动点（AP）驱动自由选队掷骰 + 全场掷骰合计触发全体开战**（`AutoChessModels.swift`、`AutoChessEngine.swift`、`AutoChessCoordinator.swift`、`AutoChessStageView.swift`、`TeacherGMConsole.swift`）：`AutoChessTeamMapProgress` 新增向后兼容 `actionPoints`（开局 2 点、上限 6 点、每战后各队补充 +2 点、课堂发分/答题每累计 2 分自动 +1 点，教师工具栏与 GM 后台均可随时 `+1点`）与 `previousNodeID`（无向随机路网优先向前不折返）；教师端按队显示 **`🎲 红队掷骰 (N点)` / `🎲 蓝队掷骰 (N点)`**，哪队有行动点即可自由选择由哪队掷骰（消耗 1 点，0 点时拦截提示）。`AutoChessMapBoard` 新增 `rollsInCurrentCycle / rollsToTriggerBattle`（不分组 3 骰、2 组 4 骰、3 组 6 骰），顶栏常驻 **`⚔️ 开战蓄力 X/Y 骰`** 进度胶囊，合计达标且当前选路/特技答题收尾后自动触发全体同步进入 2.5D 演武战斗（教师仍可随时点「⚔️ 立即开战」手动提前开打）。
- **去掉抽象「听牌」文案**（`AutoChessWorldMapView.swift`、`AutoChessEngine.swift`）：底栏英雄卡同种同星 2 只跟班提示由 `听牌!` 改为直白的 **`差1合2★` / `差1合3★`**，铜阶转盘条目改为 `"空降 1★ 可合星跟班"`。
- **验证、离屏审图与测试副本**：更新 `AutoChessTests` #20–#21 覆盖原版 `GeneratedMeadowMap` 生成、行动点扣减/0 点拦截/答题自动补点/战后补 2 点、双方合计数满 4 骰触发开战与旧档解码；`scripts/local-build.sh test` 全绿（工程/外观校验、`ProbeCore` 11/11、`AutoChessTests` **22/22**、`ClassroomGameCoreTests` 73/73）；经 `audit-v17` → `audit-v18` 离屏审图确认原版林地/天空岛随机地图、弯曲道路虚线轨迹、开战蓄力与红蓝行动点顶条及「差1合2★」全部清晰无遮挡，并在将垂直镜头偏移由 `+52` 微调至 `+28` 后重跑 `MAC_OPEN=0 scripts/local-build.sh mac`（28s）+ `codesign --verify --deep --strict`（未改 `GameCore`，未重跑 `swift test`）；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`，同步更新 `/Users/liam/Desktop/课堂自走棋玩法完整说明手册.docx`。**未实测边界**：未在可见桌面窗口或真机 iPad + 外接 TV 交互实操连续红蓝自由选队掷骰、满 4 骰自动切战、岔路 2–3 选一与「换图」手感，待用户在独立测试副本实机验收。

## 课堂自走棋沿路平滑行军、底栏真实装备/跟班/双进度条与战后个人伤害承伤战报（2026-12-17，基于 `5e64bcd`，未改版本号、未存档）

响应用户实机试用大地图与战斗后的 5 项直接反馈（「界面行动很混乱，起点到战斗节点和飞一样」「看不见实际的装备」「看不到自己有多少跟班」「积分拿到手没有直观 UI 查看升级进度」「战斗结算要弹出每个人伤害承伤一类的总结」），零修改 `MeadowCampaignSave` 且旧档 JSON 100% 兼容：
- **大地图真正沿路行军、减速节奏与高亮步进轨迹**（`AutoChessModels.swift`、`AutoChessEngine.swift`、`AutoChessCoordinator.swift`、`AutoChessWorldMapView.swift`）：`AutoChessWorldTopology` 新增基于 `roads` 路网的 BFS 最短路 `shortestPathNodeIDs(from:to:)` 与 `polyline(nodeIDs:)`，开战进军（`marchActive`，时长由 `1.85s` 放缓至 `2.40s`）彻底告别起点直飞战门，严格沿真实石板/土路与双桥推进（已在战门扎营的队伍原地整装不乱飞）；骰面实际移动步数调为 `1` 或 `2` 格（里程碑计数仍保留 `1/2/3/4` 步，避免单次掷骰直接飞跃整幕 3 跳），每跳 `0.78s` 缓动步进 + `isMapWalking` 期间防连点锁 + `AutoChessMapWalkTrail` 沿路发光虚线轨迹，行进节奏清晰可读。
- **大地图常驻底栏「全员装备 / 跟班 / 双进度条」与绘本顶栏实时星级条**（`AutoChessWorldMapView.swift`、`AutoChessEngine.swift`、`AutoChessBookAndWheelViews.swift`）：大地图节点 `y` 坐标适度上移留出底部安全区，底边常驻 `AutoChessHeroRosterStrip`（适配 1–6 人）：每人一卡直显阵营/攻击力/`⭐ 积分`/`⚡` 3 格能量、实时动画 **升星 XP 进度条**（`1★→2★ cur/span` 或 `5★+N` 共鸣）与 **孵蛋进度条**（`🥚 cur/interval`）、**3 槽真实装备像素图标**（`MeadowItemIcon` + 5 阶稀有度边框 + `+N` 锻造角标）以及 **3 槽真实跟班像素精灵**（`HD2DMonster` + `1★/2★/3★` 角标 + `+N` 强化 + 2 只相同跟班自动亮起 `听牌!` 提示），骰子结果卡浮于底栏之上互不遮挡；绘本页顶栏 `AutoChessBookTopBar` 同步升级，每人胶囊新增 `跟班数/3` 与底部实时升星 XP 进度条。
- **全过程真实个人战绩统计与战后伤害/承伤/MVP 结算弹层**（`AutoChessModels.swift`、`AutoChessEngine.swift`、`AutoChessCoordinator.swift`、`AutoChessStageView.swift`、`AutoChessTests.swift`）：`AutoChessBattleState` 新增向后兼容 `heroStats: [String: AutoChessHeroBattleStats]`，在 `stepBattle` / `stepLaneUnitsAndDPS` / `applyEnemyRetaliationAndRegen` / `applyCrossLaneEvent` / `resolveShieldQuiz` 中真实归因每名学生的英雄输出、跟班输出、破盾爆发、承伤、护盾吸收、治疗、冲锋首击与答题数/答对数；战后 `AutoChessBattleSummaryOverlay` 自动按总输出排行并颁发 `⚔️输出MVP / 🛡️铁壁 / ⚡破盾` 荣誉标，以红/橙/紫堆叠条 + 蓝承伤条 + `盾抵 / 治 / ✓答` 直观呈现全场个人表现。
- **验证、离屏审图与测试副本**：新增 `AutoChessTests` #22（个人英雄/跟班/破盾伤害、承伤、答题计数累加与旧档无 `heroStats` 解码兼容）；`scripts/local-build.sh test` 全绿（工程/外观校验、`ProbeCore` 11/11、`AutoChessTests` **22/22**、`ClassroomGameCoreTests` 73/73）；经 `audit-v15` → `audit-v16` 离屏审图确认底栏装备/跟班/双进度条、沿路行军、2 组岔路+骰子卡与战后个人战报均清晰无遮挡（并将深底发暗的 `🐾` 换为薄荷绿矢量 `pawprint.fill`）；末次视图微调后 `MAC_OPEN=0 scripts/local-build.sh mac`（30s）+ `codesign --verify --deep --strict` 通过（未改动 `GameCore`，未重跑 `swift test`）；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`，并同步更新 `/Users/liam/Desktop/课堂自走棋玩法完整说明手册.docx`。**未实测边界**：未在可见桌面窗口或真机 iPad + 外接 TV 交互完整体验连续多轮掷骰步进手感、进军转场节奏、绘本发分实时涨条与战后战报交互确认，待用户在独立测试副本实机验收。

## 课堂自走棋分叉支线大地图、6 面特技骰子、多样奇遇节点、答题发动特技与同步集结开战（2026-12-11，基于 `cabbdc8`，未改版本号、未存档）

响应用户关于大地图升级的构想（「充分利用原有地标资源、地图改为有支线、掷骰走路、距离里程碑发奖、走得远奖励多 vs 走得慢节点开得细且不拖堂、多样奇遇节点领小玩意儿、骰子特技结合答题自强/扰敌、并做好多队同步保持打怪交互性」），先梳理优化为「同步探险拍 + 同步集结战门」双拍制并完成纯逻辑内核与 Metal/SpriteKit 实景大地图落地，零修改 `MeadowCampaignSave` 且旧档缺省解码 100% 兼容：
- **菱形分叉支线大地图与原有地标全复用**（`AutoChessModels.swift`、`AutoChessEngine.swift`、`AutoChessWorldMapView.swift`）：新增 `AutoChessMapBoard` / `AutoChessMapNode` / `AutoChessMapEdge`（`AutoChessState.mapBoard` 可选兼容旧档）。每关生成独立清新的分叉探险幕（不分组 7 节点双桥 S 菱形，2 组 11–12 节点双菱形，3 组 11–13 节点三通道；中场混战与终极关自动汇聚至单一大型圣殿），通过真实 Metal + SpriteKit `MeadowLoader` 复用 `NodeRewardCache / Cottage / Wagon / Shrine / Pavilion / Waystone` 与 `SkyRewardCache / Greenhouse / StonePlaza / EmptyGazebo / EmptyWaystone` 等全部既有像素地标与真实双桥/浮岛路网。
- **6 面特技骰子、2 秒选路与自动取舍（快冲里程碑 vs 慢踩精搜）**（`AutoChessModels.swift`、`AutoChessEngine.swift`、`AutoChessCoordinator.swift`、`AutoChessWorldMapView.swift`、`AutoChessStageView.swift`）：`AutoChessDiceFace` 含 `1·精搜`（走 1 格且落点奇遇双倍收获）、`2·稳进`、`3·疾行`、`4·顺风`、`✨2·自强技`、`🧨2·扰敌技`（不分组自动转自强技）。遇岔路暂停并高亮脉冲圈与 `⬆️ 上支线 / ⬇️ 下支线` 卡片 2 秒一键选路；每累计走满 `4` 步触发 **🏅 远征里程碑大奖**（全员 `+3⭐积分` + 随机成员空降 `2★` 跟班，跨关累计清零不重置）；6 种奇遇节点分别产出稀有装备/锻造、下战盲盒加速、全员空降跟班、全员 `+1⚡` + 虚拟羁绊 `+3`、团队祝福与界石共鸣。
- **答题发动地图特技 + 同步集结战门**（`AutoChessEngine.swift`、`AutoChessCoordinator.swift`、`MeadowTeacherCoordinator.swift`、`AutoChessStageView.swift`）：掷出特技骰面或踩中 `🗿 星界界石` 时队列 1 项自强/扰敌特技（`顺风冲锋号 / 秘境双倍收获 / 圣光护体阵 / 霜冻路障 / 怪潮伏击空投 / 奇趣顺手牵羊`）并自动弹出教师端右侧 `QuizDock` 挑题栏（TV 不提前弹题），答对过半立即生效（失败不惩罚并赠 `+1⚡` 鼓励），并可直接传导至下场战斗（开局狂暴 5s / 开局冰冻 5.5s / 开局伏击怪群 / 盲盒提前空降）。率先抵达本关战门的队伍赢得 **🚩 先锋扎营奖**（`+2⭐积分 +1⚡充能 + 开局狂暴 5s`）并原地扎营待战，落后队可补掷或由教师随时点「⚔️ 全员集结开战」100% 同步切入 2.5D 镜像/三列跨界互动战场。
- **验证、离屏审图与测试副本**：新增 `AutoChessTests` #20–#21（分叉地图/岔路/精搜双倍/里程碑/先锋扎营/战前 Buff 消费、特技答题激活与旧档无 `mapBoard` 解码兼容）；`scripts/local-build.sh test` 全绿（工程/外观校验、`ProbeCore` 11/11、`AutoChessTests` **21/21**、`ClassroomGameCoreTests` 73/73）；经 `audit-v13` → `audit-v14` 离屏审图捕获并修复顶部骰子卡与上支线标签重叠问题（将骰子卡锚至地图底边居中并去掉重复吐司、奇遇 `discoveries` 改标 `"reward"`）；末次 SwiftUI 视图微调后 `MAC_OPEN=0 scripts/local-build.sh mac`（29s）+ `codesign --verify --deep --strict` 通过（未改动 `GameCore`，未重跑 `swift test`）；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台重启 `artifacts/ClassroomProbe-AutoChessTest.app`，并同步更新 `/Users/liam/Desktop/课堂自走棋玩法完整说明手册.docx`。**未实测边界**：未在可见桌面窗口或真机 iPad + 外接 TV 交互完整跑完多轮掷骰选路、右侧 `QuizDock` 技能答题与随后集结进战的连续操作，待用户在独立测试副本实机验收。

## 课堂自走棋破盾挑题自动弹出、3–7 选人修复、去前/后排标识与金币、资源梳理与专属 GM 后台（2026-12-11，基于 `4d5c1f7`，未改版本号、未存档）

响应用户实机验收反馈（「破盾题直接弹出题目选择界面」「去掉战斗画面前排/中排/后排标识」「绘本按 `3`/`4` 选人无反应并响提示音」「记分板仍显示金币」「梳理理顺资源并完善 GM 后台」），零修改原有 `MeadowCampaignSave`：
- **修复默认 `3–7` 号选人快捷键未绑定**（`ClassroomTools.swift`）：`ClassroomShortcutAction.defaultKey` 原先仅默认绑定了 `select1="1"` 与 `select2="2"`，导致新环境按 `3–7` 走未处理路径触发系统提示音；现补齐 `select3="3"`…`select7="7"`，双页勾选立即响应无提示音。
- **Boss 锁盾自动弹出右侧挑题栏 + 清理战斗地面排位标识**（`AutoChessCoordinator.swift`、`MeadowTeacherCoordinator.swift`、`AutoChessStageView.swift`）：Boss 锁盾触发 `openShieldQuiz` 时，经 `onOpenShieldQuizDock` 立即自动弹出教师端右侧 `QuizDock` 挑题列表（`autoDraw: false`，TV 保持洁净绝不自动盖题，同一护盾手动 `Esc` 后不重复打扰；破盾失利反震自动退回挑题列表便于再选题雪耻）；移除战斗舞台 `formationRowGuides` 绘制的 `后排/中排/前排`（`后/中/前`）胶囊与虚线，画面更干净。
- **记分板去金币 + 清晰化两核心资源发放条与实时进度反馈**（`ClassroomTools.swift`、`TeacherBookGrantBar.swift`、`AutoChessCoordinator.swift`）：`ClassroomScoreboard` 在自走棋模式下彻底去掉 `金币`，改显 `⭐ 积分 / ✨ 星级 / ⚡ 破盾充能` 与底部队伍补正分；`ClassroomTeamScoreboard` 改显含少人补正的 `队伍总分 / 人均分 / 领跑羁绊`。梳理资源为「`⭐ 积分`（唯一主货币：排名 + 自动升星 + 自动孵跟班）」与「`⚡ 破盾充能`（0–3 格独立能量，破盾每格 +60%）」，`BookGrantDraft` 新增独立 `acEnergy`，将自走棋底栏拆为清晰的 `[⭐ 积分] [发积分 G]` 与 `[⚡ 充能] [发充能 M]`（避免点击一次同时误发两项），且发分/充能吐司与状态栏直接回报下阶升星差值、孵蛋进度或破盾爆发百分比。
- **专属 `AutoChessGMConsole` 后台与纯逻辑 GM 接口**（`AutoChessEngine.swift`、`AutoChessTests.swift`、`AutoChessCoordinator.swift`、`TeacherGMConsole.swift`、`MeadowTeacherDashboard.swift`、`Views.swift`、`MeadowTeacherCoordinator.swift`）：在 `AutoChessEngine` 补齐 7 组守恒型 GM 方法（档案/职业/队伍、积分/星级/XP/共鸣/充能/蓄怒/金冠、跟班增删改星强化、3 槽装备换装与锻造、队伍附加分/虚拟羁绊充能/7 种团队祝福、关卡/目标分/难度/地图主题）并新增 `AutoChessTests` #19 覆盖；在游戏与绘本 `更多 → GM 修改数值` 开放 `AutoChessGMConsole`（附资源说明卡、2 页分栏、全部操作接入 20 步撤销）。
- **验证、独立测试副本与手册同步**：`scripts/local-build.sh test` 全绿（工程/外观校验、`ProbeCore` 11/11、`AutoChessTests` **19/19**、`ClassroomGameCoreTests` 73/73）；`MAC_OPEN=0 scripts/local-build.sh mac`（126s）+ `codesign --verify --deep --strict artifacts/ClassroomProbe.app` 通过；`audit-v12` 离屏审图确认战斗画面已无前/中/后排标识；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台启动 `artifacts/ClassroomProbe-AutoChessTest.app`，并同步刷新 `/Users/liam/Desktop/课堂自走棋玩法完整说明手册.docx`。**未实测边界**：未在可见桌面窗口或真机 iPad + TV 交互验证按 `3`/`4` 响应、Boss 锁盾时右侧 `QuizDock` 自动弹出的焦点衔接与 `AutoChessGMConsole` 全部交互控件，待用户在独立测试副本实机验收。

## 课堂自走棋 2.5D 透视界廊重构、原生 QuizDock 手动破盾出题、快捷奖励条/快捷键全复用与完整手册交付（2026-12-11，基于 `6972ac3`，未改版本号、未存档）

响应用户实机截图反馈（「分界线太丑、透视不对劲、纯色色条观感差」「题库改回类似之前出题样式，破盾题绝不自动弹出」「恢复绘本/战斗快捷奖励发放栏、全套快捷键与小游戏可见联动」「输出完整说明 `.docx` 到桌面」），零修改 `MeadowCampaignSave` 与 `GameCore`：
- **2.5D 单点透视实景石板界廊**（`AutoChessBattleChoreographer.swift`、`AutoChessStageView.swift`）：移除旧版竖直荧光边轨与飘浮水平色带，改由 `Canvas` 严格贴合地面可行走平面（青草林地 `y=334–626`，天空岛经 `audit-v10→v11` 实测像素对齐露台后沿 `y=446–626`）绘制梯形石板/大理石界廊（2 组居中 `x=640`，3 组向外自然张开 `456→408` / `824→872`）、12 块 `u^1.42` 二次近大远小砌块、暗金符文中线、中央椭圆祭坛与穿线涟漪、低饱和度地面氛围罩（冰冻蓝/巨化琥珀）、约 `2×` 近大远小像素锚柱/火盆晶簇，以及羊皮纸队旗角标与黄铜 `VS` 徽章。
- **原生右侧 `QuizDock` 复用、严禁自动弹题与防剧透亮色题卡**（`AutoChessCoordinator.swift`、`AutoChessStageView.swift`、`MeadowTeacherCoordinator.swift`、`ClassroomQuiz.swift`）：`openShieldQuiz(forLane:)` 不再自动抽题或盖屏 TV，仅冻结倒计时并提示教师点击 `选题破盾 (⇧Q)`；复用原生 480pt 右侧 `QuizDock` 实现 `AutoChessQuizDockView`（挑题列表支持切课、`0–6` 筛选、多跑道切换、`QuizPreview` 教师端 `👁` 预览与口头判题；判题视图支持座号竖排、`A–H/不会` 选项网格或 `对/错` 按钮、星级调整与 0.9s 可跳过揭晓）；重写 `AutoChessQuizTVCard` 对齐 `MeadowQuizCard` 亮瓷毛玻璃风格，支持 `Tab` 居中/缩略切换并修复闪卡揭晓前剧透中文释义的缺陷；拦截 `openQuiz` (`Q`)、`openClassQuiz` (`⇧Q`)、`openPractice` (`K/⇧K`)、`canSwitchNotesFlashcard` / `askNoteCard`（绘本备注双击词卡）与 `skipQuizReveal`（含点击画面快进）。
- **双页快捷奖励发放条、全套快捷键、记分板与小游戏联动**（`ClassroomTools.swift`、`TeacherBookGrantBar.swift`、`App.swift`、`MeadowTeacherDashboard.swift`、`Views.swift`、`MeadowPublicOutput.swift`、`AutoChessBookAndWheelViews.swift`、`ClassroomMiniGames.swift`）：扩展 `TeacherBookGrantBar`、`grantKey`（`G` 积分/XP、`M` 大招电池，连按两下用输入框数值）、`1–7` 座号勾选（游戏与绘本双页生效，支持自定义编号）与 20 步状态 `撤销` 到自走棋模式；绘本顶栏学生胶囊支持单击 `+1`、长按 `+2⚡` 与图标拖放，游戏/战斗/小游戏页拖放 `⭐`/`⚡` 时底部浮出带座号的大号学生徽章层；`ClassroomTVOverlays` 记分板接入 `makeMiniGameBridgeState()` 实时展示个人分与队伍平均分；小游戏出题统一走右侧 `QuizDock`（移除旧 `AutoChessMiniGameQuizRow`），并在 `MiniGameStage` 上层叠加 `AutoChessMiniGameLinkRibbon` 实时显示联动状态、`待整备 +N` 与吐司反馈（同步在 `submitActiveQuiz` 补齐 `全班打Boss` 单轮答对回流）。
- **验证、独立测试副本与说明手册**：`scripts/local-build.sh test` 全绿（工程/外观校验、`ProbeCore` 11/11、`AutoChessTests` **18/18**、`ClassroomGameCoreTests` 73/73）；经 `audit-v10` → `audit-v11`（含新增 `16_quiz_tv_flashcard_hidden.png`、`17_quiz_tv_choice_revealed.png`）离屏审图并修复天空岛 3 组界廊远端高出露台后沿的问题；末次 SwiftUI 视图微调后 `MAC_OPEN=0 scripts/local-build.sh mac`（30s）+ `codesign --verify --deep --strict artifacts/ClassroomProbe.app` 通过（未改动 `GameCore`，未重跑 `swift test`）；已刷新并在隔离 `HOME=/tmp/autochess-live-test-home` 后台启动 `artifacts/ClassroomProbe-AutoChessTest.app`；已基于源码精确数值、自绘 3 张中文流程图/曲线图与 `audit-v11` 截图生成并校验 `/Users/liam/Desktop/课堂自走棋玩法完整说明手册.docx`。**未实测边界**：未在可见桌面窗口或真机 iPad + 外接 TV 交互点击验证 `QuizDock` 快捷键焦点流转、`TeacherBookGrantBar` 拖拽手势、小游戏完整对局回流与双屏同步，待用户在独立测试副本实机验收。

## 课堂自走棋队伍阵地实景界碑升级与跨界破壁互动（拍飞小怪 / 界碑盲盒 / 5 种奇趣道具，2026-12-11，基于 `8ad1189`，未改版本号、未存档）

响应用户反馈「队伍间的分割再明显一点，加一点交互的元素能够打破这种隔阂，比如把怪物打飞到对面的场景里，或者一些奇妙道具」，在保持 1 组模式与旧存档 `Codable` 完全兼容的前提下完成纯逻辑内核与演武舞台同步升级：
- **实景阵地分割与主题界碑**（`AutoChessStageView.swift`、`AutoChessBattleChoreographer.swift`）：将旧版 3–4px 细光条升级为实体感符文石界廊（2 组 `32pt` 居中、3 组 `22pt` 分列 `x=426/854`），镶嵌双侧阵营荧光边轨与菱形金纹，上下端按地图主题锚定原生像素建筑（青草林地 `MapPropRuinedPillar` + `MiniGameBrazier`、天空岛 `SkyMarblePillar` + `SkyCrystalCluster`），配双色 `VS` / `红⚔蓝` 徽章；各阵地新增柔和阵营色地面氛围罩、水平上沿色带与 `红队阵地 / 蓝队阵地 / 黄队阵地` 角标（同时内收 `laneSpan` / `clampMobX` 边距避让界碑）；每当跨界怪或道具穿线时触发界碑闪白脉冲、冲击波环与横向抖动。
- **「拍飞怪兽」跨界砸场与真实数值影响**（`AutoChessModels.swift`、`AutoChessEngine.swift`、`AutoChessBattleChoreographer.swift`）：2/3 组 `standardWave` 累积输出与近战冲锋首击填充 `knockoutMeter`，满值即向领先敌方跑道发射 `AutoChessCrossLaneEventKind.flungMob`（每条跑道单局上限软控 4 次防拖堂）：真实全彩像素怪沿高抛物线翻滚飞跃界碑（带轨迹圆点与地面移动阴影），落地盖出淡出焦坑 `MiniGameBrawlCrater` 与 `💥 飞来横怪!` 跳字；若对面仍在清杂兵则按 ~10% `mobMaxHP` 补充血量、略推近敌线 `enemyFrontX - 0.04` 并真实空降一只带 `💥空降!` 微标的杂兵，若在打 Boss 且未锁盾则补 ~5% `bossMaxHP`。
- **「界碑奇趣盲盒」骑墙竞速与 5 种奇趣道具**（`AutoChessModels.swift`、`AutoChessEngine.swift`、`AutoChessCoordinator.swift`、`AutoChessStageView.swift`）：多组激战中定时在界碑正中央空降 `MiniGameChestClosed` 盲盒（3 组轮换左右界碑，答题锁盾时暂停），底部双色实时竞速条由相邻两队伤害拉锯推进，先填满者震开宝箱并确定性掷出 5 种跨界道具（均复用 `MiniGameBrawlItem*` 像素图标并具备真实逻辑效果）：`🧨 弹跳捣蛋炸弹`（炸回对面近战前排重新冲锋+留焦坑）、`🧊 寒冰冻冻弹`（对面全军冰霜地罩并减速 `-28%` 持续 `5.5s`）、`🍄 超级巨化糖`（己方 `+35%` 输出、近战英雄视觉巨化 `1.34×` 并顺手拍飞一只怪到对面）、`💨 疾风顺风鼓`（己方狂暴加速 `6.5s` + 吹退杂兵线 + 团队 `+1` 分）、`🍯 奇趣分享糖罐`（己方全员回血 35% 并复活倒下跟班，同时甩给对面最低血英雄 `+10%` 安慰糖）；教师端多组实战工具栏新增 `🎁 奇趣互动` 菜单支持随时手动拍飞怪、刷盲盒或投放任意道具。
- **验证与独立测试副本**：新增 `AutoChessTests` #17–#18（单组不触发、2 组盲盒生成与竞速开箱、5 种道具效果、3 组界碑轮换、拍飞小怪与旧档 JSON 缺省解码兼容）；`scripts/local-build.sh test` 全绿（`ProbeCore` 11/11、`AutoChessTests` **18/18**、`ClassroomGameCoreTests` 73/73）；经 `audit-v8` → `audit-v9` 静默离屏审图捕获并修复空中翻滚怪因 `hurtAt: now` 锁白的问题（改为 `fm.startedAt` 还原全彩贴图并增强天空岛抛物线轨迹点描边）；最终 `MAC_OPEN=0 scripts/local-build.sh mac`（41s）+ `codesign --verify --deep --strict artifacts/ClassroomProbe.app` 通过（注：末轮 2 处 SwiftUI 视图微调未改动 `GameCore`，未重复重跑 `swift test`）；已刷新并启动独立隔离测试副本 `artifacts/ClassroomProbe-AutoChessTest.app`（`org.personal.classroom.autochess-test`，`HOME=/tmp/autochess-live-test-home`）。**未实测边界**：未在可见桌面窗口或真机 iPad + 外接 TV 交互跑完多组实时抛物线飞行、盲盒开箱与教师端 `奇趣互动` 菜单手感，待用户在测试副本验收。

## 课堂自走棋真实近战走位、冲锋首击与前中后排战术机制落地（2026-12-11，基于 `6871da1`，未改版本号、未存档）

响应用户反馈「近战攻击不能原地发怵，不仅限于动画，要真正影响战斗逻辑和数值，前排后排要划分得当」，在保持原有 `MeadowCampaignSave` 与旧档 `Codable` 完全兼容的前提下完成纯逻辑内核与演武舞台同步改造：
- **14 职业与 22 怪物近远程/站位统一修正**（`AutoChessModels.swift`、`AutoChessEngine.swift`）：新增 `AutoChessEngine.isMelee(classID:)` 与 `AutoChessEngine.isMelee(minionSpecies:)` 作为引擎与表现层唯一数据源，22 种怪物 100% 对齐 `initial-content.json` 的 `attack.range`（修正 `thornTreant`、`mushroomKing` 归入前排近战，`hopShroom`、`brambleSprite` 与 `spellblade` 为中排高速近战切入）；`AutoChessFormationRow` 增补中文标题、受击优先级 `frontPriority` 与初始深度 `deployDepth`（后 `0.10` / 中 `0.24` / 前 `0.38`）。
- **纯逻辑空间接敌、冲锋首击与前排拦截/后排暴露数值**（`AutoChessModels.swift`、`AutoChessEngine.swift`）：`AutoChessLaneBattle` 新增向后兼容可缺省解码的 `enemyFrontX`、`frontlineHolding`、`unitPositions`、`minionMaxHP` 与小数伤害结转字段；`stepBattle` 内部按 `≤0.20s` 子步推进：近战未走到射程前处于 `.advancing` 且**严格 0 输出**；移速快单位更早接敌，奔跑距离 `≥0.14` 首次贴脸触发 **冲锋首击**（`×1.65`，野兽金阶+/狂暴时 `×2.10`）并击退杂兵线，换波、Boss 登场与护盾反震后重置接敌距离迫使近战重新冲锋。贴身后近战获得更高生命系数、前排减伤（最高 16%）、贴身攻击加成（`×1.20–1.26`）与 `+20%` 破盾力；有存活近战贴脸卡位时锁住敌线前进，受击严格按「前排→中排→后排、近战优先、跟班先替英雄承伤」分配（护盾反震同样优先击倒前排，森林羁绊每 3s 真实回血，击破护盾后倒下跟班 60% 血重返战场），后排获得 **前排掩护 `+12%` DPS**；无前排拦截导致敌线压近 `≤0.30` 时后排转入 `.exposed` 受压状态（缓步后撤、**DPS `-25%`**、无减伤承伤）。英雄普攻承伤保留 15% 保底以保证课堂流程稳定进入 Boss 破盾答题。
- **全局按排布阵、真实追击贴脸与默认职业武器**（`AutoChessBattleChoreographer.swift`、`AutoChessStageView.swift`、`AutoChessCoordinator.swift`）：拆除旧版「跟班强行贴在主人前方」的排布，英雄与跟班全部按自身 `back / mid / front` 全局分排；近战锁定最近杂兵持续追击、Boss 战沿弧形 `U` 阵包抄（带奔跑起伏/前倾/扬尘，近身短促 `24pt` 实感突刺，严格受距离与 `.engaged` 门控不再隔空挥砍，`teamShowdown` 同步加严近战射程判定）；未获装备的弓系/法系英雄默认手持 `huntingBow` / `woodenStaff`；舞台新增草地上沿 `后排 / 中排 / 前排` 虚线导轨、实时阵线状态胶囊（`⚔ 前排冲锋接敌中…` / `🛡 前排稳固 · 后排+12%` / `⚠ 后排受压 · 输出-25%`）、`⚠受压` 头顶微标、英雄蓝盾条、跟班受损/力竭状态以及随英雄移动的 `ownerUnitID` 铁壁护盾光罩。
- **验证与独立测试副本**：`AutoChessTests` 新增 4 项测试（#13 映射与角色数值、#14 近战在途 0 伤害与冲锋首击、#15 前排拦截/后排暴露/护盾反震优先前排/旧档 JSON 解码兼容、#16 掩护 vs 受压 DPS 对比与 Boss 登场重置接敌）。完成两轮静默离屏审图 `audit-v6` → `audit-v7`（修复 solo 状态胶囊布局、上移分排标签避开前景岩石、护盾光罩跟随移动、微调 2/3 组怪物边界避免压中线）；运行 `MAC_OPEN=0 scripts/local-build.sh mac`（43s）+ `codesign --verify --deep --strict artifacts/ClassroomProbe.app` 与 `scripts/local-build.sh test`（84s）全通过（`ProbeCore` 11/11、`AutoChessTests` 16/16、`ClassroomGameCoreTests` 73/73）；已刷新并启动独立隔离测试 App `artifacts/ClassroomProbe-AutoChessTest.app`（`org.personal.classroom.autochess-test`，`HOME=/tmp/autochess-live-test-home`）。**未实测边界**：未在可见窗口或真机 iPad + 外接 TV 交互跑完多关动态实时动画（含 `teamShowdown` 混战与完整 2 小时课堂），待用户在独立测试副本验收手感与平衡性。

## 课堂自走棋实机体验大改：战斗节奏与计时加分、左右镜像跨队互动、大体型归属跟班、小游戏级破盾出题与战后确认结算（2026-12-10，基于 `c89b672`，未改版本号、未存档）

响应用户实机试用后的 6 项核心痛点反馈，并单开独立隔离测试副本供直接上手验收，零修改原有 `MeadowCampaignSave` 与用户真实课堂数据：
- **战斗节奏、倒计时与剩余时间加分判定**（`AutoChessModels.swift`、`AutoChessEngine.swift`、`AutoChessCoordinator.swift`、`AutoChessTests.swift`）：取消硬编码 `2.4×` 加速、上调杂兵波次与 Boss 血量系数并新增教师端 `1× / 1.5× / 2×` 倍速切换，让每场战斗持续饱满可读；新增全场倒计时（普通 60s / 中场 75s / 终极 90s，破盾答题时自动暂停计时）及按剩余时间比例评定的 `S (+5分) / A (+3分) / B (+2分) / C (+1分)` 速通时间加分，同步写入个人分与团队总分。
- **取消迷惑的上下分屏，改为左右镜像对称舞台与真实跨队互动**（`AutoChessBattleChoreographer.swift`、`AutoChessStageView.swift`、`AutoChessEngine.swift`）：2 组对抗改用单张完整 4 层地平线的**左右镜像对称演武场**（左红向右、右蓝镜像向左、中线 `VS` 竞速能量柱与顶部实时进度条），3 组对抗改为左/中/右三列并列战区；新增「先手清场狂暴 +30% + 向对手 Boss 注入 8% 护盾干扰」与「率先破盾 +2 团队分 + 跨中线雷电冲击波」真实对抗机制。
- **放大跟班体型并清晰标注归属与战力**（`AutoChessStageView.swift`、`AutoChessBattleChoreographer.swift`）：跟班基础高度大幅提升（1★ ~92pt / 2★ ~110pt 双色光环 / 3★ ~132pt 璀璨金双环+王冠），脚底直显 `主人名 + 实心星级 + ⚔战力` 铭牌，一眼区分归属与强弱。
- **破盾答题控制台对齐其他小游戏 `ClassQuizPanel` 逻辑**（`AutoChessCoordinator.swift`、`AutoChessStageView.swift`）：护盾触发即自动按 `QuizDrawSettings` 抽题投屏；教师端直接展示题干与绿色正确答案、支持一键「换一题 / 题库选题列表 / 口头出题」、选择题自动切换每生 `A/B/C/D/不会` 选项网格（闪卡/口答为 `✓ 对 / ✗ 错`）与一键全员对错，点击主按钮先在 TV 揭晓答案 0.85s 再触发 3D 碎盾。
- **战后确认结算卡与独立测试 App**（`AutoChessStageView.swift`、`AutoChessCoordinator.swift`）：每场战斗结束立刻弹出含速通评级、剩余时间加分、跨队亮点与积分榜的 `AutoChessBattleSummaryOverlay`，底栏提供「✅ 确认并返回大地图 / 📖 确认并回绘本 / ⚔️ 直接进下一关」明确确认感。
- **验证与独立测试副本**：新增 `testBattleTimerBonusPausesOnQuizAndTriggersCrossTeamInterference` 后 `AutoChessTests` 12/12 全绿；完成离屏审图 `audit-v5` 复核（左右镜像舞台、大体型归属跟班、3 列战区与战后 S 级结算卡）；运行 `MAC_OPEN=0 scripts/local-build.sh mac`（28s）+ `codesign --verify` 与 `scripts/local-build.sh test` 全通过（`ProbeCore` 11/11、`GameCore` 全绿含 `AutoChessTests` 12/12 与 `ClassroomGameCoreTests` 73/73）；另外打出独立 Bundle ID（`org.personal.classroom.autochess-test`）+ 隔离 `HOME` 的测试副本 `artifacts/ClassroomProbe-AutoChessTest.app` 供用户直接实机测试。**未实测边界**：未在真机 iPad + 外接 TV 双屏跑完完整 2 小时课堂，待用户在独立测试副本实机验收。

## 课堂自走棋大地图接入真实 Metal/SpriteKit 渲染管线与全舞台离线实拍视觉精修（2026-12-10，基于 `495cef8`，未改版本号、未存档）

响应用户实机截图反馈「这画面能玩？」，彻底拆除首版临时 CoreGraphics 伪地图，改由项目原生 HD-2D Metal + SpriteKit 管线驱动，并通过无弹窗、隔离 `HOME` 的离线实机渲染审图（`-autoChessVisualReview`）完成两轮全场景视觉精修，零修改原有 `MeadowCampaignSave` 逻辑与用户本机课堂数据：
- **大地图切回真实 Metal + SpriteKit 引擎**（`AutoChessWorldMapView.swift`、`GameScene.swift`、`AutoChessCoordinator.swift`、`MeadowPublicOutput.swift`）：移除 `AutoChessWorldBackdropCache` 伪贴图与手画蓝线河道；`AutoChessWorldTopology.makeSceneDefinition()` 直接生成标准 `SceneDefinition`（严格对齐 `RandomMap.swift` 地标宽度与 `y - 26` 路网锚点）交由 `MeadowLoader` → `MeadowRoadMask` → `LivingWorld` → `MeadowShadowRenderer` 渲染，获得真实瀑布/彩虹/蜿蜒河流/湖泊/桥梁/天空岛云海浮岛/天空桥、2048px 实时 PCF 投影、HD-2D 景深泛光及原版像素标牌与飘动胜利旗帜；`GameScene` 新增默认关闭的 `autoChessSandboxMode` 钩子隐藏旧版演示旅人，战斗中自动暂停 `MTKView`（零 GPU 空耗），双屏公开窗口使用 `AutoChessMetalMapMirror` 同步快照无冲突。
- **行军与驻扎编队去重叠**（`AutoChessWorldMapView.swift`）：英雄按真实采样道路折线纵队行军、驻扎时在广场周边均匀展开（附着地接触阴影），行军抵达横幅移至缩放容器外固定屏顶，彻底消除名牌堆叠与顶栏碰撞。
- **战斗舞台 4 层顺序、地面站位与平行跑道精修**（`AutoChessStageView.swift`、`AutoChessBattleChoreographer.swift`）：修正林地 4 层景深顺序与 `MeadowPartyStageView` 一致（`FarForest → Ground → Midground → 角色与特效 → CleanForeground`），移除贴在天空/树冠上的多余平贴地标；收紧单场站位至草地/大理石露台安全区间并采用对角错位排布与脚底椭圆接触阴影，避免底排英雄被前景草遮挡或名牌互撞；`⚡ 答题破盾` 胶囊改为垂直叠放在 Boss 血条正上方；2/3 组平行跑道取消底边前景草并改用 `scaleEffect(anchor: .bottom)` 零偏移铺满草地（消除 3 组模式底部黑条与黄队遮挡）。
- **离线实机视觉核验与全量构建测试**（`App.swift`、`AutoChessWorldMapView.swift`）：新增 `-autoChessVisualReview <dir>` 静默离屏审查入口（在 `didFinishLaunchingWithOptions` 完成 GPU 合成后立即退出、零弹窗、零触碰 `~/Library/Application Support/ClassroomMeadow`），逐张目视核验 `01`–`08` 共 8 组 1280×720 实机画面（青草林地/天空岛真实 Metal 大地图、双组行军、林地与天空岛 3D 护盾 Boss 战、2/3 组平行跑道、终极古龙伤害拔河）。最后一次源码编辑后运行 `MAC_OPEN=0 scripts/local-build.sh mac`（22s）+ `codesign --verify --deep --strict artifacts/ClassroomProbe.app` 全通过，再跑 `scripts/local-build.sh test` 全绿（配置/外观校验、`ProbeCore` 11/11、`GameCore` 全绿含 `AutoChessTests` 11/11 及 `ClassroomGameCoreTests` 73/73）。**未实测边界**：未在可见桌面窗口或真机 iPad + 外接 TV 双屏上交互跑完一整堂课动态动画（实机交互手感与双屏同步待用户打开最新 `artifacts/ClassroomProbe.app` 核验）。

## 课堂自走棋视觉与演武升级 v2（V2-A + V2-B + V2-C 全量落地，基于 `e19d9dc`，未改版本号、未存档）

响应用户要求「按 v2 企划改进」，对照 `design/课堂自走棋视觉与演武升级企划_v2.txt` 完成全部三个阶段（V2-A / V2-B / V2-C）视觉与演武改造，保持 `auto-chess/` 独立隔离、零修改原有 `MeadowCampaignSave` 逻辑：
- **V2-A 去黑盒、4 层视差舞台、2.5D 地面演武与真 3D 护盾**（`AutoChessBattleChoreographer.swift`、`AutoChessStageView.swift`）：彻底拆除黑色半透明卡片框、紫色 `Circle()` 护盾占位与黑底文字整备日志；林地关接入 `MeadowCampWide*` 4 层视差舞台与实景道具，天空岛关接入 `SkyBattleStageWide` + `Sky*` 地标；2/3 组平行跑道改用 `MapTrailFence` / `SkyBridgeHoriz` 天然实景分隔。新增 `AutoChessBattleChoreographer` 驱动 30fps 实景打斗：真多品种杂兵涌潮（3–5 只独立实体 + 40 帧溶解死亡 + 爆金星飞向英雄）、跟班上地面独立冲锋/齐射 `HD2DPixelFXProjectile` 弹道雨、弹簧跳字 `MeadowBattleNumber`、60ms 顿帧/震屏/闪白、五大阵营周期实景特效、4 套真 3D Boss 像素护盾（`bossShieldNature/Dragon/Astral/Iron` 的 `Form/Idle/Hit/Break` 前后分层渲染），以及 4 秒地面实景空降三合一整备秀。
- **V2-B 大地图战役沙盘与战间自动行军**（`AutoChessModels.swift`、`AutoChessSetupSheet.swift`、`AutoChessWorldMapView.swift`、`AutoChessCoordinator.swift`、`AutoChessTests.swift`）：`AutoChessConfig` 新增 `mapTheme: MeadowMapTheme?`（旧档默认回退 `.meadow`）；开局页新增「🌿 青草林地 / ☁️ 天空岛」主题切换；新增 `AutoChessWorldMapView` 自动生成不分组 S 型 / 2–3 组平行汇聚推进线，闲置时全景驻扎、开战前播放 1.85 秒自动行军插旗 + `1.0→1.28` 推镜切入实战舞台（支持一键跳过）。
- **V2-C 中场开放式物理混战、终极火花拔河与转盘流光**（`AutoChessBattleChoreographer.swift`、`AutoChessStageView.swift`、`AutoChessBookAndWheelViews.swift`）：中场 `teamShowdown` 升级为 2 组面对面索敌冲杀 / 3 组浮岛围攻中央黄金宝箱的 2D 物理混战；终极 Boss 拉满 `390pt` 压迫感并强化 2/3 色伤害占比拔河条实时对抗火花；课间转盘中奖后追加流光飞入动画。
- **工程与验证状态**：更新 `native/tools/generate_xcode_project.py` 与 `ClassroomProbe.xcodeproj`；最后一次源码编辑后运行 `MAC_OPEN=0 scripts/local-build.sh mac` 编译 Release `artifacts/ClassroomProbe.app` 并通过 `codesign --verify`（106s），再跑 `scripts/local-build.sh test` 全通过（配置/外观校验、`ProbeCore` 11/11、`GameCore` 全绿含 `AutoChessTests` 11/11 及 `ClassroomGameCoreTests` 73/73）。**未实测边界**：遵守桌面与课堂数据保护约束，未启动 App 弹窗或做真实课堂/真机 iPad 目视实测，待用户实机核验视觉效果。

## 课堂自走棋主玩法 Phase 2–4 全链路实机可测落地（2026-12-10，基于 `d642758`，未改版本号、未存档）

响应用户要求「继续工作到我能够实机检测的程度」，完成 Phase 2 + Phase 3 + Phase 4 全部表现层与交互链路接入（`ClassroomProbe`），与原有大地图模式 100% 独立并行、零修改任何 `MeadowCampaignSave` / `GameState`：
- **入口、开局与独立存档协调**（`AutoChessCoordinator.swift`、`AutoChessSetupSheet.swift`、`MeadowTeacherDashboard.swift`、`MeadowTeacherCoordinator.swift`）：首页与「更多 → 行程」并列新增「⚔️ 自走棋大闯关（测试版）」入口；支持赛制切换（不分组固定达标 / 2 组红蓝 / 3 组红蓝黄）、课长预设（`T=100/200/300`）、目标分/单人达标线/难度/波数配置、实时节奏预览、一键导入已有班级（继承自定义外观）及 `auto-chess/` 独立续档。
- **绘本备战浮条、小游戏打通与课间四档转盘**（`AutoChessBookAndWheelViews.swift`、`Views.swift`、`ClassroomMiniGames.swift`、`MeadowPublicOutput.swift`）：绘本/PPT 公开屏与预览顶边新增可收起 `≤38pt` 备战状态浮条（进度、积分、星级、电池与飞星/微提示）；教师端绘本底部提供极简喂棋条（单击 `+1`、长按或 `+2⚡` 按钮 `+2 & +1⚡`、全班齐读、`🎡 课间转盘`、`⚔️ 进战场`）；现有 5 款小游戏与大乱斗通过纯内存 `GameState` 桥接直接在自走棋中运行并把收益回流至自走棋军团；复用 `MeadowPrizeWheelView` 实现勾选特定学生的铜/银/金/星穹四档转盘，抽中自动入阵。
- **1280×720 HD-2D 演武舞台、破盾出题与终极拔河**（`AutoChessStageView.swift`）：复用 `HD2DBattleHero` / `HD2DMonster` / `HD2DPixelFXEffect` 实现战前 5 秒 3 阶段整备瀑布流（支持一键跳过）、不分组三排宽屏战场、2/3 组平行跑道（3 组每生≤2跟班）、2 组面对面 PK / 3 组三角浮岛大乱斗、终极 Boss 2/3 色实时伤害占比拔河条、Boss 锁血护盾定格出题破盾（支持从 `QuizLibrary` 抽题投屏或口头一键判对错、蓄怒满血复活×200%暴击）、切回绘本暂停保存与无损续战，以及课终冠亚季/MVP 荣誉榜。
- **工程与验证状态**：同步更新 `native/tools/generate_xcode_project.py` 与 `ClassroomProbe.xcodeproj`；最后一次源码编辑后运行 `MAC_OPEN=0 scripts/local-build.sh mac` 编译 Mac Catalyst Release 至 `artifacts/ClassroomProbe.app` 并通过 `codesign --verify`（140s），再跑 `scripts/local-build.sh test` 全部通过（配置/外观校验、`ProbeCore` 11/11、`GameCore` 全绿含 `AutoChessTests` 10/10 及 `ClassroomGameCoreTests` 73/73）。**未实测边界**：为保护本机既有课堂数据，未在本机启动运行 `ClassroomProbe.app` 做交互点击与目视复核，亦未在真机 iPad / 外接 TV 上实测完整 2 小时课堂流程，待用户实机检验。

## 课堂自走棋主玩法 Phase 1：纯逻辑内核、独立存档与 260 次作答压测落地（2026-12-10，基于 `cc0a5f8`，未改版本号、未存档）

响应用户要求将 `design/课堂自走棋主玩法企划_v1.txt` 拆分为 4 个阶段并启动制作，本轮完成 **Phase 1（`GameCore / MeadowWorldSupport` 独立纯逻辑内核与全量单测）**，零修改任何既有 `MeadowCampaignSave` / `GameState` / 大地图逻辑文件：
- **核心数据与配置**（`AutoChessModels.swift`）：定义赛制（不分组固定达标 / 2–3 组对抗）、课长预设（`T=100/200/300`）、五大阵营（森林/野兽/烈焰/铁壁/星穹，全覆盖 14 职业与 22 怪物）、三排站位（前/中/后）、跟班与主英雄、整备瀑布流队列、5 款小游戏与大乱斗统一回流事件、4 档转盘奖励与完整 `Codable` 战中快照（支持切回绘本无损续战）。
- **确定性纯逻辑引擎**（`AutoChessEngine.swift`）：实现人均预期基数 `B = max(12, round(T / N))` 自适应升星（1★–5★ + 5★ 后神化共鸣永不封顶）、少人组自动补正 `ratio = M / k`（个人积分记真实值，XP/蛋进度/团队分按 `ratio` 折算）、3 槽位级联三合一合成与满槽溢流强化/锻造转化、50%/35%/15% 智能引力发牌、零弹窗自动穿戴与无限 `+N` 熔炼锻造（含 8 套套装与星穹 5 阶神装）、战中锁血护盾不可挂机跳过与答对破盾/蓄怒雪耻复活、以及 4 档转盘确定性抽取直接生效（含确定性 UUID 与 RNG 状态回放）。
- **独立隔离存档**（`AutoChessSaveStore.swift`）：独立存储于 `~/Library/Application Support/ClassroomMeadow/auto-chess/`，绝不读写原有 `MeadowCampaignSave`。
- **单测与压测结果**：新增 `AutoChessTests.swift` 共 10 项测试全部通过（14 职业与 22 怪物全映射、260 次连续作答压测含 3 组视觉≤2跟班限制、级联三合一与溢流、智能引力统计学检验、自动换装锻造与套装、2/3 组少人补正、Boss 锁血护盾防挂机与蓄怒满血复活、5 款小游戏回流与整备队列排序、4 档转盘确定性回放、战斗中途存读档与模拟旧存档 SHA-256 零变动）。`scripts/local-build.sh test` 全通过（`ProbeCore` 11/11、`GameCore` 全通过含新增 `AutoChessTests` 10/10 及 `ClassroomGameCoreTests` 73/73）。**未实测 / 后续阶段**：Phase 2（测试入口、绘本顶栏备战浮条、小游戏 UI 联动、课间转盘界面）、Phase 3（1280×720 HD-2D 自走棋演武战场与破盾出题界面）及 Phase 4（组间 PK/三方浮岛大乱斗/终极 Boss 伤害拔河与真机实测）尚未实现。

## 全新「天空岛」主题地图与战斗舞台完整落地（2026-12-10，基于 `2b9dfd8`，未改版本号、未存档）

响应用户要求「做一个新的天空岛主题的地图，分步实施」并选定视觉方向 A（明朗晴空古遗迹风：晴空漂浮云海、暖金翠绿高地草坡、白石金纹古遗迹与天空桥），分 6 个阶段完成全链路实现，零改动 837 项锁定原文件且 100% 兼容原有「青草林地」存档：
- **1. 数据模型与新地图界面**（`RandomMap.swift`、`SceneDefinition.swift`、`MeadowMapSettingsViewController.swift`）：新增 `MeadowMapTheme`（`.meadow` / `.skyIsland`，旧档缺省回退 `.meadow`）；新地图设置页新增主题分段切换与天空岛晴空浮岛缩略图；天空岛节点自动命名（浮空营地、云端哨塔、苍穹圣殿、云间补给、浮石广场）。
- **2. 浮空群岛地形与天空桥规划**（`MeadowRoadMask.swift`、`MeadowLoader.swift`、`LivingWorld.swift`、`MeadowAmbientLife.swift`）：新增 `planSkyArchipelago`，按节点规模聚类生成 2–7 座独立浮空主岛 + 外围装饰小浮石，采用包围盒加速零分配 SDF 与 Voronoi 云渊分隔（保证岛间干净云海通道且绝不裁切建筑），跨岛道路自动布设精准对齐的横/竖天空桥并在超宽云渊自动补踏脚小浮石；所有树木/花草/装饰严格约束在岛面内且过滤林地专属池塘/山脉/兔子/松鼠，保留高空飞鸟与飘叶花瓣。
- **3. 晴空云海与浮空岩壁 Metal 着色器**（`ShadowLabShaders.metal`、`MeadowShadowRenderer.swift`）：通过 `biome.plunge.w` 切换至专用 `skyIslandGroundFragment`（不触碰林地着色分支），扩展天空网格实现超宽屏无黑边满屏晴空与三层动态视差积云海、远景浮石剪影、岛底高空云面投影、精确距离场的 16–64px 浅灰白石灰岩浮空锥形岩底（带悬垂金绿草唇与云雾柔化）、暖金翠绿岛面草地与白石金纹大理石石板路、岛面专属冷天蓝 PCF 实时阴影。
- **4–5. 16 枚天空岛专属 HD-2D 像素素材与崖边云瀑氛围**（`Assets.xcassets/Sky*.imageset`、`ShadowLabGeometry.swift`、`LivingWorld.swift`、`RandomMap.swift`）：新增并零紫边扣图安装 16 组专属像素素材（`SkyBridgeHoriz/Vert`、`SkyCampDock`、`SkyBossSanctum/Altar`、`SkyCombatTower/Bastion`、`SkyRewardCache/Greenhouse`、`SkyEmptyGazebo/Waystone`、`SkyStonePlaza`、`SkyTreeGold`、`SkyTreeBlossom`、`SkyCrystalCluster`、`SkyMarblePillar`），同步配置地标徽章屋顶高度与阴影投射表，并在岛屿南崖边缘生成动态云海瀑布与散雾喷沫。
- **6. 天空岛战斗舞台联动**（`Assets.xcassets/SkyBattleStageWide.imageset`、`MeadowPartyStageView.swift`、`MeadowPartyBattleView.swift`、`MeadowBattlePreviewView.swift`、`GameViewController.swift`）：新增 2000×917 宽幅晴空大理石云海战斗露台背景板，进入天空岛行程战斗时自动切换为天空岛战斗舞台并保持英雄/怪物站位透视对齐。
- **测试与实测边界**：`testSkyIslandThemePreservesAcrossEditsAndCampaignSaveRoundTrip` 补充覆盖天空岛专属 `Sky*` 地标与无林地池塘校验；`scripts/local-build.sh test` 全通过（含 837 项锁定原文件校验、`ProbeCore` 11/11、`GameCore` 73/73），`MAC_OPEN=0 scripts/local-build.sh mac` Release 编译通过且 `assetutil` 确认全部 17 组新素材编入 `Assets.car`。通过隔离 Mac Catalyst 渲染宿主（纯内存 `persist: nil`，零改动本机课堂数据）完成 12 节点全图/近景、30 节点巨型群岛与天空岛战斗舞台实景目视复核。**未实测**：真机 iPad / 外接 TV 实时跑 30 节点拖动帧率、以及在真实 App 内点击新建天空岛行程走完一场完整战斗与读档流程（代码与单测已验证）。

## 新地图“小游戏”单独一类、拖动排序不再闪名字、试炼塔奖励滚动同步公开屏（2026-12-05，基于 `a8cc939`，未改版本号、未存档）

用户反馈：地图自定义里空地不要和小游戏挂钩；拖动学生顺序时名字会闪；试炼塔奖励很多时，教师端拖动奖励列表，公开屏不跟着滚。
- **小游戏单独一类**（`RandomMap.swift`、`MeadowMapSettingsViewController.swift`）：`MeadowMapConfiguration` 新增 `miniGames`（与战斗/首领/补给/空地并列，总数 = 1 + 各类之和），设了它时“空地”全部是商店，小游戏点另算；新地图页默认“巨型 · 30”为空地（商店）2 · 小游戏 5。改空地或小游戏数量时，只和战斗（再补给、首领）互相加减，二者互不影响；改总数时保持分开。上一版的 `arcade`（空地里几个是小游戏）只为读旧存档保留，不能与 `miniGames` 同时设。状态行写“空地（商店）n · 小游戏 m”；小标签加宽到 42pt，“小游戏”不再折行。
- **拖动排序**：原来手指每过半行就把两行的姓名/外观/职业互换一次，名字在手指下跳动；改为拖动时只移动行的位置（其他行滑开让位），松手时一次性重排数据，同一帧内行归位，画面无跳变。
- **试炼塔奖励滚动同步**（`TrialTowerViews.swift`、`ClassroomMiniGames.swift`）：结算墙的学生列表（竖向）与每人的装备卡（横向）在教师端照常滚动并记下位置（`TowerScrollMirror`，只有这些滚动区观察它，滚动不重绘整个舞台）；公开屏按同一位置显示（不能自己滚）。每次结算从顶部开始。
- **测试**：新增 `testMiniGameCountIsItsOwnCategoryAndEmptyPlacesStayShops`（各规模/种子；改小游戏不动空地、改空地不动小游戏；生成的小游戏点/商店数量精确；同配置同结果；开行程存读档一致；改总数保持分开；与旧 `arcade` 混用、超出总数报错）；`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过并已装回用户自己的 App 重新打开。
- **实测**（单独测试副本、假用户目录，不碰课堂数据）：新地图页默认空地 2 · 小游戏 5；空地改 4 后小游戏仍 5（战斗 12→10）；小游戏改 8 后空地仍 2（战斗 12→9）。四名学生拖 Amy 的 ≡ 从第 1 位到第 3 位：拖动中其他行滑开、名字不变，松手为 Ben、Cat、Amy、Dan。**未实测**：试炼塔奖励滚动同步（要打完一整局试炼塔且奖励多到需要滚动，只有代码）；拖动中被拖行左侧编号仍显示原编号，松手后才更新。

## 全班打Boss 掉落改成和战斗掉落一样、小游戏结束后全员免费转盘（2026-12-05，基于 `3df39f9`，未改版本号、未存档）

用户反馈：全班打Boss 没有掉落提示（要和战斗掉落一样）；其他小游戏打完如果有转盘奖励，所有人都可以免费抽，档次由老师定。
- **Boss 掉落**（`ClassroomMiniGames.swift`）：Boss 倒下约 0.9 秒后，每位学生的史诗/传说装备从 Boss 身上弹出、落地弹一下，停在品级光柱里，头顶写“品级 · 装备名”和“给 某某”（相邻两件的字上下错开），然后飞向该学生并炸开拾取光（`BossLootShower`，照战斗的 `MeadowLootShower` 做的 SwiftUI 版）；飞完弹出与战斗结束相同的“获得物品”卡（`MeadowGainPopup`，标题“击败 Boss”、史诗掉落横幅、每人一行装备），公开屏与教师预览同一画面。点底栏“收下”或点教师预览收起，之后才显示“胜利！”。发放规则不变（每人一步 GM 修改，可撤销）。
- **全员免费转盘**：翻牌寻宝结束、答题赛跑冲线时，每位学生各得一次免费抽奖（原来只给获胜方）；守护营地胜利、无尽试炼塔锁定传承本来就是全员。商店转盘打开后老师选档位（铜/银/金/星穹），成员栏切换学生，每人“奖励 · 免费抽一次”。底栏按钮改名“全员转盘”（有剩余免费次数时写“剩 n 次免费”）；营地失守显示“营地失守，没有转盘”。赛跑礼物格、擂台连胜 3 场的转盘仍只给那一方/擂主。
- **实测**（单独测试副本、假用户目录，不碰课堂数据）：全班打Boss 两人打 4 题击倒洞穴巨魔，看到两件史诗装备弹出、光柱和“给 P1 / 给 P2”，随后“击败 Boss · 史诗掉落 · P1 暗影双刃、P2 秘银板甲 · 收下”卡，点“收下”后出现“胜利！”；翻牌寻宝 4 张牌 P1 配完两对，约 2.6 秒后自动打开商店转盘，P1、P2（0 对）都显示“奖励 · 免费抽一次（剩 1 次）”。改了掉落文字错开后重新构建，错开的效果没有再看一遍。**未实测**：赛跑冲线（规则同翻牌，只改了发给谁）、6 人时掉落的排布、公开窗口上的画面。`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过并装成用户自己的 App。

## 新地图“小游戏”数量设置（2026-12-05，基于 `6a748a8`，未改版本号、未存档）

用户要求在新地图里看到小游戏的配置条。新地图页“空地/岔路”下面加一行“小游戏”（输入框+滑块，0 到空地数），旁边写“空地 n 个：小游戏 x · 商店 y”；默认约三分之二（`MeadowMapConfiguration.defaultArcade`，7 个空地默认 5 个），改空地数时跟着变，手动调过后只在超出空地数时收回。
- **核心**（`RandomMap.swift`）：`MeadowMapConfiguration.arcade`（可选，nil=旧规则按种子逐点决定，旧存档不变）；设了数量时生成器按种子在空地点里挑这么多个写成 `siteConfiguration` 小游戏点，其余空地写成商店，所以缩略图、全屏预览和开出来的行程完全一致；超出空地数报错。状态行写“空地 7（小游戏 x · 商店 y）”。
- **测试**：新增 `testNewMapMiniGameCountSetsExactlyThatManySpotsAndTheRestAreShops`（各规模/种子、0/1/一半/全部，同配置生成结果相同，开行程带存档写入并读回一致，超出报错）；`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过并已装成用户自己的 App（`artifacts/ClassroomProbe.app`，装前数据备份在 `~/ClassroomBackup-20261205-1250`）。
- **实测**：在单独的测试副本（另一个 Bundle ID、假用户目录，不碰课堂数据）里打开新地图：默认 30 地点“小游戏 5 · 商店 2”，缩略图 5 个“戏”2 个“商”；改成 2 后缩略图变 2 戏 5 商；点开始新行程成功开出行程，存档里正好 2 个小游戏点、5 个商店。**未在用户自己的 App 里操作**；上一版“创建不了地图”的问题在测试副本与单测里都没有复现，需用户实际试用确认。

## 打过的地点自动刷新（远离 / 新的一课）、GM 掉落只对个人、删掉失物与清泉、地图预览显示小游戏点（2026-12-05，基于 `f61f1ee`，未改版本号、未存档）

用户选定刷新触发方式 B+C，并要求 GM 爆率只改个人、删掉老的失物和泉水、新地图预览里看得到小游戏点。
- **地点刷新**（核心新增 `NodeRefresh.swift`，`GameState.swift` 的 `NodeRefresh`、新命令 `refreshNodes(_:reason:)`，`TeacherPlayerEdit.swift`）：打完的地点（怪物全倒、补给已领、事件已做）会换上新内容，建筑不变：战斗点按离营地远近出 1–2 只新怪（按当前难度，不出首领，原倒下的怪物移走、新怪沿用 m-地点-1…3 编号）；补给点补满（原金币的 70–120%，一半概率加小药水）；空地点变成商店或小游戏点。营地、首领、有人站着的地点不刷新。两种触发：①**远离**——每次到达地点后，若某个打完的地点离所有学生都在 10 步路以上，最远的那一个刷新（一次一个）；②**新的一课**——每天第一次打开这个行程时，随机刷新最多 3 个打完的地点（行程第一次打开只记日期，`MeadowCampaignSave.lessonDay`，旧档没有此字段照常读）。每次刷新是一步历史（“地点刷新（远离/新的一课）”），可撤销。App：到达时状态栏写“🔄 地点刷新（远离）：某地（出现新怪物）”，开行程时写“🔄 新的一课：… 刷新了”（`GameViewController.announceRefresh`、`MeadowTeacherCoordinator.install`）。没有做专门的刷新动画，只有提示和地图标记更新。
- **GM 掉落只对个人**（`GameUnit.dropOverrides`：学生 id → 掉落表，替换上一版的 `dropOverride`；命令改为 `setMonsterDrops(unit:student:drops:)`）：改的是某位学生自己掷的掉落，物品和金币都只给他；队友照旧按目录掉落掷，目录金币照旧平分。GM 掉落面板加“给谁调”（默认当前选中的学生，列出本场参战学生），每人显示“已改”。上一版 `dropOverride` 只在未提交的那一版存在过，存档不需要兼容。
- **删掉失物与清泉**（`CampaignSites.swift`）：空地点按种子只出商店（原来是商店的地点不变）或小游戏点（原来是失物/清泉的地点），新旧行程都这样，所以旧行程里还没去过的失物/清泉会显示成小游戏点；地点服务菜单只剩“小游戏点”“商店”。之前新行程开局另外指定小游戏点的规则（`arcadeNodes`）去掉。老师以前手动设成失物/清泉、存在存档里的地点照旧能用。**注意：地图答题点原来就是失物地点（有题库时失物变答题），现在不再生成**，答题改走指定答题/全班题与小游戏点。
- **地图预览**：新地图页的小缩略图上，空地点按种子画成“商”（橙）或“戏”（青）；全屏“地图预览”里空地点也显示商店/小游戏图标；生成说明文字改为“空地点为行商或小游戏点”。
- **测试**：`MonsterDropAndArcadeTests` 重写为 7 项（个人掉落只给本人、队友不变、撤销与存读档；非法值与已结算；空地点只有商店/小游戏点且预览与行程一致；小游戏点配置与完成；种子不再出失物/清泉；远离刷新最远的打完地点、可撤销、存读档；新的一课第一次只记日期、同一天不重复、换一天刷新 3 个且不碰营地/首领/有人的地点）；失物/清泉/答题相关旧测试改为先由老师把地点设成失物/清泉再测。`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。
- **实测与未实测边界**：**未在 App 里实测**（另一个会话同时在本仓库改课件并可能开 App，为免覆盖课堂数据没有开 App）。需用户实测：开行程时的“新的一课”提示（今天第一次打开会只记日期，明天起才刷新）、走远后到达时的刷新提示与地图标记变化、GM 掉落面板“给谁调”、新地图缩略图与地图预览里的商/戏标记。

## PPT 显示补全：表格、图表、SmartArt、自定义形状、主题字体与嵌入字体、动画与切换（2026-12-04，基于 `be6eb40`，未改版本号、未存档）

用户反馈导入的 PPT 仍显示不全，要求 PPT 显示功能完备、支持绝大多数字体和动画。原解析只读文字框、图片和少数预设形状：表格、图表、SmartArt、自定义形状（custGeom）、组合旋转/翻转、项目符号与编号、渐变、阴影、虚线箭头都会缺失或画错，动画只认十来种进入效果。
- **解析**（核心 `PPTXReader.swift`、`PPTXStyle.swift`、新增 `PPTXGeometry.swift`、`PPTXChart.swift`）：
  - 表格（graphicFrame `a:tbl`）：按 `tableStyles.xml` 与内置“中度样式 2”取首行/带状行颜色，支持合并单元格（gridSpan/rowSpan/hMerge/vMerge），单元格边框画成线条；图表读 `c:chartSpace` 的缓存数值与标题/图例；SmartArt 读 PowerPoint 存的 `diagramDrawing`（含 txXfrm 文字框）；OLE 对象用其预览图；`mc:AlternateContent` 取回退内容。
  - 组合：多层 chOff/chExt 变换并带上组合的旋转与翻转；组合里的元素记下所属组合 id（`owners`），作用在组合/表格/图表上的动画能找到它们。
  - 形状：预设形状的调整值（adj）、自定义路径（custGeom 按 guide 计算）、渐变/图片填充、透明度（alpha，颜色写成 8 位）、阴影（outerShdw/effectRef）、虚线、箭头、旋转与翻转、图片裁剪与透明；文字：项目符号（含 Wingdings/Symbol 映射成 Unicode）与自动编号（阿拉伯/罗马/字母/圈号/中文“一、”等）、行距/段前段后/缩进、上下标、字距、删除线、高亮、全大写、超链接颜色、竖排、不换行、自动缩小；渐变背景；读出 PPTX 里嵌入的字体（EOT 解包，MicroType 压缩的跳过）。
- **字体**（新增 `DeckText.swift`）：常见 Office 中文/英文字体映射到系统字体（微软雅黑/等线→苹方，宋体→宋体-简，楷体→楷体-简，仿宋→华文仿宋，隶书→隶变-简，幼圆→圆体-简，华文行楷/魏碑/娃娃体/手札体等，Arial/Calibri→Helvetica Neue，Times→Georgia 等），系统可下载的字体在导入时下载（最多等 8 秒），PPTX 嵌入字体直接注册；中英文分别取 latin/ea 字体（cascade），缺粗体/斜体时用描边和倾斜模拟；替代字体在导入报告里写“字体 X 以 Y 显示”。
- **绘制**（`DeckRenderer.swift`、新增 `DeckShapes.swift`、`DeckChart.swift`）：约 180 种预设形状（箭头、标注、流程图、星形、旗帜、卷轴、括号、弧形等）与自定义路径；图表画柱形/条形（簇状/堆积/百分比）、折线、面积、散点、饼图/圆环、雷达图，带坐标轴网格、数值与图例。
- **动画与切换**（核心 `PPTXAnimations.swift`、`DeckPlayback.swift`）：进入/退出新增擦除、百叶窗、劈裂、圆形/菱形/加号/方框扩展、轮子、缩放、弹跳、浮入、旋转、翻转、回旋等；强调效果：陀螺旋转、放大缩小、透明、跷跷板、闪烁、脉冲，支持重复与自动翻转；动作路径（animMotion）；触发器动画（interactiveSeq）按点击接在后面；切换新增覆盖、揭开、擦除、分割、圆形、时钟、缩放、经黑淡入。翻到下一次点击时上一次的动画直接跳到结束状态。只有媒体播放类动画会提示跳过。
- **实测与未实测边界**：新增 2 项核心单测（内存 PPTX 覆盖表格合并/单元格颜色/边框、组合旋转与 owners、custGeom、透明色、Wingdings 符号与自动编号、iris/路径/放大动画与经黑切换；编号/符号/EOT 解包/动作路径/组合变换）；`scripts/local-build.sh test` 全通过（core 11/11、GameCore 73/73），Mac Catalyst Release 编译通过（另一会话同时在 `native/catalyst-build` 构建，本次改用临时构建目录）。用本机已导入的几份课件（在会话草稿目录用 Mac Catalyst 命令行渲染器逐页渲染，未入库）目视对比：原先缺失的表格页、被裁切的标题、旋转形状、实心色条里的文字都已正常显示。**未实测**：没有在 App 里打开课件逐页点击播放动画与切换（只看了每页全部动画结束后的静态画面）、系统字体在线下载、iPad 与外接 TV 上的效果；没有用 PowerPoint 导出图片逐页比对。课件重新打开即重新解析，已导入的课件不用重新导入。

## GM 调整怪物掉落、地图新增“小游戏点”（2026-12-04，基于 `c6f37ae`，未改版本号、未存档）

用户要求：GM 工具能调整当前战斗中怪物的装备掉落；地图新增能进入小游戏的节点类型。另提出“打过的节点自动刷新成随机节点”，触发机制待讨论，本轮未实现。
- **GM 调整怪物掉落**（核心 `GameState.swift`、`Catalog.swift`、`Rules.swift`、`GameEngine.swift`、`TeacherPlayerEdit.swift`、`CampaignSiteAccess.swift`；App `TeacherDropConsole.swift`、`TeacherGMConsole.swift`）：怪物单位新增可选 `dropOverride`（为空即按目录掉落，旧档不变），新命令 `setMonsterDrops(unit:drops:)`（战斗内外都可，已结算掉落的怪物不能改；物品须在目录内、数量 1–99，金币 1–9999，概率 0–100%，最多 12 条，空列表=不掉落，nil=恢复默认），进历史并可用 GM 窗口的“撤销最近一次GM/发放”撤销。结算时 `rewardDefeats` 用改后的掉落（个人掉落规则不变：物品每位参战学生各掷一次，金币平分）。GM 窗口顶部新增“调整当前战斗怪物的掉落”：列出本场未结算的怪物（不在战斗中时列出所选成员所在地点的怪物），显示当前掉落（物品图标、品级、数量、概率；金币），可加减数量与概率、删行、加金币掉落、按品级/搜索从物品表点选加入（默认 100% 必掉），“保存掉落”一次生效，“恢复默认”还原目录掉落。
- **小游戏点**（核心 `CampaignSites.swift`、`Campaign.swift`、`CampaignSiteAccess.swift`；App `GameViewController.swift`、`GameScene.swift`、`MeadowPixelMarkers.swift`、`MeadowTeacherCoordinator.swift`）：地点服务新增 `arcade`（与行商/失物/清泉并列），配置可带 `game`（小游戏 id，空=到时由老师选）。新行程开局把约三分之一的空地点（至少 2 个空地点时至少 1 个）设成小游戏点，优先从数量最多的服务里取，保证行商/失物/清泉各至少留一个；旧行程按种子算出的地点服务不变（种子规则里没有小游戏点），老师也可在“选点→修改”的地点服务菜单把任何未处理的空地点改成“小游戏点”并指定游戏或“到时再选”。地图标记为游戏手柄像素图标。队伍到达后弹窗：指定了游戏则“开始/随机一个”，否则列出 6 种小游戏与“🎲 随机”；小游戏成功开局后该点记为已完成（不发金币），奖励走小游戏自身规则；地点按钮文字为“开始小游戏”。
- **测试**：新增 `MonsterDropAndArcadeTests` 5 项（战斗中改掉落→撤销→再改后击倒按改后掉落发放并存读档一致；非法值、玩家、已结算怪物被拒；各规模新行程小游戏点数量与保留其他服务；小游戏点配置、到达后完成一次、存读档；旧种子规则不出小游戏点）；`SiteConfigurationTests` 原“新存档不含 siteConfiguration”改为“只含小游戏点”。GameCore 全部 546 项零失败，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。
- **实测与未实测边界**：**未在 App 里实测**两项功能（当时另一个会话正在同一仓库构建并可能使用本机课堂数据，为避免互相覆盖数据没有开 App）。需用户实测：GM 掉落面板的排版与保存、击倒后掉落动画是否显示改后的物品、小游戏点地图图标、到达弹窗与开局后标记完成、地点服务菜单的“小游戏点”。

## 怪物大乱斗场景、专属美术资源与战斗/崩塌动效全面升级（2026-12-04，基于 `85f1a86`，未改版本号、未存档）

响应用户要求「优化怪物大乱斗的场景和动效，添加必要的美术资源」，在不改动模拟规则的前提下为大乱斗补齐专属 HD-2D 美术资源并重做舞台渲染与战斗动效：
- **新增 10 组专属 HD-2D 像素美术资源**（`Assets.xcassets/MiniGameSceneBrawl.imageset`、`MiniGameBrawlPlatform.imageset`、`MiniGameBrawlItem{Power,Shield,Heal,Giant,Haste,Bomb}.imageset`、`MiniGameBrawlMeteor.imageset`、`MiniGameBrawlCrater.imageset`，零触碰 837 项锁定原文件）：
  - **专属天空浮岛古斗技场背景**（`MiniGameSceneBrawl` + `ClassroomMiniGames.swift`）：替换原复用的草地木栅栏擂台，改为暮光丁达尔光束、远景悬崖古斗兽场战旗、左右石柱双火盆（接入 `HD2DAtmosphereOverlay` 实时跳动火苗与上升火山余烬）与中央大面积熔岩云海深渊。
  - **悬浮古石鎏金擂台**（`MiniGameBrawlPlatform`）：替代原先的纯色渐变椭圆，与模拟椭圆 `(640, 470, rx:450, ry:196)` 像素级对齐，自带微微悬浮呼吸与底部悬崖石壁；场地缩圈崩塌时用按实时 `ring` 缩放的真像素石崖托底 + 未缩放石板裁切，配灼热熔岩裂口边缘、深渊上升余烬与不断剥落坠落的翻滚石块。
  - **6 种道具 + 火陨石 + 持久焦裂陨石坑**：用 6 张独立像素道具精灵（力量蘑菇、奥术晶盾、回复药草瓶、泰坦紫金冠、疾风羽翼、黑铁引信炸弹）替代 SF Symbols 色球，配弹性弹出、地面光环信标与环绕星点；陨石改用 48° 斜坠炽焰陨石精灵 + 同角度火尾余烬 + 旋转红金准星与地面渐暗阴影，陨石与炸弹落地后在石台上留下冷却渐淡的熔岩焦痕坑（`MiniGameBrawlCrater`）。
- **战斗与出界动效及 HUD 统一升级**（`MonsterBrawlViews.swift`）：
  - 加入确定性事件驱动镜头震屏（暴击/炸弹/陨石/出界/开始崩塌）；攻击前扑+受击弹性挤压闪白；按实时位移速度生成冲刺/击退扬尘与疾风青色残影光带；护盾改用真实 `MeadowPixelFX` `shieldIdle` 前后双层像素护盾，力量/巨大化/疾风各配专属火焰余烬、紫金泰坦光环与旋风弧；拾取道具/闪避/暴击/格挡/炸弹/陨石分别接入对应像素特效（`fire_ring_nova`、`shieldForm`、`nature_healing_bloom_24`、`impacts_ground_slam_57`、`wind_dash_step`、`impacts_shield_block`、`bomb_firework_blast`+`bomb_star_smoke`、`explosions_plasma_blast`）；击退出界新增大乱斗风格斜向金白光束爆发与抛物线翻滚星尾。
  - 统一 `BrawlHUD` 视觉：暗木鎏金框体存活名单（带实时小血条）、战斗倒计时光晕弹跳，以及配 `MiniGameCrown` 王冠与羊皮纸鎏金边框的「怪物大乱斗 · 战果榜」。
- **实测与未实测边界**：
  - `scripts/local-build.sh test` 全量通过（工程配置与 837 项锁定原文件校验、工具单测、`ProbeCore` 9/9、`GameCore` 73/73 零失败）；`MAC_OPEN=0 scripts/local-build.sh mac` Release 编译产出 `artifacts/ClassroomProbe.app`，`xcrun assetutil --info` 确认 10/10 组新资源完整编入 `Assets.car`。
  - 通过隔离 Mac Catalyst 渲染宿主（纯内存 `persist: nil` 会话，零改动本机课堂数据）完成两轮 6 人混战实景目视复核（赛前 6 怪站位、中盘 48° 火陨石与出界、缩圈像素石崖崩塌+焦痕坑+道具+斜向出界光束、战果榜）。尚未在真机 iPad / 外接 TV 上连续人工目视实测 30fps 完整 30 秒混战流畅度与教师端底栏数值输入联动。

## 大地图桥接到对岸道路：河道避开两路并行处（2026-12-04，基于 `85f1a86`，未改版本号、未存档）

用户反馈上一轮在城堡旁补的桥“角度奇怪，接到另一座桥上而不是对岸的路”。原因：地点 12→20 与 4→20 两条路在河弯处各自过河后立即并到一起，12→20 的桥对岸几乎没有路，桥尾落在另一座桥上。
- **修复**（`MeadowRoadMask.swift`）：河道规划时除了离地点至少 124，再离“两条路相距 30 以内的路段”（路口分出、尚未分开的一段，离地点 36 以外）至少 96（推力 0.40，弱于地点的 0.48，二者冲突时地点优先），让每条路在自己单独的一段上过河、两岸都有路；桥端离地点不到 34 时改紧凑尺寸并沿路向外移 12。
- **验证方法**：把 `MeadowRoadMask.swift`、`Trail.swift`、`TrailNetwork.swift` 加最小桩代码编成 Mac Catalyst 命令行工具（临时，放在会话草稿目录，未入库），对该存档复现出与 App 完全相同的 8 座桥，再用本机全部存档（当前行程、5 个行程槽、恢复备份共 28 张不同地图）对比改前/改后：无桥过河 1→0、桥尾落在另一座桥上 4→0、桥尾贴着地点 2→1（剩下一张旧备份地图上河被夹在地点与路之间），桥总数 72→60（河避开路口后过河次数变少）。当前存档改后 4 座桥，城堡旁两座桥不再出现（河不再穿过该路口）。
- **实测与未实测边界**：`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。用户当时开着 App（旧版本），未重启，**新河道与桥未在 App 里目视**，只有离线规划结果的示意图。河道每次载入重新计算，所有存档的河道走向都会因此变化。

## 大地图漏桥修复：同一地点两条路过河相近、河道弯折后的漏网交叉（2026-12-04，基于 `344d01e`，未改版本号、未存档）

用户截图反馈当前存档（MiaZ/Tong，种子 12065308444844421494，30 地点）城堡旁过河处没有桥。用临时调试导出（`CLASSROOM_WATER_DUMP`，查完已删除）在 Mac 版读该存档的河道、桥与道路，原有 6 座桥，2 处道路过河没有桥：城堡（地点 20）到地点 12 的路在 (943,800) 过河，离 4→20 路的桥只有 60，被“64 以内算同一处”去掉；2→7 的路沿河走的一小段在 (878,1202) 过河。
- **修复**（`MeadowRoadMask.swift`）：①不同道路的过河点只有 28 以内（两条路出路口共用的一小段）才算重复；②桥都放好、河道按桥弯折后，用实际绘制的 Catmull-Rom 河线再和每条路求交，不在任何桥面内的过河点补一座桥；③两座桥相距不到 88 时都用紧凑尺寸，并各自沿自己的路向外滑开（最多 16，河在桥下收窄，桥面仍跨过河）；桥的尺寸规则提成 `makeBridge` 共用。
- **实测与未实测边界**：Mac 版读该存档后导出 8 座桥、0 处无桥过河；截图确认城堡旁两条路各有一座桥、互不重叠、都在水面上。`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。2→7 处新桥未目视（后台不能拖动镜头），未在 iPad 上实测、未装到 iPad。桥是每次载入时按地图重新算的，旧存档打开即生效，其他存档的桥位置也可能因此略有变化。测前备份、测后 `ClassroomMeadow`、`ClassroomStage0`、偏好与窗口恢复状态均已还原。

## 新玩法：怪物大乱斗（电子斗蛐蛐，2026-12-04，基于 `344d01e`，未改版本号、未存档）

用户要求：给每位玩家输入 0–500 的数值，按大小随机匹配不同强度的怪物，在一张地图里互相攻打，随机性要强（击退出界、随机道具等），最后按存活排名随机掉落相应档次的奖品。
- **规则与模拟**（核心 `MonsterBrawl.swift`，`MonsterBrawlTests` 5 项）：数值分 5 档（0–59 小怪 / 60–159 游击 / 160–269 精英 / 270–389 首领 / 390–500 传说巨兽），档内随机挑一种怪（尽量不重复）。整场战斗按种子一次算完（同种子同结果），App 回放：圆形擂台上怪物各自找目标（30% 随机换目标），近身攻击有伤害浮动、14% 暴击、按体型闪避；每次命中带击退，被打出擂台边缘即“出界”；14 秒起擂台向内崩塌，58 秒缩到 30%；每 3–6 秒刷道具（力量蘑菇、护盾、回复药草、巨大化、疾风、炸弹），每 6.5–10 秒落陨石（提前 1.3 秒红圈预警，范围伤害+击退）。名次：最后站着的第 1，其余越晚出局名次越高。调过平衡：0/250/500 三人对战 300 局，500 胜约 66%、0 胜约 7%；出界与倒下约各一半；单局约 30 秒。
- **奖品**：第 1 名 55% 传说/45% 史诗，第 2 名 20% 传说/60% 史诗/20% 稀有，第 3 名 45% 史诗/55% 稀有，中间 45% 稀有/55% 普通，最后一名 20% 稀有/80% 普通；从装备表对应品级随机抽（同局不重复），另发金币 60/40/25/其余 15。战斗结束即自动放进每人行囊（每人一步可撤销的 GM 修改）。
- **界面**（`MonsterBrawlViews.swift`、`ClassroomMiniGames.swift`）：顶栏“小游戏 → 怪物大乱斗”；底栏第二行每人一个 0–500 输入框（默认按积分，全角数字也认），旁边显示匹配到的档次与怪物，“填数值”菜单（按积分/按金币/全部随机/全部清零）、“重新匹配”、“开战”。开战后 3 秒倒计时，可暂停/继续、0.5×–3× 倍速、“跳到结果”。舞台（公开屏与教师预览同一画面）用 Canvas 画：擂台、崩塌区与发光边缘、怪物像素动画（攻击/受击/倒下/出界飞出）、名字血条与护盾、道具球、陨石预警与爆炸、伤害/暴击/闪避/出界/倒下飘字；右上存活名单，结束后中间显示名次、怪物、奖品（品级色）与金币。小游戏期间地图照常锁定；大乱斗不出题。
- **实测与未实测边界**：`scripts/local-build.sh test` 全通过（GameCore 541 项零失败），`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。App 内实测（挑食的尼基行程，MiaZ、Tong 两人，菜单借用全屏控制）：默认按积分填 116/119，把 Tong 改 450 即换成传说巨兽“蚀星古巨像”；开战后倒计时、追打、伤害飘字、陨石红圈、疾风道具与力量 buff 图标都正常；MiaZ（116，哥布林弓手）爆冷赢下 Tong，结果面板第 1 勇者金冠（传说）+60、第 2 符文甲（稀有）+40，存档核对 MiaZ 金币 153→213、行囊多一顶勇者金冠，Tong 多一件符文甲；第二局“全部随机”（171 精英/287 首领）、3× 倍速、“跳到结果”正常。**未实测**：3 人以上的混战画面（本机行程只有 2 人，多人只有模拟与单测）、公开窗口/iPad 上的帧率。测前备份、测后 `ClassroomMeadow`、`ClassroomStage0` 按校验值逐文件还原、偏好按备份导回。

## 走路点地点判定放宽（2026-12-04，基于 `344a4cb` 之后最新提交，未改版本号、未存档）

用户反馈走路的地点判定太死，只有点中一个点才算到达地点。原因：老师点地图时只有点中建筑图片本身（外扩 6pt）才算“去这个地点”，点在旁边就换成最近的道路点，队伍停在地点旁边的路上、不触发该地点的事件（`MeadowTeacherCoordinator.canvasTap` → `Campaign.plannedTravel`）。
- `MeadowCampaignSession.plannedTravel`（`Campaign.swift`）：点到的位置离某个地点 60 地图单位（地图宽 1280，`nodeSnapRadius`）以内，就按“去这个地点”规划，到达后照常询问事件；队伍所在地点（或在路上时这段路的起点）不吸附，点在它旁边仍是走出去一小段停在路上。各种规模与种子的地图上地点间距都大于 120，不会吸错。
- **实测与未实测边界**：新增 `NodeSnapTests`（各规模/种子地点间距大于吸附半径两倍；点在相邻地点旁 40 单位走到该地点）；`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。**未在 App 或 iPad 上实测**，也未装到 iPad。

## 试炼传承装备独立管理接口与面板（2026-12-02，基于 `344a4cb`，未改版本号、未存档）

响应用户要求「继承装备给我一个单独的管理接口，让我能看到并编辑每个人的继承物品」，在底层持久化与教师端分别落地独立管理入口，无需打开行程即可查看、分配、改名/跨班调整与移除每位学生的待领传承装备：
- **底层 CRUD 接口**（`TowerProgressStore.swift`）：提取 `validatedEquipment` 共享校验，新增 `setHeirloom(className:studentName:itemID:sourceFloor:catalog:replacingOldEntry:at:)`（严格校验证件与 `kind == .equipment && slot != nil`，支持编辑时通过 `replacingOldEntry` 清理原条目并在目标槽位覆盖防重）、`removeHeirloom(className:studentName:)`（按班+人精确移除且保留班级最高纪录与其他人记录）与 `removeClassRecord(className:)`（清除班级最高层纪录）。
- **独立管理面板**（`TeacherHeirloomConsole.swift`）：支持按班级筛选（全部 / 已存班级 / 当前行程班级 / 无班级）与搜索；「学生视图」按班级花名册与当前行程成员列出每位学生及其按规则匹配到的待领装备（含「来自无班级」回退提示）或「暂无继承装备」，支持一键「分配装备」「换装备」、完整编辑器（改班级/自定义班级、快速点选花名册姓名、改掉落层数与更换装备）与单人清除；同步展示「全部待领传承条目（原始存储）」与「试炼塔班级最高纪录」（带确认清除）；装备选择器支持按武器/护甲/饰品、全品质/传说/史诗/稀有/普通与套装/装备名搜索。
- **入口与实时联动**（`MeadowTeacherCoordinator.swift`、`MeadowTeacherDashboard.swift`、`MeadowMapSettingsViewController.swift`）：接入顶栏「更多 → 工具 → 继承装备管理」、欢迎页（无行程时）「传承」快捷按钮、新地图页顶栏「更多 → 管理继承装备…」以及「带入上次试炼战利品」开关旁的「管理」按钮（弹窗关闭或每次保存/删除后即时调用 `refreshHeirloomBadges()` 刷新各行徽章与下方提示）；更新 `generate_xcode_project.py` 与 `ClassroomProbe.xcodeproj`（96 项 Swift 源码）。
- **实测与未实测边界**：新增 `TrialTowerTests.testTowerProgressStoreManagementSetEditReassignAndDeleteHeirlooms`；`scripts/local-build.sh test` 全量通过（含 `validate_xcode_project.py`、`core-tests` 9/9 与含新单测在内的 `game-core-tests` 零失败），`MAC_OPEN=0 scripts/local-build.sh mac` Release 编译产出 `artifacts/ClassroomProbe.app`。**未在运行中 App / iPad 实测**：`TeacherHeirloomConsole` 弹窗与新地图「管理」按钮的实际界面排版与点击交互尚未打开 App 目视点击验证。

## iPad 安装、全班题/闪卡停靠栏在 iPad 上可用、地图上复活掉队队友（2026-12-02，基于 `b4155c7`，未改版本号、未存档）

- **装到 iPad**：用本机 Apple Development 证书（团队 `L4HPWD66M7`，自动签名）在命令行临时打开签名构建 Release（工程文件本身仍关闭签名），`xcrun devicectl device install app` 装到已配对的 iPad Air（5 代，`00008103-000338143AB8A01E`）；首次需在 iPad 上信任开发者。免费账号签名约 7 天后需重装。`xcrun devicectl device capture screenshot` 可截 iPad 屏幕。
- **iPad 上全班题看不到题、选不了学生**（`ClassroomQuiz.swift`）：iPad 停靠栏只有约 400pt 高，固定控件占满后学生对错列表高度为 0。全班题面板改为只固定标题行与“只揭晓/揭晓并发奖”行，中间（老师看的题目与正确答案、逐人对错或答案、奖励、出题方式、键盘说明）整体可滚动，学生列表排在最前；新增老师端题目+答案行（选择题网格自带题目时不重复）。闪卡面板同样改为中间可滚动、卡片（正反面与对/错）在前。内边距 22→16。
- **新地图左栏在 iPad 上底部被切**（`MeadowMapSettingsViewController.swift`）：地图卡高度不超过所在栏（优先级 500），预览图先缩（最小 150pt）。
- **地图上复活掉队队友**（`ActionPlanning.swift`、`GameEngine.swift`、`Campaign.swift`、`JourneyAuditTests.swift`）：队伍行进只带存活成员，阵亡队友留在倒下的地点，原规则要求同一地点才能用复活石，背包里“复活队友”因此失败。现在战斗外同队队友可在任何地点用自己的复活石复活倒地队友，被复活者回到施救者所在地点；若施救者的队伍停在路上（含其他队停放的路线），被复活者加入这段路一起走。战斗中仍需同节点并消耗 2 行动点。倒地者不能用自己的复活石。新增 `testTeammateRevivesFallenMemberLeftBehindOnTheMap`。
- **实测与未实测边界**：`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 与 iPad Release 签名构建通过并已装到 iPad。iPad 截图确认新地图学生行排版正常；全班题/闪卡新面板与背包复活**未在 iPad 上实测**（重装后答题状态不保留，截图过程中用户中止了后续截屏）。

## 新地图学生行排版修复（2026-12-02，基于 `0631430`，未改版本号、未存档）

用户截图反馈：选 2 队后学生行过宽，职业按钮被挤成一条竖线、行高被撑大（`MeadowMapSettingsViewController.swift`）。行内控件重新分配宽度（新地图表单约 850pt 宽，学生卡内约 400pt）：外观按钮只留头像/骰子（40pt，菜单不变）；职业按钮单行不换行、字号 14、不被压缩；三段式“红队/蓝队/绿队”换成 54pt 的队伍色小胶囊（点开菜单选队，只列当前队伍数，选择仍存在原分段控件里）；姓名框吃剩余宽度（至少 64pt）；行内间距 8→6。
- **实测与未实测边界**：`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。用户当时开着 App（旧版本），为不打断课堂没有重启 App，**新排版未在 App 里目视**，需用户重启后确认。

## 新地图学生行改为直接拖动排序（2026-12-02，基于 `842b304`，未改版本号、未存档）

用户要求学生顺序改成直接拖动（`MeadowMapSettingsViewController.swift`）：每行最前面加 ≡ 拖动柄，按住上下拖，经过相邻行一半时两行互换（姓名、外观、职业、队伍整行移动），被拖的行微微放大、白底带阴影，松手归位并在状态栏写“已把某某从第 x 位移到第 y 位”；学生列表所在滚动区让位给拖动柄（从柄上开始的拖动不滚动列表）。编号菜单（上移/下移/改为第几位/删除）与 ✕ 保留。
- **实测与未实测边界**：`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过（GameCore 未改动，上一轮全量测试已通过）。App 内后台实测确认 ≡ 柄显示正常，但后台模拟的拖动送不进这个 App（同样拖动“总数”滑块也不动），全屏控制未获批准，所以**拖动本身未在 App 里实测**，需要用户用鼠标/触控板或 iPad 手指试一下。测前备份、测后数据、偏好与窗口恢复状态均已还原。

## 新地图学生行可删任意人、可调顺序，玩家卡片随编号排序（2026-12-02，基于 `a543f24`，未改版本号、未存档）

用户反馈新地图页“点 − 固定删最后一个人很呆板”，且编号变化后下方卡片要跟着变：
- **新地图学生行**（`MeadowMapSettingsViewController.swift`）：去掉人数加减器（仍在内部保存人数），改为“添加学生”按钮（满 6 人变灰，新行为空白名字与该位默认职业）；每行末尾加 ✕ 删除这一位（后面的同学依次前移，至少留 1 人）；行首编号变为菜单：上移、下移、改为第几位、删除。姓名、外观、职业、队伍整行一起移动，传承图标按名字跟着走。
- **玩家卡片按编号排序**（`ClassroomTools.swift`、`MeadowPublicOutput.swift`、`Views.swift`）：绘本页与游戏页右下角的玩家信息卡改按座位编号（发放面板里长按改的编号）排列；卡片按学生身份绑定，换位时金币动画不会串到别人身上。
- **实测与未实测边界**：`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。App 内后台实测（新地图页，未开始行程）：载入周日下后点 Ewan 的 ✕，Celina/Rita/Jessica 依次前移、外观跟随；Jessica 编号菜单“上移”后与 Rita 互换；“添加学生”出现空白第 6 行且按钮变灰。**未在 App 里实测**：游戏/绘本里改编号后卡片重排（只有代码）、编号菜单的“改为第几位”子菜单。测前备份、测后 `ClassroomMeadow`、`ClassroomStage0`、偏好与窗口恢复状态均已还原。

## 试炼塔结算与传承操作优化、全班题 A 全选、新地图默认 30 地点与一页排下、新地图投公开屏（2026-12-02，基于 `6e40ddf`，未改版本号、未存档）

按用户要求落实上一轮提出的优化，并加三项：
- **试炼塔结算显示原传承**（`ClassroomMiniGames.swift`、`TrialTowerViews.swift`）：结算时读出每位学生已有的待领传承（`towerExisting`），战利品行末多一张虚线卡：有原传承时为“保留原传承 · 装备名”，没有时为“这次不带”；选了新装备时显示“将替换原传承：…”。原传承品级更高时默认保留，否则默认选最高品级新装备；不选新装备的学生不改动原记录。
- **试炼塔倒计时到点算上最后一题**：已发送、正在播揭晓的那一题先结算伤害再结束（原来直接丢弃）。
- **新地图传承逐人不带、标签精简**（`MeadowMapSettingsViewController.swift`）：原“✦ 装备名 [继承]”长标签改成行末 32pt 装备图标（悬停显示名字），点按即“这次不带”（变灰，记录留到下次），图标位置空着时也保留宽度，职业选择不再错位；下方一行写“带入：Lia 炎铁巨斧；留到下次：Amy”。核销只核销实际穿上的学生。
- **全班题 A 全选**（`MeadowTeacherCoordinator.swift`、`ClassroomQuiz.swift`）：全班题面板加“全选”按钮；闪卡题（含擂台）按 A 全选、再按取消，选择/填空/阅读里 A–H 是答案，改用 ⇧A；键盘说明同步。
- **新地图默认 30 个地点、一页排下**：大小加“巨型 · 30”并默认选中（默认数量取 `suggested(total:30)`：战斗 12、首领 1、补给 9、空地 7）；“详细设置”不再折叠，总数/战斗/Boss/补给/空地/岔路两两一行加种子与“按总数自动分配”一行，地图预览按剩余高度伸缩（最少 150pt），在 1100×780 窗口里不用滚动就能调全部参数。
- **新地图与职业说明投公开屏**（`MeadowTeacherCoordinator.publicPanelSource`、`MeadowClassroomFrameMirror.swift`）：新地图页和其上的职业说明加入公开屏实时复制列表（取最上层），学生能看到职业选择；复制按窗口实际可见区域适配，已在同一窗口里的页面不重复复制。
- **实测与未实测边界**：`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。App 内后台实测：新地图默认“巨型 · 30”、全部参数一屏可见；加载周日下后 Lia、Amy 行末出现装备图标，点 Amy 图标变灰并显示“留到下次：Amy”，开始新行程后 30 个地点、Lia 穿炎铁巨斧且原训练剑进行囊、Amy 记录保留；公开窗口在新地图页时显示该页的复制（本机公开窗口与教师窗口同屏，截图里另叠着教师窗口浮动的表单，投到独立屏幕时不会有）。**未在 App 里实测**：试炼塔结算页的新卡片与到点结算（小游戏菜单需全屏控制）、全班题 A/⇧A（只有代码）、行程中从“更多→新地图”打开时的投屏。职业下拉菜单是系统弹出菜单，公开屏只看到选好后的职业名。测前备份、测后 `ClassroomMeadow`、`ClassroomStage0` 按 `diff -rq` 还原、偏好按 XML 比对一致，公开窗口已关回。

## 无尽试炼塔装备传承缺陷修复（2026-12-02，基于 `d3dbbfa`，未改版本号、未存档）

用户要求检查爬塔小游戏、尤其装备继承：
- **没选班级的行程传承丢失**（`TowerProgressStore.swift`、`ClassroomMiniGames.swift`）：传承按“班级名+学生名”匹配，但旧行程与没从菜单选班级开的行程 `className` 为空，记录存在空班级下；新地图从菜单选班级后就匹配不到（本机当前行程 Lia/Amy/Ewan/Celina 即属此类，原逻辑开新图不会穿上）。现匹配顺序为：同班级 → 无班级记录 → 当前未选班级时任意班级（取最新）；试炼塔结算时行程没班级名则按“唯一包含全部学生的已存班级”推断（`inferClassName`）；新的挑选会顶掉同名学生的旧无班级记录，核销时一并清除可回落到的记录，保证只用一次。同名学生在新地图只匹配第一行。
- **未锁定就离开丢装备**：试炼塔打过题后点“结束”“再来一局”、开别的小游戏或载入行程时，自动结算并按当前（默认最高品级）选择锁定传承，不再静默丢弃。
- **继承装备顶掉原装备**（`Campaign.swift`）：开局穿上传承装备时，该位置原有装备放进行囊而不是消失。
- 新地图核销失败时在状态栏提示（原为 `try?` 静默，可能被重复领取）。
- **实测与未实测边界**：新增 2 项单测（无班级记录在选班级后可领取、核销唯一、同名不同班不串、同名重复只给一次；班级推断与原装备进行囊）；`scripts/local-build.sh test` 全通过，`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。App 内后台实测：写入一条无班级的 Lia 炎铁巨斧记录，新地图选“周日下”后 Lia 行显示“✦ 炎铁巨斧 [继承]”，开始新行程后存档 `className` 为周日下、Lia 武器为 flameAxe、待领记录已清空。小游戏菜单需全屏控制（未获批准），所以没有在 App 里实打试炼塔和测“结束”自动结算，只有代码与单测。测前备份、测后 `ClassroomMeadow`、`ClassroomStage0` 按 `diff -rq` 还原、偏好按 XML 比对一致。

## 小游戏公开屏精简去冗、无尽试炼塔逐层动态背景与怪物退场/入场演武重做（2026-12-02，基于 `85d4a9b`，未改版本号、未存档）

响应用户反馈「小游戏公开屏说明性文字太累赘」「无尽试炼塔需按层数更换背景」「怪物死亡退场与新怪入场切换过快像卡 bug」完成三项体验升级：
- **小游戏公开屏说明性文字全面精简**（`ClassroomMiniGames.swift`、`TrialTowerViews.swift`）：
  - 移除 `MiniGameChromeLayer` 底部横幅说明条（覆盖全部 6 款小游戏）与 `RaceStage` 底部图例条（同时释放赛道纵向空间）；精简 `BossStage` 爱心旁文字、`CampStage` 进度条文案、`MemoryStage` 计数与冗余副标、`ArenaStage` 标签，以及 `TrialTowerTopPill`（去掉 `怪血 X% / 攻 +Y` 数值条）、`heroPlaque`（`倒地`）与 `TrialTowerSettlementWall` 说明副标题，公开大屏仅保留画面、数值与核心图标。
- **无尽试炼塔逐层动态 HD-2D 背景与氛围系统**（`ClassroomMiniGames.swift`、`TrialTowerViews.swift`）：
  - 新增 `TrialTowerBiome` 10 层递进场景主题（F1 晨光草甸 → F2 林间古道 → F3 幽翠密林 → F4 烈日试炼场 → F5 暮色竞技场 → F6 月光古迹 → F7 翡翠秘境 → F8 熔火圣殿 → F9 冰霜极殿 → F10 星穹圣殿，11 层起在 5 套高阶圣殿间轮换），复用 4 套 `MiniGameScene*` 16:9 实景底图经 CoreImage 调色矩阵 + 移轴景深缓存与 `0.65s` 平滑淡入淡出切换；同步联动火盆开关/火光配色、飘落花瓣、余烬、冰霜降雪与星尘氛围，`TrialTowerTopPill` 层数与背景过渡同步切换。
- **怪物死亡溶解退场与新层入场分阶段演武**（`TrialTower.swift`、`TrialTowerTests.swift`、`ClassroomMiniGames.swift`、`TrialTowerViews.swift`）：
  - `TrialTower` 新增通关/团灭回退瞬间被清场怪物快照（`lastClearedFloor`、`lastClearedMonsters`、`lastRetreatFromFloor`、`lastRetreatMonsters`），解决原逻辑同帧覆盖怪物数组导致旧怪无受击/无死亡动画即消失、新怪瞬移吃旧弹道的问题。
  - 升级 `HD2DMonster`（30fps、`enteredAt` 右侧滑跃入场弧线 + 缩放弹出 + 到达高光，修正 `512×320` 死亡溶解帧相对 `384×256` 待机帧的 `+0.25×height` 横向居中偏移实现零位移像素级衔接，并在 0.80s 溶解结束后彻底隐藏）。
  - `TrialTowerStage` 落地完整分阶段演武（英雄攻击与弹道精准打向旧层怪物 → 0.24s 扣血震屏 → 0.44s 播放 40 帧 `0.80s` 死亡溶解 + `holy_sunburst_39`/`bomb_star_smoke`/`shadow_dark_explosion` 退场特效与英雄欢呼 → 1.32s 清场并淡入新层背景 + 居中层数横幅 → 1.66s 新层怪物分批跃入并触发 `impacts_heavy_landing_34`/`tribal_drum_chant` 落地特效，Boss 附带登场震屏；多怪层中途单杀同样播放完整 40 帧溶解）；`CampStage` 同步补齐换波怪物溶解退场与新波跃入过渡。
- **实测与未实测边界**：
  - `TrialTowerTests` 补充通关清场怪物快照断言；`scripts/local-build.sh test` 全量通过（工程配置与锁定原文件校验、工具单测、`ProbeCore` 9/9、`GameCore` 73/73 零失败）；`MAC_OPEN=0 scripts/local-build.sh mac` Release 编译产出 `artifacts/ClassroomProbe.app`。
  - 通过后台静默离屏渲染复核全部 10 层 `TrialTowerBiome` 调色对比（据此提亮 F9 冰霜极殿与 F6 月光古迹拉开层次）以及 `RuinDragon` 待机帧 vs 死亡第 0/14/28 帧与入场帧的像素级脚底对齐（零跳变）；另短暂启动本机 App 后立即关闭，并通过 SHA-256 校验逐字节还原 `ClassroomMeadow`、`ClassroomStage0` 及 `org.personal.classroom.stage0` 偏好设置。尚未在真机 iPad 或外接 TV 上连续人工实测 6 款小游戏完整交互与多连击快速出题时的连续播放手感。

## 大型 Boss 专属真 3D 透视四构型护盾重做与完整受击/击破碎裂动效（2026-12-01，基于 `fe92398`，未改版本号、未存档）

响应用户反馈「原护盾像破海绵、透视失真、不同 Boss 仅换色、缺受击与击破动效」，全面重写大型 Boss（`scale >= 1.20`）专属非全包护盾体系：
- **真 3D 战场透视投影 + 原生 HD-2D 像素精度 + 零海绵网点**（`PixelFXRecipes.dataset/recipes.json`、16 组 `PixelFX_bossShield*.imageset/`，移除旧 `bossShieldArcane*`，零改动 837 项锁定原文件）：
  - 画幅由 `180×150` 提升至 `240×200`（`ox=138, oy=164`）并下调 `shieldWide` 至 `0.68–1.06`，使护盾像素密度（~2.0–2.7 wu/px）与巨型 Boss 像素立绘 1:1 匹配；彻底取消棋盘格网点与平面弧线，改为真实 3D 圆柱/球壳坐标投影（匹配地面椭圆 `ry/rx ≈ 0.27` 透视）与 `back`/`front` 双层景深环绕，盾体稳扎地面法阵并自然包绕 Boss 前侧肩腹。
- **四套完全独立构型（告别简单换色）**：
  - `bossShieldNature`（千年古树精、蘑菇王）：古木拱肋穹顶 + 荆棘藤蔓花冠 + 翡翠叶脉半透光幕 + 苔藓符文根环。
  - `bossShieldDragon`（遗迹魔龙、冰晶霜凰）：三层交错 3D 倒角蓝金龙鳞晶棱壁垒 + 动态扫光折面 + 锻金翼冠与八芒星地阵。
  - `bossShieldAstral`（蚀星古巨像、水晶魔像）：三道完整 360° 3D 旋转鎏金浑天星轨环（后半段绕至 Boss 身后、前半段绕至身前）+ 紫晶星图光镜与蚀星日冕核心。
  - `bossShieldIron`（哥布林督军、洞穴巨魔）：三面悬浮弧排锻钢铆钉鎏金塔盾 + 炽热战纹徽记 + 垂弧熔岩符文锁链与铁棘战阵。
- **补全定向受击（Hit）与专属击破碎裂（Break）全生命周期**（`MeadowPixelFX.swift`、`MeadowPartyStageView.swift`）：
  - 为全部 4 套护盾制作完整 4 相动画（`Form` 14f / `Idle` 24f 循环 / `Hit` 14f 定向后仰闪白+3D 冲击波+锯齿裂纹+定向飞溅碎叶/晶屑/星火/铁星 / `Break` 16f 2 帧过载碎裂前摇+3D 实体盾片/木屑/金环/钢板翻滚炸裂）；
  - 修复原 `shield == 0` 立即销毁图层导致 Boss 破盾无动画的问题：`MeadowPixelShield` 新增 `breakAge`，破盾后持续播完 0.80s 专属 `Break` 碎裂动效并配重击震屏，同时对大型 Boss 屏蔽脚踝处不匹配的小球破盾特效。
- **实测与未实测边界**：
  - `scripts/local-build.sh test` 全量通过（工程配置与 837 项锁定原文件校验、工具单测、`ProbeCore` 9/9、`GameCore` 73/73 零失败）；Mac Catalyst Release 编译通过且 `xcrun assetutil --info` 确认 16/16 组 `PixelFX_bossShield*` 纹理完整打入 `artifacts/ClassroomProbe.app/Contents/Resources/Assets.car`。
  - 通过隔离 Mac Catalyst 战斗渲染宿主（纯内存 `persist: nil` 会话，零改动本机课堂数据）完成四套构型实景舞台渲染与真实 `OperationReceipt` 回调触发的受击/破盾实景目视复核（千年古树精 Idle、遗迹魔龙 Idle + 实景 Hit 格挡冲击波、蚀星古巨像 Idle + 实景 Break 浑天金环碎裂、哥布林督军三联铁盾 Idle）。尚未在真机 iPad 或外接 TV 上连续人工实测 20fps 连续播放手感与全部 8 只 Boss 的 `Form`/`Break` 过渡。

## 落地实现无尽试炼塔、跨局纯装备单局传承与统一动态难度（2026-12-01，基于 `35e4b0b`，未改版本号、未存档）

严格按 `design/无尽试炼塔_跨局传承与动态难度企划_v1.txt` 完成全部三大模块开发与测试验证（未触碰已修好的单词卡/绘本注释逻辑）：
- **统一「游戏难度 × 参战人数」动态缩放体系**（`Catalog.swift`、`Difficulty.swift`、`GameEngine.swift`、`Campaign.swift`、`EncounterPreview.swift`、`MeadowEncounterPreviewView.swift`）：
  - 新增共享 `ItemRarity`（统一品级与核心属性摘要）及 `PartyScaling`（`1...7` 人血量 70%–275%、护盾 85%–187%、伤害 -1 至 +2 且多怪（敌≥2）正加值整数减半），补充 `GameDifficulty` 护盾倍率与试炼塔收敛血/攻基底。
  - 在 `GameEngine.start(kind: .pve)` 进战瞬间按实际进战我方人数 `n` 锁定怪物最大生命、初始护盾与伤害加成（分兵仅计入战本队，撤退残血怪按比例重算且至少 1 HP，中途增援/退场不抖动已开战怪物血条；2 人标准局零漂移）；`encounterPreview(node:actor:)` 与遭遇浮窗按当前选中队伍人数实时换算预览并标注「（按 X 人动态调整）」。
- **无尽试炼塔 10 分钟冲层模式**（`TrialTower.swift`、`TrialTowerViews.swift`、`QuizBank.swift`、`ClassroomMiniGames.swift`、`MeadowTeacherCoordinator.swift`、`MeadowTeacherDashboard.swift`）：
  - 在「小游戏」菜单加入第 6 项 `无尽试炼塔`，并在全图战斗与首领清完时于底部提示栏提供一键入口「开启 10 分钟无尽试炼塔！」；支持 5/8/10 分钟倒计时、暂停/继续、老师 `P7` 参战勾选（开战前）、快捷喝药折叠菜单（隔离临时补给副本，不扣主行程背包）与提前结算；倒计时归零自动取消答题并锁定进结算，不卡半途。
  - 答题直驱战斗：`drawTowerQuestion` 严格优先抽错题与未考题；答对 ★ 用真实武器骰 + `baseAP ≥ 4` 触发「迅捷连击」（第 2 击 75% 向上取整），★★ 按输出/奶坦职业定位释放招牌技能或武器攻击+群疗群盾，★★★ 触发 3 件套专属大招或职业终极技 `×1.3`；此前错题/跳过触发「雪耻暴击 ×2！」，全班 100% 答对触发「全班齐心 +25% 伤害」+ 全队 `+3` 护盾；倒地答对 1 题半血自救，全队团灭半血回退 1 层继续冲；第 `1/3/5/7/9+` 里程碑独立掉落去重纯装备（高难度品级上浮，未破 1 层但答对≥1题发 T1 参与装）。
- **个人多选一单局传承与持久化**（`TowerProgressStore.swift`、`Campaign.swift`、`MeadowMapSettingsViewController.swift`）：
  - 新增 `~/Library/Application Support/ClassroomMeadow/tower-heirlooms-v1.json` 原子存储班级最高层纪录与个人待领传承装备（严格校验 `kind == .equipment`）；双屏结算墙展示到层数/破纪录横幅/三大 MVP 徽章与个人掉装卡片，默认预选最高品级并可「确认锁定传承」后衔接「获胜者转盘」。
  - `MeadowCampaignSave` 新增可选 `className`；「新地图」页按 `班级名 + 学生名` 自动匹配待领装备显示品级色 `✦ 装备名 [继承]` 徽章，提供默认开启的「带入上次试炼战利品」开关，开局直接穿戴并立即核销（请假学生及关闭开关时保留记录）。
- **实测与未实测边界**：
  - 更新 `generate_xcode_project.py` 与 `ClassroomProbe.xcodeproj`，`validate_xcode_project.py` 验证通过（95 Swift sources）。
  - 新增 `DifficultyTests.testUnifiedParticipantScalingBenchmarksSplitTeamsMultiEnemyHalvingAndWoundedRetreat` 与 `TrialTowerTests` 5 项单测；运行 `scripts/local-build.sh test` 全量通过（`ClassroomProbeCoreTests` 9/9、`MeadowWorldSupportTests` 279/279、`MeadowClassroomSupportTests` 68/68、`MeadowBattleSupportTests` 110/110、`ClassroomGameCoreTests` 73/73，合计 539/539 零失败）；`MAC_OPEN=0 scripts/local-build.sh mac` Release 编译产出 `artifacts/ClassroomProbe.app`。
  - 尚未在实际运行中的 `ClassroomProbe.app` 窗口/外接 TV 或真机 iPad 上对无尽试炼塔战斗/结算舞台与新地图继承界面做人工目视与点击交互实测。

## 无尽试炼塔、跨局纯装备单局传承与大地图统一动态难度企划定案（2026-12-01，基于v0.32.4/build48，未改版本号、未存档）

针对「下课前 10 分钟发挥装备优势 + 高频答题 + 试炼塔掉落跨局传承 + 大地图按队伍人数动态缩放」需求，完成玩法定案并输出交接企划 `design/无尽试炼塔_跨局传承与动态难度企划_v1.txt`：
- **统一「游戏难度 × 参战人数」动态缩放体系（大地图 PVE + 试炼塔共用）**：以「2 人 + 标准难度」为 100% 基准，按实际进战我方人数 `n`（1–7 人，多队分兵仅计入战该队人数）缩放血量（1 人 70%、2 人起每多 1 人 +35%）与折中护盾（85%–187%），伤害微调（-1 至 +2，多怪战正值减半防集火秒人）；大地图在进战瞬间锁定倍率并保留残血比例换算，旧存档与 2 人标准局零漂移。
- **无尽试炼塔（10 分钟极速冲层）**：开局可选 5/8/10 分钟倒计时，直接读取当前行程真实职业/装备/套装大招/补给；老师连续出全班题（优先错题与未考题），答对 ★ 普攻（基础 AP≥4 自动二连击）、★★ 职业招牌技（区分输出与奶坦）、★★★ 套装 3 件套大招或强化终极技，错题翻身触发 ×2 雪耻暴击，倒地答对 1 题半血自救；怪物血量基底联动游戏难度（80%/100%/130%/160%）× 人数 × 两段式层数成长（1–8 层血 +5%/层、每 2 层攻 +1；9 层起血 +15%/层、每层攻 +1），高难度同步上浮里程碑掉落品级。
- **试炼战利品单局传承**：严格执行「个人多选一 / 只能用一局 / 不含消耗品」三条规则——通关第 1/3/5/7/9+ 层每人独立获得纯装备掉落，结算时各自选 1 件存入 `tower-heirlooms-v1.json`，下次开新地图按班级+学生名自动匹配穿戴并立即核销（请假自动保留）。
- **实测与未实测边界**：本次为玩法策划与交接文档产出，已通过 Python 脚本逐项复核大地图与试炼塔全档数值表；未修改 App 源码或运行构建与实机测试。

## 大型 Boss 专属非全包护盾像素特效与 Boss 运镜防裁切头部修复（2026-12-01，基于 `2383400`，未改版本号、未存档）

响应用户反馈「大型不规则 Boss 不适合用全包球形护盾，且运镜过去会裁切掉头部」完成两项优化：
- **大型/不规则 Boss 专属三主题护盾特效**（`MeadowPixelFX.swift`、`MeadowPartyStageView.swift`、`PixelFXRecipes.dataset/recipes.json` 及 9 组 `PixelFX_bossShield*.imageset/`）：
  - 废除大型怪物（`scale >= 1.20`，覆盖 `crystalGolem`、`mushroomKing`、`caveTroll`、`goblinWarlord`、`thornTreant`、`ruinDragon`、`frostPhoenix`、`eclipseBehemoth`）沿用拉伸球形泡泡盾的做法，改为「脚下广域透视符文法阵 + 面朝英雄一侧的弧面六边形晶体光盾 + 浮空菱形护盾晶核」的非全包护盾构图，完整保留 Boss 头部、王冠、双翼与树冠轮廓，不遮脸不穿模；中小型怪与英雄维持原 `.bubble` 护盾。
  - 新增 3 套 180×150 HD-2D 像素护盾序列（各含 `Form` 12 帧 / `Idle` 24 帧循环 / `Hit` 12 帧，完整 `back`/`front` 景深分离，零改动 837 项锁定原文件）：`bossShieldNature`（翡翠苔藓与鎏金，配千年古树精/蘑菇王）、`bossShieldAstral`（紫晶星轨与圣金，配蚀星古巨像/水晶魔像）、`bossShieldArcane`（冰蓝奥术与锻金，配遗迹魔龙/冰晶霜凰/洞穴巨魔/哥布林督军）；通过 `MeadowPixelShield.Style` 与按物种校准的 `frontShiftX`（如遗迹魔龙 `-92` 避开吻部龙颚）精准贴合前躯战位。
- **战斗导演运镜防裁切 Boss 头部、射线居中与实时血条顶距保护**（`MeadowPartyStageView.swift`、`MeadowPixelFX.swift`）：
  - 修复原运镜焦点取近战脚踝击打位（`foot.y - 72`）+ 强推近缩放（+30%）+ 6.5% 黑色电影遮幅导致巨型 Boss 头部与王冠被切掉的问题：`cameraFramedGeometry` 对高大怪物聚焦真实上躯（`foot.y - visualHeight * 0.58`）；按 `shotMaxBossSpan` 动态限制推近倍率上限并将遮幅收窄至 1.8%–3.5%；在运镜期间加入向上护顶补偿（`minShotY`，受上背景板边界安全夹紧），并微调单巨型 Boss 待机落脚点（`applyColossalSoloAnchor`）留出充足顶空。
  - 在 `worldTransform` 与 `barTop` 算出后实时回夹怪物血条顶距（`liveTopWorldY`），确保放大或运镜施法期间 Boss 名称/血条/护盾值始终完整露出在黑边之下不被裁切；同步修正 `astral_eclipse_beam` 等脚底锚点（`oy > 0.65 * h`）射线片段在走 `casterMuzzle` 时的中轴偏移，使蚀星射线从蚀星古巨像发光胸核水平直穿英雄阵线。
- **实测与未实测边界**：
  - 全量通过 `scripts/local-build.sh test`（工程配置校验、837 项锁定原文件零改动校验、工具单测、`ProbeCore` 9/9、`GameCore` 73/73 零失败）；`MAC_OPEN=0 scripts/local-build.sh mac` 编译产出 `artifacts/ClassroomProbe.app`，`xcrun assetutil --info Assets.car` 确认 9/9 组 `PixelFX_bossShield*` 完整打包。
  - 通过隔离 Mac Catalyst 渲染宿主（纯内存 `persist: nil` 会话，零改动本机课堂数据）完成两轮实景渲染与目视复核（千年古树精自然护盾 + 荆棘缠绕、遗迹魔龙奥术护盾 + 破框喷火龙焰运镜、蚀星古巨像星穹护盾 + 蚀星射线运镜），确认 Boss 头部/双翼/光环与顶部血条均 100% 无裁切且护盾位于前躯外侧。尚未在真机 iPad / 外接 TV 上连续实测 `bossShield*Hit` 受击闪烁动画、`frostPhoenix` 运镜及小游戏联机帧率。

## 怪物体型按强度分层（含巨型破框 Boss）与技能特效按体型匹配、德鲁伊与自然系像素特效全量重做（2026-12-01，基于最新 `d799a4d`，未改版本号、未存档）

围绕「怪物体型按强度分层、比例更真实、Boss 可巍峨破框且技能特效匹配怪物大小」及「德鲁伊与对应自然/树精/蘑菇怪物技能特效质感统一重做」完成两项升级：
- **22 种怪物强度分层体型与终极 Boss 破框表现**（`MonsterVisual.swift`、`MeadowPartyStageView.swift`、`ClassroomMiniGames.swift`）：
  - 废除原先 0.88/0.94/1.04 几乎无差别的扁平缩放，以英雄身高（约 135 世界单位）为基准重构 5 档生态比例：初级小怪（`slime` 0.52、`acornBandit` 0.56、`goblinArcher` 0.58、`hopShroom` 0.62、`bubbleCrab`/`wolf` 0.64，低于英雄）→ 中阶游击怪（0.78–0.94，接近英雄）→ 重装精英（`stoneGuardian` 0.88、`runeKnight` 1.06、`frostAlphaWolf` 1.18、`crystalGolem` 1.24）→ 区域 Boss（`mushroomKing` 1.38、`caveTroll` 1.48、`goblinWarlord` 1.56）→ **终极巨型 Boss**（`thornTreant` 2.04、`ruinDragon` 2.28、`frostPhoenix` 2.42、`eclipseBehemoth` 2.82，身高 437–609 世界单位，可高耸至画面顶端并自然破框超出边缘）。现有 22 套像素立绘在放大至巨型 Boss 比例后经实景检视像素密度与英雄一致、轮廓锐利，无需重绘或触碰 837 项锁定原文件。
  - 新增 `spriteVisibleHeightPx` / `visualHeight` / `fxScale` / `footprintRadius` / `isColossal` 与真实前躯近战落点校准（保持近战英雄稳踏战道 `foot.y - 72`）；单巨型 Boss 战自动后移落脚点（`applyColossalSoloAnchor`）避免顶脸；怪物血条、目标箭头、行动中标签与飘字按实际身高贴头并对破框 Boss 做顶距安全夹紧（`visibleWorldTopY + 76`），小游戏 `BossStage` / `CampStage` 同步按 `scale` / `fxScale` 联动体型与反击特效规模。
- **技能特效动态匹配怪物体型与补齐 Boss 技能映射**（`MeadowPixelFX.swift`、`MeadowPartyStageView.swift`、`MeadowSkillProcedural.swift`）：
  - `MeadowPixelFXSource` 接入 `casterScale`、`targetScales`、`casterLift`、`targetChestLifts` 与 `casterMuzzle`：巨型 Boss 自身施放的吐息/射线/光环/护盾随体型最高放大至 1.95×，`fire_fire_breath` / `ice_breath` / `astral_eclipse_beam` 直接从怪物真实口部/胸核 `casterMuzzle` 喷出；命中巨型怪的斩击/爆裂自动抬升至躯干高度且限制英雄施法倍率上限防像素块过粗；贴地法阵/藤根/古树类特效始终稳固贴地；同步补齐 `monsterDragonFlame` → `dragonFlame`、`monsterDragonScale` → `dragonScaleWard`、`stoneSkin` → `ironBulwark` 像素特效别名，修复遗迹魔龙实机未触发像素龙焰吐息的问题；护盾球与镜头震屏强度随 Boss 体型联动。
- **德鲁伊与自然/树精/蘑菇系 9 组像素特效彻底重做**（`PixelFXRecipes.dataset/recipes.json` 及 9 组 `PixelFX_*.imageset/`）：
  - 彻底淘汰原先塑料感圆球树、棕色方柱护盾与软边喷枪孢子云，统一采用与 `MeadowMonsterThornTreant` / `nature_healing_bloom_24` / `nature_leaf_storm` 一致的 HD-2D 像素画风（1px 深色描边、5 阶古木树皮竖纹与苔藓/翡翠符文、分层锯齿像素树冠与拜耳抖动，零软边模糊，完整 `back`/`front` 前后景景深分离）：
  - 重做 `elder_tree_bloom`（生命古树 / 古木再生：盘结古木树根、纵纹树皮与发光心木符文、分层像素树冠、垂挂金露与飘叶）、`bark_aegis_shell`（树皮灵甲 / 橡木壁垒 / 藤蔓缠壁 / 树心护壁：6 面曲面古木苔藓符文盾板 + 螺旋缠绕绿藤）、`thorn_vine_erupt`（荆棘缠绕：编织暗绿荆棘藤笼与红白尖刺）、`thorn_root_sweep`（根须横扫 / 荆棘缠绕：7 根弧形古木巨根配破土土堆与展根底座）、`nature_vine_whip`（带高密度像素残影弧的荆棘藤鞭）、`thorn_spore_cloud` / `cap_spore_slam` / `spore_bubble_coat`（像素斑点毒菇与轮廓分明的荧光孢子云/冲击波/虹彩孢子泡）及 `wildwood_breeze_wave`（林野清风流线与翻飞橡叶花瓣）。
- **实测与未实测边界**：
  - 新增 `MonsterVisualTests.testMonsterScalesFollowStrengthAndRealisticProportions` 单测；全量运行 `scripts/local-build.sh test` 全部通过（工程配置与 837 项锁定原文件零改动校验、工具单测、`ProbeCore` 9/9、`GameCore` 全套件零失败）；`MAC_OPEN=0 scripts/local-build.sh mac` Release 编译产出 `artifacts/ClassroomProbe.app`，`xcrun assetutil --info Assets.car` 验证 9/9 组重做 `PixelFX_*` 纹理完整打包。
  - 通过隔离 Mac Catalyst 战斗渲染宿主（纯内存 `persist: nil` 会话，零改动本地课堂数据）进行了两轮实景战斗舞台渲染与目视检查（德鲁伊「生命古树」+ 初级小怪群、「树皮灵甲」+ 精英怪群、「荆棘缠绕」+ 千年古树精、遗迹魔龙破框喷火龙焰、蚀星古巨像破框压迫感与护盾/血条夹紧），并据此完成了龙息口部锚点、根须破土底座与黑边血条顶距精修。尚未在真机 iPad 或外接 TV 上人工连续实测全 22 种怪物的完整回合动画、冰晶霜凰吐息与小游戏实机帧率。

## 老师退场修复、六打老师对战、走到移动用完为止、小游戏奖励改商店转盘、商店背包切换、转盘恢复格子（2026-11-28，基于v0.32.4/build48，未改版本号、未存档）

用户反馈六项：
- **老师无法退场**（`Campaign.swift`）：根因是老师所在队伍停在路上（含切到别队后被“停放”的路线）时，退场先删人、后改路线记录，App 里每次写档都要校验，路线记录里还留着已离开的人就被拒，整步回滚。改为先改路线记录再执行命令（`applyChangingRoads`，失败还原），退场、换队、中途加入三处共用；上一轮“路上换队”在 App 里同样会被拒，一并修好。单元测试原先不带存档回调、不校验，所以没测出来；新测试带存档回调（`testLeavingWorksWhileOnARoad`，路上换队测试也改为带校验）。
- **六个人打老师选不到目标、版面乱**：教师端选目标只把怪物当敌人，队伍对战里攻击找不到目标（`ClassroomBackend.battleTarget` 改按战斗自身的敌我规则；治疗等给队友的技能也不会选到对面，`PartySelection.swift`）。对战站位原来每边最多排 4 人，第 5、6 人落到默认位置挤在一起，改为每边最多 7 人、按 7 人队形排开（`MeadowBattleFormation.swift`）。新增后台测试：6 名学生对老师，轮到谁攻击都能选到对面。
- **走路**（`Campaign.swift`、`GameScene.swift`）：撤回上一轮“下一段不够就不出发/停在节点”。现在点任何目的地都直接出发，按路线一直走到移动条用完：正好在节点用完就停在节点（照常询问该地点的事件），走到半路用完就停在那个位置（记为“已到达道路选点”，不再挂着等补充的半截路线），提示“移动用完了，队伍走到某地 / 去某地的路上停下”。补充后再点目的地从停下的位置接着走。旧存档里停在半路的路线仍可补充后继续。
- **小游戏转盘改为商店转盘**（`ClassroomMiniGames.swift`、`MeadowShopViewController.swift`、`MeadowLotteryView.swift`、`Lottery.swift`、`Rules.swift`）：获胜/礼物格/擂台三连胜时打开商店的抽奖页（铜/银/金/星穹由老师选档），每次获胜给每位获胜者记一次免费抽奖，抽奖按钮显示“奖励 · 免费抽一次（剩 n 次）”，抽过即扣；底栏“获胜者转盘”再打开时用剩下的次数，用完后再转按商店价格。新命令 `rewardLottery`（不扣金币，进历史可撤销）。
- **商店与背包同页切换**（`MeadowShopViewController.swift`、`MeadowInventoryViewController.swift`、`GameViewController.swift`）：商店顶栏加“行囊”、背包顶栏加“商店”，一点即换到另一页，保持当前选中的成员。
- **自定义转盘恢复格子**（`Lottery.swift`、`ClassroomCustomWheel.swift`）：被隐藏的格子记在该转盘里（`CustomWheel.removed`，旧文件照常读取，转动时不随命令保存）。按用户补充要求，转盘右侧原“奖项一览”改为常驻的格子管理栏：点按任一显示中的格子即隐藏（至少留两格），隐藏的格子灰色划线留在下方“已隐藏 n 格”区，点按即恢复到原位置，旁边“全部恢复”；抽中后的“移除这一格”保留。原先的“已移除 n 格”菜单按钮去掉。窗口较窄（舞台宽 ≥600）时也显示这一栏。App 内后台实测：一等奖转盘点“奶茶”与“20攻略费”隐藏、单独恢复奶茶、全部恢复，转盘与列表即时更新、回到原样（数据测后按 `diff -rq` 与偏好 XML 还原）。
- **实测与未实测边界**：`swift test` 全部 GameCore 测试通过（`MeadowWorldSupportTests` 273、`MeadowClassroomSupportTests` 68、`MeadowBattleSupportTests` 109、`ClassroomGameCoreTests` 73，零失败；新增免费奖励抽奖、转盘格子移除与恢复、路上退场、六打老师目标测试），`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。App 内实测（后台点按，测前备份、测后 `ClassroomMeadow`、`ClassroomStage0` 按 `diff -rq` 完全一致、偏好按 XML 比对一致）：老师 Jo 所在蓝队停在路上时在队伍窗口退场成功（存档里路线记录随之清掉）；同一状态下 Tong 换到红队成功；商店选 Tong 点“行囊”直接打开 Tong 的背包，背包点“商店”回到 Tong 的商店；自定义转盘转出后“移除这一格”生效并出现“已移除 1 格”。**未在 App 里实测**：小游戏商店转盘、六打老师对战画面、走到半路停下（这几步要打开菜单或搭对战，申请全屏控制无人响应），只有单元测试。

## 行动值不够走完下一段路就停在节点、路上不再锁配置（走路规则已被上一条“走到移动用完为止”取代；2026-11-28，基于v0.32.4/build48，未改版本号、未存档）

用户反馈：行程中很多配置改不了很拖拉；路程中行动值用完要直接截断这次移动。
- **截断移动**（`Campaign.swift`）：队伍只在移动条够走完整段路时才踏上这段路。出发时第一段就不够，直接提示“移动不够走到下一个地点：这段路要 x 步，只剩 y 步”，不出发；多段路线走到某个节点后剩下的不够下一段，就在这个节点结束这次移动（不再停在半路等补充），剩余步数保留。新增 `MeadowTravelCut`/`lastTravelCut`、`MeadowMovementRules.stepText`。地图画面提示“移动不够走下一段路（要 x 步，剩 y 步），队伍停在某地”，并按到达该节点处理（有事件照常询问）（`GameScene.swift`）。比满条还长的路、从半路重新出发仍按原规则走到用完（目前地图最长一段约 7.8 步，满条 8 步）。旧存档里已经停在半路的队伍照旧补充后继续。
- **路上不再锁配置**：换队不再要求两队都到达地点——换进正在路上的队伍就跟着那段路走，从路上换出就站到新队所在地点（`movePlayer`）；改队名随时可以，合并只要求这两队没人停在半路；编辑地点（遭遇、补给、商店/事件）停下即可改，正在走时点“修改”会先自动停下；补充移动正在走时也先自动停下再补；老师从“存档与历史”加入不再要求队伍到达（`MeadowTeamConsole.swift`、`MeadowTeacherCoordinator.swift`、`GameViewController.swift`、`MeadowTeacherDashboard.swift`、`TeacherArchiveConsole.swift`、`CampaignSiteAccess.swift`）。到达地点才能做的（交互、事件、答题点）不变。
- **测试**：旧测试里“停在半路等补充”的用例改为新规则（第一段不够不出发、多段在节点停下并保留剩余、读档后无路上游标再出发），新增“队伍在路上时换进换出”测试；走路的测试辅助改为停下后补充再出发（`TravelTestSupport.swift`、审计 `JourneyAudit.swift`）。
- **实测与未实测边界**：`scripts/local-build.sh test` 全通过（`MeadowWorldSupportTests` 270/270、`MeadowClassroomSupportTests` 67/67、`MeadowBattleSupportTests` 109/109、`ClassroomGameCoreTests` 73/73 与 ProbeCore 零失败），`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。**未在 App 里实测**：本机课堂存档 12:11 被别处改动过（App 当时已关），为免干扰没有开 App 走一遍截断提示、路上换队和停下改地点。

## 小游戏奖励改版：成功即发金币行动、获胜转转盘、Boss 掉史诗装备（2026-11-28，基于v0.32.4/build48，未改版本号、未存档）

用户要求：打 Boss 胜利后每人至少一件史诗以上装备；翻牌每配对正确一次奖励相应的行动和金币、胜利后直接让老师选转盘奖励；其余三个（守护营地、答题赛跑、擂台王）同翻牌的奖励逻辑。题目本身的答对奖励照旧，以下是小游戏另发的：
- **成功一次发一次**（`ClassroomMiniGames.swift`、核心 `MiniGameRewards`）：按难度同答对奖励——★ 10 / ★★ 20 / ★★★ 30 金币，加 1 行动（加到所在队伍移动条，同一次发放同队只加一次）。翻牌：读对一对→该方成员，难度取这张闪卡的星级（`MemoryMatch.levels`）；赛跑：本回合前进→该方成员，按题目难度；擂台：守擂成功或挑战成功→擂主；营地：这一题守住或打退（没逼近）→全班。走 `backend.grantSupplies`（可撤销）。
- **获胜转转盘**：翻牌全部配完（并列多方都算）、赛跑冲线、营地撑过 12 题胜利、擂台每连胜 3 场，以及赛跑踩礼物格时，约 1.6–2.6 秒后自动打开自定义转盘窗口（`CustomWheelViewController`，老师在里面选哪个转盘，默认选中第一位获胜者，可在成员栏切换）；结束后底栏“获胜者转盘”/擂台“领先者转盘”可再打开。原“获胜者 +5 积分”去掉。
- **Boss 掉落**：Boss 倒下即从物品表里品级为史诗/传说（`MeadowItemRarity`）的装备中给每位学生放一件进行囊（人数不超过装备数时各不相同，`MiniGameRewards.bossLoot`），每人一步 GM 修改（可撤销），播报条列出谁拿到什么；底栏显示“史诗装备已发”。输掉 Boss/营地不发。
- 规则说明文字同步写上奖励。核心新增 `MiniGameRewardTests` 3 项。
- **实测与未实测边界**：`scripts/local-build.sh test` 全通过（4 个 GameCore 测试目标与 ProbeCore 零失败），`MAC_OPEN=0 scripts/local-build.sh mac` 编译通过。经用户同意关掉 09:09 启动的旧版后，用新版实测（爱丽丝梦游仙境第三章行程，菜单点选借用全屏控制）：翻牌缩到 4 张，红队（Yoyo、Mickey）读对 shout 后状态栏“配对 shout：Yoyo、Mickey 每人 +10 金币 · 队伍 +1 行动”，Mickey 198→208、队伍移动条 5/9→6/9；配完第二对显示“胜利！Yoyo、Mickey”，约 2.6 秒后自动打开转盘窗口并选中 Yoyo（未转，直接关闭）；擂台王 Jerry 对 Mickey 出★题 wet，Jerry 错、Mickey 对 → Mickey 成新擂主，状态栏“赢下擂台：Mickey +10 金币 · 队伍 +1 行动”，Mickey 218→238（题目奖励+擂台奖励）、移动条 7/9→9/9。**未实测**：Boss 掉落史诗装备（需打完整场 Boss）、营地与赛跑的发奖和礼物格转盘。测前备份、测后 `ClassroomMeadow`、`ClassroomStage0` 按校验值逐文件还原、偏好按备份导回。

## 登场横幅用老师名字、移除战斗中的时间暂停（2026-11-28，基于v0.32.4/build48，未改版本号、未存档）

- 战斗中途登场横幅改为用老师的实际名字（如“⚡ 林老师 登场！”），学生仍为“某某 加入战斗！”（`MeadowPartyStageView.swift`）。
- 按用户要求移除游戏界面战斗栏的“暂停 / 继续”按钮与 `toggleBattlePause`（`MeadowTeacherDashboard.swift`、`MeadowTeacherCoordinator.swift`）。读档、回退的行程会带“手动暂停”标记，原来只能靠这个按钮继续；现在战斗显示时（非绘本、无小游戏、无弹窗、无动作播放）自动解除手动暂停接着打，避免卡住。探索地图上的“出发 / 暂停”（走路）、绘本与小游戏自身的暂停不变。
- **实测与未实测边界**：`scripts/local-build.sh test` 全通过（合计 524/524），`MAC_OPEN=0 scripts/local-build.sh mac` 产出 `artifacts/ClassroomProbe.app`。尝试在 App 里开一场队伍对战复看，但屏幕右侧点击被系统层挡住（“更多”菜单点不到），这两项改动没有在 App 里目视；测前测后数据与偏好已按 `diff -rq` 与偏好 XML 比对完全还原。

## 老师/学生随时出场（含战斗中登场特效）、人物变动不再重载地图、GM 物品快捷加减（2026-11-28，基于v0.32.4/build48，未改版本号、未存档）

用户要求：老师可随时选边出场（提前配置装备、职业、改名），出场直接出现、不重新加载地图；学生同样可以中途加入；加人、选人、换装不要动不动读条；GM 物品数量要有按钮快速加减；战斗中也能直接出场并有很酷的出场特效。
- **引擎与行程**（`Rules.swift`、`GameEngine.swift`、`Campaign.swift`、`ArchiveQueries.swift`、`PartyEncounter.swift`）：新命令 `playerEnter(unit:name:classID:team:node:appearance:loadout:)` 与 `playerLeave(unit:)`（旧 `addHost`/`removePlayer` 保留读旧档）。老师固定座位 p7（不占学生名额），学生取第一个空座 p1–p6（最多 6 人）。探索中站到所选队伍所在地点，队伍正在路上则跟着这段路一起走；战斗中直接加入这场战斗（PVE 站玩家一方，队伍对战只能加入对战的两方之一），掷先攻插入顺序、当轮即可行动，全队倒地时出场会解除暂停接着打。老师的预设装备直接穿上、不占背包，满血满行动。退场随时可以（战斗中也行，但不能在自己行动的回合），至少留一名学生，进历史可撤销。`MeadowCampaignSession.enter/leave/freeStudentSeat`，`PartyEncounter.syncDuelSides` 让对战中途加入的人站到所属一方。
- **不再重载地图**（`GameScene.swift`、`MeadowTeacherCoordinator.swift`、`ClassroomRosterLive.swift`）：原来老师加入、套用人物档案、删除玩家都会新建整个游戏画面并重新加载地图（读条）。现在改为原地刷新：`GameScene.syncCampaignActors` 只重建地图上的人物精灵并保留每个人原来的贴图与步态，新加入的人在外观后台烘好前先隐藏，烘好后弹入（落地缩放 + 光圈，逐帧驱动；SKAction 在这里不执行）。同一地点的人改为按座位排成居中的小队形（两人左右并排，三人以上每行三个），每隔一个的名牌下移一行，不再出现第 4 人整个叠在第 1 人身后被挡住的情况。
- **换装 / 小游戏更快**（`MeadowInventoryViewController.swift`、`ClassroomMiniGames.swift`、`ClassroomRosterLive.swift`）：行囊里试穿某件装备停留 0.4 秒后，就在后台提前烘好它的地图和战斗外观，点“装备”时人物立即换装；去掉开小游戏时在主线程同步烘焙每个学生战斗外观（每人约 1 秒卡顿），改为后台准备；载入行程和保存老师配置时预烘老师外观，出场时不用等。
- **老师出场入口与配置**（`ClassroomRosterLive.swift`、`ClassroomDecks.swift`）：顶栏新增“老师出场”菜单：不在场时按队伍列出“出场 · 某队”（战斗中只列可加入的一方）；在场时可“老师退场”、探索中可换到别的队。“老师人物配置”可设名字、职业（14 职业）、武器 / 护甲 / 饰品（按品级排序）、外观（用人物槽里的装扮或随机），带全身预览，存在本机（`classroom.teacherHero`）；老师在场时可把名字和外观立刻套用到场上的老师。旧的“存档与历史 → 老师加入行程”也改为不重载地图。
- **学生中途加入**（`MeadowTeamConsole.swift`、`ClassroomRosterLive.swift`）：队伍窗口新增“中途加入学生”（名字、职业、队伍、随机外观，按钮显示将占用的座位），探索和战斗中都能用（战斗中直接参战）；原来的“删除”改为“退场”，战斗中也能用，轮到他行动时按钮变灰。“老师出场”菜单里也能进入这个窗口。
- **战斗中登场特效**（`MeadowPartyStageView.swift`、`MeadowPartyBattleView.swift`）：有人加入正在进行的战斗时，`skybreaker` 金雷长枪 + 闪电劈下标出落点，人物从高处加速坠落，0.42 秒落地时重震屏 + 白色闪光，接着 `revive` 圣光柱、羽毛爆发与治疗光，并弹出金色胶囊横幅（老师用实际名字，如“⚡ 林老师 登场！”；学生为“某某 加入战斗！”），回合顺序条同步加入。
- **GM 物品快捷加减**（`TeacherGMConsole.swift`）：个人背包改为分类标签（已有 / 全部 / 武器 / 护甲 / 饰品 / 补给）+ 物品图标、品级与“穿着中”标记，每行 − / 数量 / ＋ 按钮点一下立即生效（每次是一步可撤销的 GM 操作，不影响其他未保存的字段），“⋯”菜单里有 ＋5 / ＋10 / 清零。
- **实测与未实测边界**：新增 7 项单测（老师带预设装备选边出场与退场撤销、战斗中加入并当轮行动、全队倒地时出场救场、只能加入对战双方、跟随道路行进的队伍、学生中途加入与战斗中退场、6 名学生上限与至少留一名学生）；`scripts/local-build.sh test` 全通过（`ProbeCore` 9/9、`MeadowWorldSupportTests` 266/266、`MeadowClassroomSupportTests` 67/67、`MeadowBattleSupportTests` 109/109、`ClassroomGameCoreTests` 73/73，合计 524/524），`MAC_OPEN=0 scripts/local-build.sh mac` 产出 `artifacts/ClassroomProbe.app`。computer use 在 Release 版实测：老师退场与选边出场即时生效、无读条；老师配置（林老师 / 龙骑士 / 骑士战戟 / 龙纹甲）预览与保存；三人同点排成一行、名牌错开；GM 护盾药水 2→4、复活石 3→2 即时生效且可撤销；队伍窗口中途加入学生“小红”（P4）即时出现在地图；队伍对战中老师退场后选绿队重新出场，完整看到闪电长枪、落地白光、“老师登场！”横幅与羽毛圣光，顺序条加入；对战中学生“小明”（P5）加入直接参战。测前备份 `ClassroomMeadow`、`ClassroomStage0` 与偏好设置，测后按 `diff -rq` 与偏好 XML 比对完全还原，测试期间无新崩溃报告。未实测：iPad 真机与外接 TV、PVE 打怪中途加入的画面（引擎有单测，与对战同一路径）、学生入场特效的完整观看（被队伍窗口挡住，只确认结果）。

## 答题与投屏小游戏闪退排查与修复（2026-11-27，基于v0.32.4/build48，未改版本号、未存档）

用户反馈答题功能很容易闪退，开公开窗口（投屏）后的小游戏更严重。本机 11-27 共 5 份 `ClassroomProbe` 崩溃报告（19:10–22:21，均为 Release）全部是主线程 SwiftUI 布局内存损坏（`EXC_BAD_ACCESS`，`swift_release` 释放野指针：`StackLayout.makeChildren`、`GeometryReader→ZStack→Padding→HStack`、渲染时 `invalidate_subgraphs` 销毁 `ViewLayoutEngine`），没有后台线程同时活动，调用栈里没有本 App 代码。
- **排查结论**（ASan Debug 构建、lldb 断点探针与 Release 实机压测）：ASan 抓不到这类问题（SwiftUI 未插桩，隔离区反而掩盖），手动在 Release 下压测（小游戏 + 公开窗口 + 计时 + 挑战 + Tab 切换 + 持续无障碍遍历）没有复现崩溃。lldb 探针确认 Mac Catalyst 上无障碍查询（电脑控制、输入法等辅助工具都会触发）会经 SwiftUI 自带的 `ViewBasedUIButton`（自定义 ButtonStyle 的按钮）在图更新中途嵌套触发 `_UIHostingView.layoutSubviews`，属于系统内部，App 无法直接改。代码审查找出多处会在 SwiftUI 更新中途重入布局或改状态的写法，正是这类内存损坏的成因，全部修掉：
  - 题卡（`ClassroomQuiz.swift`、`MeadowQuizCard.swift`）：出题/切换/揭晓/切换紧凑态时在 `updateUIView` 里调用 `layoutIfNeeded()`（UIKit 会连带布局上层的 SwiftUI 宿主视图），改为只排题卡自己的 `layoutNow()`；公开窗口开着时教师预览和公开屏各一张题卡，原来风险翻倍。
  - 右侧答题停靠栏 `DockedPanel`：在父视图更新中途替换 `rootView` 并 `becomeFirstResponder()`（旧面板视图图在更新中被拆、备注框被迫交出焦点并回写状态），改为下一轮主循环再换（只应用最新的一块面板）。
  - 游戏画面在教师预览与公开窗口之间搬家（`MeadowRendererContainer.install`）时不再在更新中 `layoutIfNeeded`；拖放发奖查询玩家框位置（`classroomPlayerDropFrames`，在 SwiftUI `onChange` 里调用）去掉强制布局。
  - 计时徽标、挑战倒计时、答题面板计时等 7 处 `TimelineView(.periodic(from: .now, …))` 改为固定起点 `Date.timelineAnchor`（原来父视图每次更新都换一个新时间表，小游戏/答题时每秒多次重建子图）。
  - 备注框 `NotesWordText` 在 `updateUIView` 设文本/切可编辑时会同步触发选区与焦点回调改 SwiftUI 状态，改为更新期间不发布、焦点回调延到下一轮。
  - 激光笔面板红点 `LaserPanelCatcher` 只留了宿主视图、把 `UIHostingController` 扔掉，改为持有控制器。
  - 头像/全身像烘焙中同一外观第二个请求的回调被丢弃（公开屏与教师预览同时要同一个人时其中一处一直显示首字母），改为排队全部回调。
- **实测与未实测边界**：`scripts/local-build.sh test` 全通过（`ProbeCore` 9/9、`MeadowWorldSupportTests` 266/266、`MeadowClassroomSupportTests` 60/60、`MeadowBattleSupportTests` 109/109、`ClassroomGameCoreTests` 73/73，合计 517/517），Mac Catalyst Release arm64 编译通过。用 computer use 在修复后 Release 版（MallocScribble + 每 0.3 秒无障碍遍历）实测：继续行程、开关公开窗口、打 Boss 出全班阅读/选择题与揭晓、Tab 切紧凑、个人挑战 + 计时器、结束答题、绘本页双击备注出闪卡与原位换卡，全程无崩溃、无新崩溃报告，画面与面板切换正常。测前备份 `ClassroomMeadow`、`ClassroomStage0` 与偏好设置，测后按 `diff -rq` 与偏好 XML 比对完全还原。修复前版本同样没能在本机复现崩溃，所以无法 100% 证明根因已全部消除，需要用户上课实际使用确认；未在 iPad 真机与外接 TV 上验证。

## 出题题卡「边看图边看题」紧凑可拖动模式与 Tab 一键切换（2026-11-27，基于v0.32.4/build48，未改版本号、未存档）

针对「出题时居中大题卡完全遮挡绘本/游戏画面、无法边看画面辅助教学」的问题，新增「居中大卡 ↔ 边看图边看题」双态平滑切换与自由拖动避让：
- **双态与偏好记忆 + Tab 一键切换**（`ClassroomQuiz.swift`、`ClassroomTools.swift`、`App.swift`、`MeadowQuizAnswerPanel.swift`、`MeadowTeacherCoordinator.swift`）：
  - 新增共享状态 `QuizCardLayout`（持久化 `classroom.quizCardCompact` 与 `classroom.quizCardAnchor`），游戏页与绘本页首次均默认「居中大卡」，切换后记住上次选择并在教师预览与外接 TV / Mac 公开窗口实时同步；个人挑战倒计时与题卡计时器在原地切换过程中保持连续走表不中断。
  - 在右侧答题停靠栏 `QuizDock` 顶部新增统一控制条 `QuizCardViewModeBar`（`居中大卡` / `边看图边看题` 切换、`Tab` 快捷键徽标、紧凑态拖动提示与拖离默认位后的一键 `复位`），全班题、个人挑战、闪卡练习与地图个人题共用且不挤压原面板标题行。
  - Mac Catalyst 通过 `QuizTabKeyMonitor`（AppKit `NSEvent` 本地监听，仅在非文本输入、无模态弹窗且无修饰键时拦截 `kVK_Tab`）避免焦点跳转劫持 `Tab`；iPadOS 与 UIKit 路径同步补齐 `UIKeyCommand(wantsPriorityOverSystemBehavior: true)`、`panelToken`（`"⇥"`）与 `pressesBegan` 兜底。
- **紧凑题卡排版减重与可拖动避让**（`MeadowQuizCard.swift`、`ClassroomQuizCardLayout.swift`、`MeadowPublicOutput.swift`、`MeadowTeacherDashboard.swift`、`Views.swift`）：
  - 紧凑模式下取消全屏暗色蒙版（底图 100% 原亮度露出），改用增强投影与顶缘拖动手柄；默认贴合顶部居中并按 `ClassroomQuizCardLayout.topInset` 自动避让个人挑战顶部横幅（`y=82`）与全班居中倒计时徽标（`y=104`），不压绘本底部玩家状态卡。
  - 四类题型全部按紧凑模式重排并取消未揭晓前底部空白占位：单词闪卡按字宽收紧为轻量浮卡（约 `360×144`）、长句闪卡与揭晓态自适应扩展不裁切；短选项选择题自动单行横排（`920×141`）、长句选项紧凑双列；填空题压缩空白下划线并紧贴候选行；阅读理解限高留出下半屏画面。
  - 在游戏与绘本教师预览上叠加透明直通拖移层 `QuizCardDragLayer` / `QuizCardDragHostView`（直接 UIKit `touchesBegan`/`touchesMoved`/`touchesEnded` + `point(inside:)` / `hitTest` 精准匹配紧凑卡矩形），卡外点击/拖动直通底层地图与绘本玩家卡，卡内拖动实时同步公开屏、双击复位，激光笔与揭晓跳过层优先级在其之上。
- **实测与未实测边界**：
  - `MeadowClassroomSupportTests` 新增 2 项布局与拖动边界单测（覆盖多宽高比画布防越界、全宽卡片仅纵移保横锚、挑战/计时顶距避让）；全量运行 `scripts/local-build.sh test` 全通过（`ProbeCore` 9/9、`MeadowWorldSupportTests` 266/266、`MeadowClassroomSupportTests` 60/60、`MeadowBattleSupportTests` 109/109、`ClassroomGameCoreTests` 73/73，合计 **517/517** 零失败），`MAC_OPEN=0 scripts/local-build.sh mac` Release 双架构编译零新增警告产出 `artifacts/ClassroomProbe.app`。
  - 通过 `computer-use-mcp` 实机运行 `artifacts/ClassroomProbe.app` 核验默认居中态、实按键盘 `Tab` 无焦点跳动切入「边看图边看题」紧凑态且倒计时持续走表（测前备份 `ClassroomMeadow`、`ClassroomStage0` 及偏好设置，测后按 SHA-256 与 `diff` 逐字节完全还原）；并通过独立 Mac Catalyst 离屏渲染与 `hitTest` 验证脚本实测验收 4 类题型（闪卡居中/紧凑/拖移左下/长句揭晓、短选项单行选择、长选项双列揭晓、双空填空、阅读理解、个人挑战避让顶条、900×720 窄停靠预览）共 10 组截图与 3 种预览尺寸下的精准穿透命中。因测试后期本机切换至前台使用，未再次通过 `computer-use-mcp` 实机拖动改造后的直接触摸版 `QuizCardDragHostView`、亦未在真实外接 TV 双屏与真机 iPad 上人工目视验收。

## 转盘实体材质纹理覆盖、拟物立体光影与极窄扇面简略规则升级（2026-11-27，基于v0.32.4/build48，未改版本号、未存档）

围绕「转盘进一步拟物化（支持纹理覆盖）、保证高可读性、极窄扇面图标与文字简略显示」完成一轮材质与排版精修：
- **新增 6 组无缝实体材质纹理入库**（`native/ClassroomProbe/Resources/Assets.xcassets/WheelTex_*.imageset/`）：
  - `WheelTex_WalnutWood`（雕刻胡桃木实木纹）、`WheelTex_BrushedBrass`（拉丝古铜黄铜）、`WheelTex_RadialBrass`（同心车削金属拉丝黄铜）、`WheelTex_Parchment`（暖色棉麻古羊皮纸）、`WheelTex_RoyalDamask`（中性灰皇家暗纹锦缎织物）与 `WheelTex_HammeredGold`（手工锻打金箔），经高通均匀化去暗角与无缝化处理，保证叠层后不干扰文字图标对比度。
- **转盘机械结构与不动光源光影拟物重构**（`MeadowPrizeWheel.swift`、`MeadowLotteryView.swift`）：
  - `WheelBezelView` 实装胡桃木实木外框与带黄铜角扣/阶梯底座的桌台木支架、28 个嵌入式黄铜灯座与顶部双螺钉铸铜指针托架；28 颗跑马灯改用预渲染 3D 玻璃灯罩精灵；新增非旋转层 `WheelDrumOverlayView` 在盘面旋转时始终维持左上顶光、木框内缘真实内凹投影与中心轮毂落影。
  - `WheelHubView` / `WheelPointerView` / `WheelPrizeCard` 同步接入车削/拉丝黄铜纹理、斜切高光棱面、嵌框红宝石与羊皮纸中奖铭牌双边框；各品级扇面分别叠加对应材质（羊皮纸普通、蓝/紫皇家暗纹锦缎、锻打金箔+日曜光束传说），配以 3D 立体黄铜分隔筋与按最小扇距自适应缩放的实体拨钉。
- **按真实内切宽度分级的极窄扇面简略规则（彻底杜绝跨筋与挤压）**（`MeadowPrizeWheel.swift`）：
  - 按每格实际内切弧宽 `wedgeWidth` 严格分档：宽格（`w72 ≥ 26pt`）显示镶黄铜边暖白珐琅图章（`×2` 徽标与超宽格完整名称向内排布且拒绝截断成 `"浆果…"`）；中等格（`w77 ≥ 19.5pt`）切换为无圆框直出像素图标；窄格（`w77 < 19.5pt`）自动简略为沿统一同心弧排列的品级宝石徽标（如金档 9 连 `1.7%` 传说套装扇区呈现金色四角星扇面），极细格（`< 1%` 如铜档 `0.6%` 蓝格与自定义转盘 `0.5%` 细格）仅保留微珠点缀或干净纯色材质。
  - 文字/金币格统一合并去重后沿径向正向排布，中窄格自动外移起笔并用精简数值，过窄格自动退回品级宝石简略显示，同时强化深色扇面微描边与高反差投影；完整明细与中奖高亮均由右侧奖池面板与中奖铭牌承接。
- **实测与未实测边界**：
  - 通过隔离 Mac Catalyst 渲染宿主（独立 Bundle ID、`persist: nil` 纯内存会话并屏蔽 `CustomWheelLibrary` 写盘，零改动本地课堂数据）两轮实景渲染并目视验收了金档（29 格）、铜档（26 格含 0.6% 极细格）、星穹档（25 格）、默认自定义转盘（8 格）与 `转盘·Jessica`（10 格含长文案与 0.5% 细格）共 4 组 Retina PNG，二轮精修消除铜档大格截断词与内缘阴影细边。
  - 全量执行 `scripts/local-build.sh test` 全通过（工程配置与 837 项锁定原文件零改动校验、工具单测、`ProbeCore` 9/9、`GameCore` 全套件通过），`MAC_OPEN=0 scripts/local-build.sh mac` Release 编译成功产出 `artifacts/ClassroomProbe.app`，`xcrun assetutil --info Assets.car` 交叉验证 6/6 张 `WheelTex_*` 材质纹理完整打入。尚未在真机 iPad 或外接 TV 双屏上人工实测转盘旋转帧率、指针拨钉弹性节奏与全档位实机抽奖。

## 小游戏 HD-2D 场景与双层特效、翻牌直点与自定义规模、拟物转盘、背包重构、商店分类与公开屏 UI 精修（2026-11-27，基于v0.32.4/build48，未改版本号、未存档）

围绕小游戏演出质量、翻牌交互直觉、背包/商店/转盘与公开屏可读性完成五项全面重构与精修：
- **5 款小游戏动态场景、比例校准与双层精确定位 PixelFX 升级**（`ClassroomMiniGames.swift`）：
  - 以 `HD2DPixelFXEffect`（严格按 `clip.ox / clip.oy` 原点注册、`back`/`front` 双层与 `direction: +1/-1` 镜像）与 `HD2DPixelFXProjectile`（抛物线弹道与切线转向）取代原简陋单层特效；并在启动时预热 46 组小游戏特效片段与全员 `PixelHeroAtlas.battle` 像素英雄帧，避免首帧出现占位圆。
  - `HD2DAtmosphereOverlay` 为 5 个场景补充动态环境细节（Boss 火盆跃动火光与拱门紫晶脉动/暮雾、营地/赛跑/擂台随风飘动花瓣树叶彩带、翻牌木桌提灯烛火呼吸与树影晃动）；校准守护营地守卫站位至木门外土路正前方、Boss 按物种比例立足地面与物种专属反击特效（`direction: -1`）、赛跑多队车道自适应与终点拱门缩放。
- **翻牌（Memory）改直接点击舞台卡牌并支持 4–24 张自定义规模**（`MeadowWorldSupport/ClassroomMiniGames.swift`、`ClassroomMiniGames.swift`、`MeadowTeacherDashboard.swift`）：
  - 彻底删除底部数字选项行 `MemoryTeacherGrid`；翻牌状态栏新增 `- / N张▾ / +` 规模选择（支持 `4–24` 偶数张并记忆 `classroom.memoryPairs`，内置 `MemoryMatch.gridDimensions` 零孤行矩形排布）。
  - 针对 Mac Catalyst / iPadOS 下透明 SwiftUI 按钮与底层地图手势层冲突导致点不动的问题，将 `MiniGameTapContent` 实现为原生 UIKit 触摸/悬停层 `MiniGameStageTouchView`（`touchesBegan`/`touchesEnded` + `UIHoverGestureRecognizer` 精确映射到 `MemoryBoardLayout` 坐标，含错配点击即刻翻回），并在小游戏进行时卸载底层 `MeadowTeacherMapInput`。卡牌接入 3D Y 轴翻面动画、悬停抬升与逐卡精准 PixelFX（翻牌火花、配对圣光、收宝金币与欢呼）。
- **拟物化胡桃木黄铜大转盘与双栏奖池面板**（`MeadowPrizeWheel.swift`、`MeadowLotteryView.swift`、`ClassroomCustomWheel.swift`）：
  - 淘汰旧版荧光糖果色扇面与冲突的外圈细条，重绘为带实体木质底座、胡桃木外圈、双层拉丝黄铜包边、28 颗暖光跑马灯、每格分界实体黄铜拨钉、宝石品质扇面材质（羊皮纸普通 / 皇家蓝宝石稀有 / 紫晶天鹅绒史诗 / 耀金日曜传说 + 外缘品级宝石镶嵌）、错排防碰撞像素图章（彻底消除窄格 `"-"`）、红宝石黄铜指针与 8 铆钉拉丝黄铜 `"抽!"` 中心钮，同步升级镀金中奖铭牌 `WheelPrizeCard`。
  - 商店抽奖 `MeadowLotteryView` 与自定义转盘 `CustomWheelViewController` 均升级为宽屏双栏布局（左转盘 + 右毛玻璃奖池/奖项概率一览，中奖后自动滚动并高亮对应条目），彻底消除左右大面积留白。
- **背包布局重构与换装属性对比 + 商店分类整理与买前对比**（`MeadowItemIcon.swift`、`MeadowInventoryViewController.swift`、`MeadowShopViewController.swift`、`EquipmentReadout.swift`、`CampInventory.swift`）：
  - 扩展 `MeadowItemRarity` 浅毛玻璃高对比度色彩体系（`inkColor`/`badgeColor`/`surfaceTint`/`borderColor`/`stars`/`shortStat`）并封装复用组件 `MeadowItemCardButton`（顶部品质彩条、实心品质胶囊、套装标、装备/数量角标、右上角绿底 `▲ 提升` 徽章）与 `MeadowEquipmentDetailUI`（横向紧凑头部、结构化双栏绿升/红降属性对比卡、套装 2/3 件进度与套装技解锁卡）。
  - `MeadowCampaignInventoryViewController` 左栏新增英雄实时「试穿预览」（选中未装备武器/护甲即刻换装展示）、职业标签、2×2 基础属性芯片与带 `将替换` 提示的品质装备槽；中栏按「已装备 → 品质降序 → 部位」自动排序并标注实时数量；右栏直观呈现综合提升判定、均伤与各项数值差值及套装进度。
  - `MeadowShopViewController` 在购买与出售模式均加入 `ShopItemCategory` 分类栏（`全部 / 武器 / 护甲 / 饰品 / 补给` 及实时数量）与品质快速筛选胶囊（`全品质 / 普通 / 稀有 / 史诗 / 传说`），`全部` 模式下按分类分段展示；通过新增 `MeadowCampaignSession.simulatedEquipmentComparison` 在购买前即于右栏展示该买家装备后的完整属性提升对比。
- **公开屏其余 UI 精修**（`MeadowGainPopup.swift`、`MeadowEncounterPreviewView.swift`、`MeadowPublicOutput.swift`、`MeadowBattleScenePresentation.swift`、`MeadowBattlePreviewView.swift`、`MeadowTurnOrderView.swift`、`ClassroomTools.swift`）：
  - 掉落弹窗改用高对比度实心品质胶囊与深墨字彻底消除普通物品浅灰白字隐身；怪物预览重排为紧凑分卡片与彩底属性徽章并校准高度防技能行裁切；旅程结算由两行纯文本重制为毛玻璃领奖台排行卡；强化探索玩家卡暗玻璃背板、战斗资源条左右对齐数字与圆角高光、行动点计数、技能卡左侧彩条与图标底座、回合条姓名胶囊及记分板第一名皇冠。
- **实测与未实测边界**：
  - 新增 3 项专项单测（`MiniGameTests.testMemoryCustomScaleClampingAndGridDimensionsCover4To24Cards`、`CampInventoryTests.testShopCategoryGroupingCoversEveryCatalogItemCleanly`、`EquipmentJourneyTests.testSimulatedShopComparisonWorksForUnownedItemsWithoutMutatingState`）；全量运行 `scripts/local-build.sh test` 全部通过（工程配置与 837 项锁定原文件零改动校验、工具单测、`ProbeCore` 9/9、`MeadowWorldSupportTests` 266/266、`MeadowClassroomSupportTests` 58/58、`MeadowBattleSupportTests` 109/109、`ClassroomGameCoreTests` 73/73，合计 **515/515** 零失败），`MAC_OPEN=0 scripts/local-build.sh mac` Release 编译零新增警告通过产出 `artifacts/ClassroomProbe.app`。
  - 通过独立 Mac Catalyst 场景渲染宿主（隔离 Bundle ID 与纯内存 `persist: nil` 会话，零改动用户本地课堂数据）导出了背包升级对比/套装解锁、分类商店、金档拟物大转盘、自定义转盘、掉落弹窗/怪物预览及全部 5 款小游戏共 11 张 1280×800 / 1280×720 实景渲染 PNG 并完成了两轮目视检查与 6 处细节精修，同时实测 `MiniGameStageTouchView` 在 1280×720 / 1500×720 / 1000×720 三种窗口比例下均 16/16 卡全命中且赢得 `hitTest`。尚未在真机 iPad 或外接 TV 双屏下人工逐项旋转转盘、连续点击实机翻牌与拖放发奖验收实时动效帧率。

## 闪卡切换去闪烁、框选按 K 修复与出题气泡、游戏页精简与紧凑玩家框（2026-11-27，基于v0.32.4/build48，未改版本号、未存档）

围绕绘本出卡流畅度与游戏探索画面排版继续优化四处交互：
- **移除双击/选词换卡时的窗口与卡片过渡动画**（`ClassroomQuiz.swift`、`MeadowQuizCard.swift`、`MeadowTeacherCoordinator.swift`）：
  - `LiveQuiz` 与 `MeadowQuizCard.present(..., animated:)` 增加无动画即时切换分支；`askNoteCard` 在当前已有闪卡显示时（全班题 / 闪卡练习 / 个人挑战）向 `openClassQuiz` / `showPracticeCard` / `challengeAsk` 传入 `instant: true`，跳过清空再 `withAnimation` 的过渡与 `0.4s` 缩放淡入。
  - `QuizDock` 移除外层 `.id(content.id)`，改为在 `DockedPanel.updateUIViewController` 原地更新 `rootView` 与按键回调（仅在内容 ID 变化时重载），消除侧边答题面板滑入滑出与预览区排版闪动。
- **修复 Mac Catalyst 框选组合词按 `K` 覆写文本/弹输入法候选框，并新增悬浮出题气泡**（`ClassroomNotesWords.swift`、`Views.swift`、`MonsterVisual.swift`）：
  - Mac Catalyst 端通过 `NotesKeyDownMonitor`（`NSEvent.addLocalMonitorForEvents` `.keyDown`）在系统 `NSWindow` / `UINSInputView` / 中文输入法 `IMK` 接管前同步拦截选中状态下的 `k`/`K` 并直接吞掉事件，彻底杜绝中文输入法弹出「1 框 2 考 …」候选条及英文/中文下的误改写；无选区或已处于拼音候选态（`markedTextRange != nil`）时原样放行输入。同时保留 `pressesBegan`、`insertText`、`setMarkedText`、`setAttributedMarkedText`、`replace`、`shouldChangeText(in:)` 与 `shouldChangeTextIn` 兜底以兼容 iPadOS。
  - 选中词组或短语时，在 `备注` 框选区正上方/下方（按顶边距自动避让）弹出 `NotesSelectionBubble` 悬浮气泡，点击与按 `K` 共用同一出卡并交还焦点的流程（双击单词主动抑制不闪出气泡）；若尚未打开行程（`campaign == nil`），`addNoteCard` 在加卡后自动呼出 `openQuiz()` 引导点击「继续上次行程」。
  - 顺带补齐 `MonsterVisualSpec.init(id:)` 公开构造器，修复 Mac Release `x86_64` 编译时 `ClassroomMiniGames` 跨模块调用报 `internal` 不可见的问题。
- **删除游戏地图上方进度横框，右下角替换为紧凑绘本风玩家框并支持拖放发奖**（`GameViewController.swift`、`MeadowPublicOutput.swift`、`ClassroomBookStatus.swift`、`MeadowTeacherDashboard.swift`、`MeadowTeacherCoordinator.swift`、`ClassroomGMTests.swift`）：
  - 课堂模式隐藏并移除地图上方 `campaignRoutePanel`（节点预览自动贴顶布局）及旧版 `campaignHUD`。
  - 新增 `ClassroomBookStatusLayout.compactCards` 将 1–7 人状态条收紧在地图右下角 `62%` 宽度内，在 `PublicSurface` 中复用 `BookPlayerCard`（带步骤/得分/金币、`BookGainBurst` 抛金币动画，并同步 `UIState.movement` 按整型步数刷新），探索阶段与战斗阶段分别由玩家框与回合头像条通过 `.game` 拖放源互不冲突地接收快捷发奖条拖放。
- **实测与未实测边界**：
  - 新增单测 `ClassroomGMTests.testGameCompactCardsStayBottomRightCompactAcrossPartySizes`；全量运行 `scripts/local-build.sh test` 通过（配置与外观校验全过，`ProbeCore` 9/9、`MeadowWorldSupportTests` 264/264、`MeadowClassroomSupportTests` 58/58、`MeadowBattleSupportTests` 108/108、`ClassroomGameCoreTests` 73/73，合计 **512/512** 零失败），`MAC_OPEN=0 scripts/local-build.sh mac` Release 双架构编译成功产出 `artifacts/ClassroomProbe.app`。
  - 在独立 Mac Catalyst 窗口测试（`ime_live_test`）中实测 `NotesKeyDownMonitor` 在有选区时于 `NSWindow` / `IMK` / `UITextView` 之前吞掉 `CGEvent('k')` 并触发选词且保持文本完整，清空选区后恢复正常 `UITextView.insertText("k")`；配合 `verify_selection_k_bubble.swift` 验证了 `UIKit` 兜底拦截链路。尚未在真实系统中文拼音输入法下实机运行最新版 `artifacts/ClassroomProbe.app` 点击验证候选框屏蔽、双屏连点双击换卡与游戏页拖放发奖。

## 绘本富文本直接编辑、拼接词与选词按 K 闪卡、快速切题及游戏页快速发奖（2026-11-27，基于v0.32.4/build48，未改版本号、未存档）

围绕课堂绘本与游戏同步操作反馈，完成绘本注释编辑、拼词闪卡匹配、连续换题及游戏页快捷发奖四项增强：
- **去掉备注编辑锁定开关并实现无源码泄露的富文本直接编辑**（`Views.swift`、`ClassroomNotesWords.swift`、`TeacherSession.swift`、`ProbeState.swift`）：
  - 删除 `TeacherBookConsole` 原右上角编辑/锁定切换按钮（`editingNotes`）与原始文本 `TextEditor`，常驻统一可编辑富文本视图 `NotesWordText`（`NotesTextView`），通过 `ClassroomProbeCore` 新增的 `NotesMarkupCodec` 做纯数据层 `**粗体**` / `__下划线__` 与原生 `NSAttributedString` 双向无损转换，阅读和编辑全程不露出 `__` / `**` 符号。
  - 原生支持 `⌘B` 粗体与 `⌘U` 下划线（有选中内容切换选区样式、无选区切换 `typingAttributes`），并在粘贴与编辑时统一规范字号/文字色，避免外部富文本样式或无效格式污染；退出备注焦点同步写回 `DeckLibrary`。
- **拼接词任意一词命中整体闪卡 + 光标框选按 `K` 出卡 + 显示中闪卡双击快速换题**（`ClassroomDictionary.swift`、`ClassroomNotesWords.swift`、`MeadowTeacherCoordinator.swift`）：
  - `ClassroomDictionary.matchingFlashcard` 在 `tokens` 中按长度由高到低优先匹配跨词组词/短语（含自定义未入词典组合及连字符/词形还原变体）并支持选中文本归一化精确查找；题库中已有 `ice cream` 等整体闪卡时，双击其中任意一词均优先呼出整体闪卡（优先于拆分的单词卡）。
  - 题库尚未收录该词组时，在备注框光标框选词组后直接按 `k`（不覆写选中文本并自动交还焦点），通过 `openSelectionCard` 自动查词出题或预填正面弹出「做成闪卡」弹窗。
  - 新增 `canSwitchNotesFlashcard` 与 `askNoteCard`，调整 `openClassQuiz` 支持在全班题、闪卡练习与个人挑战闪卡已显示时双击备注或框选按 `K` 直接平滑换题。
- **游戏页接入同款快速发奖励条及画面拖放目标**（`MeadowTeacherDashboard.swift`、`TeacherBookGrantBar.swift`、`ClassroomTools.swift`、`App.swift`、`GameViewController.swift`、`MeadowBattlePreviewView.swift`、`MeadowPartyBattleView.swift`、`MeadowTurnOrderView.swift`、`MeadowPublicOutput.swift`）：
  - 游戏页主工作区（含全屏预览）下方加入 `TeacherBookGrantBar`，与绘本页共享同一套 `grantDraft`（步数 / 金币 / 积分、多人/按队勾选、撤销、`G`/`M` 快捷发放）。未在发奖条中自定义多选时，切换地图选中成员自动同步发奖勾选点；拖放发奖图标时可在探索 HUD 成员条及战斗回合头像条上高亮并单人直投。
- **实测与未实测边界**：
  - 新增 `ProbeCoreTests.testNotesMarkupRoundTripNeverLeaksTokens` 与 `DictionaryTests.testCompoundFlashcardMatchesEitherWordAndSelection` 专项单测，并执行 `scripts/local-build.sh test` 全量通过、`MAC_OPEN=0 scripts/local-build.sh mac` Mac Catalyst Release 构建与 iPad Simulator 模拟器构建及启动截图检查；在 Mac Catalyst UIKit 独立运行时测试（`verify_notes_uikit.swift`）中实测 `NotesTextView` 隐藏 `**`/`__`、`toggleBoldface`/`toggleUnderline`、粘贴格式清洗及选区/光标属性切换全部通过。
  - 因测试时本机已有用户先前开启的 `ClassroomProbe` 窗口运行，未抢占焦点实机模拟连续键鼠操作逐项点击验证 `⌘B`/`⌘U`、框选按 `K` 及游戏页拖放发奖动画，亦未在真机 iPad 或外接 TV 双屏下目视检查。

## 拓展技能特效去复用专研与 33 组按名自研原生 PixelFX 模块全量接入（2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

针对「部分拓展技能过度复用原库素材造成撞车」与「技能名与特效画面不贴合」的反馈，沿用与原版 77 组特效同源的 `patch-gg/pixelfx` 双缓冲像素引擎（`color` + 加法 `light`、`120 Hz` 粒子、`edgeFade`、`composite(..., null)`、20 FPS `back+front` 双层切片），代码原创 33 组按技能名量身定制的原生 `pixelfx` JS 模块并重构全部 70 条拓展技能配方：
- **33 组原生自研模块 + 38 组精选原库 = 71 组拓展片段入库**（`native/ClassroomProbe/Resources/Assets.xcassets/PixelFX_*.imageset/`、`design/art-expansion-v1/pixel-fx/`、`artifacts/meadow-expansion-art-v1.zip`）：
  - **9 组专属护盾与屏障分化**：`iron_bastion_wall`（钢铁壁垒塔盾）、`bark_aegis_shell`（树皮灵甲木栅）、`crystal_shell_dome`（晶化护壳紫晶棱锥）、`night_plume_ward`（夜幕羽盾弯月暗羽）、`glacial_wings_ward`（寒冰羽壁冰凰双翼）、`astral_dome_barrier`（穹顶圣盾/星穹壁垒星座玻璃穹顶）、`spore_bubble_coat`（孢子薄膜翡翠泡）、`prayer_veil_curtain`（祈祷/祈福光幕）、`mana_barrier_hex`（魔力屏障六边形魔网）。
  - **11 组招牌职业/套装技按名自研**：`holy_orb_proj`（圣光弹）、`scout_mark_target`（弱点标记旋转准星）、`wind_dash_step`（轻身步/猎风迅捷螺旋风线）、`shield_bash_wave`（盾击震荡重盾冲击月牙）、`oath_banner_plant`（誓约战旗红金十字旗插地飘扬）、`elder_tree_bloom`（生命古树/古木再生破土成荫发光古树）、`gale_arrow_rain`（疾风连射/飓风齐射 12 支青金风箭斜雨）、`skybreaker_lance`（天穹断空带翼金雷长枪贯天）、`arcane_overdrive_surge`（奥术超载/星核充能青紫双螺旋）、`warlord_roar_wave`（战神怒吼锯齿冲击波+战神皇冠）、`wildwood_breeze_wave`（林风祈愿翠绿春风丝带+花瓣）。
  - **13 组怪物招牌技/弹道与诗人/炸弹模块**：`frost_fang_bite`（冰牙连扑上下冰狼利齿猛咬）、`tribal_drum_chant`（战鼓呐喊/战酋号令中心皮绳战鼓+火环图腾）、`wasp_swarm_buzz`（蜂群振翅条纹毒蜂群）、`wolf_frost_howl`（霜狼嗥叫银月寒霜音波）、`cap_spore_slam`（菌盖震击红菌波+孢子云），以及 4 组怪物专属弹道（`acorn_spin_proj` 橡果、`shaman_orb_proj` 萨满灵球、`shadow_feather_proj` 暗影羽箭、`eclipse_orb_proj` 黑洞星蚀球）、吟游诗人 3 组与哥布林爆弹 1 组；同步新增 `nature_boulder_smash`、`arcane_time_clock`、`fire_ring_nova` 3 组精选原库特效。全部 33 组自研模块通过 `node tools/check.mjs custom` **33/33 通过、0 错误、0 警告**。
- **70 条拓展配方复用度大幅压降与全量资产同步**（`PixelFXRecipes.dataset/recipes.json`、`design/art-expansion-v1/pixel-fx/recipes_expansion.json`、`design/art-expansion-v1/tools/verify_expansion_pack.py`、`design/art-expansion-v1/tools/package_expansion_pack.py`）：
  - 70 条拓展配方共调用 **94 组不重复片段**（71 组拓展片段零闲置），`impacts_shield_block` 由 14 次降至 1 次，`status_rage` 由 10 次降至 0 次，`projectiles_plasma_shot_45` 由 4 次降至 0 次，`seraph_wing_shield` 由 6 次降至 2 次，最高单片段复用由 14 次降至 4 次；主工程 PixelFX 总规模增至 **148 组片段（原 77 + 拓展 71）/ 116 条配方**，并同步重跑 `generate_xcode_project.py` 与 `validate_xcode_project.py`。
- **实测与未实测边界**：全部 33 组自研模块完成 3 页 5 帧序列图与 71 组总览图人工目视复核并精修 7 组细节；70 条配方程序化舞台坐标/方向/质心审计 0 告警；`verify_expansion_pack.py --zip artifacts/meadow-expansion-art-v1.zip`（235 文件 SHA-256 与非循环末帧全透明校验）、`scripts/local-build.sh test`（93 Swift 源码工程校验、837 项锁定原文件零改动校验、工具单测、`ProbeCore` 8/8、`GameCore` 501/501，合计 **509/509** 全通过）与 `MAC_OPEN=0 scripts/local-build.sh mac` Release 编译全通过，`xcrun assetutil --info Assets.car` 交叉验证 824 项编译资产中全部 148/148 组 PixelFX 与 116/116 条配方零缺失。尚未在 Mac / iPad 实机战斗画面中逐一施放并目视验收全部 70 条新技能的实时节奏与叠层观感。

## 怪物技能特效释放方向根因排查与全链路修复（2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

针对「部分怪物技能特效释放方向相反」的反馈，对战斗特效方向计算、怪物移动路径、AI 目标筛选及全部 39 组新片段与 70 条拓展配方做了全链路核查与根因修复：
- **修复自施/友方技能方向误判为朝右 `+1`**（`PartyVisual.swift`、`MeadowPartyStageView.swift`）：原 `first.chest.x >= geo.caster.x ? 1 : -1` 在怪物施放自施（`sporeCoat`、`vineGuard`、`nightPlume`、`armorCharge`、`crystalShell`、`heartwoodWall`、`glacialWard`、`frostRebirth`、`warlordRally`、`celestialBastion` 等）或对右侧队友施法（`shamanMend`、`shamanChant`、`frostHowl`）时因 `toX >= fromX` 误判为 `+1`，导致 `impacts_shield_block` 等定向特效在怪物背后反向播放；新增 `PartyVisual.effectDirection(actor:enemy:fromX:toX:sameSide:)` 统一接管全部 6 处特效生成点，同阵营/零横向位移一律遵循施法者朝向（怪物固定 `-1` 朝左，PvP 右侧英雄跟随 `PartyVisual.facing`），并同步修复 `labPlay` 远程怪物发射口偏移。
- **修复怪物吐息/射线/爆弹/地震类技能误走近战前冲导致越过前排英雄反向施放**（`PartyEncounter.swift`）：将 `.emberBreath`、`.quakeSlam`、`.boomBomb`、`.rootSweep`、`.blizzardBreath`、`.eclipseRay` 加入 `PartyAction.usesRangedMotion`，使其原地朝左施放而不越过前排 `p2/p6/p7`；同步加固 `prepareMonsterStep()` 目标筛选（自施固定 `[actor]`、进攻技能仅取玩家目标避免 `"m-..."` 字母序排在 `"p..."` 前）。
- **校准定向特效纵向锚点并补齐专项防回归单测**（`recipes_expansion.json`、`PixelFXRecipes.dataset/recipes.json`、`ExpansionContentTests.swift`）：校准 `eclipseRay` 中 `astral_eclipse_beam`（自身已内含 `-24px` 胸口偏移，将额外 `dy` 由 `-22` 调为 `-2`）与 `boomBomb`/`projBoomBomb` 中 `bomb_firework_blast`（`dy: -38` 避免烟花下坠穿地）；新增 `testMonsterSkillVFXDirectionAndRangedTravelNeverReverse` 验证怪物/英雄/PvP 镜像朝向及全部 7 项远程/吐息怪物技原地施放。
- **实测与未实测边界**：`verify_expansion_pack.py --zip artifacts/meadow-expansion-art-v1.zip`、`scripts/local-build.sh test`（配置校验、837 项外观校验、工具单测、`ProbeCore` 8/8、`GameCore` 501/501，合计 **509/509** 全通过）与 `MAC_OPEN=0 scripts/local-build.sh mac` Release 编译全通过，并完成全部 70 条配方舞台坐标覆盖与定向质心程序化审计（0 告警）。尚未在 Mac / iPad 实机战斗中逐一触发全部 26 项怪物技目视验收。

## 基于 patch-gg/pixelfx 同源管线全面重制全部新增技能特效（2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

针对上一轮手工几何绘图产出的 23 组拓展技能特效与游戏既有 77 组原版特效风格脱节的问题，接入与原版 77 组同源的开源项目 `https://github.com/patch-gg/pixelfx`（MIT），按原版 `color` + 加法 `light` 双缓冲、`120 Hz` 物理粒子模拟、`edgeFade`、`composite(..., null)` 透明光晕预乘、20 FPS `back+front` 双层精灵表与紧包围盒裁剪标准，彻底重做全部拓展技能特效并重排全 70 条技能配方：
- **39 组同源 PixelFX 片段重制入库**（`native/ClassroomProbe/Resources/Assets.xcassets/PixelFX_*.imageset/`、`design/art-expansion-v1/pixel-fx/`、`artifacts/meadow-expansion-art-v1.zip`）：
  - 彻底替换原有 23 组几何片段，并额外补齐 16 组 `patch-gg/pixelfx` 招牌特效（`ice_lance_proj`、`ice_breath_cone`、`ice_spikes_wave`、`lightning_bolt_strike`、`lightning_thunderclap`、`nature_vine_whip`、`nature_leaf_storm`、`nature_quake_rift`、`holy_smite_hammer`、`shadow_eclipse_corona`、`shadow_dark_explosion`、`fire_flame_pillar`、`melee_hammer_smash`、`melee_spear_sweep`、`impacts_shield_block`、`explosions_plasma_blast`），主工程 PixelFX 总片段规模达 **116 组（既有 77 + 拓展 39）**。
  - 针对 `pixelfx` 未内置的吟游诗人音波与哥布林童趣烟花弹，严格按 `pixelfx/docs/AUTHORING.md` 原生编写 4 组 JS 模块（`custom/sonic-note`、`custom/sonic-harmony`、`custom/sonic-anthem`、`custom/bomb-lob`），均通过 `node tools/check.mjs` 0 错误 0 警告校验；对 `holy/resurrection`（圣翼天降）、`holy/divine-shield`、`lightning/thunderclap`、`melee/*` 等 `actor` 感知特效传入空白人偶掩码以零假人残影叠加角色；并通过 `startTime` 跳帧与 `speed` 节奏调校保证打击帧即刻爆发、所有非循环片段末帧严格零透明。
- **70 条拓展技能配方与安装工具升级**（`PixelFXRecipes.dataset/recipes.json`、`design/art-expansion-v1/pixel-fx/recipes_expansion.json`、`design/art-expansion-v1/tools/install_expansion_pack.py`、`design/art-expansion-v1/tools/verify_expansion_pack.py`）：
  - 全部 30 新职业技、6 新套装技、26 新怪物技与 8 远程怪物弹道按 116 组完整片段库重编多段起手/飞行/打击/残留组合；`install_expansion_pack.py` 升级为对拓展片段与配方支持幂等覆盖更新（upsert）同时原封保留前 77 组原版片段与 46 条原版配方。
- **实测与未实测边界**：`verify_expansion_pack.py --zip artifacts/meadow-expansion-art-v1.zip`（含 203 文件 SHA-256 与非循环末帧全透明校验）、`scripts/local-build.sh test`（93 Swift 源码工程校验、837 项锁定原文件零改动校验、配置工具单测、`ProbeCore` 8/8、`GameCore` 500/500 全通过）及 `MAC_OPEN=0 scripts/local-build.sh mac` Release 编译通过；程序化交叉校验 `Assets.car` 确认全部 116 组 `PixelFX_*` 片段与 116 条配方零缺失，并对全部 39 组片段的 4 页 5 帧序列拼图及 39 组峰值总览图完成人工目视复核。尚未在 Mac / iPad 实机战斗中逐一施放并目视验收全部 70 条新技能的实时播放节奏与叠层对齐。

## 主游戏拓展内容与美术特效包正式安装并接入全链路（2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

将前期封包验证完毕的 3 倍以上拓展美术资产与 PixelFX 特效包（`design/art-expansion-v1/`）正式安装入主工程，并完成 `GameCore` 规则数据、AI、抽奖池、遭遇规划、战斗演出、旧存档兼容、穿戴烘焙、教师端/地图设置 UI 与课堂小游戏全链路接入：
- **美术资产、怪物帧索引、PixelFX 与穿戴烘焙安装**（`native/ClassroomProbe/Resources/`、`native/tools/pixel_equipment_expansion.js`、`native/tools/build_pixel_baker.py`、`design/art-expansion-v1/tools/install_expansion_pack.py`）：
  - 安装全部 **171 个新 `.imageset`**（14 枚 `ClassBadge*`、53 张 `PixelIcon*`、41 条 `PixelIconFX*` 发光条、16 只新怪物 32 张 `Motion/Death` 序列帧、8 张远程弹道 `Proj*`、23 组新 `PixelFX_*` 片段）；为保持 `meadow-port-provenance.json` 中 **837 项锁定原文件零改动**，新增独立 `MeadowMonsterVisualsExpansion.dataset`（由 `MeadowMonsterFrames.contacts` 运行时与既有 `MeadowMonsterVisuals` 合并，覆盖全 22 种怪物触地脚点），并将 23 片段与 70 条新配方合并入 `PixelFXRecipes.dataset/recipes.json`（共 100 片段 / 116 配方，交叉校验零缺失）。
  - 将 31 件穿戴件（17 把新武器 + 14 套新护甲及 16 件史诗/传说 `bakeFx` 流光）并入 `native/tools/pixel_equipment_expansion.js` 并重建 `native/ClassroomProbe/Resources/pixel-baker.js`（无头 Node 验证 `tops: 36`、`costumes: 16`）；`PixelHeroLook` 同步登记全部武器与护甲外观映射。
- **游戏内容目录、AI、四档抽奖与旧存档兼容**（`initial-content.json`、`MonsterAI.swift`、`Lottery.swift`、`Campaign.swift`、`CampInventory.swift`、`ClassroomBackend.swift`）：
  - `initial-content.json` 保留原 4 职业 / 19 技能 / 18 物品 / 2 套装 / 6 怪物前置不变，追加 10 新职业 / 62 新技能（30 职业技 + 6 套装技 + 26 怪物技）/ 53 新物品 / 6 新套装 / 16 新怪物，总规模达 **14 职业 / 81 技能 / 71 物品 / 8 套装 / 22 怪物**。
  - `MonsterAI` 为纯治疗友方技能（如 `shamanMend`）增加伤员过滤避免满血空奶；`Lottery` 扩展铜(30)/银(80)/金(180)并新增第四档 **星穹(280)** 奖池（套装概率严格递增 `11.69% → 22.22% → 35.59% → 51.34%`）；`MeadowCampaignSession.isKnownCatalog` 与 `CampSave.validate` 同时兼容拓展前（4/19/18/2/6）与拓展后（14/81/71/8/22）存档。
- **战斗、遭遇、PixelFX 演出、UI 与小游戏全量接线**（`PartyConfiguration.swift`、`ClassRoster.swift`、`Encounters.swift`、`MonsterVisual.swift`、`PartyEncounter.swift`、`PartyVisual.swift`、`PartyReadout.swift`、`BattleDice.swift`、`TrainingLoadout.swift`、`MeadowItemIcon.swift`、`MeadowSkillProcedural.swift`、`MeadowPartyStageView.swift`、`MeadowPartyBattleView.swift`、`MeadowTeacherDashboard.swift`、`MeadowMapSettingsViewController.swift`、`ClassroomMiniGames.swift`）：
  - 全部 30 新职业技、6 套装技、26 怪物技、8 种新消耗品（`PartyAction.allConsumables`）、10 种远程怪物专属弹道配方与 22 种怪物统一跑道打击高度接入战斗执行与 `MeadowPartyStageView` / `MeadowSkillProcedural` 演出管线。
  - 地图设置职业选择由 4 格分段控件升级为带 `ClassBadge` 图标的 T1–T4 分组下拉菜单，新增全 14 职业滚动图鉴 `MeadowClassGuideController`，怪物图鉴 `MeadowMonsterGalleryController` 支持全 22 种怪物分层浏览；练兵与教师端战斗菜单接入全 14 职业与全部消耗品；Boss 突袭（9 首领/顶级精英）与营地守卫（3 波按阶梯抽怪）同步拓展至全 22 怪。
- **单测、编译与实机冒烟边界**：
  - 已补齐 12 个测试集适配并新增 `ExpansionContentTests.swift`（5 项专项测试）；`scripts/local-build.sh test` 全部通过（工程配置 93 Swift 源码、837 项锁定外观零改动校验、配置工具单测、`ProbeCore` 8/8、`MeadowWorldSupportTests` 262/262、`MeadowClassroomSupportTests` 57/57、`MeadowBattleSupportTests` 108/108、`ClassroomGameCoreTests` 73/73，合计 **508/508** Swift 单测零失败）。
  - `MAC_OPEN=0 scripts/local-build.sh mac` Release 编译通过，对编译产物 `Assets.car`（776 项）做全量程序化交叉校验（14 职业徽章、71 物品图标、52 动态图标条、44 怪物图集、8 远程弹道、100 PixelFX 片段、116 配方与 22 怪物脚点均零缺失）；Mac Catalyst 实机无焦点冒烟启动载入本机既有拓展前存档运行 29 秒无崩溃（测试前已备份并在测后按 `diff -rq` 与 SHA-256 逐字节还原 `ClassroomMeadow` 73 文件、`ClassroomStage0` 21 文件及偏好设置）。未在真机 iPad / 外接 TV 双屏及人工逐一点击体验全部 14 职业/71 物品/22 怪物的实机战斗画面下目视复核。

## 主游戏拓展美术资产与 PixelFX 特效包构建与封包（待安装，2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

严格依据 `design/主游戏拓展企划_职业装备怪物_美术交接_v1.txt` 与游戏现行渲染/资产规范，完成全部拓展美术与特效制作、视觉审查、SHA-256 校验与独立封包，**按要求仅构建封包、未安装至主工程**（`native/ClassroomProbe/Resources/`、`pixel-baker.js`、`initial-content.json` 及 837 项锁定原文件均零改动）：
- **独立交付目录与归档包**：完整资源树位于 `design/art-expansion-v1/`（共 188 个文件含 `asset-manifest.json` 校验清单），压缩归档包位于 `artifacts/meadow-expansion-art-v1.zip`（12.4 MB，已通过 `zipfile.testzip()` 与全量 SHA-256 校验），并附只读校验脚本 `design/art-expansion-v1/tools/verify_expansion_pack.py` 与就绪待命的一键安装脚本 `design/art-expansion-v1/tools/install_expansion_pack.py`（默认 `--dry-run`，确认后执行 `--apply` 安装）。
- **资产与特效覆盖（100% 对齐企划第 0.2 节）**：
  - **14 枚职业徽章**（`class-badges/ClassBadge*.png`，`256×256` RGBA 硬像素去白边，新增 10 + 统一既有 4）。
  - **53 张物品静态图标 + 41 条动态发光条**（`item-icons/PixelIcon*.png` `512×512` 32×32×16 NN；`item-icon-fx/PixelIconFX*.png` `4608×192` 24 帧 12 FPS 无缝循环，覆盖 13 稀有蓝 + 13 史诗紫 + 15 传说橙金）。
  - **31 件角色上身像素装备**（`pixel-baker/pixel_equipment_expansion.js`：17 把武器严格归入 `down/shoulder/bow/up` 骨架 + 9 把史诗/传说 4 相位 `bakeFx` 流光；14 套护甲 `top_<snake_case>` 兼容 20 发型/18 瞳色 + 7 套史诗/传说 `bakeFx`）。
  - **16 只新怪物（32 张双序列帧图集）+ 8 张远程弹道 + `motion_expansion.json`**（`Motion` `3072×1792` 8×7=56 帧朝左；`Death` `4096×1600` 8×5=40 帧童趣无血腥消散且末帧 100% 透明；`mode=P` 索引透明 PNG）。
  - **8 组新增 PixelFX 特效包（23 片段）+ 70 条配方**（`pixel-fx/PixelFX_*.png` 与 `recipes_expansion.json`，20 FPS `back+front` 双层图集，覆盖全部 30 新职业技、6 套装技、26 怪物技与 8 远程攻击；全部引用 clip ID 均与既有 77 组素材库校验闭合）。
  - **9 张视觉 QA 验收拼图**（`design/art-expansion-v1/previews/qa_*.png`），均已人工逐张核查。
- **实测与未实测边界**：`verify_expansion_pack.py --zip artifacts/meadow-expansion-art-v1.zip`（含 Node.js 内存注入无头烘焙验证全部 31 件穿戴件 + `bakeFx`、尺寸/格式/去白边/末帧透明/SHA-256 与压缩包完整度）、`install_expansion_pack.py`（Dry-Run 确认 171 个新 imageset 零冲突）及 `scripts/local-build.sh test`（工程配置、837 项外观校验、工具单测、`ProbeCore` 8/8、`GameCore` 73/73）全部通过；因按要求暂未安装入库，尚未在 Mac/iPad 实机战斗画面中加载演示这些新增资产与特效。

## 主游戏职业、装备与怪物 3 倍以上拓展企划与美术交接文档（2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

基于现有 `initial-content.json`、四档难度曲线（`Difficulty.swift`）及 HD-2D 像素资产管线（`MeadowItemIcon.swift`、`pixel-baker.js`、`MeadowMonsterVisuals.dataset/motion.json`、`PixelFXRecipes`），产出面向美术团队的交接企划文本 `design/主游戏拓展企划_职业装备怪物_美术交接_v1.txt`：
- **拓展规模**：职业 `4 → 14`（3.50×，新增 10 职业/30 技能，覆盖 T1–T4 梯队）、装备与补给 `18 → 71`（3.94×，纯装备 59 件 / 4.21×；武器 23、护甲 18、饰品 18、消耗品 12；套装 `2 → 8` / 4.00×，覆盖普通白/稀有蓝/史诗紫/传说橙金全四档难度）、怪物 `6 → 22`（3.67×，普通/精英 15 种 + 首领 Boss 7 种，覆盖简单小图至噩梦终局）。
- **美术交付规格对齐**：写明 32-bit HD-2D 温暖绘本像素风格与去白边规范、`PixelIcon`(512×512) / `PixelIconFX`(4608×192 24帧)、角色穿戴件（42×62 逻辑像素 5 方向 + 4 套既有握持骨架 `down/shoulder/bow/up`）、怪物双图集（`Motion` 3072×1792 56帧 / `Death` 4096×1600 40帧与非血腥退场分镜）、8 组新增高复用 `PixelFX` 特效包及 P0–P3 分批排期验收表。
- **实测与未实测边界**：本次为纯企划文档交付，未改动 App 源码、规则 JSON 或游戏资源，已通过脚本校验全部新增 ID 零冲突、四档难度怪物血量换算精确及 P0–P3 清单数量闭合；未执行代码构建与实机测试。

## 大地图高清晶透无接缝水系、瀑布彩虹、稳态去闪阴影、高密植被与生态小动物/风吹花叶升级（2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

针对两批实机反馈（瀑布水流反向、交汇处缺水花雾气彩虹、水体分段拼接与硬边线及波浪相位不连贯、水体高清清澈透亮与波光反射强化；植被密度种类加密少露草皮、增加环境小动物、减少阴影闪动、按植被增加随风飞舞花瓣树叶草叶），完成全链路升级与实机复拍验收：
- **瀑布流向根因修复 + 交汇水花/雾气/折射彩虹**（`EnvironmentShaders.swift`、`LivingWorld.swift`）：
  - 根因修复：`waterfall` 原 `uv.y * 4.8 + t * 2.5 * accel(uv.y)` 使 `dPhi/dy` 在 `t > 2.67s` 时变负导致瀑布反向向上流动；现改为单调非线性纵坐标 `yCurve = 1 - drop^0.76` 加常量速度 `+t * speed`，保证任意时长严格自上而下重力加速倾泻。
  - 在瀑布-河道交汇处重写 `waterfallMist`（去除极角星纹改为笛卡尔翻涌泡沫云、升腾水雾与柔和阳光折射彩虹弧），并在 `LivingWorld.buildWaterfallCascade` 叠加物理抛物线飞溅水滴粒子。
- **16 位连续流场无接缝高清晶透水体与夸张波光反射**（`MeadowRoadMask.swift`、`MeadowShadowRenderer.swift`、`ShadowLabShaders.metal`、`MeadowLoader.swift`、`GameScene.swift`）：
  - 引入 Catmull-Rom 平滑河道样条 + 零保留平滑并集水深 `smoothMax`（干地严格归零、仅在潭/河/湖交界处平滑融合）及半分辨率 16 位 `rgba16Unorm` 纹理 `WaterFlow`（Metal `texture(8)`），通过高斯加权样条投影编码 0.06px 精度的连续弧长 `streamS`、横向坐标 `streamN` 与 `flowStrength`，彻底消除分段拼接感、硬岸线与跨段波浪断层。
  - `MeadowShadowRenderer.encodeComposite` 将地表/水体缓冲升级至 Retina 原生分辨率（上限 2560px）；`meadowGroundFragment` 调校为晶莹通透的翡翠蓝绿水色配水底卵石与动态焦散，并以黄金时刻斜射阳光角在迎光波峰激发高对比金白反光带与钻石波光点。
- **阴影稳态化与大幅降闪**（`MeadowShadowRenderer.swift`、`ShadowLabShaders.metal`、`EnvironmentShaders.swift`）：
  - `MeadowSun.cast(at:)` 保持稳态不再逐帧旋转，`MeadowShadowRenderer.makeUniforms` 改为围绕视口中心构建高密度阴影视锥并在光源空间做整数 texel 对齐（消除静态阴影像素爬行）；阴影片元改用线性采样与阻尼树冠摆动，剔除贴地小花草的深度图噪点，接收端升级 9 采样高斯 PCF，并放缓云影与对角光束移动速度。实测 0.45 秒双帧建筑阴影像素差均值由 `11.41 (p95=42)` 降至 `1.37 (p95=2)`。
- **高密多样植被、8 件新 32 位像素资产、环境小动物与植被匹配风吹花叶草**（`Assets.xcassets/`、`ShadowLabGeometry.swift`、`LivingWorld.swift`、`MeadowAmbientLife.swift`、`generate_xcode_project.py`）：
  - 仅消耗 2 次 2×2 纯白底生图并做数学去白边，新增 4 件地被花木（`MapCloverMossPatch`、`MapWildflowerBed`、`MapFloweringShrub`、`MapReedsCattail`）与 4 种 32 位像素小动物（`MapCritterBunny`、`MapCritterSquirrel`、`MapCritterDuck`、`MapCritterBird`），零改动既有锁定资源。
  - 大幅提升林木群落、树基伴生灌木地被、草地三叶草/野花/芦苇毯与路边草花密度并在地表着色器补充微草/三叶草/零星野花细节，同时将分批挂载步长由 `12` 提至 `32` 加快加载。
  - 新增 `MeadowAmbientLife` 驱动草地兔（轻跳与呼吸）、林间松鼠、湖面绿头鸭（带水波纹）、滑翔林鸟、花丛双翼蝴蝶、河湖蜻蜓，以及按周围真实树种/草丛生成的随风飞舞樱花瓣、红枫金叶、翠绿树叶与草叶。
- **实测与未实测边界**：`generate_xcode_project.py`、`validate_xcode_project.py`（93 Swift 源码校验通过）、`check_custom_appearance.py`（837 原始资源校验通过）、`scripts/local-build.sh test`（配置、外观校验、工具单测、`ProbeCore` 8/8、`GameCore` 73/73）与 `MAC_OPEN=0 scripts/local-build.sh mac` 全部通过；Mac Catalyst 实机对 2150px 课堂长图完成两轮 5 区域 Retina 复拍、200% 局部特写与 0.45 秒 5× 帧差稳定性验收（确认瀑布向下倾泻与交汇水花/雾气/彩虹、高清晶透无接缝波光河道、建筑与树影稳态无闪、高密植被/小动物/飞舞花叶均自然融合；测后本机 `ClassroomMeadow`、`ClassroomStage0` 及偏好设置按 `diff -rq` 与 SHA-256 逐字节还原）。未在真机 iPad、外接 TV 双屏及长时间 60 帧连续动态录屏下目视复核。

## 大地图移除石阶、台地开口楔形自然过渡与跨河漏桥根因修复（2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

针对用户实机近景反馈的两项问题（石阶元素整体效果不佳、希望移除石阶并把台地开口处的纹理过渡做自然；中上部 Asher 旁跨河道路漏放一座桥），完成以下根因修复与实机复拍验收：
- **全面移除大地图石阶，并实现台地开口的物理楔形收拢与碎石斜坡无缝过渡**（`MeadowRoadMask.swift`、`ShadowLabShaders.metal`、`LivingWorld.swift`）：
  - `planWaterSystem` 固定返回空 `stairs` 并移除 `LivingWorld.worldDioramaProps` 中的石阶生成循环（保留既有资产白名单兼容旧存档与单测）。
  - 在 `MeadowRoadMask.makeTerrainTextures` 中构建半分辨率道路距离场 `roadDistField`（扫描半径 `72px`）并对台地掩码执行 2 轮可分离平滑滤波（`rad = 20` 半分辨率纹素），在距道路 `20..68px` 区间内将垂直台地平滑过渡为缓坡；跨台地路口铺设半径 `64px` 的风化石板斜坡。
  - 在 `meadowGroundFragment` 中按 `dropHeight = pTop - pHere` 将 36px `MapCliffWallTile` 崖壁的垂向区间 `[vBot, vTop]` 做**物理高度楔形收拢**（靠近路口前绿草崖檐与花岗岩体自然收矮融入苔藓草坡，彻底消除路口竖向切口与横穿道路的硬阴影带），同时为石板路边界加入低频噪声自然散落收边。
- **跨河漏桥根因修复与 100% 落桥保障**（`MeadowRoadMask.swift`、`LivingWorld.swift`）：
  - 修复 `segmentIntersection` 原 `t ∈ [0.04, 0.96]` 在密集道路折线子段上误剔河道恰好穿过折线顶点（导致中上部 `Road 7→15` 紧邻 Asher 哨所处跨河点丢失）的漏洞，改为闭区间 `[-1e-4, 1+1e-4]` 并增加步长 `6px` 的道路-河道近距兜底检测，取消原 6 座上限与紧邻建筑静默丢弃逻辑。
  - 新增 `Bridge.spriteWidth` 与紧邻建筑时的沿路避让滑移（`±34px`）及紧凑桥宽（横桥 `76px` / 纵桥 `44px`），并保持河道局部正交穿桥与河宽收窄至 `21px`，使 Asher 旁与中段两处跨河木桥均稳落干岸且零河石压栏。
- **实测与未实测边界**：`scripts/local-build.sh test`（工程配置校验、`check_custom_appearance.py`、配置工具单测、`ProbeCore` 8/8、`GameCore` 73/73）与 `MAC_OPEN=0 scripts/local-build.sh mac` 全部通过；Mac 实机对 1930px 课堂长图完成 5 区域（北缘双帧、中上部、中段、中下部、南缘湖区）Retina 复拍与 200% 局部特写验收（确认 Asher 旁跨河横桥与中段纵桥均完备对齐、全图零石阶、各处台地开口自然楔形收坡无切口无横穿阴影带，0.9 秒双帧动态流水实测 `26.65%` 像素变化；测后本机 `ClassroomMeadow`、`ClassroomStage0` 及偏好设置按 `diff -rq` 与 SHA-256 逐字节还原）。未在真机 iPad、外接 TV 双屏及角色实际走过新增木桥与斜坡开口的动态行军过程下目视复核。

## 大地图 32 位像素纹理台地崖壁、闭环高差纵深与全向 3/4 透视石阶重构（2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

针对上一轮 400% 近景审图反馈的 3 项核心问题（程序化平滑竖条崖壁纹理与像素风画面割裂、小圆台地切穿斜路导致高差纵深感别扭、2D 刚性旋转正面石阶违背 3/4 重力透视且仅覆单向），升级崖壁材质管线、高地形态与全向石阶体系：
- **无缝 32 位 HD-2D 像素风崖壁贴图 `MapCliffWallTile` 接入 Metal `texture(7)`**（`native/ClassroomProbe/Resources/Assets.xcassets/MapCliffWallTile.imageset/`、`MeadowLoader.swift`、`MeadowShadowRenderer.swift`、`ShadowLabShaders.metal`）：
  - 单次生成并制作水平无缝、亮度均衡的 `1024×512` 32 位像素集群花岗岩崖壁贴图（与 `RockLow`/`MeadowGround` 像素粒度与色调完全统一），在 `meadowGroundFragment` 中按 `76×36px`（1:1 像素比例）实时铺贴至 **36px 立体台地崖壁**，叠加西南暖阳/东南冷岩曲面受光调制，彻底替换原先的平滑程序化竖条纹理。
- **真实闭环台地高差纵深感与斜路/岩块避让**（`MeadowRoadMask.swift`、`ShadowLabShaders.metal`、`LivingWorld.swift`）：
  - 台地轮廓由紧小圆盆升级为平直南缘的有机方圆高地（超椭圆 `p=2.5`），上台面施加 `24px` 垂向草地视差偏移与暖阳明度抬升、北缘增加背坡收口阴影与亮脊、崖底投射 3 层东南向柔和落影，彻底消除「凹槽/沟渠」错觉。
  - 新增 `evaluatePlateauCandidate` 严格审计：在允许小幅平移/缩放寻优的前提下，确保任何穿越可见南向崖壁的道路均具备合法的 3/4 透视石阶落点（零裸土斜路直接横切垂直石崖），且所有建筑屋顶与 `isOnCliffWall` 判定范围内的岩块/灌木/花草均严格避开崖面。
- **全 5 向 3/4 透视零倾角石阶体系（兼顾所有爬坡方位）**（`MeadowRoadMask.swift`、`LivingWorld.swift`、`MapStairsFront.imageset`）：
  - 裁除 `MapStairsFront` 上下多余凸出石耳（`339×344`）使其齐平嵌入 36px 崖壁切口。
  - 取消 2D 刚性旋转（所有石阶统一 `zRotation = 0`，保持 3/4 重力竖直壁面），按道路真实上坡单位切向量全向自动匹配对应透视素材：正北 `↑`（`MapStairsFront`）、东北 `↗`（`MapStoneStairs`）、西北 `↖`（`MapStoneStairs` 水平镜像）、正东 `→`（`MapStairsSide` 踏步居中偏移）、正西 `←`（`MapStairsSide` 水平镜像），南向背坡自动走风化石板斜坡。
- **实测与未实测边界**：`generate_xcode_project.py`、`validate_xcode_project.py`、`check_custom_appearance.py`（837 原始资源校验通过）、`scripts/local-build.sh test`（配置、外观校验、工具单测、`ProbeCore` 8/8、`GameCore` 73/73）与 `MAC_OPEN=0 scripts/local-build.sh mac` 全部通过；Mac 实机对 1930px 长图完成 Retina 复拍与 200% 局部特写验收（确认 32 位像素风花岗岩崖壁与 `RockLow`/建筑完全统一、西北斜向 `MapStoneStairs` 零倾角严丝合缝嵌入 36px 崖壁、无裸土斜路切崖、无浮空崖面岩块、桥与码头稳定对齐，0.9 秒双帧动态流水比对实测 `26.70%` 像素变化；测后本机 `ClassroomMeadow`、`ClassroomStage0` 及偏好设置按 `diff -rq` 与 SHA-256 逐字节还原）。未在真机 iPad、外接 TV 双屏及角色实际走过各向石阶与木桥的动态行军过程下目视复核。

## 大地图 3/4 立体高差台地崖壁与桥梁/石阶/码头严密几何放置规则重构（2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

针对上一轮实机近景反馈的 4 项问题（坡度高差处仅呈现生硬黑线缺乏纵深、桥梁河石压栏及桥台一角悬空落水、侧向石阶悬空偏离道路、湖畔码头脱离岸线漂浮水中），对地形高程着色与构筑物放置规则进行根因级重写：
- **真 3/4 透视立体台地崖壁 + 柔和宽坡面起伏，彻底消除黑线折痕**（`MeadowRoadMask.swift`、`ShadowLabShaders.metal`）：
  - 移除 `elevation(at:)` 中的非平滑 `max()` 折痕，改为纯连续低频起伏波与宽半径高斯草丘，并在 `meadowGroundFragment` 中以 `10px` 宽步长柔和坡面光照渲染，彻底消除平地黑线。
  - 在 `terrainField.a` 复用干地区域存储高地台地掩码 `plateauMask`（水域仍保留湍流能量），由 GPU 实时合成 **26px 垂向 3/4 透视层岩台地崖壁**：上缘暖阳挑檐草皮 → 垂直花岗岩柱体与水平岩缝 → 崖底暗部环境光遮蔽 → 投射至下方草地的东南向柔和落影；崖壁东西两端按侧向梯度平滑渐变回草坡，道路穿行处平滑切口，并确保任何建筑屋顶不跨骑崖壁。
- **桥梁、石阶与码头严密几何放置规则**（`MeadowRoadMask.swift`、`LivingWorld.swift`）：
  - **桥梁**：仅允许在平直路段（`±30px` 内 `dot > 0.86`）、距建筑中心及两端桥台 `>48px` 的跨河点落桥；将局部河道在 `±56px` 范围内正交掰直垂直穿桥底并收窄河宽至 `21px`，使两岸石桥台四角稳落干岸；引入桥梁有向包围盒 `Bridge.contains` 禁放区，彻底杜绝河石/树木/草丛压占桥面或护栏。
  - **石阶**：禁用易在平缓斜路漂移的侧向石阶，仅在平直南北向道路（`dot > 0.93`、`uy < -0.78`）正面攀爬真实 26px 台地崖壁落差处，将 `MapStairsFront`（宽 `30px`）严格内嵌于崖壁切口与道路中心线上。
  - **湖畔木码头**：改为从湖心沿东北/西北射线步进求解真实水岸线（`waterDepth ≈ 0.24`）并匹配 `MapWoodPier` 透视朝向，同时校验岸端干地（`<0.12`）与外端深水（`>0.45`），确保石基牢踩草岸、木栈桥垂直探入深水区。
- **实测与未实测边界**：`scripts/local-build.sh test`（配置、`check_custom_appearance.py` 837 原始资源校验、工具单测、`ProbeCore` 8/8、`GameCore` 73/73）与 `MAC_OPEN=0 scripts/local-build.sh mac` 全部通过；Mac 实机对 1930px 长图完成两轮复拍与 200% 局部放大验收（确认 26px 立体台地崖壁与内嵌石阶、桥梁正交跨河且零河石压栏、码头紧贴岸线、零平地黑线与零浮空侧阶；测后本机 `ClassroomMeadow`、`ClassroomStage0` 及偏好设置按 `diff -rq` 与 SHA-256 逐字节还原）。未在真机 iPad、外接 TV 双屏及角色实际走过木桥/石阶的动态行军过程下目视复核。

## 大地图整体美术与渲染管线大改：动态流动瀑布、写实流向水体、3D起伏地形、高山源头与轴对齐桥阶（2026-11-26，基于v0.32.4/build48，未改版本号、未存档）

针对实机反馈的 7 项结构性视觉问题（瀑布静态且与河流色系割裂、水体偏卡通、探索区过于平坦、植被种类偏少、源头缺高山气势、桥与台阶未对齐、岩石边缘白边），对大地图美术资产、地形高程与 Metal/SpriteKit 渲染管线实施底层重构（保持 `generatorVersion = 3` 完全兼容旧存档，旧存档打开即自动获得全套地形、水系、动态瀑布与植被升级）：
- **全量既有素材数学去白边 + 新增 16 件高山/植被/轴对齐桥阶资产**（`native/ClassroomProbe/Resources/Assets.xcassets/`，仅消耗 4 次单次 2×2 图集生图，零改动 `meadow-port-provenance.json` 锁定原文件）：
  - 对既有 26 件非锁定 AI 抠图 PNG 统一执行白底色去污与内向色彩扩张，将外缘白边像素占比由 `32%–85%` 降至 `0.0%–1.8%`（岩石/崖壁/桥梁/建筑均在黑底与草地拼图验收零白边）。
  - 新入库 16 件零白边独立 `.imageset`：高山与岩峡（`MapMountainPeakA`、`MapMountainPeakB`、`MapWaterfallGorge` 干湿暗岩峡道、`MapTerraceCliff`）、4 种全新轮廓乔木（`MapTreeWillow` 垂柳、`MapTreeBirch` 白桦、`MapTreeCypress` 柏树、`MapTreeAncientOak` 古橡）、4 种林下与河岸生态（`MapFernsCluster` 蕨类、`MapTallGrassTuft` 高草麦穗、`MapBerryBush` 浆果灌木、`MapRiverBoulders` 湿润河石），以及 4 件严格屏幕轴对齐结构（`MapBridgeHoriz`、`MapBridgeVert`、`MapStairsFront`、`MapStairsSide`）。
- **连续 3D 地形高程场、真实感流向水体与实时动态瀑布**（`MeadowRoadMask.swift`、`MeadowShadowRenderer.swift`、`ShadowLabShaders.metal`、`EnvironmentShaders.swift`、`MeadowLoader.swift`、`GameScene.swift`）：
  - `MeadowRoadMask.makeTerrainTextures` 同步生成 `roadMask`（`R` 道路含桥下清泥、`G` 车辙/石板、`B` 水深）与半分辨率未预乘原始数据纹理 `terrainField`（`R` 连续世界高程、`G/B` 精确下游流向矢量、`A` 急流与跌水潭湍流能量），由 `MeadowShadowRenderer.uploadRawRGBA` 无损上传至 Metal `texture(6)`。
  - `meadowGroundFragment` 基于 `terrainField.r` 实时求取 3D 地形法线并对草地与道路统一施加西北暖阳/东南冷影坡面光照，叠加高地坡地与河谷下切地形起伏；水体全面替换为物理启发式渲染（湿润暗化卵石岸与西北凹岸阴影、双相位流向图平流、浅水折射河床鹅卵石与移动焦散、Beer-Lambert 深度吸收至深林青灰湖心、Fresnel 天空/林冠反射、暖金波光高光、以及围绕跌水潭中心向外扩散的动态同心浪圈）。
  - 移除静态 `MapWaterfall` 贴图，在 `EnvironmentShaders` 新增纯 `SKUniform` 驱动的实时重力流动态瀑布着色器 `waterfall` 与上升水雾着色器 `waterfallMist`，直接覆盖于 `MapWaterfallGorge` 暗湿岩道上并与河流水色/云影光照明暗完全统一。
- **高山源头重构、严丝合缝桥阶对齐与高密分层生态**（`LivingWorld.swift`、`ShadowLabGeometry.swift`、`RandomMap.swift`）：
  - 北缘替换为多层交错的巨幅花岗岩高峰（`MapMountainPeakA/B`）配高寒柏松林带与瀑布源头主峰；河道按地图高度自适应蜿蜒并在入湖口喇叭形展开。
  - 所有跨河路口统一按道路切线方向与 SpriteKit `atan2(-dy, dx)` 精确匹配 `MapBridgeHoriz` / `MapBridgeVert`（并微调局部河段与道路垂直、清理桥下河面泥土、两端铺石板桥台）；石阶仅放置在真实高程爬坡直路段道路中心线上并按上坡方向匹配 `MapStairsFront` / `MapStairsSide`。
  - 植被按地图实际高度等比缩放，覆盖 18+ 乔木/灌木/蕨类/高草/河石/四色花丛多层群落。
- **实测与未实测边界**：`generate_xcode_project.py`、`validate_xcode_project.py`、`check_custom_appearance.py`（837 原始资源校验通过）、`scripts/local-build.sh test`（配置、外观校验、工具单测、`ProbeCore` 8/8、`GameCore` 73/73）与 `MAC_OPEN=0 scripts/local-build.sh mac` 全部通过；Mac 实机对 1930px 长图完成两轮无焦点干扰的 Retina 截屏（首轮排查并修复动态瀑布 `SKAttribute` 白块、高地露岩圆环、跨河漏桥与长图植被密度；次轮北/中/南四帧验收通过，0.9 秒间隔双帧比对实测 `25.97%` 像素动态变化且 200% 局部放大确认瀑布水流/潭面浪圈/木桥中心线/石阶对齐与零白边），测后本机 `ClassroomMeadow`、`ClassroomStage0` 及 `org.personal.classroom.stage0` 偏好设置按 `diff -rq` 与 SHA-256 逐字节还原。未在真机 iPad、外接 TV 双屏及角色实际走过木桥/石阶的动态行军过程下目视复核。

## 大地图山谷地貌、瀑布-河流-湖泊水系与石板冒险路升级（2026-11-25，基于v0.32.4/build48，未改版本号、未存档）

在保持游戏原有柔和低饱和手绘像素风（避免厚重黑描边与像素英雄冲突）前提下，落实分层山谷大地图结构，新增 8 件模块化地形/水景资产（仅消耗 **2 次**单次 2×2 纯白底图集生图）并全面升级 Metal 水系/道路着色器与 SpriteKit 山谷置景（保持 `generatorVersion = 3` 兼容旧存档）：
- **8 件新地形与水景资产入库**（`native/ClassroomProbe/Resources/Assets.xcassets/`，均独立 `.imageset`，零改动 `meadow-port-provenance.json` 锁定原文件，已逐张在真实草地/深底/浅底拼图目视验收）：
  - 山谷与水景：`MapWaterfall`（苔崖白沫瀑布）、`MapLakeIslet`（湖心苔岩小岛）、`MapWoodPier`（湖畔橡木码头）、`MapLakeFlora`（睡莲荷叶芦苇丛）。
  - 地形起伏与路边细节：`MapHillMound`（柔和手绘草丘）、`MapCliffCorner`（弧形草顶崖角）、`MapStoneStairs`（古风苔石阶梯）、`MapTrailFence`（三柱绳绑木栅栏）。
- **瀑布 → 蜿蜒溪河 → 双瓣林间湖泊连通水系与道路质感升级**（`MeadowRoadMask.swift`、`ShadowLabShaders.metal`、`ShadowLabGeometry.swift`、`SceneDefinition.swift`、`RandomMap.swift`）：
  - `MeadowRoadMask.planWaterSystem` 自动在北缘崖壁布置瀑布与跌水潭、在开阔无建筑区规划双瓣有机湖泊，生成避让全部地标建筑（`> 104px`）的蜿蜒连贯河流并识别跨河路口（最多 2 处），在 `roadMask` 中复用 `R`（道路）/ `G`（乡村车辙土路 vs 节点/桥口风化石板路）/ `B`（瀑布潭-河道-湖泊深度场）。
  - `meadowGroundFragment` 实现柔和低饱和水色分层（暖沙卵石滩 → 湿润苔岸 → 浅碧水带 → 林间青碧湖心与微动波光），以及乡村土路镶边卵石踩石与营地/哨堡/圣殿/桥口程序化风化石板路面；`SceneDefinition.Prop` 新增可选 `rotation` 使 `MapBridgeWood` 顺应跨河方向微倾。
- **连续崖壁、林冠框景与成簇植被加密**（`LivingWorld.swift`、`MeadowLoader.swift`）：
  - 北缘连续交错排布 `MapCliffTerrace` / `MapCliffCorner` / `MapHillMound` 并在崖顶上方铺设 3 排高地林冠框景（消除崖上裸草带），瀑布底端无缝落入跌水潭；湖区布置湖心岛、伸入浅水区的木码头与 6 组莲叶芦苇；Boss 圣殿入口铺 `MapStoneStairs`，营地与横路旁点缀 `MapTrailFence`，山谷坡地与边缘成簇分布约 76 组生态树林/草丘/花丛/倒木，同时清除落水或贴近主河道的冗余小泉池。
- **实测与未实测边界**：`generate_xcode_project.py`、`validate_xcode_project.py`、`check_custom_appearance.py`（837 原始资源校验通过）、`scripts/local-build.sh test`（配置、外观校验、工具单测、`ProbeCore` 8/8、`GameCore` 73/73）与 `MAC_OPEN=0 scripts/local-build.sh mac` 全部通过；Mac 实机运行并截取 Retina 窗口图完成首轮查验与 4 项细节打磨（连续崖壁与崖顶林冠、瀑布入水无缝衔接、码头探入湖水、剔除河旁冗余小泉池）后的二次实机复拍验收（测后 `ClassroomMeadow`、`ClassroomStage0` 及 `org.personal.classroom.stage0` 偏好设置按 `diff -rq` 与 SHA-256 逐字节还原）。未在真机 iPad、外接 TV 双屏及角色实际走过木桥/石阶的动态行军流程下目视复核。

## 大地图 33 件 HD-2D 美术资产全面接入与实机渲染升级（2026-11-25，基于v0.32.4/build48，未改版本号、未存档）

将已入库的全部 33 件大地图 HD-2D 像素资产全面接入地图生成、存档校验、Metal 实时投影/地表着色器与 SpriteKit 场景层（保持 `generatorVersion = 3` 完全兼容旧存档，同时旧存档打开也能获得实时微景、地貌底图与通关插旗升级）：
- **地图生成与存档校验**（`MeadowWorldSupport/RandomMap.swift`、`Campaign.swift`、`RandomMapTests.swift`）：
  - 四类节点接入全部 3 套独立建筑变体并按种子洗牌轮换：战斗（`NodeCombatOutpost`/`NodeCombatTower`/`NodeCombatDen`）、补给（`NodeRewardCache`/`NodeRewardWagon`/`NodeRewardCottage`）、Boss（`NodeBossSanctum`/`NodeBossAltar`/`NodeBossRuins`）、休息（`NodeWaystone`/`NodeShrine`/`NodePavilion`），同时抽取共享资产白名单 `MeadowMapGenerator.supportedAssets` 供 `Campaign.validate` 校验。
  - 按连续空间地貌噪声 `biomeNoise` 与 Boss 邻近度划分圣殿苔原/金秋林/春樱草地/经典草坪四区，成簇布置 10 套新树种/灌木/多色花丛/岩石，并在开阔地与外缘优先放置林间泉池（`MapPond`）、草顶边界断崖（`MapCliffTerrace`）、古石拱门（`MapPropStoneArch`）、遗迹断柱（`MapPropRuinedPillar`）与苔藓蘑菇倒木（`MapLogMushrooms`）。
- **Metal 地表地貌融合、林间小溪与阴影管线**（`ShadowLabGeometry.swift`、`ShadowLabShaders.metal`、`MeadowRoadMask.swift`、`MeadowShadowRenderer.swift`、`SceneDefinition.swift`、`MeadowLoader.swift`）：
  - `ShadowLabAsset` 完整注册全部 30 件立面/地面资产，将 `MapGroundStonePlaza` / `MapPond` / `MapBridgeWood` 标记为地面贴花（不投射竖直墙体阴影），`SceneDefinition.landmarkBadgeRise` 按各新建筑实际不透明顶缘校准浮标高度。
  - `meadowGroundFragment` 绑定 `MapGroundAutumn` / `MapGroundBlossom` / `MapGroundSanctum` 三套无缝草地底图，随世界地貌与 Boss 坐标平滑过渡；复用 `roadMask` 闲置蓝通道绘制自然避开建筑的林间小溪（水色与苔石岸边已按实机截屏精调），跨溪处放置 `MapBridgeWood` 供角色从桥面行走通过。
- **场景微景、暖光摇曳与通关胜利旗**（`LivingWorld.swift`、`GameScene.swift`）：
  - `LivingWorld.worldDioramaProps` 为 Boss/营地/哨堡铺设 `MapGroundStonePlaza` 石板广场，在起点营地旁布置营火（带暖光呼吸摇曳）+ 补给堆 + 吊灯柱，在补给/休息/三岔路口/Boss 旁自动点缀补给堆、路灯、路牌与断柱，路边花丛升级为四色花簇，并在外缘开阔区补充林带框景。
  - `GameScene` 为已通关节点自动插上随风轻摆的 `MapPropVictoryBanner` 蓝金胜利旗（实时通关时带弹入动效）。
- **实测与未实测边界**：`scripts/local-build.sh test`（工程校验、`check_custom_appearance.py`、工具单测、`ProbeCore` 8/8、`GameCore` 73/73）与 `MAC_OPEN=0 scripts/local-build.sh mac` 全部通过；Mac 实机先后验证并截取 Retina 窗口图复核了既有旧存档（含已通关节点插旗与旧图实时微景升级）以及新建 14 节点大地图的南/北半区，并依据首轮实机截屏完成了小溪避让建筑与水色柔和化、石板广场尺寸收紧、外缘林带补密与胜利旗缩放 3 项打磨及二次复拍验收（测后 `ClassroomMeadow`、`ClassroomStage0` 与 `org.personal.classroom.stage0` 偏好设置按 `diff -rq` 与 SHA-256 逐字节还原）。未在真机 iPad、外接 TV 双屏及角色实际走过木桥/触发通关插旗动画的动态流程下目视复核。

## 大地图 HD-2D 手绘地标与场景道具补齐（第 2 批 12 件，全套 33 件；2026-11-25，基于v0.32.4/build48，未改版本号、未存档）

生图配额重置后，按新省额规则（每次严格单次出图 + 2×2 纯白底图集打包，共仅消耗 **3 次**生图调用）补齐上轮暂缓的全部 12 件有机手绘地标与场景道具，以独立 `.imageset` 入库 `native/ClassroomProbe/Resources/Assets.xcassets/`（未改动任何 `meadow-port-provenance.json` 锁定原文件，暂未接入大地图代码逻辑，待审图确认后接入）：
- **2 套休息/路标节点新变体**（`512×512` RGBA，与原 `NodeWaystone` 凑齐 3 套蓝/暖灯休息节点）：`NodeShrine`（苔顶木石林间神龛与暖石灯）、`NodePavilion`（四柱木石休息亭与蓝旗吊灯）。
- **4 套水景、桥梁与边界架构件**（`512–644px` RGBA）：`MapPond`（青碧莲叶林间泉池与苔石芦苇）、`MapBridgeWood`（绳栏拱形橡木人行桥）、`MapCliffTerrace`（草顶野花层岩边界断崖墙）、`MapPropStoneArch`（藤蔓苔藓古石拱门）。
- **6 套路边与林间微景道具**（`252–440px` RGBA）：`MapPropSignpost`（双木箭路牌）、`MapPropLanternPost`（铁木吊灯柱，已精调阈值消除左侧轮廓外微黄光晕）、`MapPropCampfire`（石圈木柴营火，火焰画风对齐 `MiniGameBrazier`）、`MapPropRuinedPillar`（金叶纹古遗迹断柱，对齐 `NodeBossSanctum`）、`MapPropSupplies`（橡木桶/货箱/麻袋/盘绳补给堆，已镂空绳圈内白底）、`MapLogMushrooms`（空心苔藓倒木、树桩与红伞蘑菇）。
- **实测与未实测边界**：全部 12 件切图抠图后均在真实草地（`MeadowGround`）/ 深底 / 浅底三行拼图上逐张目视复核零白边、零孤像素与镂空透草；`python3 native/tools/generate_xcode_project.py`、`validate_xcode_project.py`、`scripts/local-build.sh test`（配置、`check_custom_appearance.py` 原始资源哈希校验、工具单测、ProbeCore 8/8、GameCore 73/73）与 `MAC_OPEN=0 scripts/local-build.sh mac`（资产目录编译入 `ClassroomProbe.app`，零资产告警）全部通过。本轮仅完成资产入库与离线拼图品控，尚未接入 `RandomMap.swift` / `LivingWorld.swift` / `ShadowLabShaders.metal` 及实机大地图渲染。

## 大地图 HD-2D 像素风美术资源包扩充（2026-11-25，基于v0.32.4/build48，未改版本号、未存档）

针对大地图单一绿草与节点建筑高度重复的问题，按既有 `NodeCombatOutpost` / `NodeRewardCache` / `NodeBossSanctum` / `OakA` / `Flowers` / `MeadowGround` 的 32-bit HD-2D 像素簇、左上暖阳光照与前向微俯视 3/4 透视标准，先完成并入库 **21 套全新独立大地图美术资产**（均以新建 `.imageset` 入库 `native/ClassroomProbe/Resources/Assets.xcassets/`，未改动任何 `meadow-port-provenance.json` 锁定原文件，暂未接入大地图生成/着色器逻辑，待审图确认后接入）：
- **6 套节点地标新变体**（`512×512` RGBA，使战斗/宝箱/Boss 三大核心节点各由 1 套扩充至 3 套独立建筑并保持红/绿/紫三色玩法辨识度）：
  - 战斗节点：`NodeCombatTower`（石木哨堡）、`NodeCombatDen`（岩穴兽窟与红旗木栅）
  - 宝箱补给节点：`NodeRewardWagon`（绿篷商队马车与金箱提灯）、`NodeRewardCottage`（林间苔顶补给木屋）
  - Boss 圣殿节点：`NodeBossAltar`（双金纹方尖碑与悬浮紫晶祭坛）、`NodeBossRuins`（藤蔓古遗迹石门与双紫焰火盆）
- **10 套季节/生态植被与岩石变体**（RGBA，保留原树干与左上受光方向，精准重映射树冠与花瓣色阶并清理孤立噪点）：
  - 树与灌木：`MapTreeAutumnOak`（金琥珀秋橡）、`MapTreeAutumnMaple`（枫红阔叶树）、`MapTreeBlossom`（樱粉花树）、`MapTreePineAlpine`（冷青高山松）、`MapShrubAutumn`（金褐红果灌木丛）
  - 多色花丛与岩石：`MapFlowersBlue`（蓝铃花）、`MapFlowersCrimson`（绯红虞美人）、`MapFlowersLavender`（薰衣紫花丛）、`MapRockSlate`（冷青苔石崖，适配 Boss 区）、`MapRockAutumn`（金秋苔岩崖，已剔除孤立右下噪点）
- **2 套微景/状态组件**：`MapGroundStonePlaza`（立体斜角苔藓石板广场补丁，适配节点底座铺垫）、`MapPropVictoryBanner`（复用原 `Banner` 旗面无痕延展的立式蓝金胜利旗，适配通关节点插旗表现）。
- **3 套无缝平铺季节/地貌草地底图**（`1024×1024` RGB，2×2 拼缝实查零接缝）：`MapGroundAutumn`（秋日金草+落叶）、`MapGroundBlossom`（春日翡翠草+落樱花瓣）、`MapGroundSanctum`（圣殿冷青苔草+碎石）。
- **实测与未实测边界**：全部 21 件资产均已生成真实草地（`MeadowGround`）/ 深色底 / 浅色底三行拼图并逐张目视复核零白边、零孤像素与风格一致性；`python3 native/tools/generate_xcode_project.py`、`validate_xcode_project.py`、`scripts/local-build.sh test`（配置、`check_custom_appearance.py` 原始资源哈希校验、工具单测、ProbeCore 8/8、GameCore 73/73）及 `MAC_OPEN=0 scripts/local-build.sh mac`（Xcode 资产目录编译入 `ClassroomProbe.app`）全部通过。因本轮生图配额在完成 6 套核心地标后触发 `429 RESOURCE_EXHAUSTED`（约 4h44m 后重置），为坚持画质统一底线，其余需复杂有机手绘的道具（休息亭/林间神龛、林间池塘、拱形木桥、路牌/灯柱/营火）本轮未用简化几何像素凑数，待额度恢复后补齐；本轮仅完成资产入库与离线拼图品控，尚未接入 `RandomMap.swift` / `LivingWorld.swift` / `ShadowLabShaders.metal` 及实机大地图渲染。

## 课堂小游戏计分联动、擂台闪卡双人记分、地图防误触与边界缺陷修复（2026-11-25，基于v0.32.4/build48，未改版本号、未存档）

按课堂实测审计与用户确认的规则口径，全面修复课堂小游戏核心判定、答题联动、地图防误触与节奏问题：
- **全班打Boss / 守护营地未勾选学生口径与结算联动**（`MeadowWorldSupport/ClassroomMiniGames.swift`、`MeadowTeacherCoordinator.swift`、`ClassroomQuiz.swift`、`ClassroomMiniGames.swift`）：
  - `MiniGameRound` 新增 `applyingSkipped(_:recordAsWrong:)`；当打 Boss 或守护营地存在未勾选学生时，复用既有「没选到：... 记入错题 / 不记」提示条并在教师确认后再统计正确率结算（记入错题则补记为答错计入分母，不记则仅按已选学生结算；切下一题或关闭面板时自动按不记结算防止丢轮次）。
- **擂台王双人独立记分与全班闪卡逐人记分**（`ClassroomQuiz.swift`、`MeadowTeacherCoordinator.swift`）：
  - `ClassQuizPanel` 为全班闪卡（及擂台王多小题）新增逐人「对 / 错」网格 `ClassFlashcardGrid`（支持一键全班对/错、单人点选及 `1–7 + D/C` 键盘记分）；擂台王开启时置顶金色「擂台双人独立记分」卡片（含擂主/挑战徽标、漏标提示与可折叠其他同学区，避免 Mac Catalyst `ScrollView` 内 `DisclosureGroup` 子树丢失问题），支持同一闪卡内分别记录一方答对、一方答错；答题赛跑同步在逐人列表中置顶并标注本轮成员。
- **保留指定答题联动并消除误伤状态**（`MeadowWorldSupport/ClassroomMiniGames.swift`、`MeadowTeacherCoordinator.swift`、`ClassroomMiniGames.swift`）：
  - 地图指定答题与顶部「指定答题（个人挑战）」均以 `singleStudent: true` 接入小游戏（闪卡练习 `K` 按用户要求保持独立）；`RaceTrack.resolve` 忽略非本轮队伍的个人作答不误判失败；`ArenaKing.resolve` 忽略旁观者作答，并对擂主/挑战者的单独作答进行暂存配对（双方均作答后再结算，全班题自动清空暂存并覆盖）。
- **底层地图暂停/防误触、揭晓提速与边界清理**（`MeadowTeacherCoordinator.swift`、`MeadowTeacherDashboard.swift`、`ClassroomMiniGames.swift`、`App.swift`、`MeadowQuizAnswerPanel.swift`）：
  - 开启小游戏时自动暂停行军并取消战斗敌方 AI；`tick()`、`classroomAdvanceTravel`、画布点击/拖拽/缩放、战斗操作与快捷键及顶部地图/战斗操作栏均加 `miniGame == nil` 防护并显示锁定提示（保留行囊/商店/队伍/转盘上层浮窗可用）。
  - 小游戏期间答题揭晓时长缩短为 1.8 秒（原 5 秒），支持点击画面、按 `Esc` / 空格或点底栏「立即推进」随时跳过等待，并以唯一递增 ID 替换 `MiniGameModel.queue` 兜底定时器防止重复轮次误触发。
  - 边界收口：`install(_:)` 切图/读档自动结束残留小游戏与未完成答题；`MiniGameSide.sides` 在分队模式下保留未分队（`teamID == nil`）学生为独立参赛方并修正队名与配色；翻牌寻宝全面隔离全班/个人答题喂入；`只揭晓 (Esc)` 清除上一题残留的「没选到」提示条。
- **实测与未实测边界**：`scripts/local-build.sh test`（工程校验、工具单测、`ProbeCore` 8/8、`GameCore` 4 个测试目标全部通过，含 `MiniGameTests` 13/13 新增未选学生分母、单人赛跑/擂台防误伤、未分队学生保留单测）与 Mac Catalyst Release 编译均通过；Mac 版后台静默（不弹窗抢焦）实机验证并截取 Retina 窗口图复核了打 Boss 地图锁定与未选学生「记入错题」后 Boss 反击扣心、`只揭晓` +「立即推进」、擂台王闪卡双人一错一对触发登台动画全流程（测后 `ClassroomMeadow`、`ClassroomStage0` 及 `org.personal.classroom.stage0` 偏好设置按 `diff -rq` 与 SHA-256 逐字节还原）。未在真机 iPad、外接 TV 双屏及真实战斗中暂停/恢复的场景下目视复核。

## 程序化人物自定义美术资源大幅扩充（2026-11-25，基于v0.32.4/build48，未改版本号、未存档）

沿用现有 `pixel-baker.js` 的 32-bit HD-2D 程序化像素绘制管线（OKLab 五阶色板、Bayer 抖动、法线光照、自动明暗轮廓与分层投射阴影），大幅扩充人物自定义的外观资源并打通全端渲染与界面：
- **程序化烘焙管线与美术资源扩展**（`native/tools/pixel_baker_core.js`、`native/tools/pixel_character_expansion.js`、`native/tools/build_pixel_baker.py` → `native/ClassroomProbe/Resources/pixel-baker.js`）：
  - **20 款发型**：保留 6 款既有发型（ID 顺序兼容旧存档）并开放核心既有 `hair_neat` / `hair_ponytail`，新增 12 款立体球面发束/编发程序化发型（活力双马尾、双丸子头、齐刘海波波、热血刺猬发、狼尾层次发、公主切长发、浪漫大波浪、半扎公主头、中分括号发、蓬松羊毛卷、侧麻花辫、飒爽背头）。
  - **20 种发色**：手工精调 20 套五阶色板（墨黑、暖棕、栗红、灿金、奶油金、焦糖橘、绯红、酒红、樱粉、珊瑚粉、薰衣紫、淡丁香、靛蓝、天空蓝、青绿、薄荷绿、翡翠绿、雾灰褐、银白、星夜紫），统一挂载至全部 20 款发型并支持独立选择（不再绑定体型）。
  - **18 种瞳色**：`face_round` 扩充至 16 种高辨识度宝石瞳色，另新增 2 款程序化双色异瞳（`face_hetero_gold_blue` 金蓝异瞳、`face_hetero_crimson_cyan` 绯青异瞳）。
  - **16 套独立原创非装备时装**（绝不复用游戏内皮甲/符文甲/星辉甲/龙纹甲装备）+ 3 款新程序化下装（百褶裙配长袜、短裤配长袜、阔腿长袴）与多色裤靴：学院制服、海风海军装、星夜学院袍、元气连帽卫衣、森林背带装、樱韵和服、青玉侠客衫、宫廷小礼服、向日葵田园裙、航海船长装、吟游诗人装、冬日毛绒大衣、探险家工装、暗夜怪盗装、甜点小厨师、星梦偶像装，均支持五向与完整行走/战斗持武动画。
- **数据模型、全端渲染与自定义工作室升级**（`PlayerAppearance.swift`、`PixelHero.swift`、`HeroFrames.swift`、`MeadowShadowRenderer.swift`、`GameScene.swift`、`GameViewController.swift`、`MeadowInventoryViewController.swift`、`MeadowMapSettingsViewController.swift`、`MeadowBattleActorView.swift`、`TeacherCharacterStudio.swift`、`TeacherArchiveConsole.swift`、`PixelCharacterLab.swift`、`CustomAppearanceTests.swift`）：
  - `PlayerAppearance` 新增向后兼容的可选 `hairColor` 字段与独立 `costumeOptions`（旧存档中的护甲外观 ID 仍保留解码与校验兼容，但不再出现在时装选择器中）；全链路（大地图、Metal 投影、战斗、5 款小游戏、行囊、开局头像、存档人物页）同步贯通 `hairColor` 与新外观。
  - `TeacherCharacterStudio` 重构为「发型 20 / 发色 20 / 瞳色 18 / 时装 16」四分类标签页（已移除冗余的「基础体型 / 款式」切换控件，发色默认项统一为「默认」）：发色与瞳色采用零耗时即时色板/3×4 像素眼预览，发型与时装采用后台异步单格烘焙缓存避免主线程卡顿。
- **实测与未实测边界**：`python3 native/tools/build_pixel_baker.py`（Node 全量无头冒烟校验 20 发型 / 20 发色 / 18 瞳色 / 16 时装五向与战斗帧 + 离线 3×/5× 审图拼图逐项复核）、`scripts/local-build.sh test`（配置校验、`check_custom_appearance.py` 原始资源哈希校验、工具单测、ProbeCore 8/8、GameCore 含新增自定义外观单测全部通过）及 Mac Catalyst Release 编译均通过；Mac 实机运行导出 `TeacherCharacterStudio` 全部 4 个标签页 Retina 窗口快照目视复核并据此放宽了宽发型格裁剪框（测试前后 `ClassroomMeadow`、`ClassroomStage0` 及 `org.personal.classroom.stage0` 偏好设置按 SHA-256 与 `diff -rq` 逐字节还原）。因当前 Mac 处于锁屏状态（`computer-use-mcp` 截屏仅见锁屏界面），实机查验采用 App 内 Retina 窗口快照完成；尚未在真机 iPad、外接 TV 双屏及真实开局大地图/战斗中目视复核 16 套时装的实机行走与出招动画。

## 课堂小游戏独立 HD-2D 场景重构、宽屏对齐修复与宽战景前景补缝（2026-11-25，基于v0.32.4/build48，未改版本号、未存档）

按用户要求彻底停止复用 `MeadowCampWide*` 战斗背景，为 5 款小游戏各自独立搭建匹配游戏 32-bit HD-2D 像素画风的专属场景并根除多处错位，同时修复宽屏战斗前景裂隙：
- **5 套专属 HD-2D 场景资产**（`native/ClassroomProbe/Resources/Assets.xcassets/MiniGameScene*.imageset/`）：
  - `MiniGameSceneBoss`（暮光古遗迹圣殿广场，原生侧视石门与紫晶祭坛 + 苔藓石板地面）、`MiniGameSceneCamp`（晨光单营地木栅栏/营门/单哨塔/单蓝帐篷 + 水平直通土路 + 右侧暗林岩壁，消除双哨塔/三帐篷重叠）、`MiniGameSceneRace`（高位地平线庆典草坡 + 彩旗与远景蓝帐篷 + 大片开阔绿草赛道）、`MiniGameSceneMemory`（高俯角橡木营地桌盘 + 左上黄铜提灯/左下卷轴皮囊/外缘花草，移除浮空贴图 `NodeWaystone`/`CampTent`/`NodeRewardCache`）、`MiniGameSceneArena`（弧形木围栏 + 落地三色旌旗与双石柱 + 开阔平整比武土场，移除视角冲突的 `NodeCombatOutpost`/`WatchTower`/悬空旗帜）。
  - 统一经 `HD2DSceneCache`（CoreImage `CIBlendWithMask` 移轴景深模糊）处理，保留游戏舞台地面 100% 锐利并将远景林带与近景边角自然虚化。
- **16:9 像素锁定与非 16:9 零漂移修复**（`ClassroomMiniGames.swift`）：
  - 引入 `HD2DAmbientBackdrop`（仿 `MeadowBattleLandscapeView.cameraBackdrop` 全铺柔和模糊氛围底）包裹严格像素锁定的 `1280*unit × 720*unit` 舞台与背景层，根治超宽 Mac 教师预览窗口与右侧答题停靠栏切换时背景 `.scaledToFill` 垂直裁切导致的提灯/帐篷/圣殿紫晶截断与元素漂移；同步微调打 Boss 三人/多人错位阵型（窄屏零铭牌遮挡）、守护营地 6 块踏脚石居中贴合土路、答题赛跑终点拱门落地贴边及擂台王石台三级石阶完整露出于底条上方。
- **既有宽战景前景裂隙修复**（`MeadowPartyStageView.swift`、`MeadowCampWideCleanForeground.imageset`）：保留原 `MeadowCampWide*` 文件以满足 `meadow-port-provenance.json` 校验，新增 `MeadowCampWideCleanForeground`（保留原中段 `1309×1201` 并无缝羽化左右翼，消除原 `04-foreground.png` 在 `x=603..789` 与 `x=1827..2013` 的两道竖向透明白条）供 `MeadowPartyStageView` 宽屏战斗使用；`MeadowCampWideFarForest`/`MeadowCampWideGround` 左右镜像翼因本轮生图额度触发 `429 RESOURCE_EXHAUSTED`（约 3.5 小时后重置）暂未重绘。
- **实测与未实测边界**：`generate_xcode_project.py`、`scripts/local-build.sh test`（配置/外观校验 + 工具单测 + ProbeCore 8/8 + GameCore 73/73）与 Mac Catalyst Release 编译均通过；Mac 版实测并导出全窗口 Retina 截图逐一复核了全部 5 款小游戏的超宽与窄屏停靠态（打 Boss 3D 掷骰/闪白/虚血条/飘字、守护营地、答题赛跑 3D d6/踩陷阱、翻牌直点翻开、擂台王石台与旌旗，测后 `ClassroomMeadow`/`ClassroomStage0` 及偏好设置按 SHA-256 与 `diff -rq` 完全还原）。因当前环境 macOS 录屏权限未授予（`CGPreflightScreenCaptureAccess: false`），`computer-use-mcp` 截屏仅返回纯灰屏，本轮未通过 `computer-use-mcp` 屏幕直拍而是通过 App 内窗口渲染快照复核；未在真实双屏外接 TV、真机 iPad 或实机宽屏战斗中目视复核。

## 课堂小游戏 HD-2D 战斗引擎化重构（2026-11-25，基于v0.32.4/build48，未改版本号、未存档）

按现有战斗界面（`MeadowBattleLandscapeView` / `MeadowPartyBattleView`）的 HD-2D 观感与原生游戏美术资产体系，全面重构 5 款课堂小游戏舞台：
- **美术资产收口与补齐**（`native/ClassroomProbe/Resources/Assets.xcassets/`）：移除此前 5 张独立扁平 AI 场景图（`MiniGameBg*`），全部改由游戏既有 4 层景深地景（`MeadowCampWideFarForest`/`Ground`/`Midground`/`Foreground`）与场景建筑/植被资产（`NodeBossSanctum`、`NodeCombatOutpost`、`NodeRewardCache`、`NodeWaystone`、`CampTent`、`WatchTower`、`OakA`、`Pines`、`RockHigh`、`Fence`、`Banner`）搭建；按相同像素密度、透视与配色补齐 4 件缺失透明像素道具（`MiniGameBrazier` 火盆、`MiniGameSteppingStone` 苔藓踏脚石、`MiniGameArenaRing` 圆形竞技石台、`MiniGameFinishArch` 终点木拱门），保留 `MiniGameChestClosed`/`MiniGameChestOpen`/`MiniGameCrown`（总自定义资产体积由约 4.3 MB 降至约 1.39 MB）。
- **原生 HD-2D 渲染管线接入**（`ClassroomMiniGames.swift`）：
  - 引入 `MeadowBattleSupport`，复用 `MeadowBattlePlateProcessor`（CoreImage 景深模糊与移轴对焦蒙版）、`MeadowPostProcess` 风格斜向日光束与漂浮微尘/火星、`PixelHeroAtlas.battle` 全身战斗精灵（呼吸待机、挥武器冲锋、受击/胜利动画、斜向落地投影与队色光环）、`MeadowMonsterFrames` 受击闪白、`MeadowPixelFX`（斩击/击中火花/圣光/金币特效）、原生 3D 宝石多面体骰子 `MeadowBattleDiceView`（打 Boss d4/d6/d10、赛跑 d6）、`MeadowBattleVitalsView` 风格延迟浅奶黄虚血条、`MeadowBattleNumber` 弹性飘字物理，以及 `MeadowPreviewPalette` 浅磨砂林间玻璃标题/播报条/面板。
  - **5 关场景**：全班打Boss（暮光遗迹圣殿 + 双火盆 + 左侧全身小队阵型 + 3D 宝石骰与斩击飘字）、守护营地（晨光林间营地 + 哨塔/帐篷/栅栏 + 全身防守小队 + 6 块苔藓踏脚石）、答题赛跑（林间庆典草地 + 终点木拱门 + 磨砂跑道与全身奔跑英雄 + 3D 宝石 d6）、翻牌寻宝（浅景深虚化林间营地背景 + 木金羊皮桌盘与直点像素宝箱牌阵）、擂台王（林间竞技场 + `MiniGameArenaRing` 石台 + 左右对峙全身英雄与像素金皇冠/闪电徽标）。
- **实测与未实测边界**：`generate_xcode_project.py`、`scripts/local-build.sh test`（配置/外观/工具单测 + ProbeCore 8/8 + GameCore 73/73）与 Mac Catalyst Release 编译均通过；Mac 版后台实测并导出全窗口 Retina 截图验证了全部 5 款游戏的开局画面及打 Boss 3D 掷骰/闪白/虚血条/飘字、赛跑 3D 宝石骰/闪电冲刺、翻牌舞台直点翻开，并根据首轮截图复核微调了打 Boss 铭牌位置、营地防守站位、赛跑中景建筑落地高度与擂台王皇冠/闪电悬停高度（测试后 `ClassroomMeadow`/`ClassroomStage0` 及偏好设置按 SHA-256 与 `diff -rq` 完全还原）。未在真实双屏外接 TV 与真机 iPad 上目视复核景深/粒子渲染性能，且未改动小游戏核心计分规则。

## 课堂小游戏美术与舞台视觉升级（2026-11-25，基于v0.32.4/build48，未改版本号、未存档）

为 5 款课堂小游戏（全班打Boss、守护营地、答题赛跑、翻牌寻宝、擂台王）补充 HD-2D 像素风专属美术资产并重构舞台布局与视觉反馈：
- **新增美术资产**（`native/ClassroomProbe/Resources/Assets.xcassets/`）：5 张匹配现有林间/遗迹像素画风的 16:9 场景背景（`MiniGameBgBoss`、`MiniGameBgCamp`、`MiniGameBgRace`、`MiniGameBgMemory`、`MiniGameBgArena`）及 3 张透明像素道具图标（`MiniGameChestClosed`、`MiniGameChestOpen`、`MiniGameCrown`）。
- **视觉与布局重构**（`ClassroomMiniGames.swift`、`ClassroomTools.swift`、`MeadowPublicOutput.swift`、`MeadowTeacherDashboard.swift`、`Views.swift`）：
  - 统一顶部金边深色徽标、安全区主舞台与底部羊皮卷播报条，去掉 `.id(model.beat)` 弹簧叠字重影；统一全部学生头像外圈为队伍色，并修正单人队伍误判个人模式（`红队（Leo）`）与发奖文案/按钮状态。
  - **全班打Boss**：黑金 Boss HUD、红宝石心形与瞬态碎心震动（不再永久放大）、去 `1.25×` 溢出并加落地投影、自动淡出的飘起伤害字与瞬态上跳攻击动画（不再撞 Boss 脚或压住学生名字）。
  - **守护营地**：合并顶部波次/进度/步数 HUD、营地前加入学生防守小队、6 格编号与渐进警戒色、修正怪物 `+40` 错位、补齐换波次提示条与规则文案。
  - **答题赛跑**：顶部常驻特殊格图例、固定左侧队名进度栏（不再压跑道顶边或多人头像溢出）、已走过格子染色、右上角弹出 6 面点数骰子。
  - **翻牌寻宝**：替换快递箱为真实像素关/开宝箱、翻开保留 `#序号` 与 `EN/中` 角标、12 张牌改 4×3 且底部不压横幅；新增 `MiniGameTapLayer` 支持教师直接在舞台大牌点击翻开并阻断穿透到底层地图/绘本；`读对了/读错了/翻回去` 移至底栏标题行，消除底部牌阵坍缩与舞台上下跳动；错配自动翻回延长至 2.4s。
  - **擂台王**：去掉旧棕色椭圆，角色落地竞技场石台并加脚底投影与皇冠/闪电徽标；`下一位挑战` 与 `胜场榜` 分置左上/右上角（2 人局自动隐藏空队列），彻底消除横幅裁切与武器遮挡；补全 `fighter` 切换过渡 ID。
  - **跨界面叠层修复**：`PublicSurface` 将 `MiniGameStage` 置于 `MeadowPanelMirror` 下层，修复外接 TV/公开窗口开转盘/商店被小游戏遮挡；`ClassroomTVOverlays` 在小游戏开启时将倒计时徽标错位停靠，避免遮盖标题。
- **实测与未实测边界**：`generate_xcode_project.py`、`scripts/local-build.sh test`（配置/外观/工具单测 + ProbeCore 8/8 + GameCore 73/73）与 Mac Catalyst Release 编译均通过；Mac 版后台实测并导出全窗口 Retina 截图验证了全部 5 款游戏的开局画面、打 Boss 攻击飘字、赛跑掷骰与礼物格、翻牌舞台直点翻开与零跳动底栏、擂台王落地与排版（测试后 `ClassroomMeadow`/`ClassroomStage0` 及偏好设置按 SHA-256 完全还原）。未在真实双屏外接 TV 上目视复核转盘叠层与倒计时错位，且暂未改动小游戏核心计分规则（如闪卡分母与指定答题联动，待用户确认规则口径）。

## Mac版（Mac Catalyst）与本地mac构建（2026-11-18，基于v0.32.4/build48，未改版本号、未存档）

用户要求转Mac原生软件，选Mac Catalyst。试编译仅`registerSceneAccessory`/`UISceneAccessoryRegistration`两处在Catalyst不可用，其余约2.2万行界面代码直接编过，用户试用Mac版“没问题”。本步：生成器开启Catalyst（Mac独立Info-Mac.plist允许多窗口、同Bundle ID、Mac本机ad-hoc签名），外接显示注册在Mac编译排除；Mac教师顶栏新增“公开窗口”，以第二窗口MacPublicWindow显示同一PublicSurface（不接受点击、计入连接），拖到投影屏全屏；`scripts/local-build.sh mac`生成并打开artifacts/ClassroomProbe.app。iPad端代码路径、Info.plist、签名与IPA流程不变，本机复跑test/ipa/sim通过。另按用户反馈：公开屏的背包/商店改为实时复制教师端正在打开的同一界面（MeadowPanelMirror，iPad电视与Mac公开窗口都生效），原先公开屏只有简化文字行囊、看不到商店。随后用computer use实测Mac版：公开窗口开关、行走、战斗、行囊、商店抽奖两窗口同步均正常；修复了“有游戏时重开公开窗口两边全黑”（教师预览渲染容器抢回游戏画面，共用代码，iPad插电视同理）、关行囊时旧简化行囊闪现（删除PublicInventoryPanel）、Mac窗口恢复/新建窗口多出教师控制台。修复后本机重跑test/sim。之后按用户要求（验证以Mac版为准，iPad同步改代码）：创建角色入口加“随机外观”（形象页与新地图每位学生），修复地图屏外成员标记头像发白（头像从未贴上）与被模糊/调色挡住（改为调色后不模糊绘制），教师地图加滚轮缩放。再修：地图节点白框（同一SKRenderer每帧渲染两遍互相覆盖缓冲，地图UI改用独立renderer）、点击屏外头像镜头跳转、人物自定义页投公开屏；地图边缘闪烁未稳定复现，可能同一成因，待复看。Mac公开窗口跨屏全屏与投影性能待用户实测。再加：记分板“队伍记分”（按队员平均积分，不含老师，D键切换）与PPT动画（读p:timing逐步播放进入/退出/强调/段落逐条，页间推入/淡入过渡，下页先播动画），Mac版实测；再加：答题扩展（选择/闪卡/填空/阅读、难度1–3按难度奖励与掉落、限时、每人各答、老师点选学生答案）与答题报告（全班+个人，导出PDF/PNG，更多→答题报告或R），Mac版实测；再加：答题全局可调出（顶栏“答题”/Q键，题卡盖在任何画面上，可随时导入题库）与报告错词（全班易错单词、个人错词本、复制错词），GameCore有测试，Mac版后台实测通过；再加：专属题（`对象：`）/公用题（老师手动发奖、参与奖）、Q个人题回车即开题与X/K/T/Y题型键、⇧Q全班题多选回车发送、K闪卡练习固定入口，界面待实测；修复打开公开窗口卡死（人物图集烘焙回调堆积/缓存挤出重烘），Mac加镜像检测一键改单独显示、公开窗口自动放到第二屏全屏；已装新版实测不再卡死，个人/全班/闪卡练习点按流程正常，面板键盘与接投影后的自动放置待用户确认。再加性能：地图SKShapeNode全部改为一次性绘制的纹理精灵（不再每帧CPU描边）、头像不被系统清掉重烘、图标缩放缓存、Mac地图默认30帧（可切60）与镜像20Hz，装机实测App CPU约105%→16–20%；自动挪屏改为确认在第二屏后才全屏（偶发未移动时曾在主屏全屏），修后实测正常。再加：专属题按“份”（题库`份：n`，App内“专属题分配”指定谁拿哪份，默认第n份给第n位，随行程保存）与自带示例题库（题库为空时一键载入），Mac后台实测。再加：闪卡只判对错（D/C）；专属题改为限时挑战（Q设人和时长，学生每题选难度、老师按1/2/3调题，时间到即停，按难度自动奖励）；计时器“关闭计时”与⇧T；题库入口移到顶栏“题库”（App级题库，新行程自动带上），已装机后台实测；计时徽标改为顶部显示。再加：题库按课程（导入文件名即课程名）存于App、与行程解耦，顶栏手动切换当前课程，行程只出当前课程的题并记录作答，已装机后台实测切换课程（顶栏课程菜单待用户确认）。再加：专属挑战选好答案即揭晓并发奖（不再按提交）；全班题按回车即揭晓答案同时发奖记录（Esc只揭晓）；闪卡练习加“全班”（A切换/⇧K直达，1–7选回答者、D/C记录并揭晓下一张，空格跳过，只记录不发奖，优先公用闪卡）；人数少于份数时多出的份默认轮流分给已有学生（仍可在专属题分配里改）；全局激光笔（L/顶栏，教师游戏或绘本预览上移动指针，电视/公开窗口与预览显示红点拖尾，点击出光圈，drawingGroup用GPU绘制）。GameCore有测试；已装机后台实测挑战点对即揭晓发奖、全班题一键揭晓发奖、全班闪卡选人记录并换卡、2人时多余份轮给学生、激光笔开关与点击光圈；激光笔跟随鼠标与拖尾需用户真鼠标确认。再改（用户反馈出题后面板把预览挡死、激光笔用不了，填空选项学生看不到）：作答面板（个人题、全班题、挑战、闪卡）改为停靠在教师预览右侧（游戏与绘本标签都有，宽480，不再是盖住窗口的模态弹窗），出题时仍可操作预览与激光笔；挑战设置/题库/专属题分配仍为弹窗；电视填空题在句子下按空列出A/B/C候选词，揭晓后选项行保留、正确项绿色✓（避免交叉淡入时文字错位）。已装机后台实测：面板停靠在右侧完整显示，出题中激光笔可用，作答与揭晓发奖正常；面板键盘快捷键（尤其点过预览后）待用户确认。再修（用户反馈挑战结束后右侧作答栏空白、不能随时退出、答完要等倒计时）：停靠栏改为每处各自用同一内容新建控制器（不再在多个界面间搬同一控制器，曾因此空白）；答题进行中顶栏“答题/全班题/闪卡”换成红色“结束答题”，一键收掉题卡、挑战与作答栏（已发的奖励与记录保留）；挑战中学生所有难度都答完即结束，挑战结果停2秒后自动关闭；实测中发现结束后电视已收起而停靠栏残留（停靠面板为弱引用、只有副本持有，关闭时找不到），改为强引用并在“结束答题”时直接清空。已装机后台实测：挑战中停靠栏正常、答对后回到选难度，时间到后结果2秒内电视与停靠栏一并收起，全班题中点“结束答题”立即收掉。再加：闪卡练习（个人与全班）可“选卡”（卡片列表点任意一张直接出，本轮对错标记）、顺序/乱序（O键，乱序每轮重洗，选择存本机）、←/→上一张/下一张（空格在个人模式也为下一张）；GameCore新增practiceDeck/classFlashDeck（按题库顺序）。已装机后台实测：选卡跳到指定卡、对错标记、顺序→乱序时当前卡保留、换人后各自牌组；按R打开报告并导出PDF（3页，示例存artifacts/答题报告-示例-2026-11-19.pdf，未入库）。报告里闪卡答错不再显示“常见错答：答错/常说成 答错”，需再练题标“结果 答错”。再改报告：课堂页“发出金币·掉落”换成“获得积分”、每位同学表去掉金币列；页脚与副标题、导出文件名用当前课程名（不再写“林间行旅”）；单人页去掉“获得金币”与“答题掉落”，“需要再练的题”改为“错题回顾”且不含闪卡（闪卡错词在错词本），只有闪卡错时不显示该卡片。题库生成提示词改为先问课程名（即文件名/课程名）、题型、份数与题量、公用题数量与学生水平，再出题；输出首行写“# 课程：…”。已装机导出复看（artifacts/答题报告-示例题库-2026-11-19.pdf，未入库）：课堂页积分格、无金币列、副标题/页脚/文件名为“示例题库”；只错闪卡的学生无错题回顾，填空错题进入错题回顾。后台打开时地图曾报“C02 首帧渲染等待超时”诊断页（窗口被遮挡时首帧不出，本轮未改地图），用户前台使用待留意。再加：备注双击出闪卡——内置ECDICT课堂精简版（MIT，ecdict-classroom.tsv约4.4MB：常用词约4.8万+由核心词组成的2–4词短语约3.8万，中文词义与词形，生成脚本tools/trim_ecdict.py，ThirdPartyNotices已加），绘本备注改为可选文本，双击英文词弹词卡：自动提示原句里含该词的短语（按原形比对、可夹两个词，如looked after/pick it up），介词副词默认选短语，按句中词性预排词义，原形/原样可选，词典无的输入后记入“我的词表”；“出题”加入当前课程（无课程则“课堂生词”，同正面覆盖）并以全班题弹出（选人、对错、发奖），“只加入题库”。所有公共题（全班题、全班闪卡）发送后，未选到的同学弹窗询问是否记入错题（记为不会/答错、不发奖）。报告：同一题或单词先错后对记为“已改正”（单人页新栏，错题回顾与错词本不再列），同题多次错只列一次。GameCore新增DictionaryTests与已改正测试，全部核心测试零失败。装机实测（经用户同意短暂接管屏幕做真实双击）：拼读课第29页备注双击build弹出词卡（v.建立/建筑优先、n.构造/体格），出题后以全班题停靠在绘本页右侧，Asher答对+15后弹窗询问P1→记入错题；再出同词P1答对、Asher不记；报告P1页“已改正（1）build 建立”、错题回顾显示“错题都已改正”。词卡原为指向单词的弹出框，Mac上内容空白，改为与其他面板相同的表单弹窗。测后两处数据目录按校验值完全恢复。再改顶栏与课件：两栏顶栏按钮统一为固定尺寸（ToolbarIconStyle 58×48），共用工具组ClassroomToolbarTools（计时、课程、答题/结束答题、全班题、闪卡、激光笔｜记分、报告），组间细分隔；新增“报告”按钮随时打开课堂报告导出；新增“课件”（DeckLibrary：导入过的PPTX存App内ClassroomStage0/Decks，首页缩略图、页数、上次页、编辑过的备注，最近打开在前，点开即回到上次页，可删，可在此导入；游戏页打开会切到绘本标签；已有课件首次启动自动登记；重新调出不弹导入提示）。并修地图卡在诊断页：首帧超时（如窗口被遮挡）被记下后，同一build每次启动都只显示诊断报告、重新诊断也无效；课堂模式不再走该拦截。已装机实测：顶栏等距、报告按钮、课件两份切换回拼读课第22页、地图恢复加载。之后改动按用户要求直接提交推送。再改绘本页（2026-11-19）：发放栏的步数/金币框可拖图标到教师预览里的玩家卡片上，只给该玩家发框里的数（卡片高亮，可撤销）；Mac绘本顶栏加“公开窗口”；删去绘本页“投放”“游戏”两个按钮（与切换顶部标签功能重复：进绘本标签即投绘本、点游戏标签即切回游戏；忙时进绘本标签改为空闲后自动投放）。Mac版实测拖金币/步数发放与撤销、绘本页开关公开窗口；拖动时的跟随数字与卡片高亮未目视确认。再加班级（2026-11-19）：新地图设置里“选择班级 / 创建班级”菜单，把当前学生行（姓名、外观、职业、队伍，1–6人）存为班级（同名替换），以后选班级一键填好学生行（队伍数不同会要求重新生成道路预览），可删除班级；存于App支持目录ClassroomMeadow/classes-v1.json（GameCore ClassRoster/ClassRosterStore，有测试）。Mac版实测创建、载入、删除（测试班已删）。再改备注做闪卡（2026-11-19）：难度程序无法可靠判断（取决于班级水平），弹窗加★/★★/★★★由老师选，默认沿用题库里同正面卡的难度，否则单词★、短语★★；用这张卡出全班题后按Esc/只揭晓且没发过奖，视为没人答上来，该卡难度+1（最高★★★，写回当前课程）。重启实测时发现Esc不起作用：双击备注后焦点留在只读备注文本上，被当成“正在输入”，所有快捷键都被跳过；改为只读UITextView不算输入，并让主窗口把按键先交给停靠的作答栏（焦点不在作答栏时也能用Esc/回车/数字）。Mac实测：短语默认★★、可改★，出题后直接按Esc即揭晓并升一星（★→★★、★★→★★★，写回题库）；测试数据已还原。再改（用户要求）：词典过滤不雅/性相关释义（ClassroomDictionary.unfitTerms逐条词义过滤，词保留其余词义如willy→柳树、seed→种子，全部不雅的词/短语不再提示）；新行程起始金币人人相同（原按人数均分余数给前几位，3人16金币成6/5/5，现每人向上取整，多出的从补给点奖励里扣回，总预算不变）。GameCore新增测试（1–6人各种子起始金币相同、不雅释义过滤），全部核心测试零失败，Mac编译通过；需重启App生效，未做界面实测。再修绘本页（用户反馈）：①玩家卡片拖动一次后无法再拖——触控区（contentShape）在offset之后，停在原位置；改为先定触控区再偏移，拖动用全局坐标。②卡片未拖动过时拖金币无效——游戏→绘本切换时卡片消失注销了位置，未移动的卡片不会再上报；改为每次出现时用GeometryReader重新登记。③发放对象按钮弹出框在Mac为空白——Mac改为表单弹窗（铺满玻璃底，iPad仍为气泡）。Mac实测：未拖卡片时拖金币给Nancy成功、卡片连续拖两次、移动后拖金币、对象弹窗勾选正常；测试发放已撤销并核对存档（仅集合顺序/镜头差异）。再改（2026-11-19）：①绘本发放对象按钮下的数字改为每位玩家一个小点（按座位编号顺序，选中点亮）。②报告：被“记入错题”的未选学生记为“未作答”（QuizAttempt.skipped），不会/未作答/答错不再出现在“常说成/常见错答”（用户截图feet“常说成 不会”实为未选中的Sally被记入）；每人新增“单词表”页（公用+其全部专属闪卡，答对/已改正/答错/未考）；报告末尾新增每人“作答记录”页（逐条时间、类型、答案、积分）。③激光笔可用于行囊/商店/转盘（LaserPanelCatcher盖在面板上，坐标按面板比例映射到公开窗口的面板副本）；商店可切换任意队伍的存活成员（与行囊一致）。④商店转盘重做为MeadowPrizeWheelView：按品级上色、灯圈跑马/停止闪烁、指针逐格拨动、金色指针与轮毂；中奖按品级特效（普通火花、稀有冲击波+星光、史诗光柱+粒子、传说闪光+旋转光芒+彩带），奖品卡弹出；全部CALayer/粒子由GPU绘制。⑤自定义转盘：顶栏“转盘”，可存多个（ClassroomMeadow/wheels.json，自带“课堂奖励转盘”），奖项可为物品/金币/积分/文字（游戏外奖励）、权重即概率、可设每次花费；新命令customWheel（奖项随命令保存，可回放可撤销），转盘画面同步到公开窗口，编辑在老师端弹窗。GameCore新增报告与转盘测试，全部核心零失败。装机实测（用户授权接管屏幕）：商店成员栏跨三队切换、铜档转动停在普通奖（火花+奖品卡）、金档抽中史诗星辉饰品（紫色光柱+粒子+史诗卡）；激光笔开时点商店物品不被选中（遮罩生效）、关后正常；自定义转盘免费转出小药水（稀有蓝色）、编辑权重保存后概率与配色更新；报告13页含单词表与作答记录；发放小点按2键点亮/熄灭。实测后修：作答记录每页改12条（15条溢出页底）、转盘页“编辑/关闭”按钮加宽、小点加大。公开窗口上的激光红点未目视（未开公开窗口）。测试数据按校验值恢复，测试转盘文件与设置已删。再改（用户反馈）：作答记录改为一行一条（每栏34行，超68条用两栏，每人≤2页可容136条）；删去课堂/个人页“获得积分”格与作答记录里的积分；“未考”→“未单独考察”、“易错单词”→“易错题”、“错词本”→“错题记录”；个人“单词表”暂名“闪卡掌握表”（待用户确认）；课堂报告在首页后新增“闪卡总表”（本课全部闪卡，全班答对/作答次数与答错的同学，QuizReport.cards）。激光笔在行囊/商店/转盘上时老师本地面板也画同一红点（LaserPanelCatcher内嵌LaserLayer）。修自定义转盘投不到公开屏：公开屏放绘本时面板镜像被关闭（surface != .book条件），绘本页打开转盘就看不到；改为始终挂镜像（只在有面板时显示）。核心测试通过。装机实测（接管屏幕，开公开窗口于用户第二屏）：报告11页（原13页），闪卡总表40张含答对/作答与答错同学、Nancy作答记录16条单页单行、个人页无积分格、错题记录改名；绘本标签打开转盘后公开窗口显示转盘；激光笔在游戏预览、商店、转盘上老师本地均显示红点，公开窗口同位置。实测中再修：公开屏红点重影（面板副本已带老师端红点又叠一层叠加层红点）→面板上只画面板内红点、叠加层只画画布上的；转盘页按L无效（未转交快捷键）→像商店一样转交。测后数据按校验值恢复、公开窗口已关闭。再改（用户要求）：转盘不标概率，扇区大小按权重分配（WheelSlice.weight/angles，转动落点、指针拨格、中奖高亮都按实际扇区；太窄的扇区只画色块），自定义转盘去掉概率列表、商店说明改“格子越大越容易抽中”；报告改为每名学生最多两页——第1页汇总（正确率与用时、题型/难度/知识点三栏、错题记录与已改正单行小卡、错题回顾最多6条单行、闪卡掌握表单行小卡），第2页作答记录（≤42条单栏，否则双栏，行高按条数缩放保证一页放下，长句单行截断）；取消末尾单独的作答记录页与单独单词表页。装机压力实测（3人各76–84条、长从句闪卡/填空/选择共240条，课程“压力测试·长句”）：首轮导出个人第1页闪卡小卡与课堂页易错题溢出页底，改为按UIFont实测宽度排小卡（ChipFit，错题记录≤3行、已改正≤2行、课堂易错题按页面剩余行数，其余写“另有n个”），闪卡掌握表移到第2页作答记录上方（≤14行，余者指向课堂闪卡总表），卡片文字截断不缩小；复导出9页：课堂页、闪卡总表与每人两页均完整显示、页脚可见，Sally 84条+30张闪卡同页放下，长句单行截断不错位。商店金档与自定义转盘扇区按权重显示（套装为细色条）。测后数据按校验值恢复、课程设回“愚蠢的威利”。再改（用户反馈省略号显示不全、错题记录与错题回顾重复、转盘配色土）：闪卡总表改为只列内容（序号/正面/背面，按实际文字高度换行分页，不再显示对错与答错同学）；个人页把“错题回顾”并入“错题记录”（所有题型仍错的题，题目全文+所答→正确答案+题型/错几次，按实测高度排满第1页，其余“见下页作答记录”）；小卡（已改正、闪卡掌握表、课堂易错题）不再截断，过长时换行（WrapFlow，ChipFit按换行占行数计）。转盘改糖果色（每格轮换珊瑚/橙/黄/薄荷/天蓝/紫/粉，相邻不同色），稀有度改为外缘色带（稀有蓝/史诗紫/传说金），深靛蓝外圈、白灯、珊瑚红指针、靛蓝轮毂；格内放不下的一律显示“-”（扇区弧长<22pt、金币/角标单行比扇区宽）；文字奖项改为沿扇区径向书写（左半边翻转不倒置，一行放不下试两行，仍放不下才“-”），原横排在窄格挤出边界。装机实测（压力数据）：报告11页——课堂页、闪卡总表4页（序号/正面/背面全文换行，无对错）、每人两页；错题记录全文（题目+所答→正确答案，去掉重复的“闪卡”题型标），按题型等小条计数改为不截断（原“77/1…”）；商店铜档细格显示“-”、外缘色带可见，自定义转盘“免作业一次/当一天小老师/再转一次”沿格书写清晰。测后数据按校验值恢复、课程设回“愚蠢的威利”。再改（用户要求，2026-11-20）：取消专属题/公用题划分，一门课一套题库，个人挑战、全班题、闪卡练习、地图答题点都从当前课程全部题出（旧题库的`份：`/`对象：`仍能导入但忽略；行程里旧的quizPortions只读保留；删除专属题分配面板与assignQuizPortion）；取消学生选难度，出题方式由老师在后台选（QuizDrawSettings，存本机，个人挑战与全班题共用）：全随机（答完从全部题随机抽下一题）、按难度随机（★/★★/★★★一档）、老师点选（QuizPicker按“全部/★/★★/★★★”标签列题，👁预览整题与正确答案，点题即出）；随机时个人挑战先出该同学没答过的、全班题先出全班没出过的，都出过才重复（MeadowCampaignSession.drawQuestion/quizPool）；重复出现的选择题、填空题打乱选项（QuizQuestion.shuffledOptions/QuizShuffle，录入时映射回原题选项判分记分，电视揭晓按打乱后的位置显示）。个人挑战（原“专属挑战”）答完自动出下一题，空格换一题，等题时1/2/3按难度出、R全随机、回车出题；全班题⇧Q在老师点选时先弹题单（ClassQuizPickPanel）。闪卡总表按难度排序并加难度列，去掉“（公用+全部专属）”；个人闪卡掌握表为全课闪卡。备注双击的词（原样、原形或所在短语）已是当前课程闪卡时直接以全班题调出，不再弹词卡。题库提示词与格式文档改为一套题库（问总题量/题型/难度分布，不再问份数），示例题库去掉`份：`。GameCore新增抽题/打乱选项测试并改写原专属题测试，全部核心零失败。装机实测（用户授权，愚蠢的威利68题）：个人挑战全随机自动出★★★闪卡→答对即揭晓+60并自动出下一题（填空）；改老师点选后题单按全部68/★23/★★24/★★★21分标签、👁预览填空选项与✓、点题即出；答过的填空再点出时选项由bed/bread/bad变为bread/bad/bed，点bed判对+30（按原题判分）、电视在新位置标✓；⇧Q老师点选弹题单，按难度随机抽到★闪卡；备注双击nose直接调出“鼻子→nose”全班题（初版只比对正面，该课闪卡正面为中文未命中，改为比对卡片英文一面后实测通过）。实测中修：480宽停靠栏里按难度随机的星级按钮挤成省略号→改两行；题单标签与说明挤行、★★★换行→紧凑并说明另起一行。测后ClassroomMeadow/ClassroomStage0按校验值恢复、偏好设置按备份导回。再改（用户要求）：个人报告的闪卡掌握表不列★★★卡（只列★/★★，按难度排）；备注双击新词不再弹词卡，直接按上下文（句中词性排序词义，老师以前改过的意思优先）选意思、★难度，加入当前课程并以全班题调出，词典查不到才弹词卡输入；闪卡面板（K）当前卡片旁加“编辑 (E)”，可改正面/背面/难度并点选词典词义，保存时在行程题库原位替换（MeadowCampaignSession.replaceQuizQuestion，同题型同选项数，题号不变，作答记录随题保留，报告显示改后的内容）并同步课程题库（QuizLibrary.replace），改后的意思记入我的词表供下次双击优先使用；编辑时回车保存、Esc取消，其他快捷键不触发。GameCore新增改卡保留记录测试与个人表不含★★★断言，全部核心零失败。装机实测（接管屏幕做真实双击）：备注双击Now直接生成now→现在★并以全班题弹出，Nancy答错；闪卡面板←到第41张，编辑(E)显示词典词义，点“目前”、改★★保存，电视卡片即时更新、提示“作答记录保留”；存档里该卡仍为题号68（行程与课程都已替换），之前的答错与之后的练习答对都在；报告Nancy闪卡掌握表23张只含★/★★单词（不含★★★句子），now显示已改正，作答记录第17条答错→目前。测后两处数据按校验值恢复（删除测试生成的my-words.json）、偏好按备份导回。再改（用户要求）：绘本页去掉“备注”开关（备注一直显示，铅笔编辑放在标题行，备注只在本机）；个人报告闪卡掌握表：学生全对了更高难度的题（如★★★句子闪卡、★★填空）且其中含有★/★★闪卡的词（按英文词比对，复数与-ed/-ing等简单词尾、短语连续出现均算），该词计为答对（从未单独考过）或已改正（单独答错后又在更难题里答对）；同难度题不算（QuizReport.englishText/Words）。GameCore新增测试，全部核心零失败，Mac编译通过；未装机实测。再改（用户要求）：所有题（含闪卡练习、全班题、个人挑战、地图答题点）答对统一按难度发奖：★ 10金币+1行动+1积分、★★ 20+1+2、★★★ 30+1+3（QuizRewards.baseCoins=[10,20,30]、steps=1；“行动”=该同学队伍移动条+1步，满条封顶，MeadowCampaignSession.applyQuizRecord/addMovementSteps，失败回滚）；部分对、答错不发，全班题答错仍可发老师设的参与奖，个人限时题超时不发；取消按比例金币、快答加成与答题掉落，题库`金币：`不再生效。引擎recordCampaignQuiz改为有明确金额（manualCoins）时练习也发奖，旧练习记录（无金额）回放仍为0，旧存档既有奖励不变。全班题面板去掉“答对金币”输入框，显示“答对 +20 金币 +1 行动 +2 积分”与参与奖；作答面板与电视卡片显示答对奖励，揭晓时显示“+1 行动”；闪卡练习答对后刷新画面。格式文档更新。GameCore测试改为新奖励规则（含练习发奖与移动条+1步），全部零失败。装机实测（愚蠢的威利）：闪卡练习Nancy答错不发（顶栏3/8、183不变），答对★卡片显示“+10 金币 +1 行动 +1 积分”，顶栏3/8→4/8、183→193；全班题★★填空Sally答对，存档核对Sally金币238→258、积分24→26、蓝队移动条+1步（50→100距离），Nancy积分10→11、红队+1步。实测后修：全班题面板“答对奖励”与“答错参与奖”分两行（原挤在一行换行）。测后两处数据按校验值恢复（重开行程会重写存档，已再次恢复）、偏好按备份导回。再改（用户要求，2026-11-20）：①题库提示词与格式文档写死“难度与题型”——★基础、★★提高只出单词（短语）闪卡（本节课高频词），★★★挑战才出句子闪卡（看中文说英文整句即口头造句）、填空、选择、阅读；示例改为选择/填空★★★并加句子闪卡示例；自带示例题库同步（★★★单词卡降为★★，删去数学/科学选择题，选择/填空改英语★★★，新增4张句子闪卡）。②报告窗口新增“学生报告/完整报告”切换（存本机，默认学生报告），学生报告每位作答同学一页（StudentSheet/StudentReportPage，文件名“学习报告-课程-日期”）：课程名作大标题与“某某的学习报告·日期”，答对率圆环与一句话总结（答对x/y、评语、高频词中已掌握几个、还要练哪些、几个句子要再练），★基础/★★提高/★★★挑战各档答对数，“本节课需要掌握的高频词”大块内分 还要练/进步了/已掌握/未记录到闪卡练习中的重点词（同词合并取最需注意的状态，每词标★/★★），选择/填空里答错的单词并入还要练，★★★句子闪卡与无单词的错题列在“要再练的句子”（英文+意思，说错的写“孩子说成”）；空分组不显示，无要练词时显示“没有要再练的词”；按页面剩余空间先收“未记录”词再收句子（写“另有n个/句”）。不含家长版字样、图例条与老师评语。完整报告不变。核心VocabItem加difficulty与公开初始化器。样稿artifacts/学习报告-家长版样稿-愚蠢的威利.pdf（HTML打印，未入库）。核心测试零失败。装机实测（愚蠢的威利）：报告窗口默认“学生报告”，3位同学各一页，导出“学习报告-愚蠢的威利-日期.pdf”3页，与样稿一致（Sally的feet并入还要练、星级与分组正确、句子含中文、无图例与家长版字样）；切到“完整报告”为原9页。导出样例存artifacts/学习报告-愚蠢的威利-App导出.pdf（未入库）。测后两处数据按校验值恢复、偏好按备份导回。再改（用户要求）：学生报告“要再练的句子”改名“挑战失败的句子”，总结句改“另有n个挑战句子没有答对”，去掉右上“英文·意思”，每句右侧标题型（句子闪卡/填空/选择题/阅读）。装机导出核对：Harris页“挑战失败的句子 3”每句标“句子闪卡”、总结句“另有3个挑战句子没有答对”；测后数据按校验值恢复。再改（用户要求）：App内去掉所有评语（学生报告总结句的“非常棒/掌握得不错/继续加油/还需要多练习”、完整报告“太棒了”），只留数字与事实。新增“出题提示词”编辑器（题库面板入口，ClassroomQuizPrompts.swift）：①出题规划：课程名、学科主题、学生水平、★/★★单词闪卡数、★★★句子闪卡/填空/选择/阅读篇数与每篇小题、闪卡方向、其他要求、课文材料，生成“直接出题不要先问”的完整提示词并复制，规划存本机；②修改反馈：选课程、勾有问题的题、选问题类型（答案错误/歧义/超纲/太简单/难度标错/题型与难度不符/重复/中文不准/干扰项/题量不够/导入报错）、写说明与导入报错，输出“完整题库”（附整套原题，存同名文件重新导入替换）或“只改过的题”。规则文本Resources/quiz-prompt-rules.txt取自文档提示词“难度与题型”至“输出前自检”，核心测试比对两者一致；QuizBankParser.text把题库转回导入格式（往返测试）。核心测试零失败。装机实测（后台操作，未开行程）：题库面板“出题提示词”打开编辑器；出题规划填“测试课”、★加1后预览即时显示“测试课、共41题、★16张”；修改反馈默认当前课程愚蠢的威利（68题，附整套原题共约7600字），选“题型与难度不符”并勾第4题（★★填空），预览列出问题类型与该题原文（填空正确答案排第一 {{legs|head|leg}}）；完成后回到题库面板。测后偏好按备份导回（含删除测试保存的出题规划），行程数据未改动、绘本状态文件按校验值恢复。再改（用户反馈，2026-11-20 格列佛游记8上课后）：①查课堂记录：备注双击的command（★）18:19全班三人答错后点了发送，未升星——原规则只在“没人发送（Esc/只揭晓）”时升星，且题库里已有的卡被双击调出时根本不判断；同样漏掉theory、decent（都全员答错仍★）。现改为：备注双击调出的闪卡（新建或已有，记noteCardIndex=行程题号）这一轮没人答对（没人答或发出的全错）即升一星，最高★★（★★★留给句子题），用行程原位替换保留记录。②备注双击调出的已有卡若正面是中文（中译英），一律以英文面朝上显示（只换显示，记录仍在原卡）。③行动奖励每题每队只一步：同队已有人答对过这题，再答对只发金币积分不加步（MeadowCampaignSession.recordQuiz查quizLog）。④整套题库编辑器（ClassroomBankEditor.swift）：题库面板每门课“编辑题目”、顶栏课程菜单“编辑题目…”、报告窗口“编辑题目”（改完报告即时刷新）；搜索、题型筛选；闪卡正反面+词典释义、选择题干/选项/正确答案、填空候选、阅读文章与小题、难度、标签、解析；删题、新增闪卡；保存走replaceQuestion（课程题库替换+行程原位替换，选项数变化时旧记录留旧题）；replaceQuizQuestion放宽为可改正确选项（题型/小题数/选项数不变）。⑤学生报告不再省略：单词与挑战句子全部列出，按估算高度放不下时分组/逐句续到下一页“某某的学习报告（续）”（StudentLayout）。⑥顶栏“答题”改名“指定答题”。⑦绘本玩家卡：头像圆标按队伍着色（红/蓝/绿/金/紫/橙），新增积分（ClassroomBookPlayerStatus加score/team，隐私测试放宽为允许这两项）。⑧老师点选题单新增“未考察”“有错”标签；随机抽题（个人按该生、全班按全班）先出未考察与最近答错的题（unaskedQuestions/mistakenQuestions，含闪卡练习记录）。GameCore新增每题每队一步、可改正确选项、未考察/有错优先测试，全部核心零失败。装机实测（用户同意补升，未还原数据）：继续行程后从报告窗口“编辑题目”搜索并把command、theory、decent改为★★，各显示“已保存（作答记录保留）”；存档核对三卡仍为行程题号54/70/72（原位，题库73题未增），课程题库同步★★，作答记录123条不变；关掉编辑器后报告自动刷新（Yoyo还要练里三词显示★★，基础23/29、提高8/13）。顶栏显示“指定答题”；绘本玩家卡Yoyo红队红色圆标、Mickey/Jerry蓝队蓝色，积分62/62/49。实测后修：编辑器列表★★★换行→不换行加宽。从报告打开的编辑器窗口偏小（嵌套弹窗），可用。再修（用户反馈）：报告窗口里删题闪退——删除后表单仍在读已清空的当前题（Binding强制解包nil，ClassroomBankEditor第160行，崩溃报告EXC_BREAKPOINT）；改为表单读取回退到当前显示的题、选项按下标安全读写，删题前弹确认，删除走协调器removeQuestion（课程删题并applyQuizCourse，行程不再抽到）。按用户意见“改题库属于题库面板、改报告是另一回事”，去掉报告窗口的“编辑题目”（入口只留题库面板每门课与顶栏课程菜单）；报告怎么编辑待用户说明。再改（用户说明：报告的编辑是改作答记录，报告要体现修改）：报告窗口新增“修改作答”（ClassroomQuizRecords.swift），按同学/关键字列出每条作答（时间、类型、题目、所答与正确答案），可“改为答对/改为答错”或删除（确认后删）；新命令editQuizRecord/removeQuizRecord（MeadowCampaignSession.setQuizRecord/removeQuizRecord，进历史可撤销），只改记录不动已发金币积分（需要时用GM）；关闭面板即按新记录重建报告（点“完成”直接重建，不依赖onDismiss，Catalyst嵌套弹窗里onDismiss不可靠）；删除确认改用confirmationDialog presenting:（原写法关闭时先清空待删项）。GameCore新增改记录/删记录测试，全部核心零失败。装机实测（格列佛游记8上）：Yoyo的decent改为答对后报告由31/42、还要练9变为32/42、还要练8；删除Jerry一条记录后作答次数123→122；题库“示例题库”编辑题目→新增闪卡→删除这题→确认，不再闪退、回到45题。测后两处数据按校验值恢复、偏好按备份导回。再改（2026-11-21，用户反馈八上语法PPT导入后样式完全不对）：原PPTX解析只读每页自身的srgbClr与背景，模板做的课件（背景在版式/母版、文字用主题色、字号字色继承占位符与母版txStyles）全部走默认白底深字。PPTXReader改为按幻灯片→版式→母版取背景（纯色/渐变首色/图片）、按主题clrScheme+母版clrMap（及clrMapOvr）解析schemeClr并支持lumMod/lumOff/tint/shade，文字属性按 run→段落→形状lstStyle→版式/母版占位符lstStyle→母版titleStyle/bodyStyle/otherStyle→defaultTextStyle 继承（+mj/+mn主题字体、normAutofit缩放），母版与版式上的非占位符装饰按showMasterSp画在下层（动画不作用），组合grpSp按chOff/chExt变换展开，形状边框/填充含p:style引用、文字框anchor与内边距按bodyPr；DeckRenderer画roundRect/三角/菱形/平行四边形/六边形/箭头形/线条与描边、文字按顶/中/底对齐、背景图。新增PPTXStyle.swift与合成测试课件Fixtures/themed.pptx（tools/make_themed_pptx_fixture.py生成，测主题背景/clrMap/母版装饰/组合/lumMod/锚点），ProbeCore测试全过。已导入课件重新打开即重新解析。仍不支持：表格、图表、图片裁剪、旋转；系统没有的字体（如微软雅黑）用系统字体。出题提示词编辑器加“完整版/简短版”（存本机）：简短版用于同一AI对话的后续消息，不带规则与格式，只写本次课程名/题量/闪卡方向/要求（出题规划约435字，完整版约3800字），修改反馈简短版只列问题与输出方式，默认不附整套题库（可勾“附上App里的现有题库”）；docs/question-bank-llm-prompt.md已说明。装机实测（格列佛游记8上，第40–49页即该语法课）：第40页深紫背景、白色粗体标题、黄色副标、紫圆白色飞岛图标，与原版一致；第41页圆角浅紫引文框、点击动画后右侧两个圆形图标与底部深紫横条、页码；42–49页圆角卡片、彩色标题栏、箭头、圆形图标、小结页深紫背景与金色望远镜均与系统快速预览的原版版式一致。简短版提示词切换正常。测后两处数据按校验值恢复、偏好按备份导回。再加（用户要求，2026-11-21）：绘本跳到指定页——点工具栏页码（或按P，快捷键窗口可改）变成页码输入框，输数字回车即跳到该页（超出范围取首/末页，全角数字也认），从该页第一步动画开始播放，点别处收起；TeacherSession.goToPage与翻页共用渲染/保存。Mac编译通过；用户未授权接管App，未做界面实测。再修（用户反馈2026-11-21：点了很久才有反应、战斗快击中时很卡）：根因为行程存档每个操作都在主线程同步校验并编码整份存档写盘——历史每条记录各存一份完整前后状态，且状态里的作答记录（约70KB）每条都重复，课上699步后campaign-v1.json达86MB，每次保存约3.2秒（Release实测），且随答题平方增长。改为：①存档历史按“相对上一状态的变化”存（GameArchive自定义编码：只存变动的角色与删除的ID，作答记录存“保留前k条+新增”，before等于上一条after时省略），读入后与原结构完全一致，旧存档照常读取；用户这份86MB→6.2MB，编码3.2s→0.24s，读入2.6s→0.44s（往返相等）。②保存时只完整校验最新一条历史（读入时仍全部校验）。③编码与写盘放到后台串行队列，连续操作合并为一次写（MeadowCampaignSaveQueue），App进入后台/退出、读存档文件、载入其他行程前先等写完；保存失败在状态栏提示。实测每个操作主线程约1.8ms，10个连续操作合并为2次写。另：题单分页切换后列表看起来为空——沿用了长列表的滚动位置，改为切换分页回到顶部、改用普通列表并每次只算一遍各分页；个人挑战计时改为可暂停（只在题目出好、等学生作答时走，选题、卡片入场动画与揭晓驻留时暂停，电视卡片同一时钟，停靠栏显示暂停标记）；挑战时间可直接输入（90、1:30、3分，10秒–60分）；闪卡个人↔全班切换保持当前卡片；转盘点中心星星即转，中奖特效与奖品卡停留1秒后淡出；两队在同一怪物地点时只有前来交互的那队参战（不再把另一队一起拉进PVE）。GameCore新增紧凑历史往返/旧格式兼容测试与“只有到达的队伍参战”测试，全部零失败，Mac编译通过。装机实测（用户授权，爱丽丝梦游仙境第二章、6人行程）：继续行程后存档即重写为新格式86MB→6.2MB；全班闪卡选人记对立即揭晓、存档后台写入（两条作答约+21KB）；闪卡个人第3张“抓；抓住”切全班后仍为同一张；题单在全部里下滚后切“未考察”从顶部显示；挑战输入1:30生效，老师点选时停在1:30并显示暂停标记，出题后开始走（电视卡片与顶部徽标同一时钟），点对后停在1:16并保持到揭晓结束；转盘点中心星星开始转动，奖品卡约1秒后与高亮一起淡出、下方文字保留。测后两处数据按校验值恢复（恢复为旧格式86MB，新版下次保存会自动转换）、偏好按备份导回。再改（用户要求）：①全班题出完一题（发奖或只揭晓）不再回主界面，作答栏回到选题（老师点选为题单，随机为“抽一题”），揭晓中直接点下一题即接上，Esc在选题里才结束。②闪卡行动力不准：原“每题每队一步”查整个行程的历史，同队任何人以前答对过这张卡就再也不给步（闪卡反复出，第二轮起基本不给），而卡片仍写“+1 行动”；改为按每次出题算（recordQuiz askedAt=这次出题时间），同一次出题同队只给一步，下一轮同卡再答对照给。③闪卡打开默认全班，A改为全选（再按取消；个人模式下按A切全班并全选），⇧K改为个人闪卡，面板加“全选 (A)”。④全班题中单组选项的题（选择题、单空填空）改为每人各记答案：每位同学一行A/B/C…/不会点选，或按1–7选人（可多选）再按字母（0不会、⌫清掉），揭晓时按每人自己的答案判分发奖（答错发参与奖），老师端标出正确项。⑤所有题揭晓答案时Esc或点击教师预览即结束展示（个人挑战/闪卡随即出下一题）。⑥转盘中奖停留改为3秒。GameCore每题每队一步测试加“下一轮同卡再给步”，全部零失败，Mac编译通过。装机实测（用户授权，爱丽丝梦游仙境第二章）：全班题选择题“What makes the big pool?”每人一行A/B/C/不会，记Zimo C、Jessie A、Miao C，显示“3人作答·2人答对”，发奖后揭晓“答对：Zimo、Miao”，作答栏直接回到题单；只揭晓后点击预览答案卡立即淡出、题单保留；闪卡打开即全班，全选(A)选中6人，记对后红队移动条只+1步（3/8→4/8）。测后两处数据按校验值恢复、偏好按备份导回。再改（用户要求）：①阅读题卡片重排：短文与题目各放在浅色面板里，题目单独一行、选项每个一行（字母+文字，折行对齐），题与题之间留空；揭晓后正确项绿色✓、学生选错的红色删除线。②填空横线不再被序号破开：序号在前，后面一条连续的下划线。③自定义转盘加入用户截图里的三个转盘（转盘·Mickey/Jessica/Jerry，奖项为课堂奖励文字，权重按格子角度估计；Mickey有一格文字被横幅挡住、Jessica有两格太小看不清，暂名“待填写”），只加一次（删了不会再出现）。④转盘抽中后出现“移除这一格”（把刚抽中的格子从这个转盘删掉并保存，至少留两格）。⑤“历史”按钮：当前同学在所有自定义转盘、所有行程的抽奖记录（App级ClassroomMeadow/wheel-history.json，按同学名字，时间/奖项/转盘与各奖项次数）。Mac编译通过。装机实测（用户授权）：阅读题“It is very hot in the hall”短文/题目分两块浅色面板、选项每行一个，揭晓后正确项绿色✓；两空填空显示“①＿＿”连续横线；三个转盘已写入转盘库，转盘·Jerry按权重分格，Zimo抽中300积分币后“移除这一格”生效并保存、历史窗显示1次记录（时间列折行，已改为单行）。测后两处数据按校验值恢复、偏好按备份导回（转盘预设标记随之清除，下次启动会把三个转盘加入用户真实的转盘库）。再改（用户反馈）：①记分板看不到分队：队伍视图原藏在记分按钮长按菜单与D键里，个人记分板不显示队伍；现个人记分板每人名字后加队伍色标签，两队及以上时底部加各队条（名次、队名、人数·总分、平均积分）。②答案卡展示时也能出下一题：个人挑战老师点选时，选好答案即回到题单（揭晓照常播放），随机时“换一题/空格”直接跳过揭晓；全班题“没选到的同学记入错题吗”由弹窗改为选题栏顶部的提示条（记入错题/不记），不再挡住选下一题；闪卡在揭晓时也能←/→和选卡。③选题栏开着时备注双击即调出闪卡（题单让位给这道题；答案展示中也可）。④姓名卡（挑战、全班题、闪卡、每人答案行）按座位号排序。Mac编译通过。装机实测（用户授权，格列佛游记8上，记分按钮与备注双击借用全屏控制）：记分板每人后有队伍色标签，底部蓝队（1人·总111·均111）、红队（2人·总191·均95.5）；全班题姓名卡为1 Tong、2 MiaZ、3 Darren；Tong答对发奖后答案卡还在，题单已回来且顶部为“没选到：MiaZ、Darren 不记/记入错题”提示条，直接点“海盗”立即换题；只揭晓后切绘本标签、题单开着时双击备注出现新卡（落在to上，取短语help to→有助于）并以全班题调出。测后两处数据按校验值恢复、偏好按备份导回。再加（用户反馈专属题有时选错人、发了很多奖励才发现）：个人挑战可整体撤销或改给另一位同学——开始时记下行程位置与各队移动条（MeadowCampaignSession.quizRunMark），每题作答用已知操作ID；只要之后没有别的操作，undoQuizRun一次收回全部作答、金币、积分与移动步（移动条恢复到开始时），moveQuizRun撤销后按原题、原答案、原时间改记到正确同学（奖励按他重新算）。挑战进行中右侧作答栏有“选错人了”菜单（改给某同学，挑战继续给他；或撤销本次挑战并结束），挑战结束后“指定答题”面板顶部显示“上次挑战：某某 · n条作答”和同一菜单；之后做过其他操作则不能整体撤销（提示去修改作答逐条删）。再加（用户要求）：发放栏加“积分”框（★可拖到玩家卡）与“积分+1”按钮；新命令grantPlayerRewards（步数/金币/积分一次发放，一次撤销全部收回，旧grantPlayerSupplies保留以读旧档）。GameCore新增挑战撤销/改给测试与积分发放撤销测试，全部零失败，Mac编译通过。装机实测（用户授权，格列佛游记8上，菜单点选借用全屏控制）：给Darren开挑战答对island（+10、蓝队移动0→1步），“选错人了→改给Tong”后挑战改为Tong继续，存档核对Darren回到588/111、Tong 416/99、红队移动+1步、蓝队回0；再“撤销这次挑战”，存档与挑战前完全一致（作答180条、历史476条、移动条原值）。绘本发放栏“积分+1”给Darren 111→112，撤销后回111。测后两处数据按校验值恢复、偏好按备份导回。用户确认：导入转盘里的“积分币”格子保持课堂奖励（文字，老师兑现），不加游戏积分。再修（用户反馈行囊装备点击不动）：行囊左侧全身像存在NSCache里，内存吃紧时被系统立即清掉，画好后刷新行囊又缓存不中、再画、再刷新，物品格子每秒重建多次（按下与松开落在不同按钮上，点选失效；全身像空白、CPU约106%）。改为全身像存最近32套的普通字典，画好后只更新人物像不再整页刷新。装机实测（真实鼠标）：CPU降到约5%，全身像正常显示，点猎弓格子选中、点装备生效。测后两处数据按校验值恢复、偏好按备份导回。再修（用户反馈PVP不能正常触发）：自v0.32.0起行程存档校验只允许探索/打怪阶段，两队对战（teamPvp+duel）存档时被拒、引擎回滚，到达弹窗“开战”与“更多→队伍PVP”都开不起来，而状态栏仍写“队伍PVP开始”（原PVP测试未写存档故没测出）。存档校验允许duel对战，开战失败时状态栏写“PVP未能开始：原因”；PVP测试改为每步写存档并读回打到一半的存档、并测后台保存模式（去掉修复时该测试报同样错误）。全部核心测试零失败。装机实测（后台操作，丛林之书下行程，红蓝两队在首领遗迹·4）：蓝队走开到道路选点再回首领遗迹，弹出“遭遇红队…开启PVP？”，点开战进入对战画面（5人顺序条），存档为teamPvp、pvpPairs记下红蓝。测后两处数据按校验值恢复、偏好按备份导回。再修（用户反馈专属题点老师点选进不去）：挑战中已出题时切到“老师点选”只改了设置与按钮字样，作答栏仍停在该题；改为切换即收回未作答的题（不记录不发奖）并打开题单，揭晓中则题单立即出现。再加（用户要求组队局内换队与删除玩家）：新命令movePlayerToTeam（战斗外，换队后站到新队伍所在地点；操作成员会先切到别人，两队各保留自己的移动条）与removePlayer（战斗外，至少留一名学生，进历史可撤销）；MeadowCampaignSession.movePlayer/removePlayer（该玩家或目标队在路上时拒绝）；队伍面板每人一行队伍分段按钮（点即换队）与“删除”（确认后删，地图按新人数重新载入），队名另存；游戏工具栏加“队伍”按钮。限制：没设自定义外观的玩家默认形象按名单位置取，删除前面的人后后面的人默认形象会变。GameCore新增局内换队/删除测试（存档读回、撤销、至少留一人），全部核心零失败。装机实测（后台操作，Kids Around the World行程5人）：挑战全随机出shorts后点老师点选，题卡收起、题单（全部32/★20）出现、计时停在20；有队伍停在路上时队伍面板各行变灰并提示；抵达后删除施然→确认→学生4/6、地图重载、历史末条removePlayer；分段按钮把Cindy换到蓝队→站到蓝队地点7、操作成员切到施然、蓝队移动条8/8、红队保留原值。测后两处数据按校验值恢复、偏好按备份导回。再整理界面（用户要求，2026-11-22）：新地图页左右两卡底边对齐开始按钮；题库面板顶部只留导入课程/出题提示词/更多（载入示例题库）/完成，标题下显示当前课程并自动滚到它，每门课只留“编辑题目”和“更多”（改名、删除，删除加确认）；存档与历史窗口改名，标签改为行程/人物/历史/老师（默认行程），每页一句说明、提示只在有结果时显示，行程页“保存到新槽”一键保存（其余空槽进“选空槽”菜单），行程/人物槽每行只留主按钮+⋯菜单（覆盖、导出），筛选收进“筛选与排序”，自动备份折叠；行囊筛选改文字标签（全部/武器/护甲/饰品/补给），详情写“穿着 · 行囊n”（原“×0”），空装备位写“未装备护甲”，补给加“用在谁身上”，送队友改为每位队友一行“这件 / 10金币”；商店头部改成与行囊一致的单行（标题与金币、购买/出售/抽奖、成员、计时、关闭），卡片写“10 金币 · 有2”，详情写价格/行囊/金币变化，按钮写“买一个 · 10 金币”“卖出一个 · +5 金币”。只改入口与文字，玩法不变。装机实测（后台操作，菜单借用全屏控制）：四个界面截图排版整齐，题库行菜单与删除确认、顶部更多菜单、存档行⋯菜单正常；存档“导入导出”按钮改为带文字与“姓名”标签在最后一次装机后未再目视。测后两处数据按校验值恢复、偏好按备份导回。再改（用户要求）：绘本发放栏删去“移动+1 / +10 / 积分+1”快捷按钮（留发放G与撤销），整条发放栏从页面上方移到教师预览正下方（靠近玩家卡片，拖框更顺手）；老师点选题单记住上次选的分类标签（个人挑战与全班题各记一份，App运行期间有效），出完一题回到题单仍停在原标签。装机实测：从新位置把金币框拖到Cindy卡片发放10金币后撤销；全班题选“未考察”出题、只揭晓后题单仍在“未考察”。测后两处数据按校验值恢复、偏好按备份导回。再加（用户要求）：拖发放框图标途中可直接敲数字改数量（第一个数字替换原数、继续敲追加、退格删，不弹输入框，跟随指针的数字和下方框里的数一起变，松手按新数发放）；拖动开始时收起文本框焦点，按键由主窗口交给BookDropTargets.dragKey。装机实测拖动发放仍正常（Cindy 304→314，已还原）；拖动中敲数字因测试工具不允许按住鼠标时按键，未实测，需用户真鼠标确认。测后两处数据按校验值恢复、偏好按备份导回。再加（用户要求，2026-11-23）：学生报告新增“挑战成功的题”（★★★题最近一次全部答对，每题一行：句子闪卡写英文+中文，填空/选择/阅读写题目+“答案：…”，右侧标题型，先错后对的加“先错后对”），放在“挑战失败的句子”之前、放不下续页；总结句加“挑战题答对n个”。核心QuizReport.Student.passedChallenges（新测试）。核心481项零失败。装机实测（愚蠢的威利，Cindy个人挑战★★★填空答对）：学生报告Cindy页出现“挑战成功的题 1”与总结“挑战题答对1个”。完整报告未加此栏。测后两处数据按校验值恢复、偏好按备份导回。再加（用户要求，2026-11-23）：课堂小游戏5种（顶栏“小游戏”菜单，约10分钟一局，题目走原全班题/指定答题流程照常记录发奖进报告，游戏只读谁答对，答案卡收起后才推进画面，不随行程存档）：①全班打Boss（随机石像/巨魔/龙，血量=学生数×18，答对每人按难度掷★d4/★★d6/★★★d10伤害，答对不到一半或没人答时Boss反击掉1心，共5心）；②守护营地（怪物离营地6步、12题：全对退1步、一半以上守住、否则逼近1步，每4题换史莱姆/狼/巨魔）；③答题赛跑（2队以上按队、否则每人一道，轮到的队有人答对掷d6前进，20格跑道含3礼物格/2陷阱格/2闪电格+3，陷阱下回合答错退2格）；④翻牌寻宝（当前课程★/★★单词闪卡取8对，英文与中文正反面各一张，老师在下方小格点牌翻开，配对后老师判“读对了/读错了”，读对拿宝箱再翻一次，没配上1.8秒自动翻回换队；同一英文或同一中文意思只取一张）；⑤擂台王（按座位号排队，擂主与挑战者答同一题：挑战者对而擂主错或答对★★★即上台，都错擂主留下，输者排队尾，连胜3场提示转转盘）。公开屏/公开窗口与教师预览都显示（1280×720画布按显示区等比缩放），教师预览下方有小游戏栏（状态、出题⇧Q、结束；结束后“获胜者+5积分”与再来一局）。GameCore新增ClassroomMiniGames（MiniGameDice/BossRaid/CampDefense/RaceTrack/MemoryMatch/ArenaKing，MiniGameTests 9项），全部核心零失败。装机实测（用户授权全屏控制点菜单）：五种都能开始；Boss三人答对造成9点伤害、没人答时反击掉心；营地没人答怪物逼近、第4题换狼、第6次冲进营地显示失败与再来一局；赛跑红队掷2前进后轮到蓝队；翻牌没配上自动翻回、配对后读对红队得宝箱；擂台施心答对Cindy未答即成新擂主。实测中修：翻牌卡用3D翻转（rotation3DEffect 180°）时Mac整窗镜像→改平面缩放；预览比16:9窄时赛跑超出边界→画布等比缩放；赛跑闪电格常被改成礼物格→改为在奇数格3–17放置；擂台底部提示条压住名字→舞台上移；示例课程两张卡同为“谢谢”→中文意思去重。Boss胜利画面与赛跑/翻牌终局未实测。测后两处数据按校验值恢复、偏好按备份导回。

## 本地构建脚本（2026-11-18，不改App、未存档）

用户因云端构建慢，改在本机Mac构建。新增`scripts/local-build.sh`（test/ipa/sim三步，对应visual-refactor-classroom-ipa.yml并加模拟器启动截图），说明见`native/CI.md`“本地一键构建”。本机仓库为该分支浅克隆（`~/Developer/classroom-boardgame`）。首次实测：c113039的核心测试零失败、v0.32.4/build48未签名IPA本地生成、iPad Pro 13模拟器启动到教师主界面；仅启动截图，未做功能/电视/性能验收。用户明确要求本步**先不存档**，只记文档；v0.20–v0.32.4的archives/索引同样尚缺，待用户决定是否补存。

## v0.32.4/build48候选 · 多队地图首领居中、分队战后显示、发放动画顺序、绘本卡片可拖、计时器修复、战斗去标题栏、大骰子、技能悬停放大、选人镜头与屏外标记（2026-11-15）

①多队地图（starts>1）：先放各队营地，再把首领放在各营地路程差最小（同等更远者优先）的地点，不再全部挤在主营地对面；单营地生成结果不变。②分队战斗结束后：顺序条保留本场参战者（lastQueue），标题/结束字样按lastOutcome判断（胜利/倒地/撤离），不再因别队有人存活而显示胜利；战斗结束后不再重新加载（去掉“演练加载失败：当前没有战斗”）；舞台在无战斗时不再把全员摆上来。③绘本发放：数字保持旧值，等像素金币/图标落入后才变（heldCoins/heldMovement）。④绘本玩家卡片：教师预览里可拖动（TV同步，BookCardsPosition存本机），双击复位。⑤计时器：到点收尾改为主线程Timer（去掉async任务），计时徽标固定0.1秒刷新；行囊/商店成为第一响应者并把计时/记分快捷键转交教师端（ClassroomGlobalTools.handlePresses）。⑥课堂战斗去掉顶部标题栏（MeadowBattleLayout showsHeader:false），战场与地图上移加高，“撤离”浮在战场右上角；骰子固定间距80、半径33（不随加值个数缩小，条带变长），整体缩放0.8–1.2。⑦教师光标悬停技能时，TV上该技能卡放大1.12、上浮并发金色光。⑧地图选人后镜头平滑移到该成员；镜头外的成员在屏幕边缘显示头像圆标+指向箭头+名字。只做CI编译，未运行App/模拟器/实机。

## v0.32.3/build47候选 · 分队各打各的、长按改编号、G/M数字发放（2026-11-15）

①分队战斗：PVE开战只拉入站在怪物地点的英雄（无人在场的演练/脚本战斗照旧全员），胜负、团灭撤回（mustRetreat/retreatAfterDefeat只看本场参战者并只扶起他们）、怪物AI选目标、可撤离判断、友方默认目标都只看本场队列；战斗画面只画本场参战的英雄。②发放面板里每位成员显示编号圆标，长按成员弹出“编号1…n”改编号（与原持有者互换，按行程存本机）；数字键按编号选人（绘本标签下为勾选/取消发放对象）。③快捷键：G发金币、新增M发体力（移动步数，可在快捷键窗口改键）。按一下后顶部出现输入条，直接敲数字、回车发放（退格删、Esc取消，按其他键取消）；连按两下按发放栏输入框里的数量立即发放。对象：绘本标签为已勾选的人，游戏标签为当前选中成员。新增分队战斗测试。只做CI编译，未运行App/模拟器/实机。

## v0.32.2/build46候选 · 发放多选与按组、点外结束输入、G按输入框发放、绘本标签直接投屏、全局计时器（2026-11-15）

①绘本发放对象改为弹出面板（不再是选一次就关的菜单）：可连续勾选多人，“全员/清空”和按队伍一键勾选（再点取消该组），点完成或面板外关闭。发放草稿（对象、移动步数、金币）放到协调器的BookGrantDraft。②教师窗口加全局轻点手势（EndEditingTap，不吞点击）：点到输入框以外的地方即结束输入并把按键交还控制台；绘本标签下按G直接按两个输入框的数量发给已勾选的人（游戏标签下G仍是给选中成员10金币），“发放”按钮也标注G。③在游戏界面点顶部“绘本”标签即把电视切到绘本。④计时器全局可呼出：计时、计时开始/暂停、+10秒、记分板快捷键在行囊/商店/其他弹窗上也生效；计时面板可叠在任何弹窗上方（不重复打开）；行囊、商店顶栏加计时器按钮（ClassroomGlobalTools）。只做CI编译，未运行App/模拟器/实机。

## v0.32.1/build45候选 · “时间到”自动消失、PPT备注加粗与下划线（2026-11-15）

①计时器：倒计时到点后“时间到”在TV上停留4秒，然后自动停止并隐藏（ClassTimerModel.scheduleFinish，暂停/重置/重新开始会取消；新增hide()）。②PPT备注：导入时保留演讲者备注里的加粗与下划线（PPTXReader.formattedParagraphText，按a:r的rPr b/u，相邻同格式合并，存为**加粗**、__下划线__标记）；教师绘本页备注默认按格式显示（NotesMarkup转AttributedString），铅笔按钮切到原文编辑。新增备注格式测试。只做CI编译，未运行App/模拟器/实机。

## v0.32.0/build44候选 · 绘本发放移动条、计时器、行囊互赠、多起点队伍PVP（2026-11-15）

基于v0.31.1（绘本发放动画）继续。①绘本发放：金币输入框任意数额都能发（数字框在中文输入法组字时也同步；点“发放”先收起键盘再读数；全角数字也认），紫色行动点改为发“移动”步数（新命令grantPlayerSupplies：金币给个人、步数加到该成员所在队伍的移动条，满条封顶，撤销一并退回）；移动条按“步”显示（1步=原来1点行动上限的距离，distancePerStep=50，距离不变），状态卡/顶栏/HUD/路线提示都改为“x/8 步”；金币补充移动改为一次补满固定80金币（不足不能买，教师手动补满仍免费），审计脚本金币不够时用教师补满。②计时器：教师绘本预览也显示倒计时/记分板；开始倒计时（预设、回车、继续）后设置窗自动关闭。③行囊：选中物品后下方“赠送给队友”（送1件此物品或10金币，仅同队、战斗外，穿着的装备需先卸下；新命令givePlayerResource）；“队伍与仓库”改为“队伍”，去掉仓库存取与队伍仓库显示。④PVP：新地图可设1–3队（MeadowMapConfiguration.starts，额外营地放在离已有营地路程最远的地点，占用空地/补给/战斗名额；不设时生成结果与旧版一致），每名学生选队，各队在自己的营地出发（team “party”/team-2/team-3，红/蓝/绿队）；两队存活成员停在同一地点时弹窗询问开战（教师后台“更多→队伍PVP”也可发起），只有这两队在场成员参战（BattleState.duel，战斗画面右侧队伍镜像站位），结束后回到探索；胜方拿走对方每人三成金币与积分和对方背包里随机一件物品，倒地者以1点生命站起；每两队只能对战一次（GameState.pvpPairs），“更多→重置PVP次数”由GM重置；PVP中“撤离”为不分胜负并用掉次数。任一营地都算回营完成行程。新增发放/赠送/多起点PVP测试，更新移动价格相关测试。只做CI编译，未运行App/模拟器/实机。

## v0.31.1/build43候选 · 绘本发放动画、骰子结果停留更久（2026-11-15）

用户反馈：①绘本区发放金币后要有动画（复用战斗掉落那套）：绘本状态卡在金币/行动点增加时，像素金币（行动点为紫色菱形）从卡片上方抛出、划弧落进数字，落点炸开拾取光（collectGold/collectEpic），飘起“+N”，数字放大弹一下；TV与教师预览同一视图都会播放，撤销（减少）不播。②战斗骰子一晃而过：掷出结果后停留由1.1秒改为2.6秒再用0.5秒淡出（BattleDice.resultHold），行动结束后骰子面板不再立刻收起，取消选择也不打断已掷出的结果（核心测试里骰子淡出时刻的断言随之更新）。只做CI编译，未运行App/模拟器/实机。

## v0.31.0/build42候选 · 装备挂载与身上特效、主题稀有光效、掉落动画、品级确认框（2026-11-15）

基于v0.30.1快进。①装备挂载：身上的武器/护甲按图标设计重画（重剑护手红宝石、龙牙剑熔岩刃、权杖大宝石、星辉刃加宽、星辉甲金腰带与大星章、护肩加大）；双手大剑扛肩改为斜伸出肩外，正面/斜前方不再整把藏在头后。②稀有装备特效按主题：图标（权杖宝石旋转光芒、龙牙剑刃口火苗+余烬、星辉刃冷光流过+冰晶、重剑红宝石脉动、符文甲符文流光、星辉甲星芒、龙纹甲护肩冒火、戒指/饰品/复活石各自特效），普通光晕只留淡底光；拿在手上/穿在身上时同样有特效：pixel-baker.js新增bakeFx，按4相位烘只含特效像素的叠加层（被身体挡住的部分自然不出），战斗人物上按时间8相位/秒循环，站着不动也在动；地图人物按帧号烘进精灵。③品级：普通白/稀有蓝/史诗紫/传说橙金（MeadowItemRarity，星辉套装史诗，龙纹套装与传奇权杖传说）。④掉落动画：怪物倒下时按规则drop事件弹出物品/像素金币，抛物线落地弹跳，稀有以上站在品级色光柱（pixelfx loot-beam）里并飘“品级·名字”，随后飞向拿到的英雄炸开拾取光（MeadowLootShower）。⑤获得物品确认框：物品按品级排序、名字与品级标签上色；稀有以上格子品级色边框、呼吸光、扫光、弹出拾取光；最好为史诗/传说时卡片边框发光并加“✦传说掉落✦”横幅。只做CI编译，未运行App/模拟器/实机。

## v0.30.1/build41候选 · 全员全身行囊预览、撤离战斗、战斗内结算卡、新骰子、浅色磨砂玻璃UI（2026-11-15）

基于v0.30.0（另一窗口的新美术）继续。①行囊：每个成员（不只P1）都显示穿着当前装备的正面全身像素像（PixelHeroAtlas.fullBody：正面待机帧按不透明像素裁到人物外框，后台串行队列烘焙，做好后刷新），预览区加高。②撤离战斗：新增MeadowCampaignSession.canLeaveBattle/leaveBattle（PVE且有人存活，走finishBattle(winner:nil)：无胜者、无掉落，英雄保留生命，怪物保留伤势留在原地，再次进入该节点重新开战）；TV战斗标题栏右侧“撤离”按钮（点两下确认，3秒内有效，iPad点投屏预览即可），教师顶栏“撤离”菜单确认。③战斗结束（胜利/团灭撤回/撤离）的结算卡直接盖在战斗画面上显示，收下后才回到地图（battleEndPending/battleEndCardOpen挡住classroomFinishBattleIfReady）。④骰子：去掉大块暗色金边底板，改为顶部细长浅色磨砂胶囊（缩放0.7–0.95）；骰子改宝石质感（亮/中/暗三色渐变面、白色描边数字、深色外轮廓、落地阴影），固定加值改为圆形徽章币（不再是方块）。⑤游戏内UI去掉墨绿材质：MeadowPreviewPalette改为与外层一致的浅色磨砂玻璃（白色玻璃+深青墨色文字、primary深青为选中/主按钮，金色加深为琥珀），玻璃分厚/中/薄三档（面板/卡片/格子与芯片）区分区域；行囊、商店、地图设置背景换成与教师端相同的草地浅色晕染，实时模糊改浅色超薄材质；技能卡/增益按钮的彩色改用readable()加深后的同色相；结算卡、答题卡、抽奖、顺序条、资源条、技能名胶囊、加载页、记分板一并改浅色。战斗场景里的拖尾/刀光改用fxLight（原奶油色）。新增撤离测试。只做CI编译，未运行App/模拟器/实机。

## v0.30.0/build40候选 · 动捕动作、像素物品图标、pixelfx技能特效与新护盾（2026-11-14）

基于v0.29.1快进，接入experiment这一轮成果（预览已经用户确认）。①人物：新pixel-baker.js（66帧/方向：斩击/重击/突刺按原型包动捕重定向8帧、射击/施法8帧、受击6帧含闪白、倒下6帧；脖子修正），info新增impact出手帧；战斗动作按帧数和出手帧排时间（约13帧/秒），弓弦/杖头发射点改取出手帧。②物品图标：18件统一像素画法（PixelIcon<Id>，512px），稀有以上带24帧发光动画（PixelIconFX<Id>，MeadowItemIcon切帧成动图，按钮缩放保留动画）；旧图标素材有哈希校验保持不动，按名字取图处改为先取PixelIcon。③技能特效：pixelfx（MIT）预渲染69个片段（PixelFX_*，约14MB）+配方PixelFXRecipes（46个游戏特效id：施法者/每个目标/目标中心/飞行，分back/front按脚y排前后，方向-1镜像）；MeadowPixelFXPlayer挂在战斗world层，接管有配方的特效与治疗，原程序化画面不再画；镜头/震屏/导演镜头/压暗仍用原代码。常驻护盾改为自制像素护盾（生成/4秒循环待机/挨打涟漪，被打碎走shieldBreak配方）。UserDefaults meadow.pixelFX=false可退回旧特效。③致谢写入ThirdPartyNotices（pixelfx MIT、Momji Pixel原型包CC BY 4.0）。只做CI编译，未运行App/模拟器/实机。

## v0.29.1/build39候选 · 地图标记、行囊排版、战斗面板细节（2026-11-14）

用户反馈：地图悬浮图标挂到了草丛/树木等环境物上、行囊杂乱留白大且文字密、战斗顺序条头像显示不全、行动点菱形下角被盖、技能描述不一致。①行程地图隐藏无节点的环境“发现”标记（自由漫游演示用）；所有图标改画在圆形像素徽章上（暗底金边），商店改金币、事件改感叹号、营地改旗帜（替代“起”字），空地不显示标记，已完成为静止的小对勾徽章。②行程行囊重排：细标题栏（图标标题、成员分段、整备与关闭图标），左栏人物/生命/行动/金币积分伤害图标行/三件装备小卡，中栏图标筛选+物品网格卡（数量、已装备金边），右栏大图标+名称+类别标签+一行效果，换装只列有变化的属性（绿升红降、获得/失去技能），去掉说明长句与页脚。③战斗：资源行加高到50避免菱形被裁、技能区下移；顺序条头像裁切放大到100px方块含边距；技能卡统一为“伤害 xDy+n · 治疗 · 护盾 · 增伤”格式（伤害并入额外伤害），剩余次数改为右侧“×n”小标；饰品无专属图标时用物品图标（不再显示空白方框）。只做CI编译。

## v0.29.0/build38候选 · 掉落回调、题库答题事件、简洁UI、到点自动询问、像素节点图标（2026-11-14）

①回调：新行程目录v2——普通怪必掉金币（≈自身生命，≥10），稀有装备（商店装备4%＋六件套装各1%）≈每8–10只普通怪出1件，首领翻倍（装备5%、套装各2%、金币2×生命）；补给节点宝藏改为6起每远一处+3。v0.28（目录v1）与更早（v0）存档均可读（isKnownCatalog）。②题库：MeadowCampaignSave.quizBank（可选），导入后地图上的“路边失物”事件变为选择题；新建行程界面“导入题库”（.txt/.json，格式见docs/question-bank-format.md与示例question-bank-sample.txt，QuizBankParser）；题目投到TV（MeadowQuizCard），老师在iPad选全班答案或跳过，答对得该题金币（默认10）+1积分，命令answerCampaignQuiz；节点按序取题（起点由种子定）。③战斗技能卡（课堂）改为彩色图标+名称+◆AP+一项短数据（骰子/剩余次数），颜色区分攻击/治疗/护盾/增益；HUD改图标+数值，去掉说明句与“阶段0/测试状态/演练结束”等字样，顶栏去掉版本号。④到达节点（路线终点）自动弹窗询问：战斗/补给/事件/答题直接询问，商店先问是否进入。⑤节点标记改为12×12像素图标（剑、王冠、宝箱、摊位、水滴、钱袋、问号、对勾、嫩芽），上下漂浮并像硬币一样转动，保留透明点击区。新增QuizTests，更新RewardCurveTests。只做CI编译，未运行App。

## v0.28.0/build37候选 · 地图用道具、团灭撤回、顺序条头像、奖励曲线、恢复泉、抽奖转盘（2026-11-14）

①地图里用不了道具：原规则探索中用药/复活也要扣行动点（战后常为0）。现探索中使用补给、复活石不耗行动点（战斗中照旧）。②团灭：新增命令retreatAfterDefeat，全队倒地2.5秒后自动结束战斗、撤回地图，全员1点生命、护盾清零，行程继续（怪物血量保留）；教师仍可手动选择结束行程。③顺序条头像：按玩家实际像素外观取正面待机帧，裁头部（后台串行队列烘，做好前用旧头像），名字用shortName。④奖励曲线：新行程用富化掉落目录（普通怪100%掉金币≥自身最大生命，首领再+40，装备×1.5、套装×2概率，战斗数值不变），旧存档仍用其保存的原目录可读；补给节点在移动预算之外加递增宝藏（最近25、每远一个+20每人，积分2+序号）。⑤恢复泉：同队在该节点的存活成员全部回满（一次性）。⑥商店抽奖转盘：铜30/银80/金180三档，奖池含药水、装备、金币与六件套装部件（套装占比随档位升高），命令campaignLottery从存档随机流抽取、可撤销；商店新增“抽奖”页，转盘减速停在规则抽中的格子。新增RewardCurveTests、LotteryTests、团灭撤回测试。只做CI编译，未运行App。

## v0.27.0/build36候选 · 计时器、记分板、人物名显示、快捷键自定义（2026-11-14）

①计时器：教师端“计时”（游戏与绘本页顶栏，快捷键T）打开面板，默认10秒；自动聚焦输入框，输入秒数/“1:30”/“+10”按回车即开始；投屏全局（游戏、绘本之上）顶部显示倒计时，最后3秒变橙，到时红色闪烁“时间到”；模型只在状态变化时发布，徽标由TimelineView按结束时间自绘。②记分板：顶栏“记分”切换TV叠加层，按积分（再按金币）排名列出每人金币与积分，静态暗色玻璃（不做实时模糊）。③人物名：GameUnit.shortName——有自定义名用名字，默认“P2 · 职业”才显示P2；地图头顶名牌（随名字加宽、中文字体）、选中提示、战斗行动点归属/目标、行囊成员与目标、探索血条标签全部改用。④快捷键：“快捷键”窗口逐项录制按键（Esc取消、可清除、恢复默认，同键自动顶替），存本机；默认1/2选人、G奖励、A攻击、E结束、空格暂停、←→翻页、T计时器、S记分板，另有第3–7位成员、计时开始/暂停、+10秒可自设。新增DisplayNameTests。只做CI编译，未运行App。

## v0.26.1/build35候选 · 教师端GPU实时画面（2026-11-14）

用户要求本地端也用GPU绘制。TV连接时教师预览改为MeadowLiveMirror：CADisplayLink 30fps，每帧取游戏视图的snapshotView(afterScreenUpdates:false)（渲染服务器已合成的GPU画面，无CPU重画/像素拷贝，全分辨率，含Metal地图/特效/像素人物）；连续取不到快照约3秒自动退回图片镜像。实时画面在屏时关闭旧的地图回读与覆盖层截图。“更多”里可切换“教师画面用GPU实时显示”（本机记忆），以防真机上跨屏快照异常。未实机验证。

## v0.26.0/build34候选 · 战斗投屏卡顿/本地看不到人物、PPTX导入（2026-11-14）

基于另一窗口的v0.25.1（分支claude/hd2d-pixel-character-walk-s2pdwi，像素人物）快进后修复。①战斗投屏卡：教师镜像在战斗中每秒30次用CPU把整个战斗层树layer.render一遍，抢TV战斗60Hz的主线程，且画不出GPU内容（本地看不到人物）。战斗改为drawHierarchy(afterScreenUpdates:false)取渲染服务器已合成的整屏画面，0.5倍、20fps，失败才退回layer.render；战斗中地图抽屉降到30fps并停掉地图镜像回读。像素人物帧改为一次性画进sRGB位图（不再每次换帧色彩转换重传），且仅在帧图片变化时赋值。②PPTX导入：根因是大量课件的标题/正文占位符位置继承自版式/母版而无xfrm，被跳过后整页为空就抛错整份失败；EMF/WMF图和超大照片也会让整份失败；32MiB/60页上限过低；错误只出现在被截断的状态行里。现按版式→母版解析占位符位置（再不行用常规位置），空页显示为空白页并记入报告，图片用ImageIO按需降采样、不支持格式跳过；上限改为150MiB/300页（PPTXLimits）；导入在后台进行并显示进度条（读取→逐页解析→生成首页→保存），结束弹窗提示成功或失败原因；翻页/暂停只写小状态文件，不再每次重写整份课件JSON。只做CI编译，未运行App。

## v0.23.0/build30候选 · 难度开关（2026-11-13）

用户认为难度曲线太简单，要求用怪物血量与攻击做难度开关。新增GameDifficulty（简单75%/-1、标准100%/0、困难150%/+2、噩梦200%/+4：怪物最大生命百分比与攻击/伤害技能平加值），存于GameState.difficulty（nil=标准，旧档兼容、编码不出现该键）。命令setDifficulty只在战斗外：全部怪物按目录属性重算，受伤怪保持血量比例、已倒怪不复活，不耗随机；之后编辑地点生成的怪物也按当前难度。新行程可传difficulty（教师上次选择记在本机UserDefaults）。教师“更多→难度”切换并显示难度标签；历史记录归类“地点配置”。玩家、物品、奖励、价格不变。新增DifficultyTests 4项。只做CI编译，未运行App。

## v0.22.1/build29候选 · 护盾规则：战斗结束清空（2026-11-13）

用户明确：护盾不跨战斗继承，开局有护盾只能来自战前（探索中）用道具。引擎finish()对本场参战单位清零护盾（PVE/PVP同规则）；原3个断言“战后保留护盾”的核心测试改为0，新增战役测试：探索中喝护盾药进入战斗保留、战后全员清零、存读档一致。战斗护盾说明加“战斗结束后清空”。v0.22.0的绘本卡/切换/护盾动效等一并在此包。

## v0.22.0/build28候选 · 绘本状态卡、绘本↔游戏切换、护盾动效、游戏内毛玻璃（2026-11-13）

用户确认v0.21.1不再卡顿。本轮：①绘本页人物状态改为按人数排版的悬浮毛玻璃卡（≤4人一行，5–7人两行3+2/3+3/4+3），盖住PPT底部，不再整宽长条；布局为纯函数ClassroomBookStatusLayout.cards并有测试；卡片用真实模糊（底下是静止图片，开销低）+暗色叠层保可读。②绘本页“游戏”按钮：切回游戏同时切到游戏标签；切到游戏标签时若TV在放绘本则自动切回游戏；离开绘本先切投放再清暂停（清暂停失败也不卡在绘本）；恢复渲染时强制重发完整镜像帧，并在每次投放后刷新镜像开关；教师游戏预览在TV放绘本时显示“切回游戏”。③护盾：规则层原本就跨战斗保留（新增测试：战斗中获得的护盾在战斗结束、存读档后保留）；画面上开局已有护盾的护罩动画时间被固定为常数导致静止，现进入战斗时补记生成时间并持续动画。④游戏内UI：面板加静态高光层；商店/背包这类静态背景全屏页面板用真实模糊+暗色底；列表行改玻璃卡样式。战斗/地图上方仍无实时模糊。只做CI编译，未运行App/模拟器/实机。

## v0.21.1/build27候选 · 去掉实时模糊（2026-11-13）

用户反馈v0.21.0卡顿。原因判断：新加的毛玻璃用了实时背景模糊（SwiftUI material/UIVisualEffectView/大半径blur），与同窗口60fps的Metal地图/战斗一起每帧重算，且每个按钮各一层。改为静态“仿毛玻璃”：半透明渐变填充+细高光描边、径向渐变柔光底，去掉按钮阴影；战斗/地图上面板、技能名胶囊、商店卡片均无实时模糊，胶囊阴影给定shadowPath。外观保持毛玻璃+图标风格。未实机测性能，待用户复核。

## v0.21.0/build26候选 · 用户六项反馈修复（2026-11-13）

用户实机反馈六项：①人物自定义不能输入名字→教师表单输入框全部改为UIKit UITextField包装（ClassroomTextField/GlassField，组字中不回写），另加系统弹窗改名兜底；有文本输入焦点时硬件快捷键（1/2/g/a/e/空格）不再拦截。②行囊打不开→canManageInventory改为“未在行进”即可（道路选点暂停后原先永远不可开），打开前自动暂停；新增探索中随时可开的商店按钮（TeacherOperation.shop），非商店地点按目录基础价交易，商店地点保留比例（CampaignSiteRules.tradePrice）；事件/地点编辑仍要求抵达。③胜利弹窗：取消4.5秒自动消失，教师窗口点击转发到公开画面弹窗（收下按钮或卡片外关闭）。④教师后台/绘本/档案/GM/队伍/导入导出与UIKit面板统一毛玻璃底+SF Symbols图标化、少文字，字体改无衬线圆体。⑤战斗技能名飘字改玻璃胶囊+无描边白字；含中文的飘字去描边改柔影（MeadowBattleText）。⑥分队独立行走：MeadowCampaignSave.parkedTravels按队伍停放暂停中的道路游标，切换到别队成员时停放/恢复，存档校验（暂停、同队、不重叠）、回退快照、结算前须无停放；队伍控制台在有队伍在路上时锁定分组/合并，可一键自动命名添加队伍；仪表盘按队伍分组选择成员。新增/修改规则测试：暂停中可交易、任意地点基础价、分队停放往返与存档恢复。只做CI编译，不运行App/模拟器/实机。

## v0.20.0/build25候选 · 视觉重构接入、50存档槽、人物自定义界面、商店界面（2026-11-12）

用户要求把experiment视觉重构分支（claude/meadowjourney-visual-refactor-kh0zpr）的美术接入课堂端，并改进：存档槽加到50、人物自定义与保存界面做成可见、商店做界面且商店与背包物品有图标。工作分支claude/meadowjourney-visual-refactor-kh0zpr（基于feat/teacher-backend-meadow-v0.13）。按docs/integration/experiment-art-sync.md逐文件三方合并，源固定89dcbdf1，基线13cbe2e2；保留教师路由/6学生+P7/自定义外观/镜像回读，未导入特效审核台与该分支P1图集。接入记录docs/integration/experiment-art-sync/2026-11-12-visual-refactor.json。新增workflow visual-refactor-classroom-ipa.yml：提交信息含[ipa]时跑核心测试、设备Release归档并发布预发布直链IPA。只做CI编译，不运行App/模拟器/实机；用户实机验收待反馈，新美术认可null。

## v0.19.0/build24永久交付已核验（2026-11-08）

人物自定义已接入：六发型/四五官/双B衣装，旧档兼容、跨探索/背包/战斗/阴影共用记录。真实编译40335ca5f8c6ba876d59c279f2b05c8a20dec30a、run42480618163，413+6测试零失败，8工具检查；829资源/411编译名/3骨架及CRC/ZIP2.0/arm64/755/Metal通过。源码快照01c222385be32310334b45ae38c0dcfab65d1db1、归档run42481372759，Git bundle独立恢复与全部公开GET通过。直接IPA 78656566字节，SHA256 94aae4eb1b3449ebf4768b665bd251e65a99c8cbc96d1b2a3db302bcf2a881de；正常GIF2700ms/80帧。索引archives/custom-appearance-meadow-v0.19.0-20261108.json。已存archive-assets，回执收尾不递归归档；没有App/模拟器/实机运行，用户设备复核仍待反馈。两只临时发布/触发分支均已清除，无重复构建任务。

## v0.19.0/build24 实际构建核验（2026-11-08）

真实编译`40335ca5f8c6ba876d59c279f2b05c8a20dec30a`、run42480618163 attempt1成功，413规则/后台+6绘本核心零失败（含10新增外观专项），另8工具检查。CRC/经典ZIP2.0/arm64/755/版本/Metal/829来源资源/411编译名称/3骨架JSON通过，二进制不同build23。发型/五官/双B衣装已接入教师人物自定义、人物/行程槽、新行程、P7与导入导出；探索、背包、战斗和影子共用选择，旧档兼容，纯装扮不改数值。源experiment13cbe2e250a74a1a8e5c4a0dd026c866fd2cdfa8，原全局基线保留，逐文件混合来源见docs/integration/experiment-art-sync/2026-11-08-custom-appearance.json。4992实际App组件全身比对零像素差；2700ms/80帧正常GIF与浏览器推进已查。主线程看整身总览/实际GIF中帧，机械穷举不等于逐张目检；无子智能体，无App/模拟器/实机。真实点选、跨场景、电视与性能待用户安装复核。永久存档与公开链接回执随后补记，不提前声称归档已完成。

## 人物自定义接入 · v0.19.0/build24（2026-11-08）

用户“接到人物自定义”授权本轮真实接入：六款发型、四五官、双B衣装，教师管理→档案→人物档案；选择、当前玩家应用、人物/行程槽、新行程、P7及导入导出共用稳定hair/face可选字段，旧档兼容。探索/背包/四武器战斗与影子读取同一选择，纯装扮不改装备属性。固定experiment13cbe2e250a74a1a8e5c4a0dd026c866fd2cdfa8，F1盖耳r4。原175c7dfc全局基线保留，829分文件来源，130新增图像名。头部/身体/近侧前景分开按原drawOrder，换装时才合成所需图集；native弓新rest头只跟一次torso。主线程自行合并/审核，无子智能体，无App/模拟器/实机。10新增专项，全量413核心零失败；实际Release/包检/公开GET和存档结果到达后另补回执，不提前称交付。详见docs/integration/custom-appearance-v0.19.0.md。必须附正常速度全身GIF和直接IPA；后两步：安装反馈复查跨场景人物一致性；教师课堂配置预设。缺独立体型只登记。

## v0.18.0/build23交付核验（2026-11-07）

实际设备Release编译`7b27d32e01582a96f4611538d9db5561663388f9`、run42396956759 attempt1成功，403规则/后台+6绘本核心零失败，14新增Swift专项在内，8工具检查通过。IPA CRC/经典ZIP2.0/arm64/755/版本/Metal/568源资源/281编译名称/3挂载JSON通过，二进制不同build22。行程/历史分类筛选、原ID回退保护、两仓库美术对接协议/模板/只读盘点工具完成；美术基线保持175c7dfc。未运行App/模拟器/实机，真实触摸/键盘/电视/性能由用户复核。源码/IPA/GIF可恢复归档与下载索引：archives/archive-browser-meadow-v0.18.0-20261107.json（回执收尾不递归归档）。

本轮本地GH_TOKEN过期，GitHub连接接口仍有效；已通过连接接口与仅本轮使用的publish-verified-build23工作流完成永久归档，收尾删除该临时工作流，无重复发布任务。命令行写权限未恢复，不输出凭据；后续写入可继续使用已连接接口。

## 当前v0.18.0/build23 · 行程/历史筛选与美术对接（2026-11-07）

用户继续下一步，并要求说明experiment后续人物骨骼/配饰/技能特效/UI等如何接入课堂端。本轮行程搜索/状态/人数/排序，历史分类/涉及对象/关键字/升降序与50条分页；原槽号/记录ID不变，坏档提示与空槽独立，回退会撤回所选记录后全部原操作（包含隐藏项），查询不写档/RNG。14新增Swift与4盘点工具专项，实际Release/包检仍需回执。美术制作/同步agent先读[对接协议](docs/integration/experiment-art-sync.md)，按[变更模板](docs/integration/experiment-art-update-template.json)成套交付与固定SHA接入；只读工具tools/plan_experiment_art_update.py不做apply，禁止整仓/旧Vendor覆盖课堂权限/7人/存档。两仓库镜像协议已建立。本轮只同步流程，没有导入新美术/推进175c7dfc资源基线，experiment仍Build95。正常GIF、直接IPA、可恢复归档和两仓库日志必须完成；不运行App/模拟器/实机，缺图只登记。详见docs/integration/archive-browser-v0.18.0.md。后两步：教师课堂配置预设；有实际源交付后接入首批美术更新。

## v0.17.0/build22交付核验（2026-11-07）

实际设备Release编译`46ae062fbb17663f4b015b9ab847dbd4f67c8289`、run42392999420 attempt1成功，389规则/后台+6绘本核心零失败，21新增专项在内，4工具检查通过。IPA CRC/经典ZIP2.0/arm64/755/版本/Metal/568源资源/281编译名称/3挂载JSON通过，二进制不同build21。人物与行程的单个/批量JSON导出、预览/目标槽/确认导入、原文件备份与中断恢复完成。未运行App/模拟器/实机，真实触摸/键盘/电视/性能由用户复核。源码/IPA/GIF可恢复归档与下载索引：archives/save-transfer-meadow-v0.17.0-20261107.json（回执收尾不递归归档）。

## 当前v0.17.0/build22 · 人物与行程导入导出（2026-11-07）

用户开始下一步，本轮只做上次第一项“存档导入导出”。教师档案窗口右上入口与各槽导出，支持单个/勾选批量JSON、系统文件保存、旧四种JSON兼容、逐项预览/目标槽/覆盖确认。只写所选槽，不切换当前游戏；备份原始目标字节，批量pending日志在中断后先恢复整批再允许读写。后台文件处理/128MiB限制/安全作用域/取消错误可见。21新增专项；实际测试与Release/包检须记回执再交付，未运行App/模拟器/实机。缺美术仍仅登记；正常GIF、直接IPA与可恢复归档继续必须完成。详见docs/integration/save-transfer-v0.17.0.md。后两步：行程与历史分类筛选；教师课堂配置预设。本轮不自动做这两项。

## v0.16.0/build21交付核验（2026-11-07）

实际设备Release编译`a14364ba89c44a76bffebe0e6004a019f860c8cd`、run42390402952 attempt1成功，368规则/后台+6绘本核心零失败，24新增专项在内，4工具检查通过。IPA CRC/经典ZIP2.0/arm64/755/版本/Metal/568源资源/281编译名称/3挂载JSON通过，二进制不同build20。12人物槽、8完整行程槽、恢复列表、私有历史回退和P7老师入口完成。未运行App/模拟器/实机，真实触摸/键盘/电视/性能由用户复核。源码/IPA/GIF可恢复归档与下载索引：archives/player-slots-meadow-v0.16.0-20261107.json（回执收尾不递归归档）。

## 当前v0.16.0/build21 · 人物/行程槽、历史与老师参战（2026-11-07）

用户已授权开始旧后两项，并新增人物名/自定义外观独立存档与地图存档槽。本轮实现12人物槽、8完整行程槽、读档/回退/新行程前Recovery备份及恢复列表、新行程逐人读档、教师私有历史列表/所选记录后回退、P7老师启用入口与7人同引擎流程。人物只改姓名/装扮，不复制数值/装备/进度；旧档兼容，错误槽原文件保留。24新增专项，Linux368+6规则/核心与4Python通过；设备Release/IPA实际结果须补回执，不提前称完成。缺独立体型/发型/脸/染色只标注，复用已认可资源；不运行App/模拟器/实机。必须实际IPA、正常速度GIF与可恢复归档再交付。详见docs/integration/player-slots-v0.16.0.md。旧“老师仅API/历史待办”已由用户本轮授权覆盖。后两步建议人物/行程手动导出导入、长行程与历史分类筛选。

## v0.15.0/build20实际构建核验（2026-11-07）

设备Release编译`92ad2d39e09bd8b289727b3be29544953a4193fa`、run42380512294成功，344规则/后台+6绘本核心零失败（含15项新增）。IPA/Metal/568源资源与挂载数据通过。绘本底部9%七人状态带、教师书页AP/金币发放、游戏/绘本私有GM编辑和最近教师操作撤销已接入；旧两项绘本待办已实现。无App/模拟器/实机运行，实际可读性/键盘/菜单/电视隐私待用户复核。交付及存档索引见archives/book-gm-meadow-v0.15.0-20261107.json（回执收尾不递归归档）。

## 当前v0.15.0/build20 · 绘本状态与发放、玩家GM（2026-11-07）

用户授权完成旧两项绘本待办并添加任意玩家数值/背包GM，覆盖旧历史“只记录不实施”的限制。公开绘本9%高度统一状态带支持7人，仅姓名/HP血条/AP/金币；教师书页固定发放条沿用同一引擎。游戏/绘本均有私有GM入口，可编辑个人资源、基础属性、增伤/技能次数和个人背包；身份/队伍/穿戴/仓库保持，错误保留草稿，最近GM/发放可经教师入口撤销。15新增专项已通过；必须完成实际设备Release IPA、正常离线动图与可恢复存档再交付，不运行App/模拟器/实机。原6学生+独立老师API、同一战斗引擎、一屏操作/30Hz目标/缺美术只标注保持。详见docs/integration/book-gm-v0.15.0.md。建议后两项为教师操作历史列表与按记录回退、老师参战启用与7人完整流程；本轮不实施。

## v0.14.0/build19实际构建核验（2026-11-07）

设备Release编译`99b25d16d0e40ed6ddfe094b91bbfa16945aa8e1`、run42375834060成功，329规则/后台+6绘本核心零失败，12项组队专项在内。IPA/Metal/568源资源与挂载通过；1—6学生、队伍/仓库、教师显式跨队调拨、分队独立移动条和独立主持人p7 API已接入。主持人启用UI仍预留，独立P3—P7外观缺失并复用现有资源。无App/模拟器/实机运行，实际六人布局/点击/性能/电视隐私待用户复核。交付及存档索引见archives/team-module-meadow-v0.14.0-20261107.json（回执收尾不递归归档）。

## 当前v0.14.0/build19 · 六名学生组队与老师独立席位（2026-11-07）

用户要求按桌游组队描述接入，学生上限6，另留老师参战接口。依据需求设计§3.2实现建队/拆分/合并/调整成员/仓库/同队转资源/实时队分；1—6学生设置姓名职业，地图/战斗/行囊动态人数，分队同行与独立距离余额。主持人p7仅教师后台API预留，host不计入学生6名，不开放加入UI。旧双人存档兼容，原一屏操作/原技能卡/固定画布与30Hz目标保持；不运行App/模拟器/实机，必须实际设备Release IPA、正常GIF与可恢复存档后交付。P3—P7独立外观缺失，仅复用现有资源并登记。详见docs/integration/team-module-v0.14.0.md。绘本两项仍为后两步，不在本轮实现。

## v0.13.4/build18实际构建核验（2026-11-07）

设备Release编译`2d6607489fa9f353c108d8b63fa98c616a0942b4`、run42365112217成功，317规则/后台+6绘本核心零失败；IPA/Metal/568源资源与挂载数据通过。教师一屏工具栏、原技能卡点击/悬停命中接入，实际iPad触摸/菜单/电视权限隔离待用户复核；未启动App/模拟器/实机。交付与存档索引见archives/teacher-window-meadow-v0.13.4-20261107.json（发布回执收尾不递归归档）。

## 当前v0.13.4/build18 · 教师游戏窗口一屏操作（2026-11-07）

用户要求教师按钮尽量移入游戏窗口，技能必须合并到画面已有选项。本轮删除后台ScrollView与独立战斗技能网格，以固定管理栏/阶段操作栏/真实画面/单行状态构成一屏；技能点选和悬停经教师命中接口映射原UIView卡片，点角色选目标，工具栏提供道具/目标/暂停/结束行动。公开原技能回调仍禁用、私有工具栏不被捕获。保持960×540/30Hz目标、原相机手势、无App/模拟器/实机运行；正常离线GIF、直接IPA、完整存档与同步experiment日志仍必须完成。详见docs/integration/teacher-window-v0.13.4.md。绘本状态≤10%与教师绘本发AP/金币仍为后两项，本轮未实施。

## v0.13.3/build17实际构建核验（2026-11-07）

设备Release编译`a4a1f901a5b01bd11f3470c1c8a403ebf1616f05`、run42356713660成功，317规则/后台+6绘本核心零失败，IPA/Metal/568源资源与挂载核验通过。教师960×540/30Hz目标，不声称设备稳定30帧；原相机拖动/缩放已接入，实际触摸由用户复核。未启动App/模拟器/实机。最终下载与可恢复存档索引见archives/preview-drag-meadow-v0.13.3-20261107.json（发布回执收尾不递归归档）。

## 当前v0.13.3/build17 · 教师30Hz高分辨率与拖动地图（2026-11-07）

用户要求提高教师预览到30fps、提高分辨率并恢复旧demo拖动。当前改960×540/30Hz目标，分层显示真实地图CGImage和缓存透明公开UIView层，避免主线程每帧重绘地图；战斗UI30Hz、静态HUD按脏更新最高10Hz。沿用原相机panBy/setZoom，增加教师单指/双指/鼠标拖动和捏合，保留点击选路/节点，手势不进入电视。21专项通过，真实触摸/帧率待用户安装，不启动App/模拟器/实机。实现见docs/integration/preview-drag-v0.13.3.md。绘本两项仍未实施，缺图只登记、正常GIF和可恢复存档要求保持。

## v0.13.2/build16构建核验（2026-11-07）

实际设备Release编译81406b3bf1c08e11b9d70defdac90a0297a4cc7a，run42350765946，313规则/后台+6绘本核心测试零失败；IPA/Metal/568源资源与挂载数据核验通过。教师辅助回传640×360/15Hz，电视60Hz目标；未量测设备帧率、CPU/GPU和触摸响应。详见docs/integration/preview-input-v0.13.2-build.json。显示规则GIF沿用v15，不作为性能对比；绘本两项仍未实施。

## 当前v0.13.2/build16 · 教师预览性能与输入返修（2026-11-07）

用户反馈v15交互卡顿/点不动。源码确认主线程30Hz完整栅格化/像素复制及全屏输入遗漏、encounter拦截地图点击。本轮改GPU半分辨率缩小、后台CGImage读取、主线程必要合成15Hz上限；隐藏/绘本/后台/私有弹窗停止回传，界面按变化发布状态，全屏补同一教师手势，怪物预览外可继续点路。电视60Hz仍为目标，不能把理论1/8像素预算称为实机提速8倍。未启动App/模拟器/实机；用户设备响应待复核。详见docs/integration/preview-input-v0.13.2.md。绘本两项仍只记录，禁止此轮顺带实现。

## v0.13.1/build15交付构建已核验（2026-11-07）

实际设备Release编译提交7ffc6b13ab3f58c39ea21f63669e2c46440d6e2f，run42346131666，310规则/后台+6绘本核心测试零失败。包检/568源资源/281编译名称/3份挂载数据/Metal通过；实际电视/断开复验仍待用户。核验见docs/integration/display-mirror-v0.13.1-build.json，存档索引在archives/display-mirror-meadow-v0.13.1-20261107.json（索引随发布回执收尾，不递归存档）。此条不认可未经实机反馈的布局效果，也不启动已记录的绘本两项待办。

## 当前返修 · 电视地图对齐与教师同画面（2026-11-07）

用户实机反馈v0.13/build14地图投电视后地面/树木/阴影错位，断开仍异常；本轮v0.13.1/build15修固定1280×720画布、跨窗口布局/Metal drawable及教师实际游戏画面回传。删除教师简略地图，按钮/编辑表单留在教师端。代码与离线几何验证不能称电视修复已实机复验，须由用户安装后检查。

用户另外要求先记录两项绘本待办：公开人物生命/AP/金币总占画面≤10%；教师在绘本页直接发放AP/金币。见docs/planning/classroom-book-status-backlog.md，本轮不实现。后两步按这两项顺序推进。详见docs/integration/display-mirror-v0.13.1.md。此前无App/模拟器/实机运行、美术缺失只登记、正常GIF及可恢复存档要求保持。

## 当前交付约定 · 教师后台与完整Meadow demo（2026-11-07）

工作分支 `feat/teacher-backend-meadow-v0.13`，当前课堂端v0.13/build14。用户已撤回v0.12简化公开适配：App删除旧PVE/规则实验/旧公开游戏入口；由教师后台控制当前demo，地图生成、节点编辑、资源/发奖/装备/技能操作都留教师端。公开端用当前demo完整Metal地图和正式战斗预览，探索只显示地图、按需只读行囊/怪物预览，禁止权限表单与教师备注。不得恢复旧游戏回退或另开训练引擎。课堂更多成员尚未扩展，当前沿用双人行程。

只做纯规则检查、设备Release归档与离线素材审核，不启动App、模拟器或实机；设备运行/截图由用户负责。每步交付要实际附正常速度GIF和可复制HTTPS动图直链；本轮GIF为离线分区示意/既有资源合成，不称UIKit/设备截图。主线程自己检查修复，缺失美术按用户授权仅登记，不自行补画。后续每步说明后两项安排，并同步experiment的AGENTS/迭代日志。

实现与验证见 `docs/integration/teacher-backend-v0.13.md`、`teacher-backend-v0.13-build.json` 及 `teacher-backend-review-v0.13/`。实际IPA编译提交与下述存档源码快照须分开记录；永续备份仍按以下原规则执行，索引收尾不递归归档。

# 项目协作与逐步存档

## 用户要求

用户于2026-10-12明确要求：“把目前我们做出来的东西都在项目或者资料库里面做一个备份存档，之后每一步都要这样做存档”。

每次实际产生新成果的交付（开发阶段、修复版本、美术/UI设计或接入、重要计划变更）都必须完成一次可恢复存档，并在最终答复提供存档位置。已有用户授权，无须再询问是否存档。索引和上传回执的收尾更新属于同一步，不递归创建“存档的存档”。

## 完成顺序

1. 完成该步已授权工作和相应检查，保留真实测试/构建/设备反馈与限制。
2. 提交源码、资料、设计及证据；记录源码快照提交与IPA实际编译提交，不能混为一谈。
3. 为该步建立唯一Git标签，例如 `archive-stage2-v0.8-20261012`，旧存档与旧标签不得覆盖。
4. 用 `tools/archive_milestone.py` 生成完整源码快照、Git历史包、该步交付文件、清单、SHA256和恢复说明。首次存档包含此前全部现存交付物；后续至少包含该步新增/修正交付，历史交付通过存档索引保留。
5. ZIP/校验/清单保存至本项目私有仓库的**archive-assets专用分支**长期留存；可用时也可放私有GitHub Release。当前连接的Release附件接口返回401，使用专用分支作为已授权备用路线。本地留可下载副本。不要把GitHub Actions的短期产物当作永久备份。
6. 在 `archives/` 记录版本、范围、标签、源码/编译提交、检查、限制、下载地址、大小和校验值，提交并推送索引。
7. 验证ZIP与逐文件校验、Git bundle及恢复出的源码提交；确认远端存档确实存在后再报告完成。

## 范围与约束

- 原需求、原开发步骤保持原样；状态和新安排另记项目资料。
- 源码main仅提交存档索引/清单。大型ZIP在archive-assets孤立分支或私有Release资产中保存；归档工具仅打包源码refs，排除archive-assets，避免Git历史包递归增长。archive-assets不得合并进main，源码标签不得指向二进制分支。
- 只归档本项目追踪文件及明确选定的交付物；排除构建缓存和个人签名材料、账号凭据、配对文件。
- 不声称自动读取或备份教师iPad上的真实课堂资料、游戏进度或SideStore账号；这些需由教师在App中导出后再明确交付。
- 存档/上传失败时如实报告具体状态，保留已生成的本地副本，不把仅有计划或失效链接写成已完成备份。
- 后续提问直接文字交流，不弹问题框。
