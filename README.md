# FreeLearn — 自由职业学习面板（egod's Free Learn）

魔兽私服（WoW-Forever-Bots）插件：`/efl` 打开面板，**任意职业技能点一下即学**，
再点即遗忘。走 GM 命令通道，**零服务端改动**（不改训练师、不改 DB2、不改 exe）。

## 用法

| 命令 | 作用 |
|---|---|
| `/efl` | 开/关面板（别名：`/freelearn`、`/fl`） |

**布局（v3：种族技能分离 + 专精分节页签）**

```
[战士][圣骑][猎][盗][牧][萨][法][术][德][其它][种族技能]
┌── 技能（当前页）──────┐  ┌── 专精 ──[武器][狂怒][防护]──┐
│ 图标 名称         等级│  │ 图标 名称                等级│
│   16行/栏, 滚轮滚动     │  │  按页签切换, 不再拉通显示     │
└──────────────────────┘  └────────────────────────────┘
  左键=学习 · 右键=遗忘 · 未学会图标灰色
```

- **职业技能页**（9 职业页签）：训练师技能（ReqLevel 1-60）+ 单职业初始技(Lv1)，
  **种族技能已从职业页剥离**（v3 修复的 bug）
- **种族技能页**（「种族技能」页签）：按种族分节的种族/通用技能
  （攻击/投掷/影遁/战争践踏/石像形态/感知…），右栏隐藏、左栏全宽
- **专精分节页签**：右栏表头内 3 个页签（如 武器/狂怒/防护）点击切换，
  不再纵向拉通所有专精
- **交互**：左键 `.learn`，右键 `.unlearn`，点击后 0.5s 刷新灰/彩状态
- 灰色 = 未学会（`SetDesaturated`），彩色 = 已学会；等级绿 = 已学会

## 分类规则（v3 核心）

`world.playercreateinfo_action` 是 `(种族,职业) → 初始动作栏`，按职业并集时会把
**种族技能混进职业技能页**。判定：

| 类别 | 特征 | 归属 |
|---|---|---|
| 职业技能 | 训练师表有（1441）或仅出现在**一个**职业的 createinfo | 该职业页 Lv1-60 |
| 种族/通用技能 | 出现在 **>1 个职业**的 createinfo（50 个：6603 攻击、20580 影遁…） | 种族技能页 |
| 服务端缺失 | `.lookup spell id` 返回 No spells found（现代分叉 ID） | **剔除**（点了必失败） |
| 引导垃圾技 | NPE 对话确认技「我知道了！」（1259812/813/817/821/823，侏儒各职业初始栏） | **黑名单剔除**（非技能） |

全量 `.lookup` 验证：trainer 1419/1441、starter 228 通过、racial 184 通过、
talents 465/467 —— 所有进面板的法术服务器都认。

## 机制

- 学习/遗忘 = 聊天直发 `.learn <id>` / `.unlearn <id>`，服务器拦截 `.` 前缀命令执行
- 权限：账号 `SecurityLevel >= 3`（rbac 417/429），**默认已具备，无需配置**
- 法术名/图标不进数据文件，运行时 `GetSpellInfo()` 获取

## 数据

`FreeLearnData.lua` 自动生成（v3 结构）：

```lua
FreeLearnData    = { [class] = { [level] = {spell,...} } }        -- 职业技能页
FreeLearnRacial  = { {race=N, spells={spell,...}}, ... }          -- 种族技能页
FreeLearnRaceNames = { [raceId] = "中文名" }                       -- 种族分节标题
FreeLearnSpecs   = { [class] = { names={3 专精名}, nodes={{spell,specIdx,lv}} } }
```

| 栏 | 来源 | 量 |
|---|---|---|
| 职业技能 | `world.trainer_spell` × `trainer_class` + 单职业 `playercreateinfo_action` | 1,446（trainer 1419 + starter 合并） |
| 种族技能 | `playercreateinfo_action` 跨职业法术按 race 归组 | 36 条 / 11 有种族技的种族 |
| 专精 | `Polestar/Talents/Builds.lua`（Forever trait tables） | 465 nodes / 9 职业 × 3 专精 |
| 验证 | 控制台 `.lookup spell id` = 服务端存在性判据 | 全量 |

重新生成：`node .tmp-gen-data.js`（输入 `.tmp-*.txt/tsv/json`，含验证结果）。

## 文件

| 文件 | 说明 |
|---|---|
| `FreeLearn.toc` | Interface 16001 |
| `FreeLearnData.lua` | 三块数据（脚本生成，勿手改） |
| `FreeLearn.lua` | 面板逻辑（~470 行） |

安装：复制到 `Interface/AddOns/FreeLearn/`。

## TODO

- [ ] 职业资源转换（战士怒气→法力等，跨职业技能的施放前提）——**用户决定单独处理**
- [ ] 制造/通用技能（trainer_class=0）未收录，可作「通用」分节
- [ ] 种族名 35/36/37/52/70/84/85 等现代种族缺中文名（ChrRaces.db2 行数据变长未解，
      fallback 显示「种族NN」）；24 个经典/常用种族名已内置

## 已知坑（本客户端 1.60.1.71139）

- `SetBackdrop` 已从普通 Frame 移除 → 必须 `CreateFrame(..., "BackdropTemplate")`
- `CreateFrame` 创建即**默认可见** → `Show()` 不触发 OnShow，初始化须显式调用
- `✕ ＋ ◀ ▍` 等特殊符号**不在游戏字体字形表** → 按钮文字用中文
- 右键不触发 `OnClick`（默认只注册左键）→ 需 `RegisterForClicks("LeftButtonUp","RightButtonUp")`
- 控制台 `.learn` 未注册（仅游戏内可用），`.lookup spell id` 可用作**服务端存在性判据**
- `playercreateinfo` 引用现代分叉法术 ID（56641/59547 等本服务端没有）→ 必须过滤
