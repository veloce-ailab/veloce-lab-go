import 'dart:convert';

class ChannelCatalogItem {
  final int id;
  final String name;
  final bool enabled;
  final List<String> models;
  final Map<String, String> modelIcons;

  const ChannelCatalogItem({
    required this.id,
    required this.name,
    this.enabled = true,
    this.models = const [],
    this.modelIcons = const {},
  });

  factory ChannelCatalogItem.fromJson(Map<String, dynamic> json) {
    final rawModels = json['models'];
    final models = rawModels is List
        ? rawModels.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[];
    final rawIcons = json['model_icons'];
    final icons = <String, String>{};
    if (rawIcons is Map) {
      rawIcons.forEach((k, v) {
        if (k != null && v != null) icons[k.toString()] = v.toString();
      });
    }
    return ChannelCatalogItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] as String?) ?? 'Channel',
      enabled: json['enabled'] != false,
      models: models,
      modelIcons: icons,
    );
  }
}

class WorkspaceItem {
  final String id;
  final String name;
  final String location;
  final String path;
  final String model;
  final String agent;
  final String deviceId;
  final String updatedAt;

  const WorkspaceItem({
    required this.id,
    required this.name,
    this.location = 'device',
    this.path = '/root/workspace',
    this.model = '',
    this.agent = '',
    this.deviceId = '',
    this.updatedAt = '',
  });

  factory WorkspaceItem.fromJson(Map<String, dynamic> json) {
    return WorkspaceItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Workspace').toString(),
      location: (json['location'] ?? 'device').toString(),
      path: (json['path'] ?? '').toString(),
      model: (json['model'] ?? '').toString(),
      agent: (json['agent'] ?? '').toString(),
      deviceId: (json['device_id'] ?? '').toString(),
      updatedAt: (json['updated_at'] ?? '').toString(),
    );
  }
}

class AgentItem {
  final String id;
  final String name;
  final String prompt;
  final String defaultModel;
  final int? userChannelId;
  final bool stream;
  final bool isDefault;
  final List<String> skillIds;
  final List<String> mcpServerIds;
  final List<String> knowledgeBaseIds;
  final List<AgentPresetMessage> presetMessages;

  const AgentItem({
    required this.id,
    required this.name,
    this.prompt = '',
    this.defaultModel = '',
    this.userChannelId,
    this.stream = true,
    this.isDefault = false,
    this.skillIds = const [],
    this.mcpServerIds = const [],
    this.knowledgeBaseIds = const [],
    this.presetMessages = const [],
  });

  factory AgentItem.fromJson(Map<String, dynamic> json) {
    return AgentItem(
      id: (json['id'] ?? json['stable_id'] ?? '').toString(),
      name: (json['name'] ?? 'Agent').toString(),
      prompt: (json['prompt'] ?? json['description'] ?? '').toString(),
      defaultModel:
          (json['default_model'] ?? json['model_name'] ?? json['model'] ?? '')
              .toString(),
      userChannelId: (json['user_channel_id'] as num?)?.toInt(),
      stream: json['stream'] != false && json['stream'] != 0,
      isDefault: json['is_default'] == true || json['is_default'] == 1,
      skillIds: _stringList(json['skill_ids']),
      mcpServerIds: _stringList(json['mcp_server_ids']),
      knowledgeBaseIds: _stringList(json['knowledge_base_ids']),
      presetMessages: _jsonList(json['preset_messages'])
          .whereType<Map>()
          .map((e) =>
              AgentPresetMessage.fromJson(Map<String, dynamic>.from(e)))
          .where((m) => m.content.trim().isNotEmpty)
          .toList(),
    );
  }

  AgentItem copyWith({
    String? name,
    String? prompt,
    String? defaultModel,
    int? userChannelId,
    bool? stream,
    List<String>? skillIds,
    List<String>? mcpServerIds,
    List<String>? knowledgeBaseIds,
    List<AgentPresetMessage>? presetMessages,
  }) {
    return AgentItem(
      id: id,
      name: name ?? this.name,
      prompt: prompt ?? this.prompt,
      defaultModel: defaultModel ?? this.defaultModel,
      userChannelId: userChannelId ?? this.userChannelId,
      stream: stream ?? this.stream,
      isDefault: isDefault,
      skillIds: skillIds ?? this.skillIds,
      mcpServerIds: mcpServerIds ?? this.mcpServerIds,
      knowledgeBaseIds: knowledgeBaseIds ?? this.knowledgeBaseIds,
      presetMessages: presetMessages ?? this.presetMessages,
    );
  }
}

