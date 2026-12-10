# 素材來源與授權

本版**沒有使用任何外部或來源不明的素材**。所有內容都在本專案內產生。全部為「臨時素材」，正式美術/音效階段需替換。

| 類別 | 來源 | 授權 | 臨時？ |
|---|---|---|---|
| 角色、敵人、物件、戰場模型 | 程式以 Godot 內建基本網格（Box/Sphere/Cylinder/Capsule/Torus）組裝（`scripts/systems/shapes.gd` 及各角色 `_build_visual`） | 專案自有 | ✅ 臨時 |
| 材質 / 描邊 | `scripts/systems/mat.gd`（StandardMaterial3D + 反向外殼描邊） | 專案自有 | ✅ 臨時 |
| 特效（粒子、預警、閃光） | `scripts/combat/fx.gd`、`telegraph.gd`（CPUParticles3D、程式網格） | 專案自有 | ✅ 臨時 |
| 音效（26 個 .wav） | `tools/gen_sfx.py` 以正弦/方波/雜訊合成 | 專案自有 | ✅ 臨時 |
| 圖示 `icon.svg` | 手寫 SVG | 專案自有 | ✅ 臨時 |
| 字型 | Noto Sans TC 可變字型 v2.004（`assets/ui/NotoSansTC.ttf`，Adobe／Google），授權全文 `assets/ui/NotoSansTC-OFL.txt`；檔案取自本機既有的同一字型檔，未從網路下載 | SIL OFL 1.1（可隨遊戲散布） | — |
| 引擎 | Godot 4.7.2（MIT） | MIT | — |
