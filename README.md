# Trap Toy Dash（機關玩具跑）

一款採用明亮 **陽光手作玩具盒四層色彩分離**、原創 **圓角方塊 × 十二生肖模組玩具（方案 C）** 的 **全 3D 第三人稱障礙競速 × *Orcs Must Die!* 表面吸附陷阱布置** 多人派對遊戲（Godot 4.8 **`Forward+`** / `Mobile` + Blender 4.0.2 + Steamworks / ENet LAN）。

## Windows 快速下載與試玩

```bat
git clone https://github.com/HelloLetsCode/trap-toy-dash.git D:\workspace\trap-toy-dash
```

如果本機已有專案，直接更新即可：

```bat
cd /d D:\workspace\trap-toy-dash
git pull
```

1. 開啟 **Godot 4.8**（Standard 版本即可）。
2. 點擊 `Import`，選擇 `D:\workspace\trap-toy-dash\project.godot`。
3. 首次匯入完成後按 `F5` 直接啟動遊戲（Windows 預設啟用 **`Forward+`** 渲染管線，支援 SSAO、SSIL、柔化 PCF 陰影與微妙 Glow/Bloom）。

> 註：`.gitignore` 已忽略 `.godot/`、`*.import`、`*.uid` 與自動解包的暫存貼圖，後續 `git pull` 不會與本機快取產生衝突。

## 一行修改遊戲名稱（暫定名稱 Trap Toy Dash）

所有標題與介面文字皆集中管理於 [scripts/autoload/loc.gd](scripts/autoload/loc.gd) 頂部：

- `"game.title": "TRAP TOY DASH"`
- `"game.title_sub": "機關玩具跑"`

修改該兩行即可同步更新各介面名稱（並可於設定頁切換 `繁體中文` / `English`；主畫面 3D 擠出立體 Logo 位於 `assets/ui/logo_trap_toy_dash.png`，可透過 `tools/blender/v2_textures_and_icons.py` 重新渲染）。

## 操作方式

### 陷阱部署階段（`PREP`）
| 按鍵 | 功能 |
| :--- | :--- |
| `WASD` + `滑鼠` | 第三人稱高速勘查（移速 `1.8×`）與準心掃描 `2m × 2m` 表面插槽 |
| `滑鼠左鍵` | 放置全息藍圖陷阱至高亮地板／牆面／頂樑插槽 |
| `R` / `滑鼠滾輪` | 依表面法線精準旋轉 `90°` |
| `Q` / `Tab` | 切換機關（支援地板／牆面／懸掛分頁） |
| `1` / `2` / `3` | 快速傳送至賽道前／中／後區段 |
| `Esc` | 釋放游標並開啟暫停選單 |

### 競速階段（`RACE`）
| 按鍵 | 功能 |
| :--- | :--- |
| `WASD` + `滑鼠` | 第三人稱奔跑與鏡頭旋轉 |
| `Space` | 跳躍（支援非對稱重力、長按／短按可變跳高、土狼時間與跳躍緩衝） |
| `Shift` / `滑鼠右鍵` | 飛撲衝刺（空中接肚皮滑行與揚塵特效） |
| `E` | 推擠干擾（將鄰近對手推入陷阱或懸崖可獲助攻分） |
| `Esc` | 釋放游標並開啟暫停選單 |

## 本機雙開 LAN 與 Steamworks 連線測試

### ENet 區域網路（無需 Steam 即可測試）
1. 在 Godot 啟動兩個遊戲視窗（或匯出執行檔雙開）。
2. 視窗 A：點擊 `多人連線` -> 選擇 `ENet 區域網路` -> `建立房間`（預設埠口 `27680`）。
3. 視窗 B：點擊 `多人連線` -> 選擇自動掃描到的房間，或手動輸入 `127.0.0.1` / `27680` -> `加入房間`。
4. 視窗 A 於大廳點擊 `開始比賽`。

### Steam AppID 480（Spacewar）測試
- 安裝 `GodotSteam` GDExtension 後，於專案根目錄建立 `steam_appid.txt`（內容為 `480`，已由 `.gitignore` 忽略），登入 Steam 用戶端即可透過 `Steam 好友大廳` 建房與 P2P 連線；未安裝時自動降級為離線／ENet 模式。

