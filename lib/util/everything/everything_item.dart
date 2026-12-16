import 'package:list_linker/util/file_type.dart';
import 'package:list_linker/util/file_utils.dart';

enum EverythingFileFilter {
  all,
  folder,
  video,
  image,
  audio,
  document,
  archive,
}

enum EverythingSortField {
  name,
  path,
  size,
  dateModified,
}

extension EverythingSortFieldApi on EverythingSortField {
  String get apiValue {
    switch (this) {
      case EverythingSortField.name:
        return 'name';
      case EverythingSortField.path:
        return 'path';
      case EverythingSortField.size:
        return 'size';
      case EverythingSortField.dateModified:
        return 'date_modified';
    }
  }
}

/// Search parameters for Everything HTTP Server JSON API.
class EverythingSearchOptions {
  final String query;
  final String? parentFolder;
  final EverythingFileFilter filter;
  final EverythingSortField sortBy;
  final bool ascending;
  final bool matchCase;
  final bool wholeWord;
  final bool matchPath;
  final bool useRegex;
  final bool hideHidden;
  final int offset;
  final int count;

  const EverythingSearchOptions({
    this.query = '',
    this.parentFolder,
    this.filter = EverythingFileFilter.all,
    this.sortBy = EverythingSortField.name,
    this.ascending = true,
    this.matchCase = false,
    this.wholeWord = false,
    this.matchPath = false,
    this.useRegex = false,
    this.hideHidden = true,
    this.offset = 0,
    this.count = 100,
  });

  EverythingSearchOptions copyWith({
    String? query,
    String? parentFolder,
    bool clearParentFolder = false,
    EverythingFileFilter? filter,
    EverythingSortField? sortBy,
    bool? ascending,
    bool? matchCase,
    bool? wholeWord,
    bool? matchPath,
    bool? useRegex,
    bool? hideHidden,
    int? offset,
    int? count,
  }) {
    return EverythingSearchOptions(
      query: query ?? this.query,
      parentFolder:
          clearParentFolder ? null : (parentFolder ?? this.parentFolder),
      filter: filter ?? this.filter,
      sortBy: sortBy ?? this.sortBy,
      ascending: ascending ?? this.ascending,
      matchCase: matchCase ?? this.matchCase,
      wholeWord: wholeWord ?? this.wholeWord,
      matchPath: matchPath ?? this.matchPath,
      useRegex: useRegex ?? this.useRegex,
      hideHidden: hideHidden ?? this.hideHidden,
      offset: offset ?? this.offset,
      count: count ?? this.count,
    );
  }

  /// Composes the final Everything search syntax string.
  String buildEffectiveQuery() {
    final parts = <String>[];
    final folder = parentFolder?.trim();
    if (folder != null && folder.isNotEmpty) {
      final escaped = folder.replaceAll('"', '');
      parts.add('parent:"$escaped"');
    }
    final filterClause = _filterClause(filter);
    if (filterClause != null) {
      parts.add(filterClause);
    }
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      parts.add(trimmed);
    }
    return parts.join(' ');
  }

  static String? _filterClause(EverythingFileFilter filter) {
    switch (filter) {
      case EverythingFileFilter.all:
        return null;
      case EverythingFileFilter.folder:
        return 'folder:';
      case EverythingFileFilter.video:
        return 'ext:mp4;mkv;mov;avi;wmv;flv;ts;m4v;webm;mpg;mpeg;rmvb';
      case EverythingFileFilter.image:
        return 'ext:jpg;jpeg;png;gif;webp;bmp;svg;tif;tiff;heic;ico';
      case EverythingFileFilter.audio:
        return 'ext:mp3;flac;wav;aac;m4a;ogg;opus;wma;ape;aiff';
      case EverythingFileFilter.document:
        return 'ext:pdf;doc;docx;xls;xlsx;ppt;pptx;txt;md;csv;json;xml;yaml;yml;log';
      case EverythingFileFilter.archive:
        return 'ext:zip;rar;7z;tar;gz;bz2;xz;iso';
    }
  }
}

