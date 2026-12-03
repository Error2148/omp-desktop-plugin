#!/bin/sh
# omp Desk 一键安装（Windows / macOS / Linux 相同）：
#   免克隆：omp sh -c "curl -fsSL https://raw.githubusercontent.com/Error2148/omp-desktop-plugin/main/install.sh | omp sh"
#   已克隆：omp sh install.sh（Windows 也可运行 install.ps1）
# 加 --models 同时应用 omp/models.txt（免克隆时写成 omp sh -s -- --models）。
# OMP_DESK_ARCHIVE 可指向仓库压缩包的镜像地址或本地文件。
install_omp_desk() {
	die() { printf '%s\n' "$*" >&2; exit 1; }
	run() { "$@" </dev/null || die "执行失败：$1"; }
	changed() { changes="$changes$nl  $1"; }
	unchanged() { current="$current$nl  $1"; }
	warn() { warnings="$warnings$nl  $1"; }

	normalize_path() {
		case "$1" in
		[A-Za-z]:\\*|\\\\*) jq -nr --arg path "$1" '$path | gsub("\\\\"; "/")' </dev/null ;;
		*) printf '%s\n' "$1" ;;
		esac
	}

	cleanup() {
		for temp in "$archive_dir" "$plugin_stage" "$settings_tmp"; do
			[ -z "$temp" ] || rm -rf "$temp" </dev/null
		done
	}

	find_repo() {
		if [ -f "$0" ]; then
			script=$(normalize_path "$0") || exit 1
			dir=$(dirname "$script" </dev/null) || exit 1
			dir=$(cd "$dir" && pwd) || die "无法读取安装脚本所在目录：$dir"
			REPO_DIR=$(normalize_path "$dir") || exit 1
			[ ! -f "$REPO_DIR/omp/settings.txt" ] || return 0
		fi

		tmp_root=$(normalize_path "${TMPDIR:-${TEMP:-/tmp}}") || exit 1
		tmp_root=$(cd "$tmp_root" && pwd) || die "无法读取临时目录：$tmp_root"
		tmp_root=$(normalize_path "$tmp_root") || exit 1
		archive_dir=$(mktemp -d "$tmp_root/omp-desk.XXXXXX" </dev/null) || die "无法创建临时目录"
		archive=${OMP_DESK_ARCHIVE:-https://codeload.github.com/Error2148/omp-desktop-plugin/tar.gz/refs/heads/main}
		if [ ! -f "$archive" ]; then
			curl -fsSL -o "$archive_dir/archive.tar.gz" "$archive" </dev/null || die "无法下载安装包：$archive"
			archive="$archive_dir/archive.tar.gz"
		fi
		# GNU tar interprets a Windows drive prefix in the archive name as a remote host.
		archive=$(normalize_path "$archive") || exit 1
		archive_parent=$(dirname "$archive" </dev/null) || exit 1
		(cd "$archive_parent" && tar -xzf "./${archive##*/}" -C "$archive_dir" </dev/null) ||
			die "无法解压安装包：$archive"
		set -- "$archive_dir"/*/
		[ "$#" -eq 1 ] && [ -f "$1/omp/settings.txt" ] || die "安装包目录结构不正确"
		REPO_DIR=${1%/}
	}

	config_checksum() {
		[ ! -f "$AGENT_DIR/config.yml" ] || cksum "$AGENT_DIR/config.yml" </dev/null
	}

	apply_settings() {
		before=$(config_checksum) || die "无法读取 omp 配置"
		while read -r key value || [ -n "$key" ]; do
			case "$key" in
			''|\#*) continue ;;
			*'[]') record= list=${key%'[]'} ;;
			modelRoles.*) record=modelRoles list= ;;
			task.agentModelOverrides.*) record=task.agentModelOverrides list= ;;
			task.agentServiceTierOverrides.*) record=task.agentServiceTierOverrides list= ;;
			*) record= list= ;;
			esac
			if [ -n "$record$list" ]; then
				# Project overrides must not be written into the global config.
				if ! result=$(omp config list --scope=global --json </dev/null 2>&1); then
					warn "跳过 $key：${result%%"$nl"*}"
					continue
				fi
				if [ -n "$record" ]; then
					entry=${key#"$record".}
					value=$(printf '%s\n' "$result" | jq -c --arg record "$record" --arg key "$entry" --arg value "$value" \
						'(.[$record].value // {}) | .[$key] = $value') || die "无法合并 omp 设置：$key"
				else
					# `key[] value` adds value to an array setting, keeping the entries already there.
					value=$(printf '%s\n' "$result" | jq -c --arg list "$list" --arg value "$value" \
						'(.[$list].value // []) | if any(.[]; . == $value) then . else . + [$value] end') || die "无法合并 omp 设置：$key"
				fi
			fi
			if ! result=$(omp config set "${record:-${list:-$key}}" "$value" </dev/null 2>&1); then
				warn "跳过 $key：${result%%"$nl"*}"
			fi
		done < "$1" || die "无法读取设置：$1"
		after=$(config_checksum) || die "无法读取 omp 配置"
		if [ "$before" = "$after" ]; then unchanged "$2"; else changed "$2"; fi
	}

	install_shell_path() {
		cur_shell=$(omp config get shellPath --json </dev/null) || die "无法读取 shellPath"
		cur_shell=$(jq -nr --argjson setting "$cur_shell" '$setting.value // empty' </dev/null) || exit 1
		if [ -n "$cur_shell" ]; then
			unchanged "omp shellPath：$cur_shell"
		else
			git_root=$(git --exec-path 2>/dev/null </dev/null) || git_root=
			git_root=${git_root%/mingw64/libexec/git-core}
			if [ -n "$git_root" ] && [ -f "$git_root/bin/bash.exe" ]; then
				git_shell=$(jq -nr --arg path "$git_root/bin/bash.exe" '$path | gsub("/"; "\\")' </dev/null) || exit 1
				run omp config set shellPath "$git_shell"
				changed "omp shellPath：$git_shell"
			else
				printf '%s\n' '未找到 Git Bash，跳过 shellPath'
			fi
		fi
	}

	has_binding() {
		[ -f "$kb" ] || return 1
		while IFS= read -r bound || [ -n "$bound" ]; do
			case "$bound" in "$1:"*|"\"$1\":"*|"'$1':"*) return 0 ;; esac
		done < "$kb"
		return 1
	}

	install_omp_files() {
		src="$REPO_DIR/omp/extensions/$EXT_NAME"
		dst="$AGENT_DIR/extensions/$EXT_NAME"
		if [ -f "$dst" ] && cmp -s "$src" "$dst" </dev/null; then
			unchanged "omp 扩展：$EXT_NAME"
		else
			run mkdir -p "$AGENT_DIR/extensions"
			if [ -f "$dst" ] && [ ! -e "$dst.bak" ] && [ ! -L "$dst.bak" ]; then
				run cp "$dst" "$dst.bak"
				printf '已备份原文件：%s\n' "$dst.bak"
			fi
			run cp "$src" "$dst"
			changed "omp 扩展：$EXT_NAME"
		fi

		kb="$AGENT_DIR/keybindings.yml"
		if [ ! -f "$kb" ]; then
			if [ -f "$AGENT_DIR/keybindings.yaml" ]; then
				kb="$AGENT_DIR/keybindings.yaml"
			elif [ -f "$AGENT_DIR/keybindings.json" ]; then
				warn "跳过 omp 快捷键：请先启动一次 omp，再重新运行安装脚本，以便迁移 keybindings.json"
				return
			fi
		fi
		while IFS= read -r line || [ -n "$line" ]; do
			case "$line" in ''|\#*) continue ;; esac
			action=${line%%:*}
			if has_binding "$action"; then
				unchanged "omp 快捷键：$action"
			else
				if [ -s "$kb" ] && [ -n "$(tail -c1 "$kb" </dev/null)" ]; then
					printf '\n' >> "$kb" || die "无法写入快捷键：$kb"
				fi
				printf '%s\n' "$line" >> "$kb" || die "无法写入快捷键：$kb"
				changed "omp 快捷键：$action"
			fi
		done < "$REPO_DIR/omp/keybindings.yml" || die "无法读取内置快捷键"
	}

	backup() {
		if [ -z "$BACKUP_DIR" ]; then
			stamp=$(date +%Y%m%d%H%M%S </dev/null) || die "无法获取备份时间"
			BACKUP_DIR="$TERN_DIR/backup-$PLUGIN_ID-$stamp"
			run mkdir "$BACKUP_DIR"
		fi
		run cp -R "$1" "$BACKUP_DIR/"
	}

	install_plugin() {
		src="$REPO_DIR/tern/plugins/$PLUGIN_ID"
		dst="$PLUGINS_DIR/$PLUGIN_ID"
		if [ -d "$dst" ] && diff -qr -x .tern-origin.json "$src" "$dst" </dev/null >/dev/null; then
			unchanged "Tern 插件：$PLUGIN_ID"
			return
		fi
		if [ -e "$dst" ] || [ -L "$dst" ]; then backup "$dst"; fi
		if [ "$tern_cli" = yes ]; then
			run tern plugin install "$src" --force
		else
			run mkdir -p "$PLUGINS_DIR"
			plugin_stage=$(mktemp -d "$PLUGINS_DIR/.$PLUGIN_ID.XXXXXX" </dev/null) || die "无法暂存 Tern 插件"
			run cp -R "$src" "$plugin_stage/"
			if [ -e "$dst" ] || [ -L "$dst" ]; then run mv "$dst" "$plugin_stage/old"; fi
			if ! mv "$plugin_stage/$PLUGIN_ID" "$dst" </dev/null; then
				if [ -e "$plugin_stage/old" ] || [ -L "$plugin_stage/old" ]; then run mv "$plugin_stage/old" "$dst"; fi
				die "无法安装 Tern 插件：$dst"
			fi
		fi
		changed "Tern 插件：$PLUGIN_ID"
	}

	install_tern_settings() {
		ts="$TERN_DIR/settings.json"
		set -- "$REPO_DIR/tern/settings.json"
		if [ -e "$ts" ] || [ -L "$ts" ]; then
			if [ ! -f "$ts" ] || ! jq -es 'length == 1 and (.[0] | type == "object")' "$ts" </dev/null >/dev/null 2>&1; then
				warn "保留原文件（不是有效的 JSON 对象）：$ts"
				return
			fi
			set -- "$ts" "$@"
		fi
		merged=$(jq -s --arg os "$os" '
			(.[-1] | if $os == "macos" then del(.keybinds) else . end) as $overlay
			| if length == 1 then $overlay
			  else (.[0] * $overlay) as $merged
			    | if $merged == .[0] then empty else $merged end
			  end
		' "$@" </dev/null) || die "无法合并 Tern 设置：$ts"
		if [ -z "$merged" ]; then
			unchanged "Tern 设置：$ts"
		else
			settings_tmp=$(mktemp "$TERN_DIR/.settings.json.XXXXXX" </dev/null) || die "无法暂存 Tern 设置：$ts"
			printf '%s\n' "$merged" > "$settings_tmp" || die "无法写入 Tern 设置：$ts"
			if [ -f "$ts" ]; then backup "$ts"; fi
			run mv -f "$settings_tmp" "$ts"
			settings_tmp=
			changed "Tern 设置：$ts"
		fi
	}

	install_tern() {
		if command -v tern >/dev/null 2>&1; then
			tern_cli=yes
			dir=$(tern plugin dir </dev/null) || die "无法获取 Tern 插件目录"
			PLUGINS_DIR=$(normalize_path "$dir") || exit 1
			TERN_DIR=$(dirname "$PLUGINS_DIR" </dev/null) || exit 1
		else
			tern_cli=no
			case "$os" in
			windows) dir="$APPDATA/Tern" ;;
			macos) dir="$HOME/Library/Application Support/Tern" ;;
			linux) dir="${XDG_CONFIG_HOME:-$HOME/.config}/tern" ;;
			esac
			TERN_DIR=$(normalize_path "${TERN_CONFIG_DIR:-$dir}") || exit 1
			PLUGINS_DIR="$TERN_DIR/plugins"
		fi
		if [ ! -d "$TERN_DIR" ]; then
			warn "跳过 Tern：未找到 $TERN_DIR，请先安装并启动一次 Tern"
			return
		fi
		install_plugin
		install_tern_settings
	}

	command -v omp >/dev/null 2>&1 || die "未找到 omp，请先安装 Tern（自带 omp）"
	if ! jq -n 1 </dev/null >/dev/null 2>&1; then
		if [ -f "$0" ]; then exec omp sh "$0" "$@" </dev/null; fi
		die "缺少 jq，请将脚本通过管道传给 omp sh"
	fi
	models=no
	case "$#:$*" in
	0:) ;;
	1:--models) models=yes ;;
	*) die "用法：omp sh install.sh [--models]" ;;
	esac

	PLUGIN_ID=omp-desk
	EXT_NAME=compact-tools.ts
	archive_dir= plugin_stage= settings_tmp= BACKUP_DIR=
	changes= current= warnings=
	nl='
'
	trap cleanup 0
	trap 'exit 1' HUP INT TERM
	find_repo

	# OMP_DESK_OS exercises platform branches without requiring each host OS.
	os=${OMP_DESK_OS:-}
	if [ -z "$os" ]; then
		kernel=$(uname -s </dev/null) || die "无法识别系统"
		case "$kernel" in
		MSYS*|MINGW*|CYGWIN*|Windows_NT) os=windows ;;
		Darwin) os=macos ;;
		*) os=linux ;;
		esac
	fi
	case "$os" in windows|macos|linux) ;; *) die "未知系统：$os" ;; esac

	dir=$(omp config path </dev/null) || die "无法获取 omp 配置目录"
	AGENT_DIR=$(normalize_path "$dir") || exit 1
	apply_settings "$REPO_DIR/omp/settings.txt" "omp 配置：$AGENT_DIR"
	if [ "$models" = yes ]; then apply_settings "$REPO_DIR/omp/models.txt" "omp 模型设置"; fi
	if [ "$os" = windows ]; then install_shell_path; fi
	install_omp_files
	install_tern

	printf '\n== 安装摘要 ==\n'
	printf '已更新：%s\n' "${changes:-无}"
	printf '已是最新：%s\n' "${current:-无}"
	if [ -n "$warnings" ]; then printf '警告：%s\n' "$warnings"; fi
	if [ -n "$BACKUP_DIR" ]; then printf '原文件备份在：%s\n' "$BACKUP_DIR"; fi
	printf '%s\n' '请完全退出并重新打开 Tern。' '如果还未登录模型提供商，请运行 omp login。'
}

{ install_omp_desk "$@"; }
