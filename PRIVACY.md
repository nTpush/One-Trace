# 一痕（One Trace）隐私政策 / Privacy Policy

生效日期：2026 年 12 月 25 日 · 版本 1.0 (1)
Effective date: December 25, 2026 · Version 1.0 (1)

---

## 中文

**一、完全离线**
一痕（One Trace）全部在设备本地运行，不连接互联网，没有服务器，也不集成任何第三方 SDK、广告、分析或崩溃上报组件。识别、轮廓计算、海报渲染与立体展示均在本机完成。

**二、照片处理**
你通过系统照片选择器选取的人像，仅在设备内存中用于 Apple Vision 关键点检测与本地轮廓计算。一痕只读取你主动选中的这一张照片；原图不会上传，也不会写入 App 存储，处理结束后即释放。App 内置一张示例人像供体验。

**三、相册权限**
仅在你主动点击「存入相册」时，生成的 A4 海报才会写入系统相册；作品集依据该海报的相册本地标识符读回缩略图与详情，且禁用网络访问。App 不会读取、修改或删除相册中的其他照片。在作品集详情中删除海报，会同步从系统相册移除，且不可恢复。

**四、本地记录**
App 仅在文档目录保存一份作品集索引（`works.json`），记录每条作品的编号、算法、题跋、笔法与版式参数、版号、创建时间，以及对应相册海报的本地标识符。原图与海报图片文件不保存在 App 内，也不跨设备同步。你可以在「关于与隐私」中清除本地作品记录，或卸载 App 以彻底移除全部本地数据。

**五、账号与儿童数据**
本 App 无需注册，不要求姓名、邮箱或任何个人身份信息，也不定向收集儿童数据。

**六、权限管理与数据删除**
可随时在 iPhone「设置 → 隐私与安全性 → 照片」中调整一痕的相册权限。「清除本地作品记录」只移除 App 内索引，不删除系统相册中的海报；如需删除海报本体，请在作品集详情中删除，或在系统相册中手动删除。

**七、政策更新与联系**
若隐私政策随版本调整，更新内容会在此页及 App 内「隐私政策」页体现。问题与反馈：[GitHub Issues](https://github.com/nTpush/One-Trace/issues)。

---

## English

**1. Fully offline**
One Trace runs entirely on your device. It never connects to the internet, has no server, and includes no third-party SDKs, ads, analytics, or crash reporting. Detection, contour computation, poster rendering, and the 3D presentation all happen locally.

**2. Photo processing**
The portrait you pick through the system photo picker is held in memory only for on-device Apple Vision landmark detection and local contour extraction. One Trace reads only the single image you select. The original photo is never uploaded or written to app storage, and is released once processing finishes. One sample portrait is bundled for demonstration.

**3. Photo Library access**
Only when you tap "Save to Photos" is the generated A4 poster written to your Photo Library. The gallery reads back those posters using their local asset identifiers, with network access disabled. The app never reads, edits, or deletes any other photos. Deleting a poster in the gallery also removes that poster from your Photo Library, irreversibly.

**4. Local records**
The app stores only a gallery index (`works.json`) in its documents directory, containing each work's ID, algorithm, inscription, stroke and layout parameters, edition, creation date, and the local identifier of the corresponding Photo Library asset. Original photos and poster image files are not stored inside the app and are never synced across devices. You can clear local records in About & Privacy, or delete the app to remove all local data.

**5. Accounts and children's data**
No account is required. The app does not ask for your name, email, or any personal identity information, and does not knowingly collect data from children.

**6. Managing permissions and data**
You can change One Trace's photo access at any time in iPhone Settings → Privacy & Security → Photos. "Clear local records" removes only the in-app index and leaves posters in your Photo Library intact; to delete a poster itself, remove it in the gallery detail view or in the Photos app.

**7. Updates and contact**
Any changes to this policy will appear here and in the in-app Privacy Policy page. Support and feedback: [GitHub Issues](https://github.com/nTpush/One-Trace/issues).