/// One of the messages an agent sends before the user's first turn. The server
/// stores the same role/content pairs the web editor uses.
class AgentPresetMessage {
  final String role; // system | user | assistant
  final String content;

  const AgentPresetMessage({this.role = 'user', this.content = ''});

  factory AgentPresetMessage.fromJson(Map<String, dynamic> json) {
    final role = (json['role'] ?? 'user').toString();
    return AgentPresetMessage(
      role: const ['system', 'user', 'assistant'].contains(role)
          ? role
          : 'user',
      content: (json['content'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {'role': role, 'content': content};
}

/// The server serialises list-typed agent fields either as JSON arrays or as
/// JSON-encoded strings, depending on the build, so both shapes are accepted.
List<dynamic> _jsonList(Object? raw) {
  Object? value = raw;
  if (value is String) {
    final text = value.trim();
    if (text.isEmpty) return const [];
    try {
      value = jsonDecode(text);
    } catch (_) {
      return const [];
    }
  }
  return value is List ? value : const [];
}

List<String> _stringList(Object? raw) =>
    _jsonList(raw).map((e) => e.toString()).where((e) => e.isNotEmpty).toList();

class AdminChannelItem {
  final int id;
  final String name;
  final String type;
  final String baseUrl;
  final String apiKey;
  final int priority;
  final bool enabled;
  final String lastHealthStatus;

  const AdminChannelItem({
    required this.id,
    required this.name,
    required this.type,
    this.baseUrl = '',
    this.apiKey = '',
    this.priority = 1,
    this.enabled = true,
    this.lastHealthStatus = 'unknown',
  });

  factory AdminChannelItem.fromJson(Map<String, dynamic> json) {
    return AdminChannelItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] ?? '').toString(),
      type: (json['type'] ?? 'openai').toString(),
      baseUrl: (json['base_url'] ?? '').toString(),
      apiKey: (json['api_key'] ?? '').toString(),
      priority: (json['priority'] as num?)?.toInt() ?? 1,
      enabled: json['enabled'] != false && json['enabled'] != 0,
      lastHealthStatus: (json['last_health_status'] ?? 'unknown').toString(),
    );
  }
}

class ChannelModelItem {
  final int id;
  final int channelId;
  final int modelId;
  final String modelName;
  final String upstreamModelName;
  final int maxContextTokens;
  final bool enabled;

  const ChannelModelItem({
    required this.id,
    required this.channelId,
    this.modelId = 0,
    required this.modelName,
    required this.upstreamModelName,
    this.maxContextTokens = 1000000,
    this.enabled = true,
  });

  factory ChannelModelItem.fromJson(Map<String, dynamic> json) {
    final upstream = (json['upstream_model_name'] ?? '').toString();
    final name = (json['model_name'] ?? upstream).toString();
    return ChannelModelItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      channelId: (json['channel_id'] as num?)?.toInt() ?? 0,
      modelId: (json['model_id'] as num?)?.toInt() ?? 0,
      modelName: name.isEmpty ? upstream : name,
      upstreamModelName: upstream.isEmpty ? name : upstream,
      maxContextTokens:
          (json['max_context_tokens'] as num?)?.toInt() ?? 1000000,
      enabled: json['enabled'] != false && json['enabled'] != 0,
    );
  }
}

class OperationRecordItem {
  final String id;
  final String type; // 'reasoning' | 'tool_call' | 'command' | ...
  final String status; // 'running' | 'completed' | 'failed' | 'pending_approval' | 'queued' | 'cancelled'
  final String title;
  final String toolName;
  final String command;
  final String path;
  final String inputText;
  final String outputText;
  final String error;
  final List<String> meta;

  const OperationRecordItem({
    required this.id,
    required this.type,
    this.status = 'completed',
    this.title = '',
    this.toolName = '',
    this.command = '',
    this.path = '',
    this.inputText = '',
    this.outputText = '',
    this.error = '',
    this.meta = const [],
  });

  bool get isReasoning =>
      type == 'reasoning' || type == 'thinking' || type.contains('reason');

  bool get isCommand =>
      command.isNotEmpty ||
      toolName.contains('command') ||
      toolName.contains('terminal') ||
      toolName.contains('shell') ||
      toolName.contains('exec') ||
      type.contains('command');

