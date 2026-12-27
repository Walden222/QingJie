#!/bin/bash
# User-triggered local setup. Never capture, change permissions, or replace another copy.
set -euo pipefail
if [[ "$(uname -s)" != Darwin ]] || (( $(sw_vers -productVersion | cut -d. -f1) < 14 )); then
    echo '轻截需要 macOS 14 或更新版本。' >&2
    exit 2
fi
here="$(cd "$(dirname "$0")" && pwd)"
app="$HOME/Applications/轻截.app"
if [[ ! -e "$app" && ! -L "$app" && -d "/Applications/轻截.app" ]]; then
    app="/Applications/轻截.app"
fi
installed() { [[ -e "$app" || -L "$app" ]]; }
# Do not mistake a copy running from another folder for the installed app.
running=unknown
if ids="$(/usr/bin/pgrep -u "$(id -u)" -x QingJie 2>/dev/null)"; then
    running=other
    for pid in $ids; do
        if [[ "$(/bin/ps -ww -p "$pid" -o comm= 2>/dev/null)" == "$app/Contents/MacOS/QingJie" ]]; then
            running=here
            break
        fi
    done
elif [[ $? == 1 ]]; then
    running=none
fi
version() { /usr/bin/plutil -extract "$1" raw -o - "$app/Contents/Info.plist" 2>/dev/null || echo unknown; }
check_app() {
    if ! installed; then echo '没有在应用程序文件夹找到轻截。' >&2; exit 3; fi
    if [[ "$(version CFBundleIdentifier)" != io.github.walden222.QingJie ||
          "$(version CFBundleExecutable)" != QingJie || ! -x "$app/Contents/MacOS/QingJie" ]] ||
          ! /usr/bin/codesign --verify --strict "$app" 2>/dev/null; then
        echo '已有其他版本或文件不完整。已保留原文件，请核对来源并手动打开。' >&2
        exit 4
    fi
}
case "${1:-status}" in
    status)
        echo "macOS $(sw_vers -productVersion) · $(uname -m)"
        if installed; then
            echo "找到轻截 $(version CFBundleShortVersionString)"
            case "$running" in
                here) echo '这份轻截正在运行。' ;;
                other) echo '另一份轻截正在运行。' ;;
                none) echo '未检测到运行中的轻截。' ;;
                *) echo '当前环境无法确认运行状态。' ;;
            esac
            check_app
            echo '文件检查通过。截屏权限请在轻截的「使用说明」中查看。'
        else
            echo '没有在应用程序文件夹找到轻截。'
        fi
        ;;
    install)
        if installed; then
            echo '已保留现有轻截，没有覆盖。'
            check_app
            exit 0
        fi
        if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
            echo '本机没有 Swift 编译工具。可以从项目主页下载 Mac 版。' >&2
            exit 5
        fi
        mkdir -p "$HOME/Applications"
        tmp="$(mktemp -d "$HOME/Applications/.QingJie.XXXXXXXX")"
        trap 'rm -rf -- "$tmp"' EXIT
        /bin/bash "$here/../../../native/build.sh" "$tmp" >/dev/null
        if installed; then echo '已存在同名应用，停止安装。' >&2; exit 6; fi
        /bin/mv -n "$tmp/轻截.app" "$app"
        check_app
        echo '已安装到个人应用程序文件夹。'
        ;;
    start)
        check_app
        case "$running" in
            here) echo '轻截已经在运行，请点菜单栏或聊天框旁的剪刀。' ;;
            other) echo '另一份轻截正在运行。请先从菜单栏退出它，避免出现两把剪刀。' >&2; exit 7 ;;
            *) /usr/bin/open -g "$app"; echo '已请求启动轻截。请检查菜单栏剪刀或首次使用提示。' ;;
        esac
        ;;
    *) echo '用法：bash qingjie.sh status | install | start' >&2; exit 2 ;;
esac
