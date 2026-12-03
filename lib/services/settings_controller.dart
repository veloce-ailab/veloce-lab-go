import 'package:flutter/foundation.dart';

import '../models/settings_models.dart';
import 'chat_controller.dart';
import 'veloce_api_client.dart';

/// Settings state that mirrors the Veloce Lab web console: account, message
/// inbox, registered tools, plugin management and usage statistics.
///
/// The HTTP client is owned by [ChatController] (it carries the session
/// cookie), so this controller borrows it instead of opening a second session.
class SettingsController extends ChangeNotifier {
  final ChatController chatController;

  SettingsController({required this.chatController});

  VeloceApiClient get _api => chatController.api;

  UserProfileItem? _profile;
  bool _loadingProfile = false;
  String? _profileError;

  MessageTypeCatalog _messageCatalog = const MessageTypeCatalog();
  List<UserMessageItem> _messages = const [];
  bool _loadingMessages = false;
  String? _messagesError;

  List<ManagedPluginItem> _plugins = const [];
  PluginConfigMeta? _configMeta;
  bool _loadingPlugins = false;
  String? _pluginsError;

  List<RegisteredToolItem> _tools = const [];
  bool _loadingTools = false;
  String? _toolsError;

  UsageStatisticsItem? _usage;
  bool _loadingUsage = false;
  String? _usageError;

  ServerInfoItem? _serverInfo;

  UserProfileItem? get profile => _profile;
  bool get loadingProfile => _loadingProfile;
  String? get profileError => _profileError;

  MessageTypeCatalog get messageCatalog => _messageCatalog;
  List<UserMessageItem> get messages => _messages;
  int get unreadMessageCount => _messages.where((m) => !m.read).length;
  bool get loadingMessages => _loadingMessages;
  String? get messagesError => _messagesError;

  List<ManagedPluginItem> get plugins => _plugins;
  PluginConfigMeta? get configMeta => _configMeta;
  bool get loadingPlugins => _loadingPlugins;
  String? get pluginsError => _pluginsError;

  List<RegisteredToolItem> get tools => _tools;
  bool get loadingTools => _loadingTools;
  String? get toolsError => _toolsError;

  UsageStatisticsItem? get usage => _usage;
  bool get loadingUsage => _loadingUsage;
  String? get usageError => _usageError;

  ServerInfoItem? get serverInfo => _serverInfo;

  bool get _alive => chatController.instanceController.httpHealthy;

  // ---- Account ----

  Future<void> refreshProfile() async {
    if (!_alive) return;
    _loadingProfile = true;
    _profileError = null;
    notifyListeners();
    try {
      _profile = await _api.fetchCurrentUser();
    } on VeloceAuthRequiredException {
      _profileError = '需要登录后查看账户信息';
    } catch (e) {
      _profileError = e.toString();
    } finally {
      _loadingProfile = false;
      notifyListeners();
    }
  }

  Future<bool> login(String username, String password) async {
    final ok = await chatController.login(username, password);
    if (ok) {
      await refreshProfile();
      await refreshMessages();
    }
    return ok;
  }

