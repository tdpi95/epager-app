import 'dart:convert';

import 'package:flutter/material.dart';

import '../../ble/board_link.dart';
import '../../l10n/app_localizations.dart';
import '../../protocol/protocol.dart';
import '../../session/board_requests.dart';
import '../../session/board_session.dart';
import '../demo/demo_views.dart';
import 'board_controller.dart';

class WifiNetworksScreen extends StatelessWidget {
  const WifiNetworksScreen({super.key, required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return _ManagementScreen<String>(
      controller: controller,
      title: l.wifiNetworks,
      load: (session) => session.wifiList(),
      items: (context, session, networks, run) => [
        _WifiStatus(status: controller.status),
        if (networks.isEmpty) ListTile(title: Text(l.wifiEmpty)),
        for (final ssid in networks)
          ListTile(
            title: Text(ssid),
            trailing: IconButton(
              tooltip: l.forget,
              icon: const Icon(Icons.delete_outline),
              onPressed: run == null
                  ? null
                  : () => run(() async {
                      if (!await _confirm(context, l.wifiForgetOne(ssid))) return false;
                      await session.wifiForget(ssid);
                      return true;
                    }),
            ),
          ),
        if (networks.length >= 3) ListTile(title: Text(l.wifiReplacement(networks.last))),
        ListTile(
          leading: const Icon(Icons.add),
          title: Text(l.wifiAdd),
          onTap: run == null
              ? null
              : () => run(() async {
                  final network = await showDialog<(String, String)>(
                    context: context,
                    builder: (_) => const _WifiNetworkDialog(),
                  );
                  if (network == null) return false;
                  await session.wifiSave(network.$1, password: network.$2);
                  return true;
                }),
        ),
        if (networks.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.delete_sweep_outlined),
            title: Text(l.wifiForgetAll),
            onTap: run == null
                ? null
                : () => run(() async {
                    if (!await _confirm(context, l.wifiForgetAllConfirm)) return false;
                    await session.wifiForget();
                    return true;
                  }),
          ),
      ],
    );
  }
}

class _WifiStatus extends StatelessWidget {
  const _WifiStatus({required this.status});

  final DeviceStatus? status;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final state = switch (status?.wifiState) {
      WifiState.unconfigured => l.wifiUnconfigured,
      WifiState.idle => l.wifiIdle,
      WifiState.connecting => l.wifiConnecting,
      WifiState.connected => l.wifiConnected,
      WifiState.authFailed => l.wifiAuthFailed,
      WifiState.notFound => l.wifiNotFound,
      WifiState.noInternet => l.wifiNoInternet,
      _ => l.wifiStatusUnavailable,
    };
    final ssid = status?.wifiSsid;
    return ListTile(
      leading: const Icon(Icons.wifi),
      title: Text(state),
      subtitle: ssid == null ? null : Text(ssid),
    );
  }
}

class _WifiNetworkDialog extends StatefulWidget {
  const _WifiNetworkDialog();

  @override
  State<_WifiNetworkDialog> createState() => _WifiNetworkDialogState();
}

class _WifiNetworkDialogState extends State<_WifiNetworkDialog> {
  final _form = GlobalKey<FormState>();
  String _ssid = '';
  String _password = '';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final spec = messageSpecs[MsgType.wifiSet]!;
    final ssidLimit = spec.fieldByName('ssid')!.maxLen!;
    final passwordLimit = spec.fieldByName('password')!.maxLen!;
    return AlertDialog(
      scrollable: true,
      title: Text(l.wifiAdd),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              autofocus: true,
              autocorrect: false,
              decoration: InputDecoration(labelText: l.wifiNetworkName),
              onChanged: (value) => _ssid = value,
              validator: (value) {
                final length = utf8.encode(value ?? '').length;
                return length == 0 || length > ssidLimit ? l.wifiInvalidSsid(ssidLimit) : null;
              },
            ),
            TextFormField(
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: l.wifiPassword,
                helperText: l.wifiPasswordHint,
              ),
              onChanged: (value) => _password = value,
              validator: (value) {
                final length = utf8.encode(value ?? '').length;
                return length != 0 && (length < 8 || length > passwordLimit)
                    ? l.wifiInvalidPassword(passwordLimit)
                    : null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) Navigator.pop(context, (_ssid, _password));
          },
          child: Text(l.save),
        ),
      ],
    );
  }
}