  bool get isRunning => status == 'running' || status == 'queued' || status == 'pending';
  bool get isPendingApproval =>
      status == 'pending_approval' || status == 'approval_required';
  bool get isFailed => status == 'failed' || status == 'error';

  OperationRecordItem mergeWith(OperationRecordItem incoming) {
    return OperationRecordItem(
      id: id,
      type: incoming.type.isNotEmpty ? incoming.type : type,
      status: incoming.status.isNotEmpty ? incoming.status : status,
      title: incoming.title.isNotEmpty ? incoming.title : title,
      toolName: incoming.toolName.isNotEmpty ? incoming.toolName : toolName,
      command: incoming.command.isNotEmpty ? incoming.command : command,
      path: incoming.path.isNotEmpty ? incoming.path : path,
      inputText: incoming.inputText.isNotEmpty ? incoming.inputText : inputText,
      outputText:
          incoming.outputText.isNotEmpty ? incoming.outputText : outputText,
      error: incoming.error.isNotEmpty ? incoming.error : error,
      meta: incoming.meta.isNotEmpty ? incoming.meta : meta,
    );
  }

  static String _stringify(dynamic value) {
    if (value == null) return '';
    if (value is String) return value;
    try {
      return const JsonEncoder.withIndent('  ').convert(value);
    } catch (_) {
      return value.toString();
    }
  }

  static String _normalizeStatus(String raw) {
    switch (raw.toLowerCase()) {
      case 'ok':
      case 'done':
      case 'completed':
        return 'completed';
      case 'error':
      case 'failed':
      case 'invalid_arguments':
      case 'missing':
        return 'failed';
      case 'approval_required':
      case 'pending_approval':
        return 'pending_approval';
      case 'running':
        return 'running';
      case 'queued':
      case 'pending':
        return 'queued';
      case 'cancelled':
      case 'rejected':
        return 'cancelled';
      default:
        return raw.isEmpty ? 'completed' : raw;
    }
  }

  factory OperationRecordItem.fromOperationJson(Map<String, dynamic> json) {
    final type = (json['type'] ?? 'operation').toString();
    final input = json['input'];
    final output = json['output'];

    String toolName = '';
    String command = '';
    String path = '';
    String inputText = '';
    String outputText = '';

    if (input is Map) {
      toolName = (input['name'] ?? input['tool'] ?? '').toString();
      final args = input['arguments'] is Map ? input['arguments'] as Map : input;
      command = (args['command'] ?? args['cmd'] ?? args['script'] ?? '').toString();
      path = (args['path'] ?? args['file_path'] ?? args['cwd'] ?? '').toString();
      inputText = _stringify(args);
    } else if (input != null) {
      inputText = _stringify(input);
    }

    if (output is Map) {
      if (output['text'] != null) {
        outputText = output['text'].toString();
      } else if (output['reasoning'] != null) {
        outputText = output['reasoning'].toString();
      } else if (output['result'] != null) {
        outputText = _stringify(output['result']);
      } else if (output['stdout'] != null || output['stderr'] != null) {
        final out = (output['stdout'] ?? '').toString();
        final err = (output['stderr'] ?? '').toString();
        outputText = [out, err].where((s) => s.isNotEmpty).join('\n');
      } else {
        outputText = _stringify(output);
      }
    } else if (output != null) {
      outputText = _stringify(output);
    }

    if (type == 'reasoning' || type == 'thinking') {
      if (outputText.isEmpty) {
        outputText = (json['text'] ?? json['content'] ?? inputText).toString();
      }
    }

    final rawMeta = json['meta'];
    final meta = rawMeta is List
        ? rawMeta.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[];

    final rawTitle = (json['title'] ?? '').toString().trim();
    final effectiveTitle = rawTitle.isNotEmpty
        ? rawTitle
        : (toolName.isNotEmpty ? toolName : type);

    return OperationRecordItem(
      id: (json['id'] ?? '${type}_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      type: type,
      status: _normalizeStatus((json['status'] ?? 'completed').toString()),
      title: effectiveTitle,
      toolName: toolName,
      command: command,
      path: path,
      inputText: inputText,
      outputText: outputText,
      error: (json['error'] ?? '').toString(),
      meta: meta,
    );
  }

  factory OperationRecordItem.fromToolCallJson(Map<String, dynamic> json) {
    final name = (json['name'] ?? json['tool'] ?? 'tool_call').toString();
    final args = json['arguments'];
    String command = '';
    String path = '';
    if (args is Map) {
      command = (args['command'] ?? args['cmd'] ?? args['script'] ?? '').toString();
      path = (args['path'] ?? args['file_path'] ?? args['cwd'] ?? '').toString();
    }
    return OperationRecordItem(
      id: (json['id'] ?? 'tool_${DateTime.now().microsecondsSinceEpoch}')
          .toString(),
      type: 'tool_call',
      status: _normalizeStatus((json['status'] ?? 'running').toString()),
      title: name,
      toolName: name,
      command: command,
      path: path,
      inputText: args != null ? _stringify(args) : '',
      outputText: json['result'] != null ? _stringify(json['result']) : '',
    );
  }
}

class PendingApprovalTask {
  final String id;
  final String action;
  final String status;
  final String deviceId;
  final String command;
  final String path;
  final String reason;
  final bool sandboxEscalation;
  final String payloadPreview;

