import 'dart:convert';

import 'package:veloce_lab_go/models/chat_models.dart';
import 'package:veloce_lab_go/models/settings_models.dart';
import 'package:veloce_lab_go/services/veloce_api_client.dart';

import 'settings_fixtures.dart';

/// In-memory [VeloceApiClient] for widget tests. Only the settings routes the
/// pages under test call are wired; anything else throws (via `noSuchMethod`)
/// so a page that starts depending on a new endpoint fails loudly instead of
/// silently rendering an empty state.
class FakeVeloceApiClient implements VeloceApiClient {
  String? pluginsPayload;
  String? messageTypesPayload;
  String? messagesPayload;
  String? agentsPayload;

  /// Records the calls the pages make, so a test can assert the exact payload
  /// that would have gone over the wire.
  final List<Map<String, dynamic>> savedPluginConfigs = [];
  final List<Map<String, dynamic>> pluginActions = [];
  final List<Map<String, dynamic>> messagePreferences = [];

  @override
  String baseUrl = 'http://127.0.0.1:3000';

  @override
  String? bearerToken;

  @override
  bool get hasSessionCookie => true;

  @override
  String? get cookieHeader => 'veloce_session=test';

  @override
  void setCookieHeader(String? value) {}

  @override
  Future<({List<ManagedPluginItem> plugins, PluginConfigMeta? configMeta})>
      fetchManagedPluginsWithMeta() async {
    final raw = pluginsPayload;
    if (raw == null) return (plugins: const <ManagedPluginItem>[], configMeta: null);
    final map = decodeMap(raw);
    final rawMeta = map['configMeta'];
    return (
      plugins: parsePlugins(raw),
      configMeta: rawMeta is Map
          ? PluginConfigMeta.fromJson(Map<String, dynamic>.from(rawMeta))
          : null,
    );
  }

  @override
  Future<List<ManagedPluginItem>> fetchManagedPlugins() async {
    final raw = pluginsPayload;
    if (raw == null) return const [];
    return parsePlugins(raw);
  }

  @override
  Future<MessageTypeCatalog> fetchMessageTypes() async {
    final raw = messageTypesPayload;
    if (raw == null) return const MessageTypeCatalog();
    return MessageTypeCatalog.fromJson(decodeMap(raw));
  }

  @override
  Future<List<UserMessageItem>> fetchMessages() async {
    final raw = messagesPayload;
    if (raw == null) return const [];
    return (decodeMap(raw)['messages'] as List)
        .whereType<Map>()
        .map((e) => UserMessageItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  @override
  Future<List<AgentItem>> fetchAgents() async {
    final raw = agentsPayload;
    if (raw == null) return const [];
    return parseAgents(raw);
  }

  @override
  Future<void> savePluginConfig(String name, Map<String, dynamic> config) async {
    savedPluginConfigs.add({'name': name, 'config': config});
    pluginsPayload = jsonEncode({
      'plugins': [
        {
          'name': name,
          'module': name,
          'title': name,
          'enabled': true,
          'status': 'enabled',
          'depend': <String>[],
          'provide': <String>[],
          'dependents': <String>[],
          'schema': null,
          'config': config,
        },
      ],
    });
  }

  @override
  Future<void> pluginAction({
    required String name,
    required String action,
    Map<String, dynamic>? config,
  }) async {
    pluginActions.add({'name': name, 'action': action, if (config != null) 'config': config});
    pluginsPayload = jsonEncode({
      'plugins': [
        {
          'name': name,
          'module': name,
          'title': name,
          'enabled': action == 'enable',
          'status': action == 'enable' ? 'enabled' : 'disabled',
          'depend': <String>[],
          'provide': <String>[],
          'dependents': <String>[],
          'schema': null,
          'config': config ?? <String, dynamic>{},
        },
      ],
    });
  }

  @override
  Future<void> setMessagePreference({
    required String plugin,
    String type = '',
    required bool enabled,
  }) async {
    messagePreferences.add({'plugin': plugin, 'type': type, 'enabled': enabled});
  }

  @override
  Future<List<RegisteredToolItem>> fetchRegisteredTools() async => const [];

  @override
  Future<List<AdminChannelItem>> fetchAdminChannels() async => const [];

  @override
  Future<List<String>> fetchChannelAdapters() async => const [];

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(
        'FakeVeloceApiClient did not stub ${invocation.memberName}',
      );
}