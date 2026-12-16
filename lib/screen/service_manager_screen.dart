import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:list_linker/l10n/intl_keys.dart';
import 'package:list_linker/util/named_router.dart';
import 'package:list_linker/widget/app_ui.dart';

enum ServiceKind { alist, everything, smb }

class ServiceManagerScreen extends StatelessWidget {
  const ServiceManagerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('service_manager'.tr)),
      body: SafeArea(
        child: ListView(
          padding: AppUi.pageInsets(context, top: 12),
          children: [
            _ServiceCard(
              kind: ServiceKind.alist,
              title: 'service_alist'.tr,
              description: 'service_alist_hint'.tr,
              onManage: () => Get.toNamed(NamedRouter.account),
            ),
            _ServiceCard(
              kind: ServiceKind.everything,
              title: 'service_everything'.tr,
              description: 'service_everything_hint'.tr,
              onManage: () => Get.toNamed(NamedRouter.everything),
            ),
            _ServiceCard(
              kind: ServiceKind.smb,
              title: 'service_smb'.tr,
              description: 'service_smb_hint'.tr,
              onManage: () => Get.toNamed(NamedRouter.smb),
            ),
          ],
        ),
      ),
    );
  }
}

class ServiceManagerPanel extends StatelessWidget {
  const ServiceManagerPanel({super.key, required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context)
          .colorScheme
          .surfaceContainerHighest
          .withOpacity(0.28),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const Icon(Icons.hub_outlined, size: 18),
              if (!compact) ...[
                const SizedBox(width: 8),
                Expanded(
                    child: Text('service_manager'.tr,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall)),
              ],
              PopupMenuButton<ServiceKind>(
                tooltip: 'service_add'.tr,
                icon: const Icon(Icons.add_rounded, size: 20),
                onSelected: _open,
                itemBuilder: (_) => [
                  PopupMenuItem(
                      value: ServiceKind.alist,
                      child: Text('service_add_alist'.tr)),
                  PopupMenuItem(
                      value: ServiceKind.everything,
                      child: Text('service_add_everything'.tr)),
                  PopupMenuItem(
                      value: ServiceKind.smb,
                      child: Text('service_add_smb'.tr)),
                ],
              ),
            ]),
            const SizedBox(height: 4),
            _panelEntry(
                ServiceKind.alist, 'service_alist'.tr, Icons.cloud_outlined),
            _panelEntry(ServiceKind.everything, 'service_everything'.tr,
                Icons.manage_search_outlined),
            _panelEntry(
                ServiceKind.smb, 'service_smb'.tr, Icons.storage_outlined),
          ],
        ),
      ),
    );
  }

  Widget _panelEntry(ServiceKind kind, String label, IconData icon) {
    return Tooltip(
      message: compact ? label : '',
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, size: 19),
        title: compact ? null : Text(label, overflow: TextOverflow.ellipsis),
        onTap: () => _open(kind),
      ),
    );
  }

  void _open(ServiceKind kind) {
    switch (kind) {
      case ServiceKind.alist:
        Get.toNamed(NamedRouter.login);
      case ServiceKind.everything:
        Get.toNamed(NamedRouter.everything);
      case ServiceKind.smb:
        Get.toNamed(NamedRouter.smb);
    }
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.kind,
    required this.title,
    required this.description,
    required this.onManage,
  });

  final ServiceKind kind;
  final String title;
  final String description;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    final icon = switch (kind) {
      ServiceKind.alist => Icons.cloud_outlined,
      ServiceKind.everything => Icons.manage_search_outlined,
      ServiceKind.smb => Icons.storage_outlined,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: AppIconBadge(icon: icon, size: 48, iconSize: 24),
        title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(description),
        ),
        trailing: FilledButton.tonal(
          onPressed: onManage,
          child: Text('service_manage'.tr),
        ),
      ),
    );
  }
}
