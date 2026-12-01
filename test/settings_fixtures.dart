import 'dart:convert';

import 'package:veloce_lab_go/models/chat_models.dart';
import 'package:veloce_lab_go/models/settings_models.dart';

/// Fixtures are the shapes the running Veloce Lab build actually returns, so a
/// field rename in the server surfaces here rather than as an empty page.

final String pluginsPayload = jsonEncode({
  'plugins': [
    {
      'name': '@velocelab/advanced-chat',
      'module': '@velocelab/advanced-chat',
      'title': 'Advanced Chat',
      'enabled': true,
      'status': 'enabled',
      'depend': ['adapters'],
      'optional': <String>[],
      'provide': ['advanced-chat'],
      'dependents': <String>[],
      'schema': {
        'type': 'object',
        'properties': {
          'retryAttempts': {
            'type': 'number',
            'description': '聊天重试次数',
            'defaultValue': 5,
          },
          'connectorOnlineWindowSeconds': {
            'type': 'string',
            'description': '连接器在线窗口（秒）',
            'defaultValue': '60',
          },
          'registrationMode': {
            'type': 'string',
            'description': '允许自助注册的方式',
            'defaultValue': 'disabled',
            'enum': ['disabled', 'password', 'external', 'any'],
          },
        },
      },
      'config': {'retryAttempts': 3, 'connectorOnlineWindowSeconds': '60'},
    },
    {
      'name': '@velocelab/auth-google',
      'module': '@velocelab/auth-google',
      'title': 'Auth Google',
      'enabled': false,
      'status': 'disabled',
      'depend': <String>[],
      'provide': <String>[],
      'dependents': <String>[],
      'schema': {'type': 'object', 'properties': <String, dynamic>{}},
      'config': <String, dynamic>{},
    },
  ],
});

final String messageTypesPayload = jsonEncode({
  'types': [
    {'id': 'message:test', 'plugin': 'message', 'label': '测试消息'},
    {
      'id': 'advanced-chat:completed',
      'plugin': 'advanced-chat',
      'label': '任务完成',
    },
    {
      'id': 'advanced-chat:approval',
      'plugin': 'advanced-chat',
      'label': '请求审批',
    },
  ],
  'preferences': [
    {
      'plugin': 'advanced-chat',
      'type': 'advanced-chat:approval',
      'enabled': false,
    },
  ],
});

final String messagesPayload = jsonEncode({
  'messages': [
    {
      'id': 7,
      'title': '任务已完成',
      'subtitle': '会话「重构设置页」已完成',
      'type': 'advanced-chat:completed',
      'source': 'advanced-chat',
      'read': 0,
      'updated_at': '2026-12-01T04:00:00.000Z',
    },
  ],
});

/// The server returns capability ids either as JSON arrays or as JSON-encoded
/// strings, so the fixture carries both shapes.
final String agentsPayload = jsonEncode([
  {
    'id': 'default',
    'user_id': 1,
    'name': 'Default',
    'prompt': 'You are a helpful assistant.',
    'default_model': '',
    'user_channel_id': null,
    'stream': 0,
    'skill_ids': '[]',
    'mcp_server_ids': '[]',
    'knowledge_base_ids': '[]',
    'preset_messages': '[]',
    'stable_id': 'default',
    'is_default': true,
  },
  {
    'id': 'reviewer',
    'user_id': 1,
    'name': '代码审阅助手',
    'prompt': 'Review the diff.',
    'default_model': 'deepseek-v4.1-flash-1017',
    'user_channel_id': 1,
    'stream': 1,
    'skill_ids': jsonEncode(['skill-1']),
    'mcp_server_ids': jsonEncode(<String>[]),
    'knowledge_base_ids': jsonEncode(['kb-1']),
    'preset_messages': jsonEncode([
      {'role': 'user', 'content': '请先阅读 CONTRIBUTING.md'},
    ]),
    'stable_id': 'reviewer',
    'is_default': false,
  },
]);

Map<String, dynamic> decodeMap(String raw) =>
    Map<String, dynamic>.from(jsonDecode(raw) as Map);

List<dynamic> decodeList(String raw) => jsonDecode(raw) as List;

List<ManagedPluginItem> parsePlugins(String raw) =>
    (decodeMap(raw)['plugins'] as List)
        .whereType<Map>()
        .map((e) => ManagedPluginItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

List<AgentItem> parseAgents(String raw) => decodeList(raw)
    .whereType<Map>()
    .map((e) => AgentItem.fromJson(Map<String, dynamic>.from(e)))
    .toList();