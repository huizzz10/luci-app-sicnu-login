#!/bin/sh
# SICNU Suining campus network ePortal auto login

LOG_FILE="/var/log/luci-app-sicnu-login.log"
LOG_MAX_BYTES=65536
LOG_KEEP_LINES=200

[ -f /lib/functions.sh ] && . /lib/functions.sh

log_msg() {
	local level="$1"
	shift
	local msg="$*"
	local ts size prio

	ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)

	[ -d /var/log ] || mkdir -p /var/log 2>/dev/null
	if [ -n "$LOG_FILE" ]; then
		printf '%s [%s] %s\n' "$ts" "$level" "$msg" >> "$LOG_FILE" 2>/dev/null
		size=$(wc -c < "$LOG_FILE" 2>/dev/null)
		case "$size" in
			''|*[!0-9]*) ;;
			*)
				if [ "$size" -gt "$LOG_MAX_BYTES" ]; then
					tail -n "$LOG_KEEP_LINES" "$LOG_FILE" > "${LOG_FILE}.tmp" 2>/dev/null \
						&& mv "${LOG_FILE}.tmp" "$LOG_FILE" 2>/dev/null
				fi
				;;
		esac
	fi

	case "$level" in
		error) prio="err" ;;
		warning) prio="warning" ;;
		*) prio="notice" ;;
	esac
	if command -v logger >/dev/null 2>&1; then
		logger -t 'luci-app-sicnu-login' -p "daemon.${prio}" "$msg" 2>/dev/null
	fi
}

load_config() {
	CFG_ENABLED=1
	CFG_INTERFACE=wan
	CFG_ACCOUNT=
	CFG_PASSWORD=
	CFG_CARRIER='ct'
	CFG_ACCOUNT_PREFIX=',0,'
	CFG_ACCOUNT_SUFFIX='@ct'
	CFG_PORTAL_URL='http://10.16.1.242:801/eportal/portal/login'
	CFG_CALLBACK=dr1003
	CFG_LOGIN_METHOD=1
	CFG_TERMINAL_TYPE=1
	CFG_CHECK_INTERVAL=60
	CFG_PROBE_URL='http://connect.rom.miui.com/generate_204'
	CFG_PROBE_HOST='223.5.5.5'

	if [ -f '/etc/config/luci-app-sicnu-login' ] && command -v config_load >/dev/null 2>&1; then
		config_load 'luci-app-sicnu-login'
		config_get_bool CFG_ENABLED main enabled 1
		config_get CFG_INTERFACE main interface wan
		config_get CFG_ACCOUNT main account ''
		config_get CFG_PASSWORD main password ''
		config_get CFG_CARRIER main carrier ct
		config_get CFG_ACCOUNT_PREFIX main account_prefix ',0,'
		config_get CFG_ACCOUNT_SUFFIX main account_suffix '@ct'
		config_get CFG_PORTAL_URL main portal_url 'http://10.16.1.242:801/eportal/portal/login'
		config_get CFG_CALLBACK main callback dr1003
		config_get CFG_LOGIN_METHOD main login_method 1
		config_get CFG_TERMINAL_TYPE main terminal_type 1
		config_get CFG_CHECK_INTERVAL main check_interval 60
		config_get CFG_PROBE_URL main probe_url 'http://connect.rom.miui.com/generate_204'
		config_get CFG_PROBE_HOST main probe_host '223.5.5.5'
	fi

	[ -n "$CFG_INTERFACE" ] || CFG_INTERFACE=wan
	[ -n "$CFG_ACCOUNT_PREFIX" ] || CFG_ACCOUNT_PREFIX=',0,'
	[ -n "$CFG_PORTAL_URL" ] || CFG_PORTAL_URL='http://10.16.1.242:801/eportal/portal/login'
	[ -n "$CFG_CALLBACK" ] || CFG_CALLBACK=dr1003
	[ -n "$CFG_LOGIN_METHOD" ] || CFG_LOGIN_METHOD=1
	[ -n "$CFG_TERMINAL_TYPE" ] || CFG_TERMINAL_TYPE=1
	[ -n "$CFG_PROBE_URL" ] || CFG_PROBE_URL='http://connect.rom.miui.com/generate_204'
	[ -n "$CFG_PROBE_HOST" ] || CFG_PROBE_HOST='223.5.5.5'

	case "$CFG_CHECK_INTERVAL" in
		''|*[!0-9]*) CFG_CHECK_INTERVAL=60 ;;
	esac
	if [ "$CFG_CHECK_INTERVAL" -lt 10 ]; then
		CFG_CHECK_INTERVAL=10
	elif [ "$CFG_CHECK_INTERVAL" -gt 3600 ]; then
		CFG_CHECK_INTERVAL=3600
	fi
}

