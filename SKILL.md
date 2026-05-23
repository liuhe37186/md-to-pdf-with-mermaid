---
name: md-to-pdf-with-mermaid
description: 将 Markdown 导出为 PDF，并确保文档中的 Mermaid（```mermaid``` 代码块）在 PDF 内“可见”（自动渲染为图片后嵌入）。当用户说“md 转 pdf / 导出 pdf / mermaid 在 pdf 里显示 / mermaid 不显示要修复”等场景务必使用本技能。
---

# Markdown → PDF（Mermaid 可见）导出技能

## 你要解决的问题
很多 Markdown → PDF 的导出链路（pandoc/weasyprint 等）**不会原生渲染 Mermaid**，导致 PDF 中流程图丢失或显示异常。

本技能提供一个稳定的导出流程：
1) 自动提取 Markdown 里的 Mermaid 代码块  
2) 将 Mermaid 渲染为图片（jpg）  
3) 用图片替换 Mermaid 代码块  
4) 再将替换后的 Markdown 导出为 PDF  

> 设计目标：**最终 PDF 中一定能看到流程图**，且不依赖 PDF 阅读器是否支持 Mermaid。

---

## 输入 / 输出

### 输入
- 一个 Markdown 文件路径（`.md`）

### 输出
- 一个 PDF 文件路径（`.pdf`）

---

## 使用方式（推荐）

### 1) 运行脚本导出
使用本技能目录下脚本：

`scripts/md_to_pdf_with_mermaid.sh "<输入md路径>" "<输出pdf路径>"`

### 2) 自测（强制要求）
导出完成后，务必做最小自测以确认“图片确实进入 PDF”：
- 将 PDF 第 1 页渲染为图片（例如用 `pdftoppm`），观察“流程图预览”处是否能看到图形（而不是空白/断裂图标）。

---

## 关键实现说明（给模型）

### Mermaid 渲染策略（优先级）
1. **优先：mermaid.ink 渲染服务**（最稳，PDF 可见性最好）
   - 将 `code` 封装成 mermaid.ink 支持的 `pako:<base64(zlib(json))>` 格式
   - 请求 `https://mermaid.ink/img/pako:...?...` 获取图片
   - 失败时要重试（503 常见）
2. **不建议：直接依赖本地 Mermaid 渲染**（容易遇到无 headless 浏览器/字体测量等兼容问题）

### Markdown 元信息（YAML front matter）
如果输入 md 顶部存在：
```yaml
---
title: ...
---
```
导出 PDF 时建议**剔除**，避免被当正文打印到 PDF（这在某些 pandoc 参数组合下会发生）。

---

## 约束与边界
- 本技能只负责“Markdown → PDF + Mermaid 可见”，不做业务内容改写。
- Mermaid 渲染依赖联网访问 `mermaid.ink`；若网络不可用，应明确告知用户“无法渲染流程图图片”，并给出替代方案（例如：用户允许使用可用的本地浏览器/或先导出无图版本）。

