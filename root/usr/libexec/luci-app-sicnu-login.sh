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

add_interface() {
	local iface="$1"

	[ -n "$iface" ] || return 0
	case " $CFG_INTERFACES " in
		*" $iface "*) ;;
		*) CFG_INTERFACES="${CFG_INTERFACES:+$CFG_INTERFACES }$iface" ;;
	esac
}

add_interfaces() {
	local raw item

	raw=$(printf '%s' "$1" | tr ',;' '  ')
	for item in $raw; do
		add_interface "$item"
	done
}

MWAN3_FOUND=""
_mwan3_iface_cb() {
	local name="$1" enabled family

	config_get_bool enabled "$name" enabled 1
	[ "$enabled" = "1" ] || return 0

	config_get family "$name" family ipv4
	[ "$family" != "ipv6" ] || return 0

	MWAN3_FOUND="${MWAN3_FOUND:+$MWAN3_FOUND }$name"
}

discover_mwan3() {
	[ -f /etc/config/mwan3 ] || return 0

	if command -v config_load >/dev/null 2>&1 && command -v config_foreach >/dev/null 2>&1; then
		MWAN3_FOUND=""
		config_load mwan3
		config_foreach _mwan3_iface_cb interface
		printf '%s' "$MWAN3_FOUND"
		return 0
	fi

	awk '
		function flush() {
			if (insec && name != "" && enabled != "0" && family != "ipv6")
				printf "%s ", name
		}
		/^[ \t]*config[ \t]+interface([ \t]|$)/ {
			flush()
			insec=1
			name=$3
			enabled="1"
			family="ipv4"
			gsub(/["\047]/, "", name)
			next
		}
		/^[ \t]*config[ \t]/ {
			flush()
			insec=0
			next
		}
		insec && /^[ \t]*option[ \t]+enabled[ \t]/ {
			enabled=$3
			gsub(/["\047]/, "", enabled)
			next
		}
		insec && /^[ \t]*option[ \t]+family[ \t]/ {
			family=$3
			gsub(/["\047]/, "", family)
			next
		}
		END { flush() }
	' /etc/config/mwan3
}

load_config() {
	CFG_ENABLED=1
	CFG_INTERFACE=wan
	CFG_INTERFACES_RAW=
	CFG_INTERFACES=
	CFG_MWAN3_AUTO=1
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
		config_get CFG_INTERFACES_RAW main interfaces ''
		config_get_bool CFG_MWAN3_AUTO main mwan3_auto 1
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

	# Explicit "interfaces" takes precedence; otherwise keep legacy single "interface".
	if [ -n "$CFG_INTERFACES_RAW" ]; then
		add_interfaces "$CFG_INTERFACES_RAW"
	else
		add_interfaces "$CFG_INTERFACE"
	fi

	# With mwan3, automatically include all enabled IPv4 mwan3 interfaces.
	if [ "$CFG_MWAN3_AUTO" = "1" ]; then
		add_interfaces "$(discover_mwan3)"
	fi

	[ -n "$CFG_INTERFACES" ] || CFG_INTERFACES=wan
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

interface_count() {
	local n=0 iface

	for iface in $CFG_INTERFACES; do
		n=$((n + 1))
	done
	printf '%s' "$n"
}

# Perform one login request through a specific logical WAN interface.
# Config must already be loaded. The second argument controls whether the
# interface name is included in the returned text (useful for multiple WANs).
login_iface() {
	local iface="$1"
	local multi="$2"
	local dev account_full account_suffix enc_account enc_password url resp snippet

	dev=$(resolve_device "$iface")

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
		log_msg info "登录成功（接口 ${iface}/${dev}）"
		if [ "$multi" = "1" ]; then
			printf '登录成功（%s）\n' "$iface"
		else
			printf '登录成功\n'
		fi
		return 0
	fi

	snippet=$(printf '%s' "$resp" | tr '\r\n' ' ' | cut -c 1-200)
	if [ -z "$snippet" ]; then
		log_msg error "登录失败：接口无响应或网络不可达（接口 ${iface}/${dev}）"
		if [ "$multi" = "1" ]; then
			printf '登录失败（%s）：接口无响应或网络不可达\n' "$iface"
		else
			printf '登录失败：接口无响应或网络不可达\n'
		fi
	else
		log_msg error "登录失败（接口 ${iface}/${dev}）：${snippet}"
		if [ "$multi" = "1" ]; then
			printf '登录失败（%s）：%s\n' "$iface" "$snippet"
		else
			printf '登录失败：%s\n' "$snippet"
		fi
	fi
	return 1
}

login() {
	local iface multi=0 all_ok=1

	load_config

	if [ -z "$CFG_ACCOUNT" ] || [ -z "$CFG_PASSWORD" ]; then
		log_msg error "账号或密码未填写，无法登录"
		printf '账号或密码未填写\n'
		return 1
	fi

	[ "$(interface_count)" -gt 1 ] && multi=1

	for iface in $CFG_INTERFACES; do
		login_iface "$iface" "$multi" || all_ok=0
	done

	[ "$all_ok" = "1" ]
}

once() {
	local iface dev multi=0 all_ok=1

	load_config

	if [ -z "$CFG_ACCOUNT" ] || [ -z "$CFG_PASSWORD" ]; then
		log_msg error "账号或密码未填写"
		printf '账号或密码未填写\n'
		return 1
	fi

	[ "$(interface_count)" -gt 1 ] && multi=1

	for iface in $CFG_INTERFACES; do
		dev=$(resolve_device "$iface")
		if is_online "$dev"; then
			log_msg info "当前已在线，无需登录（接口 ${iface}/${dev}）"
			if [ "$multi" = "1" ]; then
				printf '在线（%s）\n' "$iface"
			else
				printf '在线\n'
			fi
		else
			login_iface "$iface" "$multi" || all_ok=0
		fi
	done

	[ "$all_ok" = "1" ]
}

check() {
	local iface dev multi=0 all_ok=1

	load_config

	[ "$(interface_count)" -gt 1 ] && multi=1

	for iface in $CFG_INTERFACES; do
		dev=$(resolve_device "$iface")
		if is_online "$dev"; then
			[ "$multi" = "1" ] && printf '%s online\n' "$iface"
		else
			all_ok=0
			[ "$multi" = "1" ] && printf '%s offline\n' "$iface"
		fi
	done

	if [ "$multi" = "0" ]; then
		if [ "$all_ok" = "1" ]; then
			printf 'online\n'
		else
			printf 'offline\n'
		fi
	fi

	[ "$all_ok" = "1" ]
}

iface_key() {
	printf '%s' "$1" | tr -c 'A-Za-z0-9_' '_'
}

STATE_DB=""
state_get() {
	local key="$1" rest="$STATE_DB" item

	while [ -n "$rest" ]; do
		item=${rest%%|*}
		rest=${rest#*|}
		case "$item" in
			"$key="*) printf '%s' "${item#*=}"; return 0 ;;
		esac
	done
	return 0
}

state_set() {
	local key="$1" val="$2" rest="$STATE_DB" item new=""

	while [ -n "$rest" ]; do
		item=${rest%%|*}
		rest=${rest#*|}
		[ -n "$item" ] || continue
		case "$item" in
			"$key="*) ;;
			*) new="${new}${item}|" ;;
		esac
	done
	STATE_DB="${new}${key}=${val}|"
}

daemon() {
	local last_state=""
	local iface dev key st

	while :; do
		load_config

		if [ "$CFG_ENABLED" != "1" ]; then
			if [ "$last_state" != "disabled" ]; then
				log_msg info "插件已禁用，等待启用"
				last_state="disabled"
			fi
			STATE_DB=""
			sleep 10
			continue
		fi

		if [ -z "$CFG_ACCOUNT" ] || [ -z "$CFG_PASSWORD" ]; then
			if [ "$last_state" != "unconfigured" ]; then
				log_msg warning "账号或密码未填写，等待配置"
				last_state="unconfigured"
			fi
			STATE_DB=""
			sleep "$CFG_CHECK_INTERVAL"
			continue
		fi

		for iface in $CFG_INTERFACES; do
			dev=$(resolve_device "$iface")
			key=$(iface_key "$iface")
			st=$(state_get "$key")

			if is_online "$dev"; then
				if [ "$st" != "online" ]; then
					log_msg info "网络在线（接口 ${iface}/${dev}）"
					state_set "$key" online
				fi
			else
				log_msg warning "检测到网络离线（接口 ${iface}/${dev}），尝试登录"
				if login_iface "$iface" 0 >/dev/null 2>&1; then
					state_set "$key" online
				else
					state_set "$key" offline
				fi
			fi
		done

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
