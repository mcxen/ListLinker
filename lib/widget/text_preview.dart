import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:list_linker/l10n/intl_keys.dart';
import 'package:list_linker/util/file_type.dart';
import 'package:list_linker/util/file_utils.dart';

bool canPreviewText(String name) {
  final type = FileUtils.getFileType(false, name);
  return [FileType.txt, FileType.markdown, FileType.code, FileType.html]
          .contains(type) ||
      RegExp(r'\.(json|ya?ml|csv|ini|toml|conf)$', caseSensitive: false)
          .hasMatch(name);
}

typedef TextSnippet = ({String text, bool truncated});

Future<TextSnippet> readLocalSnippet(File file) async {
  const limit = 256 * 1024;
  final handle = await file.open();
  try {
    final bytes = await handle.read(limit + 1);
    return (
      text: utf8.decode(bytes.length > limit ? bytes.sublist(0, limit) : bytes,
          allowMalformed: true),
      truncated: bytes.length > limit,
    );
  } finally {
    await handle.close();
  }
}

class TextPreview extends StatefulWidget {
  const TextPreview({super.key, required this.load, this.errorLabel});
  final Future<TextSnippet> Function() load;
  final String Function(Object)? errorLabel;

  @override
  State<TextPreview> createState() => _TextPreviewState();
}

class _TextPreviewState extends State<TextPreview> {
  late final _snippet = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _snippet,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
                child: Text(widget.errorLabel?.call(snapshot.error!) ??
                    Intl.fileManager_operationFailed.tr));
          }
          final data = snapshot.data;
          if (data == null) {
            return const Center(child: CircularProgressIndicator.adaptive());
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (data.truncated)
                Text('ev_truncated'.tr,
                    style: Theme.of(context).textTheme.labelMedium),
              SelectableText(data.text,
                  style: const TextStyle(fontFamily: 'monospace', height: 1.5)),
            ]),
          );
        },
      );
}
