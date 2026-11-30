import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import '../services/instance_controller.dart';
import '../services/session_terminal_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/tap_scale.dart';

class SessionTerminalScreen extends StatefulWidget {
  final SessionTerminalController terminalController;
  final InstanceController instanceController;
  final String initialWorkDir;

  const SessionTerminalScreen({
    super.key,
    required this.terminalController,
    required this.instanceController,
    required this.initialWorkDir,
  });

  @override
  State<SessionTerminalScreen> createState() => _SessionTerminalScreenState();
}

class _SessionTerminalScreenState extends State<SessionTerminalScreen> {
  final GlobalKey<TerminalViewState> _terminalViewKey =
      GlobalKey<TerminalViewState>();
  final FocusNode _terminalFocusNode = FocusNode();

  static const TerminalTheme _veloceTerminalTheme = TerminalTheme(
    cursor: Color(0xFF7B8CFF),
    selection: Color(0x557B8CFF),
    foreground: Color(0xFFE6E9F2),
    background: Color(0xFF0B0D14),
    black: Color(0xFF1A1E2B),
    red: Color(0xFFF87171),
    green: Color(0xFF34D399),
    yellow: Color(0xFFFBBF24),
    blue: Color(0xFF60A5FA),
    magenta: Color(0xFFC084FC),
    cyan: Color(0xFF22D3EE),
    white: Color(0xFFDDE2EE),
    brightBlack: Color(0xFF647088),
    brightRed: Color(0xFFFCA5A5),
    brightGreen: Color(0xFF6EE7B7),
    brightYellow: Color(0xFFFDE68A),
    brightBlue: Color(0xFF93C5FD),
    brightMagenta: Color(0xFFD8B4FE),
    brightCyan: Color(0xFF67E8F9),
    brightWhite: Color(0xFFFFFFFF),
    searchHitBackground: Color(0xFFFBBF24),
    searchHitBackgroundCurrent: Color(0xFF34D399),
    searchHitForeground: Color(0xFF0B0D14),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.terminalController.ensureTabOpen(
        workDir: widget.initialWorkDir,
        instanceController: widget.instanceController,
      );
    });
  }

  @override
  void dispose() {
    // Deliberately keep PTY tabs alive in SessionTerminalController!
    _terminalFocusNode.dispose();
    super.dispose();
  }

  void _requestSoftKeyboard() {
    _terminalFocusNode.requestFocus();
    _terminalViewKey.currentState?.requestKeyboard();
    SystemChannels.textInput.invokeMethod<void>('TextInput.show');
  }

  Future<void> _pasteToActiveTab(TerminalTabSession tab) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) {
      tab.terminal.paste(text);
    }
  }

  Future<void> _renameTabDialog(TerminalTabSession tab) async {
    final ctrl = TextEditingController(text: tab.title);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名终端'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: '标签名称'),
        ),
        actions: [
          PressScaleWrapper(
            child: TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
          ),
          PressScaleWrapper(
            child: FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('保存'),
            ),
          ),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      widget.terminalController.renameTab(tab.id, ctrl.text);
    }
    ctrl.dispose();
  }

  Future<void> _showActionsSheet(TerminalTabSession tab) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1D212F),
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: 14),
                  child: Text(
                    tab.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFECEFF8),
                    ),
                  ),
                ),
                // Card 1: 唤起键盘 / 粘贴
                _SheetActionCard(
                  children: [
                    _SheetActionRow(
                      icon: Icons.keyboard_outlined,
                      label: '唤起键盘',
                      onTap: () {
                        Navigator.of(ctx).pop();
                        Future<void>.delayed(
                          const Duration(milliseconds: 160),
                          () {
                            if (mounted) _requestSoftKeyboard();
                          },
                        );
                      },
                    ),
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                    _SheetActionRow(
                      icon: Icons.content_paste_rounded,
                      label: '粘贴',
                      onTap: () async {
                        Navigator.of(ctx).pop();
                        await _pasteToActiveTab(tab);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Card 2: 重命名 / 新建终端
                _SheetActionCard(
                  children: [
                    _SheetActionRow(
                      icon: Icons.edit_outlined,
                      label: '重命名',
                      onTap: () {
                        Navigator.of(ctx).pop();
                        _renameTabDialog(tab);
                      },
                    ),
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.06),
                    ),
                    _SheetActionRow(
                      icon: Icons.add_rounded,
                      label: '新建终端',
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        widget.terminalController.createTab(
                          workDir: widget.initialWorkDir,
                          instanceController: widget.instanceController,
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Card 3: 关闭终端
                _SheetActionCard(
                  children: [
                    _SheetActionRow(
                      icon: Icons.close_rounded,
                      iconColor: AppTheme.dangerRed,
                      label: '关闭终端',
                      labelColor: AppTheme.dangerRed,
                      onTap: () async {
                        Navigator.of(ctx).pop();
                        await widget.terminalController.closeTab(tab.id);
                        if (widget.terminalController.tabs.isEmpty && mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _sendSpecialKey(TerminalTabSession tab, TerminalKey key) {
    final ctrl = widget.terminalController.ctrlArmed;
    final alt = widget.terminalController.altArmed;
    if (ctrl || alt) {
      widget.terminalController.clearModifiers();
    }
    tab.terminal.keyInput(key, ctrl: ctrl, alt: alt);
  }

  void _sendCharacterKey(TerminalTabSession tab, String char) {
    final ctrl = widget.terminalController.ctrlArmed;
    final alt = widget.terminalController.altArmed;
    if (ctrl || alt) {
      widget.terminalController.clearModifiers();
      final code = char.codeUnitAt(0);
      if (ctrl && alt) {
        widget.terminalController
            .sendRawInput(tab.id, String.fromCharCodes([0x1b, _ctrlCode(code)]));
      } else if (ctrl) {
        widget.terminalController
            .sendRawInput(tab.id, String.fromCharCode(_ctrlCode(code)));
      } else {
        widget.terminalController.sendRawInput(tab.id, '\x1b$char');
      }
      return;
    }
    widget.terminalController.sendRawInput(tab.id, char);
  }

  int _ctrlCode(int code) {
    if (code >= 97 && code <= 122) return code - 96;
    if (code >= 64 && code <= 95) return code - 64;
    if (code == 47) return 31;
    return code;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.terminalController,
      builder: (context, _) {
        final ctrl = widget.terminalController;
        final tabs = ctrl.tabs;
        final active = ctrl.activeTab;

        final wsLabel = active?.workspaceLabel ??
            (widget.initialWorkDir
                    .split('/')
                    .where((s) => s.isNotEmpty)
                    .lastOrNull ??
                'workspace');

        return Scaffold(
          backgroundColor: AppTheme.bgDeep,
          body: SafeArea(
            child: Column(
              children: [
                // Top Header matching reference screenshot
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                  child: Row(
                    children: [
                      TapScale(
                        borderRadius: BorderRadius.circular(21),
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppTheme.pillSurface.withValues(alpha: 0.92),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          child: const Icon(
                            Icons.arrow_back_rounded,
                            size: 20,
                            color: Color(0xFFE6E9F2),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              '终端',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFECEFF8),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              wsLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.52),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TapScale(
                        borderRadius: BorderRadius.circular(21),
                        onTap: active == null
                            ? null
                            : () => _showActionsSheet(active),
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppTheme.pillSurface.withValues(alpha: 0.92),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          child: Icon(
                            Icons.more_horiz_rounded,
                            size: 20,
                            color: active == null
                                ? Colors.white30
                                : const Color(0xFFE6E9F2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Pill Tab Strip + '+' button
                SizedBox(
                  height: 46,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                    children: [
                      for (final t in tabs) ...[
                        TapScale(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => ctrl.selectTab(t.id),
                          onLongPress: () => _showActionsSheet(t),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: active?.id == t.id
                                  ? const Color(0xFFEAEEF8)
                                  : AppTheme.pillSurface.withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: active?.id == t.id
                                    ? Colors.transparent
                                    : Colors.white.withValues(alpha: 0.07),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (t.exited) ...[
                                  Container(
                                    width: 6,
                                    height: 6,
                                    margin: const EdgeInsets.only(right: 5),
                                    decoration: const BoxDecoration(
                                      color: AppTheme.dangerRed,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                                Text(
                                  t.title,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: active?.id == t.id
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: active?.id == t.id
                                        ? const Color(0xFF141722)
                                        : Colors.white.withValues(alpha: 0.65),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      TapScale(
                        borderRadius: BorderRadius.circular(17),
                        onTap: () => ctrl.createTab(
                          workDir: widget.initialWorkDir,
                          instanceController: widget.instanceController,
                        ),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: AppTheme.pillSurface.withValues(alpha: 0.9),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            size: 19,
                            color: Color(0xFFC8CEDC),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Rounded Terminal Surface
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B0D14),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.07),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: active == null
                          ? const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : TerminalView(
                              active.terminal,
                              key: _terminalViewKey,
                              controller: active.controller,
                              scrollController: active.scrollController,
                              focusNode: _terminalFocusNode,
                              autofocus: true,
                              alwaysShowCursor: true,
                              deleteDetection: true,
                              cursorType: TerminalCursorType.block,
                              theme: _veloceTerminalTheme,
                              textStyle: const TerminalStyle(
                                fontSize: 13.5,
                                height: 1.28,
                              ),
                              padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                            ),
                    ),
                  ),
                ),

                // Bottom Extra-Keys Bar matching reference screenshot 2
                if (active != null)
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.bgDeep,
                      border: Border(
                        top: BorderSide(
                          color: Colors.white.withValues(alpha: 0.06),
                        ),
                      ),
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _ExtraTextKey(
                            label: 'Esc',
                            onTap: () =>
                                _sendSpecialKey(active, TerminalKey.escape),
                          ),
                          _ExtraTextKey(
                            label: 'Tab',
                            onTap: () =>
                                _sendSpecialKey(active, TerminalKey.tab),
                          ),
                          _ExtraTextKey(
                            label: 'Ctrl',
                            active: ctrl.ctrlArmed,
                            onTap: ctrl.toggleCtrl,
                          ),
                          _ExtraTextKey(
                            label: 'Alt',
                            active: ctrl.altArmed,
                            onTap: ctrl.toggleAlt,
                          ),
                          _ExtraIconKey(
                            icon: Icons.chevron_left_rounded,
                            onTap: () =>
                                _sendSpecialKey(active, TerminalKey.arrowLeft),
                          ),
                          _ExtraIconKey(
                            icon: Icons.keyboard_arrow_up_rounded,
                            onTap: () =>
                                _sendSpecialKey(active, TerminalKey.arrowUp),
                          ),
                          _ExtraIconKey(
                            icon: Icons.keyboard_arrow_down_rounded,
                            onTap: () =>
                                _sendSpecialKey(active, TerminalKey.arrowDown),
                          ),
                          _ExtraIconKey(
                            icon: Icons.chevron_right_rounded,
                            onTap: () =>
                                _sendSpecialKey(active, TerminalKey.arrowRight),
                          ),
                          _ExtraTextKey(
                            label: '|',
                            onTap: () => _sendCharacterKey(active, '|'),
                          ),
                          _ExtraTextKey(
                            label: '~',
                            onTap: () => _sendCharacterKey(active, '~'),
                          ),
                          _ExtraTextKey(
                            label: '/',
                            onTap: () => _sendCharacterKey(active, '/'),
                          ),
                          _ExtraTextKey(
                            label: '-',
                            onTap: () => _sendCharacterKey(active, '-'),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ExtraTextKey extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool active;

  const _ExtraTextKey({
    required this.label,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: TapScale(
        borderRadius: BorderRadius.circular(10),
        scaleDown: 0.90,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: active
                ? AppTheme.primarySeed.withValues(alpha: 0.28)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: active
                ? Border.all(color: AppTheme.primarySeed.withValues(alpha: 0.7))
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active
                  ? const Color(0xFFAEB9FF)
                  : const Color(0xFFD5DBE8),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExtraIconKey extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _ExtraIconKey({
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: TapScale(
        borderRadius: BorderRadius.circular(10),
        scaleDown: 0.88,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Icon(
            icon,
            size: 20,
            color: const Color(0xFFD5DBE8),
          ),
        ),
      ),
    );
  }
}

class _SheetActionCard extends StatelessWidget {
  final List<Widget> children;

  const _SheetActionCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF262B3B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.06),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }
}

class _SheetActionRow extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String label;
  final Color? labelColor;
  final Widget? trailing;
  final VoidCallback onTap;

  const _SheetActionRow({
    required this.icon,
    this.iconColor,
    required this.label,
    this.labelColor,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TapScale(
      borderRadius: BorderRadius.zero,
      scaleDown: 0.98,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: iconColor ?? const Color(0xFFD6DCE9),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: labelColor ?? const Color(0xFFEAEDF6),
                ),
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}
