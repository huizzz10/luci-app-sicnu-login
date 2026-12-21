'use strict';
'require view';
'require form';
'require uci';
'require fs';
'require ui';

return view.extend({
	load: function() {
		return uci.load('luci-app-sicnu-login');
	},

	render: function() {
		var m, s, o;

		m = new form.Map('luci-app-sicnu-login',
			_('校园网自动登录'),
			_('四川师范大学遂宁校区校园网 ePortal 自动检测并登录（v1.4.0，支持多 WAN / mwan3）。'));

		s = m.section(form.NamedSection, 'main', 'login', _('登录设置'));
		s.addremove = false;
		s.anonymous = false;

		s.tab('basic', _('基本设置'));
		s.tab('advanced', _('高级设置'));

		o = s.taboption('basic', form.Flag, 'enabled', _('启用'));
		o.default = '1';
		o.rmempty = false;
		o.description = _('启用后后台守护进程会定时检测并在掉线时自动登录。');

		o = s.taboption('basic', form.Value, 'interfaces', _('多 WAN 接口列表'));
		o.placeholder = 'wan wan2 wan3';
		o.description = _('可选，多个逻辑接口用空格或逗号分隔（与 mwan3 中的接口名一致，如 wan wanb）。填写后将忽略下方单个“WAN 接口”字段；留空则使用下方字段。');

		o = s.taboption('basic', form.Flag, 'mwan3_auto', _('自动发现 mwan3 接口'));
		o.default = '1';
		o.rmempty = false;
		o.description = _('自动读取 /etc/config/mwan3 中已启用的 IPv4 接口并加入检测/登录列表，配合 mwan3 多 WAN 使用。');

		o = s.taboption('basic', form.Value, 'interface', _('WAN 接口（单个）'));
		o.default = 'wan';
		o.rmempty = false;
		o.description = _('兼容旧配置的单个网络接口逻辑名，一般为 wan；仅在上方“多 WAN 接口列表”留空时生效。');

		o = s.taboption('basic', form.Value, 'account', _('账号'));
		o.placeholder = '你的学号';
		o.rmempty = false;
		o.description = _('只需填写学号，插件会自动拼接 ,0, 前缀和运营商后缀。');

		o = s.taboption('basic', form.ListValue, 'carrier', _('运营商'));
		o.widget = 'radio';
		o.orientation = 'horizontal';
		o.default = 'ct';
		o.rmempty = false;
		o.value('ct', _('中国电信 (@ct)'));
		o.value('cmcc', _('中国移动 (@cmcc)'));
		o.value('cucc', _('中国联通 (@cucc)'));
		o.value('custom', _('自定义后缀'));
		o.description = _('选择校园网出口运营商，插件会自动拼接对应的账号后缀。');

		o = s.taboption('basic', form.Value, 'password', _('密码'));
		o.password = true;
		o.rmempty = false;

		o = s.taboption('basic', form.Value, 'check_interval', _('检测间隔（秒）'));
		o.default = '60';
		o.datatype = 'range(10,3600)';
		o.rmempty = false;
		o.description = _('每隔多少秒检测一次网络状态，范围 10 ~ 3600 秒。');

		o = s.taboption('basic', form.Value, 'portal_url', _('登录接口地址'));
		o.default = 'http://10.16.1.242:801/eportal/portal/login';
		o.rmempty = false;

		o = s.taboption('basic', form.Button, '_test_login');
		o.inputtitle = _('立即登录');
		o.inputstyle = 'apply';
		o.onclick = function() {
			return fs.exec('/usr/libexec/luci-app-sicnu-login.sh', [ 'login' ]).then(function(res) {
				var out = ((res.stdout || '') + '\n' + (res.stderr || '')).trim();
				if (res.code === 0) {
					ui.addNotification(null, E('p', out || _('登录成功')), 'info');
				} else {
					ui.addNotification(null, E('p', out || _('登录失败')), 'warning');
				}
			}).catch(function(err) {
				ui.addNotification(null, E('p', _('调用登录脚本失败：') + (err && err.message ? err.message : err)), 'error');
			});
		};

		o = s.taboption('advanced', form.Value, 'account_prefix', _('账号前缀'));
		o.default = ',0,';
		o.placeholder = ',0,';
		o.description = _('拼接到账号前面作为 user_account，默认 ,0,。');

		o = s.taboption('advanced', form.Value, 'account_suffix', _('账号后缀'));
		o.default = '@ct';
		o.placeholder = '@ct';
		o.depends('carrier', 'custom');
		o.description = _('仅在运营商选择“自定义后缀”时生效；账号中已带 @ 时不重复拼接。');

		o = s.taboption('advanced', form.Value, 'callback', _('callback'));
		o.default = 'dr1003';
		o.placeholder = 'dr1003';

		o = s.taboption('advanced', form.Value, 'login_method', _('login_method'));
		o.default = '1';
		o.placeholder = '1';

		o = s.taboption('advanced', form.Value, 'terminal_type', _('terminal_type'));
		o.default = '1';
		o.placeholder = '1';

		o = s.taboption('advanced', form.Value, 'probe_url', _('检测地址（probe_url）'));
		o.default = 'http://connect.rom.miui.com/generate_204';
		o.placeholder = 'http://connect.rom.miui.com/generate_204';
		o.description = _('通过 WAN 请求该地址，返回 HTTP 204 视为在线。');

		o = s.taboption('advanced', form.Value, 'probe_host', _('检测主机（probe_host）'));
		o.default = '223.5.5.5';
		o.placeholder = '223.5.5.5';
		o.description = _('HTTP 检测失败时 ping 该地址，成功也视为在线。');

		return m.render();
	}
});