  const PendingApprovalTask({
    required this.id,
    required this.action,
    this.status = 'pending_approval',
    this.deviceId = '',
    this.command = '',
    this.path = '',
    this.reason = '',
    this.sandboxEscalation = false,
    this.payloadPreview = '',
  });

  factory PendingApprovalTask.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> payload = const {};
    final rawPayload = json['payload'];
    if (rawPayload is Map) {
      payload = Map<String, dynamic>.from(rawPayload);
    } else if (rawPayload is String && rawPayload.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(rawPayload);
        if (decoded is Map) payload = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }

    final escalation = payload['sandbox_escalation'];
    final isEscalation = escalation is Map;
    final reason = isEscalation
        ? (escalation['reason'] ?? '').toString()
        : (payload['reason'] ?? '').toString();

    final command = (payload['command'] ?? payload['cmd'] ?? '').toString();
    final path = (payload['path'] ??
            payload['file_path'] ??
            payload['cwd'] ??
            payload['workspace_path'] ??
            '')
        .toString();

    String preview = '';
    if (command.isNotEmpty) {
      preview = command;
    } else if (path.isNotEmpty) {
      preview = path;
    } else if (payload.isNotEmpty) {
      try {
        preview = const JsonEncoder.withIndent('  ').convert(payload);
      } catch (_) {
        preview = payload.toString();
      }
    }

    return PendingApprovalTask(
      id: (json['id'] ?? '').toString(),
      action: (json['action'] ?? 'execute').toString(),
      status: (json['status'] ?? 'pending_approval').toString(),
      deviceId: (json['device_id'] ?? '').toString(),
      command: command,
      path: path,
      reason: reason,
      sandboxEscalation: isEscalation,
      payloadPreview: preview,
    );
  }
}

class TimelineSegment {
  final String id;
  final String kind; // 'text' | 'operation'
  final int round;
  final String text;
  final OperationRecordItem? operation;

  const TimelineSegment.text({
    required this.id,
    this.round = 1,
    required this.text,
  })  : kind = 'text',
        operation = null;

  const TimelineSegment.operation({
    required this.id,
    this.round = 1,
    required OperationRecordItem op,
  })  : kind = 'operation',
        text = '',
        operation = op;

  bool get isText => kind == 'text';
  bool get isOperation => kind == 'operation' && operation != null;

  TimelineSegment copyWithText(String nextText) => TimelineSegment.text(
        id: id,
        round: round,
        text: nextText,
      );

  TimelineSegment copyWithOperation(OperationRecordItem nextOp) =>
      TimelineSegment.operation(
        id: id,
        round: round,
        op: nextOp,
      );
}

class MessageAttachmentItem {
  final String id;
  final String name;
  final String mimeType;

  const MessageAttachmentItem({
    required this.id,
    required this.name,
    this.mimeType = '',
  });

  bool get isImage =>
      mimeType.toLowerCase().startsWith('image/') ||
      name.toLowerCase().endsWith('.png') ||
      name.toLowerCase().endsWith('.jpg') ||
      name.toLowerCase().endsWith('.jpeg') ||
      name.toLowerCase().endsWith('.webp') ||
      name.toLowerCase().endsWith('.gif');

