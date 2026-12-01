import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:veloce_lab_go/models/settings_models.dart';
import 'package:veloce_lab_go/screens/settings_agents_tab.dart';
import 'package:veloce_lab_go/screens/settings_messages_tab.dart';
import 'package:veloce_lab_go/screens/settings_plugins_tab.dart';
import 'package:veloce_lab_go/screens/settings_screen.dart';
import 'package:veloce_lab_go/screens/settings_tools_tab.dart';
import 'package:veloce_lab_go/screens/settings_usage_tab.dart';
import 'package:veloce_lab_go/services/chat_controller.dart';
import 'package:veloce_lab_go/services/instance_controller.dart';
import 'package:veloce_lab_go/services/settings_controller.dart';
import 'package:veloce_lab_go/theme/app_theme.dart';

import 'fake_api_client.dart';
import 'settings_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('model parsing', () {
    test('plugin payload parses schema, enums and defaults', () {
      final plugins = parsePlugins(pluginsPayload);

      expect(plugins, hasLength(2));
      final chat = plugins.first;
      expect(chat.displayTitle, 'Advanced Chat');
      expect(chat.schema, isNotNull);
      expect(chat.schema!.properties['retryAttempts']!.defaultValue, 5);
      expect(
        chat.schema!.properties['registrationMode']!.enumValues,
        ['disabled', 'password', 'external', 'any'],
      );
      expect(chat.config['retryAttempts'], 3);
      expect(plugins.last.enabled, isFalse);
    });

    test('message catalog keeps the plugin-wide preference separate', () {
      final catalog = MessageTypeCatalog.fromJson(decodeMap(messageTypesPayload));

      expect(catalog.types, hasLength(3));
      expect(catalog.pluginOrder, ['message', 'advanced-chat']);
      expect(catalog.isPluginEnabled('advanced-chat'), isTrue);
      expect(
        catalog.isTypeEnabled('advanced-chat', 'advanced-chat:approval'),
        isFalse,
      );
      expect(
        catalog.isTypeEnabled('advanced-chat', 'advanced-chat:completed'),
        isTrue,
      );
    });

    test('agents accept list-shaped and string-shaped capability ids', () {
      final agents = parseAgents(agentsPayload);

      expect(agents.first.isDefault, isTrue);
      expect(agents.first.skillIds, isEmpty);
      expect(agents.last.skillIds, ['skill-1']);
      expect(agents.last.knowledgeBaseIds, ['kb-1']);
      expect(agents.last.presetMessages.first.role, 'user');
      expect(agents.last.stream, isTrue);
    });
  });

  group('settings pages', () {
    testWidgets('plugins list opens a configuration page per plugin',
        (tester) async {
      final harness = _Harness()..api.pluginsPayload = pluginsPayload;

      await tester.pumpWidget(harness.wrap(
        SettingsPluginsTab(
          settingsController: harness.settings,
          instanceController: harness.instance,
        ),
      ));
      await tester.pumpAndSettle();

      // The list stays a list: no configuration form is inlined into it.
      expect(find.text('Advanced Chat'), findsOneWidget);
      expect(find.text('@velocelab/advanced-chat'), findsOneWidget);
      expect(find.text('聊天重试次数'), findsNothing);

      // Tapping a plugin opens its own page with the schema-rendered form.
      await tester.tap(find.text('Advanced Chat'));
      await tester.pumpAndSettle();
      expect(find.text('聊天重试次数'), findsOneWidget);
      expect(find.text('连接器在线窗口（秒）'), findsOneWidget);
      expect(find.text('保存配置'), findsOneWidget);
      expect(find.text('已启用'), findsWidgets);

      // Back to the list, then into a plugin with nothing to configure.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Auth Google'));
      await tester.pumpAndSettle();
      expect(find.text('该插件没有可配置项'), findsOneWidget);
      expect(find.text('保存配置'), findsNothing);

      harness.dispose();
    });

    testWidgets('messages page shows switches reflecting saved preferences',
        (tester) async {
      final harness = _Harness()
        ..api.messageTypesPayload = messageTypesPayload
        ..api.messagesPayload = messagesPayload;

      await tester.pumpWidget(harness.wrap(
        SettingsMessagesTab(settingsController: harness.settings),
      ));
      await tester.pumpAndSettle();

      expect(find.text('通知类型'), findsOneWidget);
      expect(find.text('请求审批'), findsOneWidget);
      expect(find.text('任务已完成'), findsOneWidget);

      // Plugin switch on, approval type switch off: the saved preference wins.
      final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
      expect(switches.where((s) => s.value == false), isNotEmpty);

      harness.dispose();
    });

    testWidgets('agents page lists agents and marks the default one',
        (tester) async {
      final harness = _Harness()..api.agentsPayload = agentsPayload;

      await tester.pumpWidget(harness.wrap(
        SettingsAgentsTab(
          chatController: harness.chat,
          instanceController: harness.instance,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('代码审阅助手'), findsOneWidget);
      expect(find.text('Default'), findsOneWidget);
      expect(find.text('默认'), findsOneWidget);
      expect(find.text('技能 1'), findsOneWidget);
      expect(find.text('知识库 1'), findsOneWidget);

      harness.dispose();
    });

    testWidgets('saving plugin config sends the edited values', (tester) async {
      final harness = _Harness()..api.pluginsPayload = pluginsPayload;

      await tester.pumpWidget(harness.wrap(
        SettingsPluginsTab(
          settingsController: harness.settings,
          instanceController: harness.instance,
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Advanced Chat'));
      await tester.pumpAndSettle();

      // Edit the numeric field, then save: the payload must carry the typed
      // value together with the untouched ones.
      final retryField = find.widgetWithText(TextFormField, '聊天重试次数');
      expect(retryField, findsOneWidget);
      await tester.enterText(retryField, '8');

      // The save button sits below the fold of the tap surface in the test
      // viewport, so it is scrolled into view before tapping.
      final saveButton = find.text('保存配置');
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(harness.api.savedPluginConfigs, hasLength(1));
      final payload = harness.api.savedPluginConfigs.single;
      expect(payload['name'], '@velocelab/advanced-chat');
      final config = payload['config'] as Map<String, dynamic>;
      expect(config['retryAttempts'], 8);
      expect(config['connectorOnlineWindowSeconds'], '60');
      expect(find.text('配置已保存'), findsWidgets);

      harness.dispose();
    });

    testWidgets('disabling a plugin posts the action', (tester) async {
      final harness = _Harness()..api.pluginsPayload = pluginsPayload;

      await tester.pumpWidget(harness.wrap(
        SettingsPluginsTab(
          settingsController: harness.settings,
          instanceController: harness.instance,
        ),
      ));
      await tester.pumpAndSettle();

      // The actions live on the plugin's page, not on the list row.
      await tester.tap(find.text('Advanced Chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(PopupMenuButton<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('禁用'));
      await tester.pumpAndSettle();

      expect(harness.api.pluginActions, hasLength(1));
      expect(harness.api.pluginActions.single['action'], 'disable');
      expect(harness.api.pluginActions.single['name'], '@velocelab/advanced-chat');

      harness.dispose();
    });

    testWidgets('toggling a notification type stores the preference',
        (tester) async {
      final harness = _Harness()
        ..api.messageTypesPayload = messageTypesPayload
        ..api.messagesPayload = messagesPayload;

      await tester.pumpWidget(harness.wrap(
        SettingsMessagesTab(settingsController: harness.settings),
      ));
      await tester.pumpAndSettle();

      // The approval toggle starts off (saved preference); flipping it on must
      // be persisted against its own type, not the plugin-wide switch.
      final approvalRow = find.ancestor(
        of: find.text('请求审批'),
        matching: find.byType(Row),
      );
      final approvalSwitch = find.descendant(
        of: approvalRow.first,
        matching: find.byType(Switch),
      );
      await tester.tap(approvalSwitch.first);
      await tester.pumpAndSettle();

      expect(harness.api.messagePreferences, hasLength(1));
      expect(
        harness.api.messagePreferences.single,
        {
          'plugin': 'advanced-chat',
          'type': 'advanced-chat:approval',
          'enabled': true,
        },
      );

      harness.dispose();
    });

    testWidgets('settings root lists every contributed section',
        (tester) async {
      final harness = _Harness()
        ..api.pluginsPayload = pluginsPayload
        ..api.messageTypesPayload = messageTypesPayload;

      // The list is lazy, so the viewport is made tall enough for every row to
      // build without scrolling.
      tester.view.physicalSize = const Size(1200, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.darkTheme(),
        home: SettingsScreen(
          controller: harness.instance,
          chatController: harness.chat,
          settingsController: harness.settings,
          onEnvironmentReset: () {},
          onOpenTerminal: () {},
        ),
      ));
      await tester.pumpAndSettle();

      for (final entry in [
        '账户资料',
        '安全',
        '外观与语言',
        '通知与消息',
        '渠道与模型',
        '助理管理',
        '助手偏好',
        '设备与连接器',
        '外部消息渠道',
        '上游配额监控',
        '连接模式与远程实例',
        '容器环境与构建',
        '后台运行保活',
        '插件管理',
        '已注册工具',
        '使用统计',
        '插件市场与外部源',
        '计费与配额（管理员）',
        '用户管理（管理员）',
        '系统代理与新手引导',
        'PRoot 控制台与日志',
        '关于',
      ]) {
        await tester.scrollUntilVisible(
          find.text(entry),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(entry), findsOneWidget, reason: 'missing $entry');
      }

      harness.dispose();
    });

    testWidgets('usage and tools pages render their empty states',
        (tester) async {
      final harness = _Harness();

      await tester.pumpWidget(harness.wrap(
        SettingsUsageTab(settingsController: harness.settings),
      ));
      await tester.pumpAndSettle();
      expect(find.text('统计区间'), findsOneWidget);
      expect(find.text('筛选'), findsOneWidget);

      await tester.pumpWidget(harness.wrap(
        SettingsToolsTab(settingsController: harness.settings),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('已注册工具'), findsWidgets);

      harness.dispose();
    });
  });
}

/// Wires the controllers the settings pages read. The instance controller is
/// subclassed rather than mocked so the "backend reachable" gate behaves the
/// way it does on device.
class _Harness {
  final FakeVeloceApiClient api = FakeVeloceApiClient();
  late final _FakeInstanceController instance = _FakeInstanceController();
  late final ChatController chat = ChatController(
    instanceController: instance,
    api: api,
  );
  late final SettingsController settings =
      SettingsController(chatController: chat);

  Widget wrap(Widget child) => MaterialApp(
        theme: AppTheme.darkTheme(),
        home: Scaffold(body: child),
      );

  void dispose() {
    settings.dispose();
    chat.dispose();
    instance.dispose();
  }
}

class _FakeInstanceController extends InstanceController {
  @override
  bool get httpHealthy => true;

  /// The update check talks to the platform channel, which does not exist in a
  /// widget test; an empty result keeps the page's own empty state exercised.
  @override
  Future<List<PluginUpdateInfo>> checkPluginUpdates({
    List<String> plugins = const [],
  }) async =>
      const [];
}
