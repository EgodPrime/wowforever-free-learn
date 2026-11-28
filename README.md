# FreeLearn — 自由学习面板（egod's Free Learn）

魔兽私服（WoW-Forever-Bots）插件：`/efl` 打开面板，**任意职业技能点一下即学**，
再点即遗忘。走 GM 命令通道，**零服务端改动**（不改训练师、不改 DB2、不改 exe）。

## 用法

| 命令 | 作用 |
|---|---|
| `/efl` | 开/关面板（别名：`/freelearn`、`/fl`） |

- 顶部 10 个页签：9 个职业 + 「其它职业」（跨职业合并页），默认打开自己的职业
- 每行按**原版等级需求**排序：图标 | 名称 | 等级 | 状态 | 学习/遗忘按钮
- 点击行 = 学习；点击右侧按钮 = 学习或遗忘
- 底部「上一页 / 下一页」翻页

## 机制

- 学习/遗忘 = 聊天直发 `.learn <id>` / `.unlearn <id>`，服务器拦截 `.` 前缀命令执行
- 权限：账号需 `account_access.SecurityLevel >= 3`（Administrator 角色已含
  rbac 417 `.learn` / 429 `.unlearn`），**默认已具备，无需配置**
- 法术名/图标不进数据文件，运行时 `GetSpellInfo()` 获取（本地化自动正确）

## 数据

`FreeLearnData.lua`：**1441 个职业技能**，格式 `职业 -> 等级 -> {法术ID}`

来源（生成于 2026-11-28）：

```sql
SELECT DISTINCT ts.SpellId, c.trainer_class, ts.ReqLevel
FROM creature_template c
JOIN creature_trainer ct ON ct.CreatureID = c.entry
JOIN trainer_spell ts ON ts.TrainerID = ct.TrainerID
WHERE c.npcflag & 16 AND c.trainer_class BETWEEN 1 AND 12
ORDER BY c.trainer_class, ts.ReqLevel, ts.SpellId;
-- 过滤 ReqLevel>0; trainer_class: 1战 2骑 3猎 4盗 5牧 7萨 8法 9术 11德
```

各职业：战士101 / 圣骑153 / 猎人170 / 盗贼114 / 牧师210 / 萨满168 / 法师192 /
术士147 / 德鲁伊186。

## 文件

| 文件 | 说明 |
|---|---|
| `FreeLearn.toc` | Interface 16001 |
| `FreeLearnData.lua` | 职业技能目录（脚本生成，勿手改） |
| `FreeLearn.lua` | 面板逻辑（~380 行） |

安装：复制到 `Interface/AddOns/FreeLearn/`。

## TODO

- [ ] 职业资源转换（战士怒气→法力等，否则跨职业技能学了也放不出）
- [ ] 专精分组页签（经典数据无专精表，需自行归类）
- [ ] 制造/通用技能（trainer_class=0 的 4465 个）未收录，可作「通用」页

## 已知坑（本客户端 1.60.1.71139）

- `SetBackdrop` 已从普通 Frame 移除 → 必须 `CreateFrame(..., "BackdropTemplate")`
- `CreateFrame` 创建即**默认可见** → `Show()` 不触发 OnShow，初始化须显式调用
- `✕ ＋ ◀ ▶` 等特殊符号**不在游戏字体字形表** → 按钮文字用中文