  factory MessageAttachmentItem.fromJson(Map<String, dynamic> json) {
    return MessageAttachmentItem(
      id: (json['id'] ?? json['file_id'] ?? '').toString(),
      name: (json['name'] ?? 'file').toString(),
      mimeType: (json['mime_type'] ?? json['type'] ?? '').toString(),
    );
  }
}

class ChatMessageItem {
  final String id;
  final String role; // 'user' | 'assistant' | 'system' | 'tool'
  final String content;
  final String? displayContent;
  final String reasoning;
  final List<String> toolSummaries;
  final List<OperationRecordItem> operations;
  final List<TimelineSegment> timeline;
  final List<MessageAttachmentItem> attachments;
  final String createdAt;

  const ChatMessageItem({
    required this.id,
    required this.role,
    required this.content,
    this.displayContent,
    this.reasoning = '',
    this.toolSummaries = const [],
    this.operations = const [],
    this.timeline = const [],
    this.attachments = const [],
    this.createdAt = '',
  });

  bool get isUser => role == 'user';
  bool get isAssistant => role == 'assistant';

  String get visibleText =>
      (displayContent != null && displayContent!.trim().isNotEmpty)
          ? displayContent!
          : content;

  factory ChatMessageItem.fromJson(Map<String, dynamic> json) {
    String reasoning = '';
    final tools = <String>[];
    final ops = <OperationRecordItem>[];
    final segments = <TimelineSegment>[];

    void upsertOp(OperationRecordItem item, {int round = 1}) {
      final idx = ops.indexWhere((e) => e.id == item.id);
      OperationRecordItem merged = item;
      if (idx < 0) {
        ops.add(item);
      } else {
        merged = ops[idx].mergeWith(item);
        ops[idx] = merged;
      }
      final segIdx =
          segments.indexWhere((s) => s.isOperation && s.operation!.id == item.id);
      if (segIdx < 0) {
        segments.add(
          TimelineSegment.operation(id: item.id, round: round, op: merged),
        );
      } else {
        segments[segIdx] = segments[segIdx].copyWithOperation(merged);
      }
    }

    final rawRecords = json['records'];
    List<dynamic>? recordsList;
    if (rawRecords is List) {
      recordsList = rawRecords;
    } else if (rawRecords is String && rawRecords.trim().startsWith('[')) {
      try {
        final decoded = jsonDecode(rawRecords);
        if (decoded is List) recordsList = decoded;
      } catch (_) {}
    }

    if (recordsList != null) {
      var textSeq = 0;
      for (final rec in recordsList) {
        if (rec is! Map) continue;
        final map = Map<String, dynamic>.from(rec);
        final kind = (map['kind'] ?? '').toString();
        final round = (map['round'] as num?)?.toInt() ?? 1;
        if (kind == 'text') {
          final textContent = (map['content'] ?? '').toString();
          if (textContent.trim().isNotEmpty) {
            final segId = (map['id'] ?? 'text_${textSeq++}').toString();
            if (segments.isNotEmpty &&
                segments.last.isText &&
                segments.last.round == round) {
              segments[segments.length - 1] = segments.last
                  .copyWithText('${segments.last.text}\n$textContent');
            } else {
              segments.add(
                TimelineSegment.text(id: segId, round: round, text: textContent),
              );
            }
          }
        } else if (kind == 'operation' && map['operation'] is Map) {
          final op = OperationRecordItem.fromOperationJson(
            Map<String, dynamic>.from(map['operation'] as Map),
          );
          upsertOp(op, round: round);
        } else if (kind == 'tool_call' && map['tool_call'] is Map) {
          final op = OperationRecordItem.fromToolCallJson(
            Map<String, dynamic>.from(map['tool_call'] as Map),
          );
          upsertOp(op, round: round);
          if (op.toolName.isNotEmpty) tools.add(op.toolName);
        } else {
          final type = (map['type'] ?? '').toString();
          if (type == 'reasoning' || type == 'thinking') {
            final text = (map['text'] ?? map['content'] ?? '').toString();
            if (text.isNotEmpty) {
              reasoning = reasoning.isEmpty ? text : '$reasoning\n$text';
            }
          } else if (type == 'tool_call' || type.startsWith('tool')) {
            final op = OperationRecordItem.fromToolCallJson(map);
            upsertOp(op, round: round);
            if (op.toolName.isNotEmpty) tools.add(op.toolName);
          }
        }
      }
    }

    final rawToolCalls = json['tool_calls'];
    List<dynamic>? toolCallsList;
    if (rawToolCalls is List) {
      toolCallsList = rawToolCalls;
    } else if (rawToolCalls is String && rawToolCalls.trim().startsWith('[')) {
      try {
        final decoded = jsonDecode(rawToolCalls);
        if (decoded is List) toolCallsList = decoded;
      } catch (_) {}
    }
    if (toolCallsList != null) {
      for (final tc in toolCallsList) {
        if (tc is Map) {
          upsertOp(OperationRecordItem.fromToolCallJson(
            Map<String, dynamic>.from(tc),
          ));
        }
      }
    }

    if (reasoning.isEmpty && json['reasoning'] is String) {
      reasoning = json['reasoning'] as String;
    }
    if (reasoning.isNotEmpty && !ops.any((o) => o.isReasoning)) {
      final rOp = OperationRecordItem(
        id: 'reasoning_${json['id'] ?? 'msg'}',
        type: 'reasoning',
        status: 'completed',
        title: '思考过程',
        outputText: reasoning,
      );
      ops.insert(0, rOp);
      segments.insert(0, TimelineSegment.operation(id: rOp.id, op: rOp));
    }

    final contentStr = (json['content'] ?? '').toString();
    final displayStr = json['display_content'] as String?;
    final visible = (displayStr != null && displayStr.trim().isNotEmpty)
        ? displayStr
        : contentStr;
    if (!segments.any((s) => s.isText) && visible.trim().isNotEmpty) {
      segments.add(
        TimelineSegment.text(
          id: 'text_final_${json['id'] ?? 'msg'}',
          text: visible,
        ),
      );
    }

    final rawAttachments = json['attachments'] ?? json['files'];
    List<dynamic>? attList;
    if (rawAttachments is List) {
      attList = rawAttachments;
    } else if (rawAttachments is String &&
        rawAttachments.trim().startsWith('[')) {
      try {
        final decoded = jsonDecode(rawAttachments);
        if (decoded is List) attList = decoded;
      } catch (_) {}
    }
    final attachments = attList != null
        ? attList
            .whereType<Map>()
            .map((e) =>
                MessageAttachmentItem.fromJson(Map<String, dynamic>.from(e)))
            .where((a) => a.id.isNotEmpty)
            .toList()
        : const <MessageAttachmentItem>[];

    return ChatMessageItem(
      id: (json['id'] ?? DateTime.now().microsecondsSinceEpoch).toString(),
      role: (json['role'] ?? 'assistant').toString(),
      content: contentStr,
      displayContent: displayStr,
      reasoning: reasoning,
      toolSummaries: tools,
      operations: ops,
      timeline: segments,
      attachments: attachments,
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class NamedResourceItem {
  final String id;
  final String name;
  final String description;

  const NamedResourceItem({
    required this.id,
    required this.name,
    this.description = '',
  });

  factory NamedResourceItem.fromJson(Map<String, dynamic> json) {
    return NamedResourceItem(
      id: (json['id'] ?? json['stable_id'] ?? '').toString(),
      name: (json['name'] ?? json['title'] ?? 'Item').toString(),
      description: (json['description'] ?? '').toString(),
    );
  }
}

class ConnectorDeviceItem {
  final String id;
  final String name;
  final String kind;
  final String status;
  final bool online;

  const ConnectorDeviceItem({
    required this.id,
    required this.name,
    this.kind = '',
    this.status = 'offline',
    this.online = false,
  });

  factory ConnectorDeviceItem.fromJson(Map<String, dynamic> json) {
    final status = (json['status'] ?? 'offline').toString();
    return ConnectorDeviceItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? json['hostname'] ?? json['kind'] ?? 'Device')
          .toString(),
      kind: (json['kind'] ?? '').toString(),
      status: status,
      online: json['online'] == true || status == 'online',
    );
  }
}

class ChatSessionItem {
  final String id;
  final String title;
  final String workspaceId;
  final String workspacePath;
  final String connectorDeviceId;
  final String latestRunId;
  final String latestRunStatus;
  final String modelName;
  final int? userChannelId;
  final String runMode;
  final String agentId;
  final List<String> skillIds;
  final List<String> mcpServerIds;
  final List<String> knowledgeBaseIds;
  final String connectorApprovalMode;
  final bool connectorAutoApprove;
  final int maxTokens;
  final double? temperature;
  final String reasoningEffort;
  final bool autoCompressContext;
  final bool archived;
  final String createdAt;
  final String updatedAt;
  final List<ChatMessageItem> messages;

