# google-services.json 放这里（占位说明，不是真配置）

这个文件夹里目前**没有**真的 `google-services.json`，因为它必须从你自己的
Firebase 项目下载，不能用假的。

放法（二选一）：

1. 本地编译：从 Firebase 控制台下载 `google-services.json`，
   直接放到本文件夹（`android/app/google-services.json`）。
2. GitHub Actions 编译：把文件内容转成 base64，存进仓库 Secret
   `GOOGLE_SERVICES_JSON_BASE64`，workflow 会自动解码写入这个位置。

没有这个文件时项目仍可编译，但 APP 打开会显示「未配置 Firebase」提示页，
注册/登录/同步不能用。详细步骤见项目根目录 README.md。