# Byte-wise URL encoding using only shell builtins (no od/awk dependency).
urlencode() {
	local LC_ALL=C
	local s="$1"
	local out=""
	local c code

	while [ -n "$s" ]; do
		c=${s%"${s#?}"}
		s=${s#?}
		case "$c" in
			[A-Za-z0-9._~-])
				out="$out$c"
				continue
				;;
		esac
		code=$(printf '%d' "'$c")
		out="$out$(printf '%%%02X' "$code")"
	done

	printf '%s' "$out"
}

resolve_device() {
	local iface="$1"
	local dev=""

	[ -n "$iface" ] || iface=wan

	if [ -f /lib/functions/network.sh ]; then
		. /lib/functions/network.sh
		if command -v network_get_l3_device >/dev/null 2>&1; then
			network_get_l3_device dev "$iface" 2>/dev/null \
				&& [ -n "$dev" ] \
				&& { printf '%s\n' "$dev"; return 0; }
		fi
		if command -v network_get_device >/dev/null 2>&1; then
			network_get_device dev "$iface" 2>/dev/null \
				&& [ -n "$dev" ] \
				&& { printf '%s\n' "$dev"; return 0; }
		fi
	fi

	if command -v ubus >/dev/null 2>&1; then
		dev=$(ubus call "network.interface.${iface}" status 2>/dev/null \
			| sed -n 's/.*"l3_device"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
			| head -n 1)
		if [ -z "$dev" ]; then
			dev=$(ubus call "network.interface.${iface}" status 2>/dev/null \
				| sed -n 's/.*"device"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
				| head -n 1)
		fi
		if [ -n "$dev" ]; then
			printf '%s\n' "$dev"
			return 0
		fi
	fi

	printf '%s\n' "$iface"
}

is_online() {
	local dev="$1"
	local code

	if [ -n "$dev" ]; then
		code=$(curl -s -o /dev/null -w '%{http_code}' --connect-timeout 3 --max-time 5 \
			--interface "$dev" "$CFG_PROBE_URL" 2>/dev/null)
	else
		code=$(curl -s -o /dev/null -w '%{http_code}' --connect-timeout 3 --max-time 5 \
			"$CFG_PROBE_URL" 2>/dev/null)
	fi
	[ "$code" = "204" ] && return 0

	if [ -n "$dev" ]; then
		ping -c 1 -W 2 -I "$dev" "$CFG_PROBE_HOST" >/dev/null 2>&1 && return 0
	else
		ping -c 1 -W 2 "$CFG_PROBE_HOST" >/dev/null 2>&1 && return 0
	fi

	return 1
}

