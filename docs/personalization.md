# 个性化内容与来源

更新日期：2026-11-20。本阶段沿用参考站版式，接入课题组自身信息。此前复刻记录 `reference-replica.md` 与 `reference-verification.json` 为历史阶段记录，不适用于当前内容和页面高度。

## 用户确认

- 以中文为主，课题组暂定名“遥感和空气质量”，所属成都信息工程大学资源环境学院。
- 张洋，副教授，课题组负责人。
- 王浩帆，讲师；英文姓名 Haofan Wang，邮箱及 GitHub / Scholar 链接沿用仓库。
- 英文组名采用 Remote Sensing and Air Quality Research Group。

未推断王浩帆的毕业日期，也不再展示旧档案中“在读博士”的当前身份。未把猫头像用作真人照片；两位教师暂用姓名首字头像。

## 公共资料来源

- [张洋的学院教师主页](https://hjgcx.cuit.edu.cn/info/1192/4554.htm)：副教授、硕士研究生导师、大气遥感与数值模拟方向、公开邮箱、项目选录。仅选录 3 个项目，按网页列出的历史执行期展示，不称为当前在研项目。
- [学院教师教学能力提升研讨会](https://hjgcx.cuit.edu.cn/info/1004/7031.htm)：2026-10-26 发布，报道 10 月 23 日活动；页面按新闻发布日期展示。王浩帆参与试讲的描述与原文一致。
- [遥感专业培养方案专家论证会](https://hjgcx.cuit.edu.cn/info/1004/6907.htm)：2026-04-10 发布，报道张洋介绍专业现状及培养方案。
- [Zhang et al., Atmospheric Measurement Techniques, 2021](https://doi.org/10.5194/amt-14-1655-2021)：新增遥感代表作的题名、作者、日期与 DOI。原文的[更正](https://doi.org/10.5194/amt-14-1655-2021-corrigendum)修正了单位英文名中缺失的 Chengdu，论文记录保留更正链接。

课题组介绍和四方向说明是基于上述公开方向、用户已确认名称、原仓库研究兴趣与论文内容形成的网页文案。其他团队成员、教育经历、奖项与招生名额未补写。

## 图片来源

| 本地图片 | 来源与处理 |
| --- | --- |
| `assets/group/images/aerosol-retrieval.webp` | Zhang et al. (2021), AMT, Fig. 3，期刊原图；CC BY 4.0。保持完整图形，缩放并转换为 WebP。研究页提供作者、期刊、年份、图号与许可链接。 |
| `assets/group/images/meiat-workflow.webp` | 仓库 `assets/pdf/2024_MEIAT-CMAQ_AE.pdf` 第 3 页 Fig. 1。裁取完整图形，未改动数据或标注。 |
| `assets/group/images/urban-land-cover.webp` | 仓库 `assets/pdf/2021_UCP_AE.pdf` 第 3 页 Fig. 3。裁取完整图形。 |
| `assets/group/images/ozone-domain.webp` | 仓库 `assets/pdf/2024_xian_uc.pdf` 第 2 页 Fig. 1。裁取完整图形。 |
| `assets/group/images/news-teaching.webp` | 2026-10-26 学院新闻第一张活动照片，转换为 WebP；链接至原文。 |
| `assets/group/images/news-curriculum.webp` | 2026-04-10 学院新闻照片，转换为 WebP；链接至原文。 |
| `assets/reference/media/31bb4ffaf1b7be41.jpg` | 沿用参考站云层背景，仅作装饰，不描述为本组校区、设备或观测活动。来源见历史参考素材清单。 |

论文图的版权归原作者或出版方；原仓库 LICENSE 不覆盖新增外部素材。展示图不等于新增研究数据或新结果。亮点轮播中的图片可点击进入对应研究方向，查看来源与相关文献。

未使用的水果、纸片示例封面与猫头像仍留在原始资产目录，但不参与新页面展示。原参考站其他成员照片和成果图不参与新页面。

## 维护与发布状态

当前页面以 `_data/` 和 `_publications/` 为内容入口。模板在 `_includes/group/`；本地 JSON 和切换片段由 Jekyll 生成，不需复制论文元数据。

本轮未执行 Git 提交、推送、发布或远端设置修改。完整复刻阶段源文件另存于本机 Codex 可视化目录的 `acem-reference-source.tar.gz`，便于回看。


## 验证结果（2026-11-20）

- Jekyll 严格 front matter / safe 构建通过，原有 14 篇论文文件未改动。
- 18 个主页面分别检查 1440、768、390、320 px 宽度，共 72 个页面与视口组合；无横向溢出、失效图片或旧课题组身份。
- 修复手机端研究卡片点击和长刊名换行后，复验桌面与手机首页、团队、成果、研究、英文首页的截图；14 组交互检查全部通过，无 JavaScript 错误、失败 HTTP 响应或外部资产请求。
- 根目录与 `/group` 子路径构建的 HTML 站内链接均可解析，排除目录与旧参考站公开数据未进入输出。
- 检查记录：`personalization-verification.json`。截图保存在本机 Codex 可视化目录，以 `rsaq-group-` 开头。