## V2 全面升級亮點（畫質、手感與非 AI 感 UI）

- **軟膠玩具渲染與 Cycles 頂點 AO 烘焙**：
  - `project.godot` 預設升級為 **`Forward+`**（Windows 自動享有 SSAO、SSIL、柔化陰影與微妙 Glow/Bloom；Linux 無 GPU 環境則支援 `--rendering-method gl_compatibility` 降級）。
  - 全部 **35 件 `.glb` 模型** 由 Blender 4.0.2 重新雕塑並烘焙非均勻 Cycles 頂點 AO（`COLOR_0`），搭配跨管線相容的軟膠著色器 [shaders/fall_toy_vinyl.gdshader](shaders/fall_toy_vinyl.gdshader)（柔化粉藍暗部 `#ADCEF9` 與奶油色邊緣光澤）。
  - 新增 **3 張 512×512 無縫抱枕地磚貼圖**（`tile_ivory_albedo.png`、`tile_slate_albedo.png`、`tile_normal.png`）、體素重構平滑棉花糖雲朵、附迷你玩具樹的浮島，以及 **熱氣球** 與 **旋轉風車塔**。
- **Fall Guys 級角色手感與物理反饋**：
  - **非對稱跳躍重力**（上升 `1.0×`／滯空頂點 `0.52×`／下落 `1.55×`）與可變跳高鬆手截斷（`×0.62`）。
  - **二階阻尼彈簧擠壓拉伸**（`k=180, d=14`）、空中飛撲接肚皮滑行（`0.28s`＋揚塵）、柔韌彈性碰撞推擠、頭部轉向點頭晃動、身體搖擺壓彎。
  - **擊飛翻滾與衝擊反饋**：受擊後前後空翻旋轉、離線 `40ms` 頓幀（Hitstop）、塵土與衝擊環特效、每個動態機關 `0.45s` 獨立受擊冷卻、彈簧追尾鏡頭落地微沉與衝刺動態 FOV（`62° → 72°`）。
- **實體 3D 頒獎台與 3D 渲染 UI 圖示**：
  - 結算畫面改為 **開放式即時 3D 頒獎台**（`victory_podium_3d.glb`＋前 3 名慶祝舞蹈＋96 片 `MultiMeshInstance3D` 翻滾彩紙），底部僅保留輕量冰白霧面積分與獎項托盤。
  - 移除所有手繪簡陋圖示，改由 Blender Cycles 渲染 **3D 擠出立體 Logo**（`logo_trap_toy_dash.png`）與 **16 張高光透明 3D PNG 圖示**（6 座陷阱、4 大獎盃獎項、6 款生肖頭像）。
- **原創方案 C 模組角色與三局盃賽核心**：
  - 保留單一共用圓角方塊骨架＋6 大換裝插槽、賽道 1《雲霄彩虹衝刺 / Sky Dash》（183 個 `2m × 2m` 表面吸附插槽）、6 座 *Orcs Must Die!* 表面吸附陷阱、三局持續累積異變賽制、開源 `GenSenRounded2TW-H` / `B` 重磅圓體與 `zh_TW` / `en` 雙語架構。
- **品質驗證**：`tools/test_logic.gd` 通過 **874 項斷言**；`qa-experience-verifier` 完成 V2 **14 畫面全量審查與修復（0 P0 / 0 P1）**，零系統 Emoji、零粵語口語殘留。

## 常用驗證指令

```bash
# 執行核心邏輯、語系衛生與 ENet 迴圈測試
godot4 --headless --path . --rendering-method gl_compatibility --script res://tools/test_logic.gd

# 重新擷取 14 張 QA 截圖（無 Vulkan 的 Linux VM 請加 gl_compatibility）
xvfb-run -a -s "-screen 0 1280x720x24" godot4 --path . --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tools/capture_qa.gd

# 由 Blender 重新生成全部 35 件 GLB 資產、地磚貼圖與 3D UI 圖示／Logo
blender --background --python tools/blender/generate_trap_toy_assets.py
blender --background --python tools/blender/v2_textures_and_icons.py
```