class PairedPhonesScreen extends StatelessWidget {
  const PairedPhonesScreen({super.key, required this.controller});

  final BoardController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return _ManagementScreen<BondEntry>(
      controller: controller,
      title: l.bondedCount,
      load: (session) => session.bondsList(),
      items: (context, session, phones, run) => [
        if (phones.isEmpty) ListTile(title: Text(l.bondsEmpty)),
        for (final (index, phone) in phones.indexed)
          ListTile(
            leading: const Icon(Icons.phone_android),
            title: Text(phone.name ?? l.bondPhoneNumber(index + 1)),
            subtitle: phone.thisPhone ? Text(l.bondThisPhone) : null,
            trailing: IconButton(
              tooltip: l.forget,
              icon: const Icon(Icons.delete_outline),
              onPressed: run == null
                  ? null
                  : () => run(() async {
                      final prompt = phone.thisPhone
                          ? l.bondForgetThis
                          : l.bondForgetOther(phone.name ?? l.bondPhoneNumber(index + 1));
                      if (!await _confirm(context, prompt)) return false;
                      if (controller.session != session) throw const LinkClosedException();
                      await controller.forgetBond(phone);
                      return !phone.thisPhone;
                    }),
            ),
          ),
      ],
    );
  }
}

Future<bool> _confirm(BuildContext context, String prompt) async {
  final l = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(prompt),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l.forget)),
          ],
        ),
      ) ??
      false;
}

typedef _RunMutation = Future<void> Function(Future<bool> Function());

class _ManagementScreen<T> extends StatelessWidget {
  const _ManagementScreen({
    required this.controller,
    required this.title,
    required this.load,
    required this.items,
  });

  final BoardController controller;
  final String title;
  final Future<List<T>> Function(BoardSession) load;
  final List<Widget> Function(BuildContext, BoardSession, List<T>, _RunMutation?) items;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      final session = controller.session;
      final demo = controller.endpoint is DemoEndpoint;
      if (controller.canWrite && session != null && !controller.selfForgotten) {
        return _ManagementList<T>(
          key: ObjectKey(session),
          title: title,
          demo: demo,
          load: () => load(session),
          items: (context, data, run) => items(context, session, data, run),
        );
      }
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Column(
          children: [
            if (demo) const DemoBanner(),
            ListTile(
              title: Text(
                controller.selfForgotten
                    ? controller.endpoint is BleEndpoint
                          ? l.bondRemoveInSettings
                          : l.bondThisForgotten
                    : l.notConnectedHint,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _ManagementList<T> extends StatefulWidget {
  const _ManagementList({
    super.key,
    required this.title,
    required this.demo,
    required this.load,
    required this.items,
  });

  final String title;
  final bool demo;
  final Future<List<T>> Function() load;
  final List<Widget> Function(BuildContext, List<T>, _RunMutation?) items;

  @override
  State<_ManagementList<T>> createState() => _ManagementListState<T>();
}

class _ManagementListState<T> extends State<_ManagementList<T>> {
  late Future<List<T>> _list = widget.load();
  bool _working = false;

  void _reload() {
    final list = widget.load();
    setState(() {
      _list = list;
    });
  }

  Future<void> _mutate(Future<bool> Function() action) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      if (await action() && mounted) _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_error(context, error))));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  String _error(BuildContext context, Object? error) {
    final l = AppLocalizations.of(context);
    return switch (error) {
      BoardStatusException(status: StatusCode.busy) => l.boardManagementBusy,
      BoardStatusException(status: StatusCode.unknownMessage || StatusCode.unsupported) =>
        l.boardManagementUnsupported,
      BoardStatusException(status: StatusCode.notFound) => l.boardManagementNotFound,
      _ => l.boardManagementFailed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: l.boardManagementRefresh,
            onPressed: _working ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          if (widget.demo) const DemoBanner(),
          Expanded(
            child: FutureBuilder<List<T>>(
              future: _list,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return ListTile(title: Text(_error(context, snapshot.error)));
                }
                return ListView(
                  children: widget.items(context, snapshot.data!, _working ? null : _mutate),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