login() {
	load_config

	if [ -z "$CFG_ACCOUNT" ] || [ -z "$CFG_PASSWORD" ]; then
		log_msg error "账号或密码未填写，无法登录"
		printf '账号或密码未填写\n'
		return 1
	fi

	local dev account_full account_suffix enc_account enc_password url resp snippet

	dev=$(resolve_device "$CFG_INTERFACE")
	case "$CFG_CARRIER" in
		ct) account_suffix='@ct' ;;
		cmcc) account_suffix='@cmcc' ;;
		cucc) account_suffix='@cucc' ;;
		custom) account_suffix="$CFG_ACCOUNT_SUFFIX" ;;
		*) account_suffix="$CFG_ACCOUNT_SUFFIX" ;;
	esac
	account_full="${CFG_ACCOUNT_PREFIX}${CFG_ACCOUNT}"
	case "$CFG_ACCOUNT" in
		*@*) ;;
		*) account_full="${account_full}${account_suffix}" ;;
	esac
	enc_account=$(urlencode "$account_full")
	enc_password=$(urlencode "$CFG_PASSWORD")
	url="${CFG_PORTAL_URL}?callback=${CFG_CALLBACK}&login_method=${CFG_LOGIN_METHOD}&user_account=${enc_account}&user_password=${enc_password}&terminal_type=${CFG_TERMINAL_TYPE}"

	if [ -n "$dev" ]; then
		resp=$(curl -s --connect-timeout 5 --max-time 10 --interface "$dev" "$url" 2>/dev/null)
	else
		resp=$(curl -s --connect-timeout 5 --max-time 10 "$url" 2>/dev/null)
	fi

	if printf '%s' "$resp" | grep -Eq '"result"[[:space:]]*:[[:space:]]*("1"|1)([^0-9]|$)'; then
		log_msg info "登录成功（接口 ${CFG_INTERFACE}/${dev}）"
		printf '登录成功\n'
		return 0
	fi

	snippet=$(printf '%s' "$resp" | tr '\r\n' ' ' | cut -c 1-200)
	if [ -z "$snippet" ]; then
		log_msg error "登录失败：接口无响应或网络不可达（接口 ${CFG_INTERFACE}/${dev}）"
		printf '登录失败：接口无响应或网络不可达\n'
	else
		log_msg error "登录失败：${snippet}"
		printf '登录失败：%s\n' "$snippet"
	fi
	return 1
}

once() {
	local dev

	load_config

	if [ -z "$CFG_ACCOUNT" ] || [ -z "$CFG_PASSWORD" ]; then
		log_msg error "账号或密码未填写"
		printf '账号或密码未填写\n'
		return 1
	fi

	dev=$(resolve_device "$CFG_INTERFACE")
	if is_online "$dev"; then
		log_msg info "当前已在线，无需登录（接口 ${CFG_INTERFACE}/${dev}）"
		printf '在线\n'
		return 0
	fi

	login
}

check() {
	local dev

	load_config
	dev=$(resolve_device "$CFG_INTERFACE")
	if is_online "$dev"; then
		printf 'online\n'
		return 0
	fi
	printf 'offline\n'
	return 1
}

daemon() {
	local last_state=""
	local dev

	while :; do
		load_config

		if [ "$CFG_ENABLED" != "1" ]; then
			if [ "$last_state" != "disabled" ]; then
				log_msg info "插件已禁用，等待启用"
				last_state="disabled"
			fi
			sleep 10
			continue
		fi

		if [ -z "$CFG_ACCOUNT" ] || [ -z "$CFG_PASSWORD" ]; then
			if [ "$last_state" != "unconfigured" ]; then
				log_msg warning "账号或密码未填写，等待配置"
				last_state="unconfigured"
			fi
			sleep "$CFG_CHECK_INTERVAL"
			continue
		fi

		dev=$(resolve_device "$CFG_INTERFACE")

		if is_online "$dev"; then
			if [ "$last_state" != "online" ]; then
				log_msg info "网络在线（接口 ${CFG_INTERFACE}/${dev}）"
				last_state="online"
			fi
		else
			log_msg warning "检测到网络离线（接口 ${CFG_INTERFACE}/${dev}），尝试登录"
			if login >/dev/null 2>&1; then
				last_state="online"
			else
				last_state="offline"
			fi
		fi

		sleep "$CFG_CHECK_INTERVAL"
	done
}

case "${1:-daemon}" in
	daemon) daemon ;;
	login) login ;;
	once) once ;;
	check) check ;;
	*)
		printf 'Usage: %s {daemon|login|once|check}\n' "$0" >&2
		exit 1
		;;
esac