  const ChatSessionItem({
    required this.id,
    required this.title,
    this.workspaceId = '',
    this.workspacePath = '/root/workspace',
    this.connectorDeviceId = '',
    this.latestRunId = '',
    this.latestRunStatus = '',
    this.modelName = '',
    this.userChannelId,
    this.runMode = 'assistant',
    this.agentId = '',
    this.skillIds = const [],
    this.mcpServerIds = const [],
    this.knowledgeBaseIds = const [],
    this.connectorApprovalMode = 'sandbox',
    this.connectorAutoApprove = false,
    this.maxTokens = 0,
    this.temperature,
    this.reasoningEffort = '',
    this.autoCompressContext = true,
    this.archived = false,
    this.createdAt = '',
    this.updatedAt = '',
    this.messages = const [],
  });

  bool get hasRunningBackendRun =>
      latestRunId.isNotEmpty &&
      (latestRunStatus == 'running' ||
          latestRunStatus == 'queued' ||
          latestRunStatus == 'pending');

  ChatSessionItem copyWith({
    String? title,
    String? workspaceId,
    String? workspacePath,
    String? connectorDeviceId,
    String? latestRunId,
    String? latestRunStatus,
    String? modelName,
    int? userChannelId,
    String? runMode,
    String? agentId,
    List<String>? skillIds,
    List<String>? mcpServerIds,
    List<String>? knowledgeBaseIds,
    String? connectorApprovalMode,
    bool? connectorAutoApprove,
    int? maxTokens,
    double? temperature,
    bool clearTemperature = false,
    String? reasoningEffort,
    bool? autoCompressContext,
    bool? archived,
    List<ChatMessageItem>? messages,
  }) {
    return ChatSessionItem(
      id: id,
      title: title ?? this.title,
      workspaceId: workspaceId ?? this.workspaceId,
      workspacePath: workspacePath ?? this.workspacePath,
      connectorDeviceId: connectorDeviceId ?? this.connectorDeviceId,
      latestRunId: latestRunId ?? this.latestRunId,
      latestRunStatus: latestRunStatus ?? this.latestRunStatus,
      modelName: modelName ?? this.modelName,
      userChannelId: userChannelId ?? this.userChannelId,
      runMode: runMode ?? this.runMode,
      agentId: agentId ?? this.agentId,
      skillIds: skillIds ?? this.skillIds,
      mcpServerIds: mcpServerIds ?? this.mcpServerIds,
      knowledgeBaseIds: knowledgeBaseIds ?? this.knowledgeBaseIds,
      connectorApprovalMode:
          connectorApprovalMode ?? this.connectorApprovalMode,
      connectorAutoApprove: connectorAutoApprove ?? this.connectorAutoApprove,
      maxTokens: maxTokens ?? this.maxTokens,
      temperature: clearTemperature ? null : (temperature ?? this.temperature),
      reasoningEffort: reasoningEffort ?? this.reasoningEffort,
      autoCompressContext: autoCompressContext ?? this.autoCompressContext,
      archived: archived ?? this.archived,
      createdAt: createdAt,
      updatedAt: updatedAt,
      messages: messages ?? this.messages,
    );
  }

