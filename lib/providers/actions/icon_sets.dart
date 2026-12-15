part of '../action.dart';

typedef _Gallery = ({String name, List<IconSetIcon> icons});

@Riverpod(keepAlive: true)
class IconSetsAction extends _$IconSetsAction {
  @override
  void build() {}

  Future<IconSet?> importUrl(String url, {String name = ''}) async {
    final existing = (await database.iconSetsDao.query().get())
        .where((item) => item.url == url)
        .firstOrNull;
    final content = await _download(url);
    if (existing != null) {
      return database.iconSetsDao.change(
        existing,
        icons: content.icons,
        name: name.isEmpty ? null : name,
      );
    }
    return _create(content, url.urlFileName, url: url, name: name);
  }

  Future<IconSet> importContent(String fileName, String content) =>
      _create(_parse(content), fileName);

  Future<IconSet> sync(IconSet iconSet, {bool fresh = false}) async {
    final before = await _stored(iconSet.id);
    final content = await _download(iconSet.url, fresh: fresh);
    final latest = before == null ? null : await _stored(iconSet.id);
    if (before != null && (latest == null || latest.url != before.url)) {
      return latest ?? iconSet;
    }
    final base = switch ((before, latest)) {
      (final before?, final latest?) => latest.copyWith(
        name: iconSet.name == before.name ? latest.name : iconSet.name,
        url: iconSet.url,
      ),
      _ => iconSet,
    };
    return _put(
      base.copyWith(icons: content.icons, lastUpdateTime: DateTime.now()),
    );
    await database.into(database.iconSets).insert(set.toCompanion());
    return set;
  }

  Future<IconSet?> sync(IconSet set) async =>
      database.iconSetsDao.change(set, icons: (await _download(set.url)).icons);

  Future<IconSet?> edit(IconSet set, String name, {String? url}) async {
    if (name.isEmpty && url == null) return null;
    return database.iconSetsDao.change(
      set,
      name: name.isEmpty ? null : name,
      url: url,
      icons: url == null ? null : (await _download(url)).icons,
    );
  }

  String _nameOf(String name, String parsedName, String fallback) {
    for (final candidate in [name, parsedName, fallback]) {
      if (candidate.trim().isNotEmpty) {
        return candidate.trim();
      }
    }
    return currentAppLocalizations.iconSets;
  }

  Future<({String name, List<IconSetIcon> icons})> _download(
    String url, {
    bool fresh = false,
  }) async {
    final response = await request.getTextResponseForUrl(url, fresh: fresh);
    return _parse(response.data ?? '');
  }

  _Gallery _parse(String content) {
    try {
      return parseIconSet(content);
    } on FormatException {
      throw MessageException(currentAppLocalizations.invalidIconSet);
    }
  }
}
