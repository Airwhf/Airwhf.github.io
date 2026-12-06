# 大气遥感与化学模拟课题组

成都信息工程大学资源环境学院。英文名称：**Atmospheric Remote Sensing and Chemical Modeling（ARSCM）**。网站以中文为主，保留既有英文页面路径，暂不显示中英切换按钮。视觉设计以 [ACEM 参考站](https://acem-sysu.com/) 为起点。

当前按刘志红教授、张洋副教授、王浩帆特聘副教授的顺序展示团队成员。课题组名称暂定；成员身份由用户确认，刘志红与张洋的职称、研究方向和联系方式参考学院教师主页。新闻以日期和第一作者发表论文的祝贺记录展示，链接至原文。

## 本地预览

```sh
ruby scripts/site.rb install
ruby scripts/site.rb serve --host 127.0.0.1
```

打开终端显示的地址，默认 [http://127.0.0.1:4000](http://127.0.0.1:4000)。`Ctrl+C` 停止服务。正常安装 Bundler 的环境也可使用 `bundle install` 和 `bundle exec jekyll serve`；兼容脚本不修改系统环境。

```sh
ruby scripts/site.rb build --strict_front_matter --safe
```

输出目录为 `_site/`。使用原有 Jekyll / GitHub Pages 架构，不需要 Node.js 构建。若部署在项目子目录，设置 `_config.yml` 的 `baseurl`。

## 内容维护

日常论文维护推荐使用本机表单：

```sh
ruby scripts/site.rb manage
```

打开 [论文管理页](http://127.0.0.1:4010/admin/)，输入密码登录。首次启动生成随机密码，保存在 `.local/paper-manager/auth/initial-password.txt`；终端只提示文件位置。登录后可在顶部“修改密码”设置自己的密码，也可主动“退出”。忘记密码时运行 `ruby scripts/site.rb manage --reset-password`，生成新密码并使现有登录失效。

登录后即可输入 DOI 自动填写题名、作者、期刊和日期，再上传 PDF、选择方向与“团队文章”，并按需生成发表动态；也支持手动新增或编辑。保存后自动更新本地仓库并构建预览。公开网站仍使用原有 Git 发布流程；管理页、密码配置和备份不发布到网站。

完整操作见 [论文维护指南](docs/publication-maintenance.md)。需要手工编辑时，也已提供 [论文记录](docs/templates/publication.md)、[方向与团队归属](docs/templates/publication-meta.yml) 和 [发表新闻](docs/templates/publication-news.yml) 三份可复制模板。

| 要修改的内容 | 位置 |
| --- | --- |
| 名称、单位、首屏介绍、邮箱、网页更新日期 | `_data/group.yml` |
| 教师身份、简介、照片、个人链接 | `_data/members.yml` |
| 三个展示中的研究方向、暂存方向及配图 | `_data/research.yml` |
| 新闻事项、网络发表日期、原文链接 | `_data/news.yml` |
| 联系我们中的业务服务项目 | `_data/services.yml` |
| 16:9 研究图选与后续 PPT 页面图片 | `_data/highlights.yml` |
| 项目选录 | `_data/projects.yml` |
| 论文原始记录 | `_publications/` |
| 论文所属方向、团队文章标记、中文检索词与保留的摘要数据 | `_data/publication_meta.yml` |
| 中英文栏目及界面文字 | `_data/ui.yml` |
| 页面模板、公共组件 | `_includes/group/`、`_layouts/group.html` |
| 本地交互、整站样式 | `assets/group/site.js`、`assets/group/site.css`、`assets/group/interior.css` |
| 研究图（旧新闻图保留但不展示） | `assets/group/images/` |
| 来源和配图说明 | `docs/personalization.md` |

这些 YAML 数据直接参与 Jekyll 构建，修改后无需运行额外的内容生成脚本。论文数量、年份统计和筛选数据自动生成。`selected: true` 的论文出现在首页和精选列表中，首页每行一篇；所有论文标题使用原文，列表和详情均不显示概述。`title_zh` 仅保留为中文检索词，不用于显示题名。

`research.yml` 中的 `homepage: true` 同时控制当前公开的研究方向、首页卡片与研究导航，按 `home_order` 排序。目前展示遥感反演、污染溯源、城市气象与环境三项；生态方向和工具方向的数据仍保留，相关论文可在“全部论文”中查到。成果页使用完整的五类论文主题，方向标签来自 `research.yml` 的 `label`，每篇的分类来自 `publication_meta.yml` 的 `area`；标签可点击进入对应的筛选结果。首页方向卡片使用 `card_image` 概念插图；`image` 保留论文原图供研究详情使用。首屏中英要点位于 `group.yml`，调整方向时需同步。

研究图选单独读取 `highlights.yml`，以 16:9 画框仅展示图片，完整保留图片内容、不裁切。后续收到 PPT 单页导出的 16:9 图片后，将图片放入 `assets/group/images/`，新增或替换对应条目的 `image`，填写中英文 `alt` 和论文 `source` 即可；无需修改页面模板。现阶段沿用已有论文图，未虚构 PPT 内容。

新闻第一作者根据 `paper_id` 对应的论文自动读取，英文文章使用论文原署名，包括 Haofan Wang。中文文章可在论文记录设置 `language: zh`，或在新闻条目设置 `article_language: zh`，再使用原文中文作者名；只有明确为中文文章时才启用已知成员的中文姓名映射。

添加成员时可以设置 `image: /assets/images/photos/your-photo.jpg`。未提供照片时显示姓名首字，避免把仓库中原来的猫头像当作真人照片。学生和校友名单尚未提供，当前不生成虚构记录或人数。

刘志红、张洋和王浩帆的照片已由用户提供并确认对应关系，分别保存于 `assets/group/images/` 下的 `liu-zhihong.png`、`zhang-yang.png` 和 `wang-haofan.png`，首页、团队页、个人页和联系我们共用。文件与原始上传图片逐字节一致；展示时通过 CSS 统一肖像框。

论文保留了原仓库的 14 篇记录，新增 1 篇经期刊官网核对的张洋遥感论文，并保留其更正链接。页面使用“论文选录 / 已收录论文”表示当前收录范围，不将其声称为团队完整成果。原记录的年份和摘要沿用仓库资料，没有进行全量文献核验。

## 结构与边界

- 中英文首页、研究、成果、团队、新闻、联系我们、资料库，以及三位教师的个人页，共 20 个主页面。
- 资料库暂不显示在桌面和手机导航中，页面仍保留；由 `_data/ui.yml` 中对应导航项的 `hidden: true` 控制。个人介绍的作者列表自动加粗当前老师的署名，包含通讯作者标记。
- 成果页面支持搜索（含两位教师中文姓名）、年份与研究方向筛选、分页、详情展开、统计、项目与工具标签。
- 资料库展示 MEIAT-CMAQ 源码链接及原仓库的 6 份论文 PDF。
- 招生信息引导至学院正式通知，未虚构招生名额、在研项目、奖项或团队合影。
- 原参考站的成员详情路由和公开数据已退出当前构建；原参考模板保留为历史资料，当前页面不读取它们。
- 当前页面使用独立的 `assets/group/site.css` 和 `assets/group/interior.css`，统一中英文及移动端样式；不再加载原参考站的七份 CSS 和字体。原文件仍保存在 `assets/reference/` 供历史对照。首屏换为卫星遥感与化学传输模拟概念插图，来源与提示词见 [主视觉说明](docs/hero-artwork.md)。`_data/reference_assets.json` 是复刻阶段的历史来源清单。
- 原 `_data/profile.yml`、`current_work.yml` 与旧模板保留为历史资料，不是当前网站内容入口。
- `accounts/`、管理页、开发文档、依赖目录不进入公开站点。

公开网站使用 GitHub Pages，从 `main` 分支构建并发布到 [airwhf.github.io](https://airwhf.github.io/)。正式构建允许搜索引擎收录，本地预览保留 `noindex, nofollow`。每次在本机管理页保存后，需提交并推送仓库更新，才能更新线上网站。Admin 只在本机运行，GitHub Pages 不提供在线管理服务。

旧 `accounts/` 与 `management.html` 保留在本机并停止版本跟踪；Git 历史未改写。`.local/` 中的密码、会话相关状态、备份及预览不提交、不发布。

整站视觉优化方案与验证记录见 [frontend-design.md](docs/frontend-design.md)。首页研究卡片只展示图片、可点击标题和分点研究内容，详细介绍数据保留在 `research.yml`，当前研究页突出概念插图、分点内容与相关论文。图集由访客手动切换；研究与成果标签支持左右方向键、Home / End，切换后保留焦点。

## 项目级 Agent Skills

已将 [Anthropic Skills](https://github.com/anthropics/skills) 的 19 个技能安装到 `.agents/skills/`，供本仓库中的 Codex 任务使用。下一轮对话即可使用，例如“使用 frontend-design 调整首页”或“使用 webapp-testing 检查网站”。具体来源、固定版本和技能清单见 [安装说明](.agents/README.md)。

技能目录已从 Jekyll 构建中排除。各技能的依赖在实际使用时按需配置；安装本身不运行上游脚本。

2026-11-21 的浏览器批注调整记录见 [批注处理说明](docs/browser-comments-2026-11-21.md)。当前顺序为首屏 → 研究方向 → 新闻与团队 → 研究图选 → 论文选录。口号“以星察气，向净而行”使用本地加载的 Ma Shan Zheng 字体；三张方向插图、最终提示词和字体许可见 [插图与字体说明](docs/research-artwork.md)。

六个内页的布局与组件说明见 [内页设计说明](docs/interior-design.md)。研究页可展开论文配图及来源；团队与个人页保留研究兴趣和联系入口，不显示简介段落。新闻按年份归档，资料库提供开源工具与 PDF 入口。页脚只显示 `group.yml` 中明确设置的 `updated_at`，内容更新时同步修改该日期，不以每次构建的时间代替内容更新时间。王浩帆的公开邮箱已统一为 `wanghaofan@cuit.edu.cn`。

“团队文章”的口径已由用户确认：刘志红（Zhihong Liu）、张洋（Yang Zhang）或王浩帆（Haofan Wang）为第一作者或通讯作者。根据现有作者顺序及通讯标记判断，一般合著和含糊的姓名缩写不自动归入团队文章。2026-12-06 的规则更新及已有记录核对见 `docs/member-liu-zhihong.md`。每篇归属在 `publication_meta.yml` 中用布尔字段 `team_paper` 明确维护。管理页的新记录默认按第一作者和通讯作者自动判断，手动更改后保存为 `team_paper_mode: manual`；既有历史记录默认保留手动归属。个人页展示该成员全部署名论文，按本人角色分为“第一作者或通讯作者”和“共同作者”，符合团队归属的额外显示“团队文章”；首页、成果、研究相关论文、资料库及发表新闻统一只展示团队文章；非团队文章仅在参与署名成员的个人页展示，管理页保留全部记录。

研究方向标签使用高对比色：遥感蓝、污染溯源橙、城市气象青绿；历史论文分类使用独立的紫色与橄榄绿。标签文字始终保留，颜色不作为唯一的分类线索。

导航和页头的“加入”已更名为“联系我们”（英文 Contact / Contact us），保留 `/join/` 及旧链接的路径兼容。服务项目根据已列研究方向整理为遥感分析、污染溯源、空气质量模拟、排放清单处理和城市环境分析五项，不声称具体商业业绩或资质。业务咨询说明与学生、学术交流入口同时保留。

“联系我们”采用开放式联系人布局、三幅研究概念插图和两项模式工具支持；咨询按钮直接打开邮箱，学生交流说明可以展开；`services.yml` 的 `category: focus` / `support` 控制两组服务的位置，`area` 对应方向识别色。


论文发表新闻在首页及新闻归档显示对应的方向与团队标签，直接读取同一份 `publication_meta.yml`。论文管理工具位于 `scripts/paper_manager/`，只监听本机地址，包含会话校验、输入检查、重复记录检查、并发编辑检测与保存前备份。运行 `ruby scripts/paper_manager/tests/store_test.rb` 可在临时目录验证核心保存逻辑，不修改真实论文。浏览器验证记录见 [paper-manager-verification.json](docs/paper-manager-verification.json)。


DOI 查询使用 Crossref 的公开元数据接口，支持 DOI 编号或链接。只有完整的发表日期才自动填入；年月不完整时提示核对，不使用注册日期代替。手动输入、PDF 和分类保持不变，另提供明确的替换操作。DOI 查询单元检查：`ruby scripts/paper_manager/tests/doi_lookup_test.rb`；浏览器实测记录见 `docs/doi-import-verification.json`。


上传 PDF 后，管理页会在本机提取前四页文字，匹配通讯作者说明或脚注，显示页码与证据；根据第一作者和通讯作者自动判断团队文章。支持中文和英文姓名，含糊缩写与一般合著不用于团队判定。作者通讯标记和团队勾选均可手动覆盖并保存；扫描件或不明确的版式提示人工核对。工具自动检测 Poppler 的 `pdftotext`（系统或现有 Codex 运行时），也可用 `PAPER_MANAGER_PDFTOTEXT` 指定路径。

团队文章的发表新闻默认同步，使用单独的 `online_date`；DOI 只读取 `published-online`，PDF 只识别明确的在线发表日期。两种来源矛盾时要求选择，缺少时须补充或暂不生成新闻。管理页保存时同步新闻文本、链接、日期和标签。识别器与在线日期测试：`ruby scripts/paper_manager/tests/pdf_inspector_test.rb`；浏览器记录见 `docs/pdf-author-verification.json`。


新闻管理入口为 [admin/news/](http://127.0.0.1:4010/admin/news/)。可关联团队文章创建发表动态，或录入获奖、活动等独立新闻；支持编辑、隐藏与首页展示开关。论文新闻的标题、作者、标签和 online 日期直接关联论文，避免重复维护。非团队论文新闻保留记录但自动隐藏；手动隐藏的动态不会被论文保存重新启用。新增测试：`ruby scripts/paper_manager/tests/news_store_test.rb`，覆盖展示资格、日期同步、重复条目、跨编辑器冲突和隐藏状态。


论文研究方向标签支持多选，管理页至少选择一个。新增或编辑记录使用 `publication_meta.yml` 的 `areas` 列表，旧 `area` 单值兼容读取。论文、新闻和成员页显示所有标签，成果筛选与研究相关论文按任一标签匹配；分类计数允许交叉，总数仍按论文去重。数据验证：`ruby scripts/paper_manager/tests/areas_test.rb`；浏览器记录见 `docs/multiple-tags-verification.json`。

管理页启用服务端密码认证，论文与新闻 API 均要求登录；密码哈希、会话有效期、退出失效、尝试限速与 CSRF 防护由 `scripts/paper_manager/auth.rb` 和 `server.rb` 实现。过期会话保留编辑表单，支持在新窗口重新登录后继续保存。使用说明见[管理密码与登录](docs/publication-maintenance.md#管理密码与登录)，隔离测试运行 `ruby scripts/paper_manager/tests/auth_test.rb`，浏览器记录见 `docs/admin-auth-verification.json`。
