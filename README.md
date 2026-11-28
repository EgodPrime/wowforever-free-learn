# FreeLearn — 自由职业学习面板（egod's Free Learn）

魔兽私服（WoW-Forever-Bots）插件：`/efl` 打开面板，**任意职业技能点一下即学**，
再点即遗忘。走 GM 命令通道，**零服务端改动**（不改训练师、不改 DB2、不改 exe）。

## 用法

| 命令 | 作用 |
|---|---|
| `/efl` | 开/关面板（别名：`/freelearn`、`/fl`） |

**布局（v2 框体重构）**

```
[战士][圣骑士][猎人][盗贼][牧师][萨满][法师][术士][德鲁伊][其它职业]
┌── 技能 ──────────────┐   ┌── 专精 ──────────────┐
│ 图标 名称         等级│   │ — 武器 —             │
│  ...  (初始 Lv1 +     │   │  图标 名称        等级 │
│       训练师 Lv1-60)  │   │  ...  天赋授予的法术   │
└──────────────────────┘   └───────────────────────┘
   滚轮滚动; 左键=学习 右键=遗忘; 未学会图标灰色
```

- **左栏 技能**：初始技能（Lv1）+ 训练师可学技能（ReqLevel 1-60），按等级升序
- **右栏 专精**：3 个专精分节（如 武器/狂怒/防护），列出各天赋树授予的法术，
  等级 = 天赋层级近似（10 + 5×(row−1)）
- **交互**：左键 `.learn`，右键 `.unlearn`，点击后 0.5s 刷新灰/彩状态
- 灰色 = 未学会（`SetDesaturated`），彩色 = 已学会；等级绿 = 已学会
- 「其它职业」页 = 其余 8 职业的技能合并（跨职业自由学）

## 机制

- 学习/遗忘 = 聊天直发 `.learn <id>` / `.unlearn <id>`，服务器拦截 `.` 前缀命令执行
- 权限：账号需 `account_access.SecurityLevel >= 3`（Administrator 角色已含
  rbac 417 `.learn` / 429 `.unlearn`），**默认已具备，无需配置**
- 法术名/图标不进数据文件，运行时 `GetSpellInfo()` 获取（本地化自动正确）

## 数据

`FreeLearnData.lua` 自动生成（v2 结构）：

```lua
FreeLearnData = { [class] = { [level] = {spell,...}, ... } }   -- 左栏
FreeLearnSpecs = { [class] = { names={"武器","狂怒","防护"},
                               nodes={{spell, specIdx, level},...} } }  -- 右栏
```

| 栏 | 来源 | 量 |
|---|---|---|
| 左 技能 | `world.trainer_spell` × `creature_template.trainer_class`（ReqLevel>0）+ `world.playercreateinfo_action`（type=0 并集，Lv1） | 1441 + 425 |
| 右 专精 | `Polestar/Talents/Builds.lua`（`forge data talents build`，Forever trait tables） | 467 节点 × 9 职业 |
| 验证 | 控制台 `.lookup spell id` 全量 467 个确认服务器认识 | 见 `.tmp-talent-validate.tsv` |

`hotfixes.specialization_spells` 为空（classic 无现代专精）→ 专精栏改用**天赋树
授予的法术**（Builds.lua 的 node `spec` 列 = 专精分节，`row` 列算等级）。

重新生成：跑 `node .tmp-gen-data.js`（依赖 `.tmp-freelearn-raw.txt` /
`.tmp-starter-raw.txt` / `.tmp-talent-nodes.json` / `.tmp-talent-validate.tsv`）。

## 文件

| 文件 | 说明 |
|---|---|
| `FreeLearn.toc` | Interface 16001 |
| `FreeLearnData.lua` | 左右栏数据（脚本生成，勿手改） |
| `FreeLearn.lua` | 面板逻辑（~470 行） |

安装：复制到 `Interface/AddOns/FreeLearn/`。

## TODO

- [ ] 职业资源转换（战士怒气→法力等，否则跨职业技能学了也放不出）——**用户决定单独处理**
- [ ] 制造/通用技能（trainer_class=0 的 4465 个）未收录，可作「通用」分节

## 已知坑（本客户端 1.60.1.71139）

- `SetBackdrop` 已从普通 Frame 移除 → 必须 `CreateFrame(..., "BackdropTemplate")`
- `CreateFrame` 创建即**默认可见** → `Show()` 不触发 OnShow，初始化须显式调用
- `✕ ＋ ◀ ▶` 等特殊符号**不在游戏字体字形表** → 按钮文字用中文
- 右键会同时触发 `OnMouseDown` 和 `OnClick` → 点击逻辑只挂 `OnClick(btn)` 一处
