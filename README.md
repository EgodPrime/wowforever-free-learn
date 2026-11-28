# FreeLearn — 自由职业学习面板（egod's Free Learn）

魔兽私服（WoW-Forever-Bots）插件：`/efl` 打开面板，**任意职业技能点一下即学**，
再点即遗忘。走 GM 命令通道，**零服务端改动**（不改训练师、不改 DB2、不改 exe）。

## 用法

| 命令 | 作用 |
|---|---|
| `/efl` | 开/关面板（别名：`/freelearn`、`/fl`） |

**布局（v0.4.0：技能链合并 + rank 升降级）**

```
[战士][圣骑][猎][盗][牧][萨][法][术][德][种族技能]
┌── 技能（当前页）──────┐  ┌── 专精 ──[武器][狂怒][防护]──┐
│ 图标 名称         5/6 │  │ 图标 名称                等级│
│  同技能链合并为一行    │  │  按页签切换, 不再拉通显示     │
│  16行/栏, 滚轮滚动    │  └────────────────────────────┘
└──────────────────────┘
  左键=学下一rank · 右键=遗忘当前rank · 未学会图标灰色
```

- **职业技能页**（9 职业页签）：训练师技能（ReqLevel 1-60）+ 单职业初始技(Lv1)，
  **种族技能已从职业页剥离**（v3 修复的 bug）
- **种族技能页**（「种族技能」页签）：种族/通用技能**去重拉通展示，不分种族**
  （攻击/投掷/影遁/战争践踏/石像形态/感知…共 20 个，避免各族重复）
- **专精分节页签**：右栏表头内 3 个页签（如 武器/狂怒/防护）点击切换，
  不再纵向拉通所有专精
- **技能链合并**（经典 rank 多行 → 一行）：同职业同名训练师技能归链，行尾显示
  **`已学/总级`**（绿，如 `5/6`）；未学链显示首 rank 需求等级（超等级红）。
  左键 `.learn` **下一 rank**（等级闸按下一 rank 算），右键 `.unlearn` **当前最高
  已学 rank**；满级点左键提示已满级。
- **专精页 = 单级 `.learn` 模拟加点**（v0.4.4 定稿，天赋点系统下线）：每个点位
  一行，行尾 **`a/b`**（`a`=已学 0/1，`b`=等级解锁 0/1）：`1/1` 绿=已学、
  `0/1` 黄=可学、`0/0` 红=等级不够；左键 `.learn`、右键 `.unlearn`；解锁等级
  = 节点行位 `10+5*(row-1)`。**为何不搞多级 rank**（取证实录）：服务端
  `Talent.db2` 的 `SpellRank2..9` 列虽解析得出连续 Spell ID（如致命守护
  `19552,19553..19556`），但这些 ID 在服务器 **SpellName 不存在**（`.lookup` 实测
  MISSING，服务器回 `spell id does not exist`）——多级效果只存在于原生
  `character_trait_entry` trait 系统（仅本职业 config，登录校验）。跨职业/本职业
  统一单级。
  **下线原因**（双坑实录）：① 服务器 `character_trait_config` 每角色只有本职业
  1 个 config（绑 `chrSpecializationId`，登录 `talent_login` 校验不符即 reset），
  客户端拿不到异职业树 → `PurchaseRank` 对异职业报「无法加点 false」；
  ② 单点退点用 `C_Traits.TryRefundToNode` 曾**把整树清空**（其语义是「退到该节点
  为止（含下游连片）」而非级联退自身）——`TryRefundToNode`/`clearEdges=true`
  **永不再用**。真天赋点若将来要支持，需改服务器 exe 建多 config，不走客户端野路。
- **交互**：点击后**持续刷新 2.4s**（每 0.3s 一次，最多 8 次）等服务器回包，
  修「学了之后仍灰」；`SPELLS_CHANGED` 事件也触发刷新。
- 灰色 = 未学会（`SetDesaturated`），彩色 = 已学会（`C_SpellBook.IsSpellKnown` 判定）

## 分类规则（v3 核心）

`world.playercreateinfo_action` 是 `(种族,职业) → 初始动作栏`，按职业并集时会把
**种族技能混进职业技能页**。判定：

| 类别 | 特征 | 归属 |
|---|---|---|
| 职业技能 | 训练师表有（1441）或仅出现在**一个**职业的 createinfo | 该职业页 Lv1-60 |
| 种族/通用技能 | 出现在 **>1 个职业**的 createinfo（50 个：6603 攻击、20580 影遁…） | 种族技能页 |
| 服务端缺失 | `.lookup spell id` 返回 No spells found（现代分叉 ID） | **剔除**（点了必失败） |
| 专精已在右栏 | 法术同时是天赋节点（spec 技能） | 左栏**剔除**（否则左右两处重复） |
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
FreeLearnRacial  = {spell,...}                                -- 种族技能页(去重拉通)
FreeLearnRaceNames = {}                                       -- 不再分种族, 空表兼容
FreeLearnChains  = { [class] = { {sp,lv, sp,lv, ...}, ... } }  -- 同名技能链(按lv升序)
FreeLearnSpecs   = { [class] = { names={3 专精名}, nodes={{spell,specIdx,lv,nodeID,entryID,maxRank}} } }
```

| 栏 | 来源 | 量 |
|---|---|---|
| 职业技能 | `world.trainer_spell` × `trainer_class` + 单职业 `playercreateinfo_action` | 1,440（其中 275 组链合并 1268 行 → 447 行） |
| 种族技能 | `playercreateinfo_action` 跨职业法术**去重**拉通 | 20 个（原 184 条目去重后） |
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

## 已知坑（本客户端 1.60.1.71139）

- `SetBackdrop` 已从普通 Frame 移除 → 必须 `CreateFrame(..., "BackdropTemplate")`
- `CreateFrame` 创建即**默认可见** → `Show()` 不触发 OnShow，初始化须显式调用
- `✕ ＋ ◀ ▍` 等特殊符号**不在游戏字体字形表** → 按钮文字用中文
- 右键不触发 `OnClick`（默认只注册左键）→ 需 `RegisterForClicks("LeftButtonUp","RightButtonUp")`
- 控制台 `.learn` 未注册（仅游戏内可用），`.lookup spell id` 可用作**服务端存在性判据**
- `playercreateinfo` 引用现代分叉法术 ID（56641/59547 等本服务端没有）→ 必须过滤