/// One entry returned by Everything HTTP Server (`json=1`).
class EverythingItem {
  final String name;
  final String path;
  final bool isFolder;
  final int? size;
  final DateTime? dateModified;

  const EverythingItem({
    required this.name,
    required this.path,
    required this.isFolder,
    this.size,
    this.dateModified,
  });

  FileType get fileType => FileUtils.getFileType(isFolder, name);

  bool get isHidden =>
      name.startsWith('.') ||
      pathSegments.any((segment) => segment.startsWith('.'));

  /// Full Windows/POSIX path combining [path] and [name].
  String get fullPath {
    if (path.isEmpty) return name;
    final separator = path.contains('\\') || path.endsWith(':') ? '\\' : '/';
    if (path.endsWith('\\') || path.endsWith('/')) {
      return '$path$name';
    }
    return '$path$separator$name';
  }

  /// Normalized forward-slash segments used to construct Everything HTTP URLs.
  List<String> get pathSegments {
    final normalized = fullPath.replaceAll('\\', '/');
    return normalized
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .toList(growable: false);
  }

  factory EverythingItem.fromJson(Map<String, dynamic> json) {
    final type = json['type']?.toString().toLowerCase() ?? 'file';
    final isFolder = type == 'folder';
    final rawSize = json['size'];
    int? parsedSize;
    if (!isFolder && rawSize != null) {
      if (rawSize is int) {
        parsedSize = rawSize;
      } else {
        parsedSize = int.tryParse(rawSize.toString());
      }
    }
    return EverythingItem(
      name: json['name']?.toString() ?? '',
      path: json['path']?.toString() ?? '',
      isFolder: isFolder,
      size: parsedSize,
      dateModified: parseEverythingDate(json['date_modified']),
    );
  }

  /// Converts Windows FILETIME (100ns ticks since 1601-01-01 UTC), Unix epoch
  /// milliseconds/seconds, or ISO-8601 strings to local [DateTime].
  static DateTime? parseEverythingDate(dynamic raw) {
    if (raw == null) return null;
    final text = raw.toString().trim();
    if (text.isEmpty) return null;

    final intValue = raw is int ? raw : int.tryParse(text);
    if (intValue != null) {
      if (intValue <= 0) return null;
      // Windows FILETIME for years 1970..3000 is ~1.16e17 .. 4.4e17
      const windowsEpochOffsetMs = 11644473600000;
      if (intValue > 100000000000000) {
        final unixMs = (intValue ~/ 10000) - windowsEpochOffsetMs;
        if (unixMs < -62135596800000 || unixMs > 253402300799000) {
          return null;
        }
        return DateTime.fromMillisecondsSinceEpoch(unixMs, isUtc: true)
            .toLocal();
      }
      // Unix milliseconds
      if (intValue > 100000000000) {
        return DateTime.fromMillisecondsSinceEpoch(intValue, isUtc: true)
            .toLocal();
      }
      // Unix seconds
      return DateTime.fromMillisecondsSinceEpoch(intValue * 1000, isUtc: true)
          .toLocal();
    }

    return DateTime.tryParse(text)?.toLocal();
  }
}

class EverythingSearchResult {
  final int totalResults;
  final List<EverythingItem> items;
  final int offset;
  final int? _fetchedCount;
  final int? _nextOffset;

  const EverythingSearchResult({
    required this.totalResults,
    required this.items,
    required this.offset,
    int? fetchedCount,
    int? nextOffset,
  })  : _fetchedCount = fetchedCount,
        _nextOffset = nextOffset;

  int get fetchedCount => _fetchedCount ?? items.length;

  int get nextOffset => _nextOffset ?? offset + fetchedCount;

  bool get hasMore => fetchedCount > 0 && nextOffset < totalResults;
}
