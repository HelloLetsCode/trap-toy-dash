# Trap Toy Dash（機關玩具跑）

一款採用明亮 **陽光手作玩具盒四層色彩分離**、原創 **圓角方塊 × 十二生肖模組玩具（方案 C）** 的 **全 3D 第三人稱障礙競速 × *Orcs Must Die!* 表面吸附陷阱布置** 多人派對遊戲（Godot 4.8 `GL Compatibility` + Blender 4.0.2 + Steamworks / ENet LAN）。

## Windows 快速下載與試玩

```bat
git clone https://github.com/HelloLetsCode/trap-toy-dash.git D:\workspace\trap-toy-dash
```

1. 開啟 **Godot 4.8**（Standard 版本即可）。
2. 點擊 `Import`，選擇 `D:\workspace\trap-toy-dash\project.godot`。
3. 首次匯入完成後按 `F5` 直接啟動遊戲。

> 註：`.gitignore` 已忽略 `.godot/`、`*.import` 與 `*.uid`，後續 `git pull` 不會與本機快取產生衝突。

## 一行修改遊戲名稱（暫定名稱 Trap Toy Dash）

所有標題與介面文字皆集中管理於 [scripts/autoload/loc.gd](scripts/autoload/loc.gd) 頂部：

- `"game.title": "TRAP TOY DASH"`
- `"game.title_sub": "機關玩具跑"`

修改該兩行即可同步更新主畫面 Logo 與各介面名稱（並可於設定頁切換 `繁體中文` / `English`）。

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
| `Space` | 跳躍（支援土狼時間與跳躍緩衝） |
| `Shift` / `滑鼠右鍵` | 飛撲衝刺 |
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

## Milestone 1 MVP 已實裝特色

- **原創方案 C 模組角色骨架**：單一圓角方塊軟膠基礎骨架（圓潤球形連指手掌，無 *Fall Guys* 膠囊豆身或樂高 C 爪／凸粒），預留 `head`、`face`、`torso`、`back`、`ko_fx`、`emote` 六大換裝插槽；內建 6 款生肖頭飾、6 款專屬尾翼與 1 款旋轉黃銅發條背飾。
- **賽道 1《雲霄彩虹衝刺 / Sky Dash》**：全長約 `140m`，內建 5 組明亮動態機關（雙臂旋轉橫桿、雙層黃色翹翹板、滑動推進閘門、彈力圓柱林、終點皇冠跳台）、**183 個 `2m × 2m` 表面吸附插槽**（地板 125 / 牆面 46 / 懸掛 12）與保留暢通車道驗證。
- **6 座核心 *Orcs Must Die!* 表面吸附陷阱**：
  - 地板：`彈射翻板`、`極速滑冰墊`、`失控加速帶`
  - 牆面：`拳套推擠牆`、`橫向強風渦輪`
  - 懸掛：`擺盪巨錘`
- **三局持續累積盃賽**：陷阱跨第 1–3 局保留疊加、第 3 局套用動態賽道異變與 **2× 分數**、`1.5s` 檢查點極速重生（零軟鎖）、即時擊倒分（`+15` 直接 / `+25` 連擊 / `+10` 推擠助攻 / `-5` 自坑）、2–3 人動態收窄跑道與雙倍陷阱配額、落後 ≥ 70 分補償 +1 陷阱。
- **去 AI 感玩具盒 UI**：採用開源 SIL OFL `GenSenRounded2TW-H` / `B` 重磅圓體、無背板開放式浮空 Logo、厚實 3D 按壓按鈕、明亮雲白 `260px` 右欄精準對齊視窗，全介面支援 `zh_TW` / `en` 即時切換。
- **品質驗證**：`tools/test_logic.gd` 通過 **874 項斷言**；`qa-experience-verifier` 完成 **14 畫面全量審查與修復（0 P0 / 0 P1）**。

## 常用驗證指令

```bash
# 執行核心邏輯、語系衛生與 ENet 迴圈測試
godot4 --headless --path . --script res://tools/test_logic.gd

# 重新擷取 14 張 OpenGL3 QA 截圖
xvfb-run -a -s "-screen 0 1280x720x24" godot4 --path . --rendering-driver opengl3 --script res://tools/capture_qa.gd

# 由 Blender 重新生成全部 32 件 GLB 資產
blender --background --python tools/blender/generate_trap_toy_assets.py
```