  static List<String> _parseStringList(dynamic raw) {
    if (raw is List) {
      return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
    }
    if (raw is String && raw.trim().startsWith('[')) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList();
        }
      } catch (_) {}
    }
    return const [];
  }

  factory ChatSessionItem.fromJson(Map<String, dynamic> json) {
    final rawMsgs = json['messages'];
    final msgs = rawMsgs is List
        ? rawMsgs
            .whereType<Map>()
            .map((m) => ChatMessageItem.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : <ChatMessageItem>[];

    final autoApprove = json['connector_auto_approve'] == true ||
        json['connector_auto_approve'] == 1;
    final rawApprovalMode = (json['connector_approval_mode'] ?? '').toString();

    String runId = (json['active_run_id'] ?? json['latest_run_id'] ?? '').toString();
    String runStatus = '';
    if (json['active_run'] is Map) {
      final ar = json['active_run'] as Map;
      if (runId.isEmpty) runId = (ar['id'] ?? '').toString();
      runStatus = (ar['status'] ?? '').toString();
    }
    if (json['latest_run'] is Map) {
      final lr = json['latest_run'] as Map;
      if (runId.isEmpty) runId = (lr['id'] ?? '').toString();
      if (runStatus.isEmpty) runStatus = (lr['status'] ?? '').toString();
    }

    final rawRunMode = (json['run_mode'] ?? '').toString().trim();
    final effectiveRunMode =
        ['assistant', 'chat', 'agent_group'].contains(rawRunMode)
            ? rawRunMode
            : 'assistant';

    return ChatSessionItem(
      id: (json['id'] ?? '').toString(),
      title: ((json['title'] ?? '').toString().trim().isEmpty)
          ? '新会话'
          : (json['title'] ?? '').toString().trim(),
      workspaceId: (json['workspace_id'] ?? '').toString(),
      workspacePath: (json['connector_workspace_path'] ?? '').toString(),
      connectorDeviceId: (json['connector_device_id'] ?? '').toString(),
      latestRunId: runId,
      latestRunStatus: runStatus,
      modelName: (json['model_name'] ?? '').toString(),
      userChannelId: (json['user_channel_id'] as num?)?.toInt(),
      runMode: effectiveRunMode,
      agentId: (json['agent_id'] ?? '').toString(),
      skillIds: _parseStringList(json['skill_ids']),
      mcpServerIds: _parseStringList(json['mcp_server_ids']),
      knowledgeBaseIds: _parseStringList(json['knowledge_base_ids']),
      connectorApprovalMode:
          ['sandbox', 'full_access', 'assistant'].contains(rawApprovalMode)
              ? rawApprovalMode
              : (autoApprove ? 'full_access' : 'sandbox'),
      connectorAutoApprove: autoApprove,
      maxTokens: (json['max_tokens'] as num?)?.toInt() ?? 0,
      temperature: (json['temperature'] as num?)?.toDouble(),
      reasoningEffort: (json['reasoning_effort'] ?? '').toString(),
      autoCompressContext: json['auto_compress_context'] != false &&
          json['auto_compress_context'] != 0,
      archived: json['archived'] == true || json['archived'] == 1,
      createdAt: (json['created_at'] ?? '').toString(),
      updatedAt: (json['updated_at'] ?? '').toString(),
      messages: msgs,
    );
  }
}

