# CHAOS RECYCLERS／亂鬥回收站 — V6 核心玩法驗證版

> 「把怪物當成武器，把戰場當成遊樂場。」
> 本版**不是完整遊戲**。目的只有一個：在相同條件下比較三種戰鬥循環，找出哪一種讓玩家想一直玩。

**線上試玩（Web 版，桌機瀏覽器）：https://yen2147.github.io/chaos-recyclers-v6/**　（Web 版中文目前顯示為方框，見 KNOWN_ISSUES #1）

- 引擎：Godot **4.7.2 stable**（Compatibility 渲染器，兼顧 PC / 手機 / Web）
- 平台：PC 可玩（macOS 已實測；Windows 已匯出未實測）；Web 測試版可玩（中文字型問題見 KNOWN_ISSUES）；Android / iOS 只有觸控架構，**尚未匯出、尚未真機測試**

## 1. 直接玩（不需要 Godot）

| 平台 | 檔案 | 狀態 |
|---|---|---|
| macOS（Apple Silicon / Intel） | `builds/macos/ChaosRecyclersV6.zip` → 解壓 → 開 `CHAOS RECYCLERS V6.app` | 已實測可啟動 |
| Windows x64 | `builds/windows/ChaosRecyclersV6.exe` | 已匯出，**未在 Windows 上實測** |
| Web | `builds/web/` 需用本機伺服器開啟（見下） | 已實測可玩；中文顯示為方框 |

macOS 首次開啟若被 Gatekeeper 擋下（未經 Apple 公證）：在 Finder 對 app 按右鍵 → 打開。

Web 測試：
```bash
cd builds/web && python3 -m http.server 8765
```
然後開 http://127.0.0.1:8765/

## 2. 用 Godot 開專案

1. 安裝 Godot 4.7.x（`brew install --cask godot` 或官網）。
2. Godot 專案管理器 → 匯入 → 選本資料夾的 `project.godot`。
3. 按 F5 執行。或命令列：
```bash
godot --path .
```
直接進入某原型（跳過選單）：
```bash
godot --path . -- --proto=B
```

## 3. 遊戲流程

開始畫面 → 選原型 A / B / C（滑鼠點卡片或鍵盤 1/2/3）→ 戰場 → 四波固定敵人 → 結果畫面 →
**再來一次（R）／換原型（1/2/3）／主選單**。戰鬥中 Esc 暫停（可重開、換原型、設定）。

三個原型使用**完全相同**的戰場、敵人種類、數量、出生順序、HP 基準（100）、移動速度基準（6.5）與時間上限（4 分鐘）。

## 4. 操作

通用（PC）：**WASD** 移動 · **滑鼠** 瞄準 · **左鍵** 攻擊（連段）· **空白鍵** 衝刺／閃避（無敵幀）· **Esc** 暫停 · **R** 立即重來

| 原型 | 核心操作 |
|---|---|
| **A 磁暴拾荒者** | 右鍵/E 抓取（輕、中型敵人、油桶、箱子、自爆兵）→ 左鍵或右鍵 **直線投擲**；Q **砸地**（範圍暈眩）。重裝兵抓不起來（會顯示「太重了」），但被丟中會失衡。 |
| **B 爆破狂人** | 右鍵/E 丟炸彈到游標位置（最多 3 顆，逐顆回充）；Q **一次引爆**；F **黏著炸彈**（黏在敵人身上 1.5 秒後自爆）。普攻可以把自己的炸彈踢出去。自己的爆炸會傷到自己（40%）。 |
| **C 幻影刺客** | 右鍵/E **幻影步**：朝瞄準方向瞬移 6 m，穿越路徑上的敵人造成傷害並留下印記；攻擊有印記的敵人會「印記爆發」（額外傷害＋縮短冷卻）。在敵人攻擊命中瞬間閃避＝**完美閃避**（慢動作、強化攻擊、幻影步冷卻重置）。連擊數越高傷害越高（被打就歸零）。 |

