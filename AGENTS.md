# AGENTS.md — 本仓库的协作规则

## Git 规则（必须遵守）

**不要自动 commit 和 push。**

- 完成改动后**停在工作区**（staged 或 unstaged 都可以），把改动内容和建议的提交
  信息汇报给用户，**由用户决定**何时 commit / push。
- 除非用户在本轮对话中明确说「commit」「push」「提交并推送」之类的指令，
  否则一律不执行 `git commit`、`git push`。
- 顺带修复（如顺手改的 README、数据文件）也一样：一并汇报，不擅自入库。

## 仓库概览

- **FreeLearn**（/efl 面板）：WoW 私服插件，自由学习任意职业技能
  - `FreeLearn.lua` — 面板逻辑
  - `FreeLearnData.lua` — 自动生成的数据（勿手改；生成器在主项目 `.tmp-gen-data.js`）
  - `README.md` — 用法、数据来源、分类规则、已知坑
- 数据管线输入（`.tmp-*` 文件）在主项目目录 `D:/game/WoW-Forever-Bots/`，不入库

## 环境要点

- 客户端 1.60.1.71139；插件装在
  `D:/game/World of Warcraft/_forever_/Interface/AddOns/FreeLearn/`
- 改 .lua 后 `/reload` 可生效；改 .toc / 新文件需重启客户端
- 语法检查：`node C:/Users/singl/AppData/Local/Temp/check_lua.js <file>`
- 本客户端特殊坑（详见 README「已知坑」）：
  `BackdropTemplate`、`CreateFrame` 默认可见、特殊符号无字形、
  右键需 `RegisterForClicks`、控制台 `.learn` 不可用但 `.lookup spell id` 可用
