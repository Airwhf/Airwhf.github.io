# 项目级技能

来源：[anthropics/skills](https://github.com/anthropics/skills)。安装日期：2026-11-20。

本次安装上游 `skills/` 下的全部 19 个技能，固定到提交 [`e4bb5d960d87126ff3b3a8af1a104b7db67560ba`](https://github.com/anthropics/skills/commit/e4bb5d960d87126ff3b3a8af1a104b7db67560ba)。使用 Codex 自带的 `skill-installer` 安装器，通过 `--dest` 指向本仓库 `.agents/skills/`。技能文件保持上游原样；没有修改全局技能目录。

## 使用

下一轮对话即可使用本项目技能。可直接指定名称，例如：

- 使用 `frontend-design` 调整课题组首页。
- 使用 `webapp-testing` 检查页面交互。
- 使用 `web-artifacts-builder` 制作交互组件。

安装包含指令、脚本和素材，不代表已安装每个技能的全部运行依赖。依赖在实际使用时按需配置。部分技能针对 Claude 工具编写，在 Codex 中使用时需依照当前可用工具执行；安装时未执行上游脚本。

用户已有的学术工作规范（优先使用适用的 Nature 技能等）继续生效。

## 已安装技能

- academy-guide
- algorithmic-art
- brand-guidelines
- canvas-design
- claude-api
- discernment-nudge
- doc-coauthoring
- docx
- frontend-design
- internal-comms
- mcp-builder
- pdf
- pptx
- skill-creator
- slack-gif-creator
- theme-factory
- web-artifacts-builder
- webapp-testing
- xlsx

## 来源与维护

- 固定版本和校验结果：`anthropic-skills.lock.json`。
- 上游原始说明与第三方声明：`upstream/anthropics-skills/`。
- 各技能的许可和素材声明保留在对应目录中。
- 更新时先核对上游版本，再更新对应技能目录和版本记录；不会自动跟随 `main`。
- `.agents/` 已加入 Jekyll 的 `exclude`，不进入公开网站。