手把：左搖桿移動、右搖桿瞄準、X 攻擊、A 閃避、RB 能力1、LB 能力2、Y 能力3。
按鍵可在「設定 → 按鍵配置」重新綁定（存於使用者設定檔）。

觸控：設定 → 觸控介面「開」（手機上「自動」即開啟）。左半螢幕拖曳＝虛擬搖桿；右側大「攻擊」鈕＋該原型需要的能力鈕。

## 5. 執行測試

```bash
tools/run_tests.sh unit        # 自動化測試（約 30 秒，100 項檢查）
tools/run_tests.sh soak 6      # AI 輔助壓力測試：機器人每個原型玩 6 局（約 3–4 分鐘）
tools/run_tests.sh all 6       # 兩者
```
結果：`tests/results/unit_test_output.txt`、`tests/results/soak_results.json`。

畫面巡覽截圖（會開視窗，機器人自動遊玩並截圖到 `tests/results/shots/`）：
```bash
godot --path . --resolution 1280x720 res://tests/shot_tour.tscn
godot --path . --resolution 1200x540 res://tests/shot_tour.tscn -- --touch --tag=phone
```

重新產生音效（全部程式合成，無外部素材）：`python3 tools/gen_sfx.py`
重新匯出：`godot --headless --path . --export-release "macOS"`（或 `"Web"`、`"Windows Desktop"`）

## 6. 真人測試

照 `docs/PLAYTEST_FORM.md` 執行。每場結果自動存成 JSON（主選單底部會顯示資料夾；macOS 為
`~/Library/Application Support/Godot/app_userdata/CHAOS RECYCLERS V6/playtest_logs/`），
內含測試者代號、原型、結果、致命原因、各種擊倒來源、能力使用次數、第一次移動/攻擊/用能力的秒數、結束後選擇（重來/換原型/回選單）、選填的 1–5 好玩分數。

## 7. 文件

| 文件 | 內容 |
|---|---|
| `DEVELOPMENT_LOG.md` | 各階段完成內容、問題、修正 |
| `DESIGN_DECISIONS.md` | 核心設計決策、替代方案與否決理由 |
| `TEST_REPORT.md` | 自動測試、AI 輔助測試、畫面檢查、真人測試（尚未進行） |
| `KNOWN_ISSUES.md` | 已知問題、重現方式、狀態 |
| `NEXT_PHASE_RECOMMENDATION.md` | 下一階段建議 |
| `docs/PLAYTEST_FORM.md` | 真人測試表 |
| `docs/ASSETS.md` | 素材來源與臨時素材標記 |
| `CHANGELOG.md` | 版本紀錄 |

## 8. 專案結構

```text
CHAOS_RECYCLERS_V6/
├── project.godot / export_presets.cfg
├── scenes/core/main.tscn        # 唯一入口場景（其餘物件由程式組裝，方便測試與快速迭代）
├── scripts/
│   ├── core/        main（流程/選單/紀錄）、session（一場測試）、actor（共用角色基底）
│   ├── arena/       arena_builder（共用戰場）、iso_camera、hazard_grate（電網）
│   ├── combat/      combat（爆炸/範圍）、fx（特效）、telegraph（攻擊預警）、projectile
│   ├── characters/  player_base、proto_magnet(A)、proto_demo(B)、proto_phantom(C)、bomb
│   ├── enemies/     enemy_base、chaser、ranged、heavy、bomber
│   ├── interactables/ barrel（爆炸桶）、crate（可移動箱）
│   ├── systems/     events、settings（含按鍵綁定）、game_input（統一輸入）、sfx、feel、mat、shapes
│   └── ui/          hud、touch_controls、ui_kit
├── assets/audio/sfx/   程式合成音效    assets/ui/NotoSansTC.ttf（OFL 字型）
├── tests/           test_runner、bot_soak、bot_brain、shot_tour、results/
├── tools/           run_tests.sh、gen_sfx.py
├── docs/            PLAYTEST_FORM.md、ASSETS.md
└── builds/          匯出檔（不進版控）
```
