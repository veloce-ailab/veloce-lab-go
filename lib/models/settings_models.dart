/// Models for the settings surfaces that mirror the Veloce Lab web console:
/// account, message inbox, registered tools, plugin management, usage
/// statistics and build information.
library;

class UserProfileItem {
  final int id;
  final String username;
  final String email;
  final String? phone;
  final String avatarUrl;
  final bool isAdmin;
  final int permissionLevel;
  final bool hasPassword;
  final String createdAt;

  const UserProfileItem({
    required this.id,
    this.username = '',
    this.email = '',
    this.phone,
    this.avatarUrl = '',
    this.isAdmin = false,
    this.permissionLevel = 10,
    this.hasPassword = false,
    this.createdAt = '',
  });

  String get displayName => username.isNotEmpty ? username : email;

  factory UserProfileItem.fromJson(Map<String, dynamic> json) {
    final rawLevel = (json['permission_level'] as num?)?.toInt() ?? 0;
    return UserProfileItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      username: (json['username'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: json['phone']?.toString(),
      avatarUrl: (json['avatar_url'] ?? '').toString(),
      isAdmin: json['is_admin'] == true || json['is_admin'] == 1,
      permissionLevel: rawLevel,
      hasPassword: json['has_password'] == true,
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class MessageTypeEntry {
  final String id;
  final String plugin;
  final String label;

  const MessageTypeEntry({
    required this.id,
    required this.plugin,
    this.label = '',
  });

  factory MessageTypeEntry.fromJson(Map<String, dynamic> json) {
    return MessageTypeEntry(
      id: (json['id'] ?? '').toString(),
      plugin: (json['plugin'] ?? '').toString(),
      label: (json['label'] ?? json['labelKey'] ?? '').toString(),
    );
  }
}

class MessagePreferenceEntry {
  final String plugin;
  final String type;
  final bool enabled;

  const MessagePreferenceEntry({
    required this.plugin,
    this.type = '',
    this.enabled = true,
  });

  factory MessagePreferenceEntry.fromJson(Map<String, dynamic> json) {
    return MessagePreferenceEntry(
      plugin: (json['plugin'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      enabled: json['enabled'] != false && json['enabled'] != 0,
    );
  }
}

class MessageTypeCatalog {
  final List<MessageTypeEntry> types;
  final List<MessagePreferenceEntry> preferences;

  const MessageTypeCatalog({this.types = const [], this.preferences = const []});

  /// A plugin-wide preference is stored with an empty `type`.
  bool isPluginEnabled(String plugin) {
    for (final p in preferences) {
      if (p.plugin == plugin && p.type.isEmpty) return p.enabled;
    }
    return true;
  }

  bool isTypeEnabled(String plugin, String type) {
    for (final p in preferences) {
      if (p.plugin == plugin && p.type == type) return p.enabled;
    }
    return isPluginEnabled(plugin);
  }

  /// Plugin ids in the order their types were registered: the server returns
  /// them grouped already, but the order is not otherwise stable.
  List<String> get pluginOrder {
    final seen = <String>[];
    for (final type in types) {
      if (!seen.contains(type.plugin)) seen.add(type.plugin);
    }
    return seen;
  }

  factory MessageTypeCatalog.fromJson(Map<String, dynamic> json) {
    final rawTypes = json['types'];
    final rawPrefs = json['preferences'];
    return MessageTypeCatalog(
      types: rawTypes is List
          ? rawTypes
              .whereType<Map>()
              .map((e) => MessageTypeEntry.fromJson(Map<String, dynamic>.from(e)))
              .where((e) => e.id.isNotEmpty)
              .toList()
          : const [],
      preferences: rawPrefs is List
          ? rawPrefs
              .whereType<Map>()
              .map((e) =>
                  MessagePreferenceEntry.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class UserMessageItem {
  final int id;
  final String title;
  final String subtitle;
  final String type;
  final String source;
  final bool read;
  final String updatedAt;

  const UserMessageItem({
    required this.id,
    this.title = '',
    this.subtitle = '',
    this.type = '',
    this.source = '',
    this.read = false,
    this.updatedAt = '',
  });

  factory UserMessageItem.fromJson(Map<String, dynamic> json) {
    return UserMessageItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: (json['title'] ?? '').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      source: (json['source'] ?? '').toString(),
      read: json['read'] == true || json['read'] == 1,
      updatedAt: (json['updated_at'] ?? json['created_at'] ?? '').toString(),
    );
  }
}

class RegisteredToolItem {
  final String name;
  final String description;
  final bool deferred;

  const RegisteredToolItem({
    required this.name,
    this.description = '',
    this.deferred = false,
  });

  factory RegisteredToolItem.fromJson(Map<String, dynamic> json) {
    final parameters = json['parameters'];
    final properties = parameters is Map ? parameters['properties'] : null;
    final description = (json['description'] ?? '').toString();
    final paramNames =
        properties is Map ? properties.keys.map((k) => k.toString()).toList() : <String>[];
    return RegisteredToolItem(
      name: (json['name'] ?? '').toString(),
      description: paramNames.isEmpty
          ? description
          : '$description\n参数: ${paramNames.join(', ')}',
      deferred: json['deferred'] == true,
    );
  }
}

/// A node of the configuration schema a plugin exports through yumeri.
class PluginSchemaNode {
  final String type;
  final String description;
  final Object? defaultValue;
  final bool required;
  final List<String> enumValues;
  final Map<String, PluginSchemaNode> properties;
  final PluginSchemaNode? items;

  const PluginSchemaNode({
    required this.type,
    this.description = '',
    this.defaultValue,
    this.required = false,
    this.enumValues = const [],
    this.properties = const {},
    this.items,
  });

  static PluginSchemaNode? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final json = Map<String, dynamic>.from(raw);
    final rawProperties = json['properties'];
    final rawItems = json['items'];
    final rawEnum = json['enum'];
    return PluginSchemaNode(
      type: (json['type'] ?? 'string').toString(),
      description: (json['description'] ?? '').toString(),
      defaultValue: json['defaultValue'],
      required: json['isRequired'] == true || json['required'] == true,
      enumValues:
          rawEnum is List ? rawEnum.map((e) => e.toString()).toList() : const [],
      properties: rawProperties is Map
          ? rawProperties.map((key, value) {
              final parsed = tryParse(value);
              return MapEntry(
                key.toString(),
                parsed ?? const PluginSchemaNode(type: 'string'),
              );
            })
          : const {},
      items: tryParse(rawItems),
    );
  }
}

class PluginConfigLayer {
  final String kind;
  final String source;

  const PluginConfigLayer({this.kind = '', this.source = ''});

  factory PluginConfigLayer.fromJson(Map<String, dynamic> json) {
    return PluginConfigLayer(
      kind: (json['kind'] ?? '').toString(),
      source: (json['source'] ?? '').toString(),
    );
  }
}

class PluginConfigMeta {
  final bool layered;
  final String? configPath;
  final String? overridePath;
  final List<PluginConfigLayer> layers;

  const PluginConfigMeta({
    this.layered = false,
    this.configPath,
    this.overridePath,
    this.layers = const [],
  });

  factory PluginConfigMeta.fromJson(Map<String, dynamic> json) {
    final rawLayers = json['layers'];
    return PluginConfigMeta(
      layered: json['layered'] == true,
      configPath: json['configPath']?.toString(),
      overridePath: json['overridePath']?.toString(),
      layers: rawLayers is List
          ? rawLayers
              .whereType<Map>()
              .map((e) =>
                  PluginConfigLayer.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class ManagedPluginItem {
  final String name;
  final String module;
  final String title;
  final bool enabled;
  final String status; // enabled | disabled | pending
  final bool inBase;
  final bool overridden;
  final List<String> depend;
  final List<String> provide;
  final List<String> dependents;
  final PluginSchemaNode? schema;
  final Map<String, dynamic> config;

  const ManagedPluginItem({
    required this.name,
    this.module = '',
    this.title = '',
    this.enabled = false,
    this.status = 'disabled',
    this.inBase = false,
    this.overridden = false,
    this.depend = const [],
    this.provide = const [],
    this.dependents = const [],
    this.schema,
    this.config = const {},
  });

  String get displayTitle => title.isNotEmpty ? title : name;

  factory ManagedPluginItem.fromJson(Map<String, dynamic> json) {
    final rawConfig = json['config'];
    return ManagedPluginItem(
      name: (json['name'] ?? '').toString(),
      module: (json['module'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      enabled: json['enabled'] == true,
      status: (json['status'] ?? 'disabled').toString(),
      inBase: json['inBase'] == true,
      overridden: json['overridden'] == true,
      depend: _stringList(json['depend']),
      provide: _stringList(json['provide']),
      dependents: _stringList(json['dependents']),
      schema: PluginSchemaNode.tryParse(json['schema']),
      config: rawConfig is Map
          ? Map<String, dynamic>.from(rawConfig)
          : const <String, dynamic>{},
    );
  }
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const [];
  return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
}

class PluginVersionsItem {
  final List<String> versions;
  final Map<String, String> distTags;

  const PluginVersionsItem({this.versions = const [], this.distTags = const {}});

  factory PluginVersionsItem.fromJson(Map<String, dynamic> json) {
    final rawVersions = json['versions'];
    final rawTags = json['distTags'];
    return PluginVersionsItem(
      versions: rawVersions is List
          ? rawVersions.map((e) => e.toString()).toList()
          : const [],
      distTags: rawTags is Map
          ? rawTags.map((k, v) => MapEntry(k.toString(), v.toString()))
          : const {},
    );
  }
}

class UsageSummaryItem {
  final int requestCount;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;
  final double cost;

  const UsageSummaryItem({
    this.requestCount = 0,
    this.inputTokens = 0,
    this.outputTokens = 0,
    this.totalTokens = 0,
    this.cost = 0,
  });

  factory UsageSummaryItem.fromJson(Map<String, dynamic> json) {
    return UsageSummaryItem(
      requestCount: (json['request_count'] as num?)?.toInt() ?? 0,
      inputTokens: (json['input_tokens'] as num?)?.toInt() ?? 0,
      outputTokens: (json['output_tokens'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
      cost: double.tryParse('${json['total_cost'] ?? 0}') ?? 0,
    );
  }
}

class UsageDayPoint {
  final String date;
  final int requestCount;
  final int totalTokens;

  const UsageDayPoint({
    required this.date,
    this.requestCount = 0,
    this.totalTokens = 0,
  });

  factory UsageDayPoint.fromJson(Map<String, dynamic> json) {
    return UsageDayPoint(
      date: (json['date'] ?? '').toString(),
      requestCount: (json['request_count'] as num?)?.toInt() ?? 0,
      totalTokens: (json['total_tokens'] as num?)?.toInt() ?? 0,
    );
  }
}

class UsageStatisticsItem {
  final String from;
  final String to;
  final List<String> components;
  final UsageSummaryItem summary;
  final List<UsageDayPoint> series;

  const UsageStatisticsItem({
    this.from = '',
    this.to = '',
    this.components = const [],
    this.summary = const UsageSummaryItem(),
    this.series = const [],
  });

  bool get hasBilling => components.contains('billing');

  factory UsageStatisticsItem.fromJson(Map<String, dynamic> json) {
    final rawSummary = json['summary'];
    final rawSeries = json['series'];
    return UsageStatisticsItem(
      from: (json['from'] ?? '').toString(),
      to: (json['to'] ?? '').toString(),
      components: _stringList(json['components']),
      summary: rawSummary is Map
          ? UsageSummaryItem.fromJson(Map<String, dynamic>.from(rawSummary))
          : const UsageSummaryItem(),
      series: rawSeries is List
          ? rawSeries
              .whereType<Map>()
              .map((e) => UsageDayPoint.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
    );
  }
}

class ServerInfoItem {
  final String backendVersion;
  final String siteName;
  final String edition;

  const ServerInfoItem({
    this.backendVersion = 'dev',
    this.siteName = 'Veloce Lab',
    this.edition = 'community',
  });

  factory ServerInfoItem.fromJson(Map<String, dynamic> json) {
    return ServerInfoItem(
      backendVersion: (json['backend_version'] ?? 'dev').toString(),
      siteName: (json['site_name'] ?? 'Veloce Lab').toString(),
      edition: (json['edition'] ?? 'community').toString(),
    );
  }
}
/// One line of the plugin-update report. Mirrors what the Android side returns
/// from `PluginUpdateChecker`, which reads the registry directly so the check
/// still works when the backend itself is broken.
class PluginUpdateInfo {
  final String name;
  final String currentVersion;
  final String availableVersion;
  final List<String> versions;
  final bool registryAvailable;
  final bool packageFound;
  final String? fixedVersion;
  final bool hasUpdate;

  const PluginUpdateInfo({
    required this.name,
    this.currentVersion = '',
    this.availableVersion = '',
    this.versions = const [],
    this.registryAvailable = false,
    this.packageFound = false,
    this.fixedVersion,
    this.hasUpdate = false,
  });

  String get displayName => name.replaceFirst('@velocelab/', '');

  factory PluginUpdateInfo.fromJson(Map<String, dynamic> json) {
    final rawVersions = json['versions'];
    final current = (json['currentVersion'] ?? '').toString();
    final available = (json['availableVersion'] ?? '').toString();
    final computedHasUpdate = json.containsKey('hasUpdate')
        ? json['hasUpdate'] == true
        : (available.isNotEmpty && current.isNotEmpty && available != current);
    return PluginUpdateInfo(
      name: (json['name'] ?? '').toString(),
      currentVersion: current,
      availableVersion: available,
      versions: rawVersions is List
          ? rawVersions.map((e) => e.toString()).toList()
          : const [],
      registryAvailable: json['registryAvailable'] == true,
      packageFound: json['packageFound'] == true,
      fixedVersion: json['fixedVersion']?.toString(),
      hasUpdate: computedHasUpdate,
    );
  }
}