  Future<String?> updateProfile({
    String? username,
    String? email,
    String? phone,
  }) async {
    try {
      _profile = await _api.updateCurrentUser(
        username: username,
        email: email,
        phone: phone,
      );
      _profileError = null;
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> sendPasswordEmailCode() async {
    try {
      await _api.sendPasswordEmailCode();
      return null;
    } on VeloceEndpointUnavailableException {
      return '当前服务端未开放邮箱验证码接口';
    } catch (e) {
      if (e.toString().contains('HTTP 404')) return '当前服务端未开放邮箱验证码接口';
      return e.toString();
    }
  }

  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
    String emailCode = '',
  }) async {
    try {
      await _api.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
        emailCode: emailCode,
      );
      return null;
    } on VeloceEndpointUnavailableException {
      return _passwordUnavailable;
    } catch (e) {
      // A build without the account routes answers 404 rather than serving
      // them, so both shapes mean the same thing to the user.
      if (e.toString().contains('HTTP 404')) return _passwordUnavailable;
      return e.toString();
    }
  }

  static const String _passwordUnavailable =
      '当前服务端版本未提供修改密码接口，请在 Web 控制台的「设置 → 安全」中修改。';

  Future<void> logout() async {
    await _api.logout();
    await chatController.onLoggedOut();
    _profile = null;
    _messages = const [];
    notifyListeners();
  }

  // ---- Messages ----

  Future<void> refreshMessages() async {
    if (!_alive) return;
    _loadingMessages = true;
    _messagesError = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _api.fetchMessages(),
        _api.fetchMessageTypes(),
      ]);
      _messages = results[0] as List<UserMessageItem>;
      _messageCatalog = results[1] as MessageTypeCatalog;
    } on VeloceAuthRequiredException {
      _messagesError = '需要登录后查看消息';
    } catch (e) {
      _messagesError = e.toString();
    } finally {
      _loadingMessages = false;
      notifyListeners();
    }
  }

  Future<void> setMessagePreference({
    required String plugin,
    String type = '',
    required bool enabled,
  }) async {
    await _api.setMessagePreference(plugin: plugin, type: type, enabled: enabled);
    _messageCatalog = await _api.fetchMessageTypes();
    notifyListeners();
  }

  Future<void> markMessageRead(int id) async {
    await _api.markMessageRead(id);
    _messages = _messages
        .map((m) => m.id == id
            ? UserMessageItem(
                id: m.id,
                title: m.title,
                subtitle: m.subtitle,
                type: m.type,
                source: m.source,
                read: true,
                updatedAt: m.updatedAt,
              )
            : m)
        .toList();
    notifyListeners();
  }

  Future<void> deleteMessage(int id) async {
    await _api.deleteMessage(id);
    _messages = _messages.where((m) => m.id != id).toList();
    notifyListeners();
  }

  Future<void> clearMessages() async {
    await _api.clearMessages();
    _messages = const [];
    notifyListeners();
  }

  Future<void> sendTestMessage() async {
    await _api.sendTestMessage();
    await refreshMessages();
  }

  // ---- Tools ----

  Future<void> refreshTools() async {
    if (!_alive) return;
    _loadingTools = true;
    _toolsError = null;
    notifyListeners();
    try {
      _tools = await _api.fetchRegisteredTools();
    } on VeloceAuthRequiredException {
      _toolsError = '需要登录后查看已注册工具';
    } catch (e) {
      _toolsError = e.toString();
    } finally {
      _loadingTools = false;
      notifyListeners();
    }
  }

  // ---- Plugins ----

  Future<void> refreshPlugins() async {
    if (!_alive) return;
    _loadingPlugins = true;
    _pluginsError = null;
    notifyListeners();
    try {
      final res = await _api.fetchManagedPluginsWithMeta();
      _plugins = res.plugins;
      _configMeta = res.configMeta;
    } on VeloceAuthRequiredException {
      _pluginsError = '需要管理员账号才能管理插件';
    } catch (e) {
      _pluginsError = e.toString();
    } finally {
      _loadingPlugins = false;
      notifyListeners();
    }
  }

  Future<String?> savePluginConfig(
    String name,
    Map<String, dynamic> config,
  ) async {
    try {
      await _api.savePluginConfig(name, config);
      await refreshPlugins();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> pluginAction({
    required String name,
    required String action,
    Map<String, dynamic>? config,
  }) async {
    try {
      await _api.pluginAction(name: name, action: action, config: config);
      await refreshPlugins();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> installPlugin({
    required String name,
    String version = 'latest',
  }) async {
    try {
      await _api.installPlugin(name: name, version: version);
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<PluginVersionsItem?> fetchPluginVersions(String name) async {
    try {
      return await _api.fetchPluginVersions(name);
    } catch (_) {
      return null;
    }
  }

  // ---- Usage ----

  Future<void> refreshUsage({String? from, String? to}) async {
    if (!_alive) return;
    _loadingUsage = true;
    _usageError = null;
    notifyListeners();
    try {
      _usage = await _api.fetchUsageStatistics(
        from: from ?? _usage?.from ?? '',
        to: to ?? _usage?.to ?? '',
      );
    } catch (e) {
      _usageError = e.toString();
    } finally {
      _loadingUsage = false;
      notifyListeners();
    }
  }

  // ---- Build information ----

  Future<void> refreshServerInfo() async {
    if (!_alive) return;
    try {
      _serverInfo = await _api.fetchServerInfo();
      notifyListeners();
    } catch (_) {
      // Build information is cosmetic; a failure must not surface as an error.
    }
  }

  Future<void> refreshAll() async {
    await Future.wait([
      refreshProfile(),
      refreshMessages(),
      refreshTools(),
      refreshPlugins(),
      refreshUsage(),
      refreshServerInfo(),
    ]);
  }
}