class UploadedFileItem {
  final String id;
  final String name;
  final String mimeType;
  final int size;
  final String extractedText;
  final bool binary;

  const UploadedFileItem({
    required this.id,
    required this.name,
    required this.mimeType,
    required this.size,
    this.extractedText = '',
    this.binary = false,
  });

  factory UploadedFileItem.fromUploadResponse(Map<String, dynamic> json) {
    final file = (json['file'] as Map?) ?? const {};
    final content = (json['content'] as Map?) ?? const {};
    return UploadedFileItem(
      id: (file['id'] ?? content['id'] ?? '').toString(),
      name: (file['name'] ?? 'file').toString(),
      mimeType: (file['mime_type'] ?? 'application/octet-stream').toString(),
      size: (file['size'] as num?)?.toInt() ?? 0,
      extractedText: (content['text'] ?? '').toString(),
      binary: content['binary'] == true,
    );
  }
}

class SessionUsageInfo {
  final int promptTokens;
  final int completionTokens;
  final int totalTokens;
  final double cost;

  const SessionUsageInfo({
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.totalTokens = 0,
    this.cost = 0,
  });

  factory SessionUsageInfo.fromJson(Map<String, dynamic> json) {
    final s = (json['session'] as Map?) ?? json;
    final prompt = (s['prompt_tokens'] as num?)?.toInt() ??
        (s['input_tokens'] as num?)?.toInt() ??
        0;
    final completion = (s['completion_tokens'] as num?)?.toInt() ??
        (s['output_tokens'] as num?)?.toInt() ??
        0;
    final total =
        (s['total_tokens'] as num?)?.toInt() ?? (prompt + completion);
    final cost = (s['cost'] as num?)?.toDouble() ??
        (s['total_cost'] as num?)?.toDouble() ??
        0.0;
    return SessionUsageInfo(
      promptTokens: prompt,
      completionTokens: completion,
      totalTokens: total,
      cost: cost,
    );
  }
}

class ChatStreamEvent {
  final String type;
  final Map<String, dynamic> payload;

  const ChatStreamEvent({
    required this.type,
    required this.payload,
  });
}
