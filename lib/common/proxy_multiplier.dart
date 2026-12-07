import 'package:fl_clash/enum/enum.dart';

/// Semantic tier for a proxy node's traffic billing multiplier.
enum ProxyMultiplierTier {
  /// Free / charity / 0x traffic nodes.
  free,

  /// Discounted multiplier (< 1x, e.g. 0.2x, 0.5x, 0.8x).
  low,

  /// Standard 1x billing (explicit 1x or default when unspecified).
  normal,

  /// Moderately elevated multiplier (> 1x and <= 2x, e.g. 1.5x, 2x).
  elevated,

  /// High multiplier (> 2x, e.g. 3x, 5x, 10x).
  high,
}

/// Parsed traffic multiplier and cleaned display name for a proxy card.
///
/// The raw `proxy.name` is never mutated; [displayName] is used purely for UI
/// presentation while all core/selection/delay operations continue using the
/// original name.
class ProxyMultiplierInfo {
  final String displayName;

  /// Effective traffic multiplier, or `null` when the entry is not a billable
  /// proxy node (e.g. proxy groups, built-in `DIRECT`/`REJECT`, or airport
  /// status info entries).
  final double? rate;

  /// Whether the multiplier came from an explicit rate token or free/charity
  /// keyword rather than the default `1x` fallback.
  final bool isExplicit;

  const ProxyMultiplierInfo({
    required this.displayName,
    required this.rate,
    required this.isExplicit,
  });

  bool get hasBadge => rate != null;

  ProxyMultiplierTier? get tier {
    final value = rate;
    if (value == null) return null;
    if (value == 0) return ProxyMultiplierTier.free;
    if (value < 1) return ProxyMultiplierTier.low;
    if (value == 1) return ProxyMultiplierTier.normal;
    if (value <= 2) return ProxyMultiplierTier.elevated;
    return ProxyMultiplierTier.high;
  }

  /// Formatted badge text, e.g. `0x`, `0.5x`, `1x`, `1.5x`, `2x`, `5x`.
  String get badgeLabel {
    final value = rate;
    if (value == null) return '';
    if (value == 0) return '0x';
    if (value == value.roundToDouble()) {
      return '${value.toInt()}x';
    }
    var text = value.toStringAsFixed(3);
    while (text.contains('.') && (text.endsWith('0') || text.endsWith('.'))) {
      text = text.substring(0, text.length - 1);
    }
    return '${text}x';
  }
}

class _MultiplierCandidate {
  final int start;
  final int end;
  final double rate;
  final bool wrapped;
  final bool isUnitWord;
  final int confidence;

  const _MultiplierCandidate({
    required this.start,
    required this.end,
    required this.rate,
    required this.wrapped,
    required this.isUnitWord,
    required this.confidence,
  });
}

const double _maxValidMultiplier = 50.0;
const int _maxCacheEntries = 1024;
final Map<(String, bool, String?), ProxyMultiplierInfo> _parseCache = {};

const Set<String> _nonBillableNames = {
  'DIRECT',
  'REJECT',
  'REJECT-DROP',
  'PASS',
  'COMPATIBLE',
};

const Set<String> _nonBillableTypes = {
  'direct',
  'reject',
  'rejectdrop',
  'pass',
  'compatible',
};

/// Dummy informational / status / announcement rows commonly injected by
/// subscription providers.
final RegExp _infoRowRe = RegExp(
  r'(?:'
  r'剩余流量|剩餘流量|套餐到期|到期时间|到期時間|过期时间|過期時間|'
  r'距离下次重置|距離下次重置|下次重置|重置日|重置剩余|重置剩餘|流量重置|'
  r'已用流量|可用流量|累计已用|累計已用|套餐剩余|套餐剩餘|'
  r'流量已用尽|流量已用盡|流量耗尽|流量耗盡|套餐已过期|套餐已過期|已到期|已过期|已過期|'
  r'官网地址|官網地址|最新网址|最新網址|最新地址|永久网址|永久網址|备用网址|備用網址|'
  r'备用域名|備用域名|最新域名|发布页|發布頁|防失联|防失聯|失联地址|失聯地址|'
  r'订阅更新|訂閱更新|更新订阅|更新訂閱|节点失效|節點失效|订阅地址|訂閱地址|订阅转换|訂閱轉換|'
  r'特殊时期|特殊時期|线路不稳|線路不穩|维护通知|維護通知|预计持续|預計持續|预计恢复|預計恢復|'
  r'如遇无法|如遇無法|请及时|請及時|请收藏|請收藏|请牢记|請牢記|温馨提示|溫馨提示|'
  r'官方(?:网站|網站|网址|網址|频道|頻道|群组?|群組?|电报|電報|TG|客服)|'
  r'(?:TG|Telegram|QQ|电报|電報)\s*(?:群|频道|頻道|通知|交流|客服)|'
  r'客服(?:邮箱|郵箱|QQ|TG|微信|群|联系|聯繫|地址)|(?:联系|聯繫|在线|在線)客服|'
  r'流量\s*[:：]\s*\d+(?:\.\d+)?\s*(?:[KMGT]i?B?|[KMGT]\b)|'
  r'(?:到期|过期|過期|剩余|剩餘|官网|官網|网站|網站|网址|網址|域名|地址|重置|订阅|訂閱|邮箱|郵箱|频道|頻道|群组?|群組?|公告|通知|提示|警告|续费|續費)\s*[:：]|'
  r'(?<![A-Za-z0-9.-])[A-Za-z0-9-]{2,}\.(?:com|net|org|info|cc|xyz|top|me|io|app|site|vip|pro|club|shop|online|link|icu|pw|tv|la|gg|cn)\b|'
  r'^\s*(?:[A-Za-z]{0,3}\s*)?20\d{2}[-/.]\d{1,2}[-/.]\d{1,2}\s*$|'
  r'Traffic\s*Remaining|Remaining\s*(?:Traffic|Data)\b|Data\s*Remaining|Used\s*Traffic|'
  r'(?:Remaining|Used)\s*:|'
  r'Expire(?:s|d)?\s*(?:Date|Time|On|At)?\s*[:：]|'
  r'Expire(?:s|d)?\s+\d{4}[-/.]\d{1,2}|'
  r'Expiration\s*[:：]|Next\s*Reset|Reset\s*(?:In|Date|Days?)\b|'
  r'Official\s*(?:Site|Website|Channel|Group)\b|Update\s*Sub(?:scription)?\b'
  r')',
  caseSensitive: false,
);

/// Paired bracket characters: opening -> matching closing (ASCII + CJK +
/// fullwidth variants).
const Map<String, String> _bracketPairs = {
  '(': ')',
  '[': ']',
  '{': '}',
  '<': '>',
  '（': '）',
  '【': '】',
  '「': '」',
  '『': '』',
  '《': '》',
  '〔': '〕',
  '〖': '〗',
  '［': '］',
  '｛': '｝',
  '＜': '＞',
  '〈': '〉',
  '｢': '｣',
};

const String _cjkOpenBrackets = '（【「『《〔〖［｛＜〈｢';
const String _cjkCloseBrackets = '）】」』》〕〗］｝＞〉｣';

/// Numeric value pattern: 0, 0.xxx, 1..99(.xxx), or .xxx (rejects zero-padded
/// integers such as 01, 02, 08 which are server indices like X01 / W02).
const String _numPattern =
    r'(?:0(?:\.\d{1,3})?|[1-9]\d?(?:\.\d{1,3})?|\.\d{1,3})';
const String _decNumPattern =
    r'(?:0\.\d{1,3}|[1-9]\d?\.\d{1,3}|\.\d{1,3})';

/// CJK billing descriptors & labels (Simplified + Traditional).
const String _descExpr = r'(?:流量|计费|扣费|消耗|計費|扣費)';
const String _cjkKeyExpr = r'(?:倍率|倍数|倍數|计费|扣费|费率|計費|扣費|費率)';

/// "倍" not followed by speed / acceleration / line / network characters.
const String _beiExpr = r'倍(?![速线通网線網加])(?:率|数|數)?';

/// English billing labels (guarded against partial word matches like "pirate").
const String _enKeyExpr = r'(?<![A-Za-z])(?:rate|ratio|mult(?:iplier)?)';
const String _enSuffixExpr = r'(?:traffic|billing|rate|ratio|mult(?:iplier)?)\b';

/// Multiplication symbols, allowing an optional emoji variation selector (✖️).
const String _mulSymExpr = '[xX×*]\uFE0F?';

/// Explicit zero-multiplier words (stripped from title as `0x`).
const String _zeroTokenExpr =
    r'(?:零倍率|零倍|免倍率|免计费|免扣费|零计费|零扣费|零消耗|免計費|免扣費|零計費|零扣費)';

/// Explicit standard-unit words ("无倍率" = no extra multiplier -> `1x`,
/// stripped from title; yields to free/charity keywords when both appear).
const String _unitTokenExpr = r'(?:无倍率|無倍率|不加倍率)';

/// Core multiplier expression (without outer boundaries or brackets).
const String _coreMultiplierExpr =
    // 1. Explicit label prefix: 倍率1.5 / 倍率:x2 / 倍率-1.5 / 流量倍率 0.5倍 / rate-0.2 / Rate x2 / 計費0.5
    r'(?<k1>(?:'
    '$_descExpr'
    r'\s*[:=\-_]?\s*)?(?:'
    '$_cjkKeyExpr|$_enKeyExpr'
    r'))\s*[:=\-_]?\s*(?:'
    '$_mulSymExpr'
    r'\s*)?(?<v1>'
    '$_numPattern'
    r')(?:\s*(?:'
    '$_mulSymExpr|$_beiExpr'
    r'(?:\s*'
    '$_descExpr'
    r')?))?'
    '|'
    // 2. Number + suffix: 0.8x / 1.5X / 2× / 0.5* / 1.5倍 / 2倍数 / 1.5X流量倍率 / 流量2倍 / 2x traffic / 1.5 rate
    r'(?<d2>'
    '$_descExpr'
    r'\s*[:=\-_]?\s*)?(?<v2>'
    '$_numPattern'
    r')(?<s2>\s*(?:(?<sym2>'
    '$_mulSymExpr'
    r')(?:\s*(?:'
    '$_descExpr'
    r'?(?:倍率|倍数|倍數|倍|率)?|'
    '$_enSuffixExpr'
    r'))?|(?<bei2>'
    '$_beiExpr'
    r')(?:\s*'
    '$_descExpr'
    r')?|(?<en2>(?:rate|ratio)\b)))'
    '|'
    // 3. Prefix symbol + number: x0.8 / X1.5 / ×2 / ✖️0.5 / *0.5 / 流量x2 / 计费x0.5 / x2流量 / ×0.5倍率
    r'(?<d3>'
    '$_descExpr'
    r'\s*[:=\-_]?\s*)?(?<pfx>'
    '$_mulSymExpr'
    r')(?<psp>\s*)(?<v3>'
    '$_numPattern'
    r')(?<s3>(?:\s*(?:'
    '$_beiExpr'
    r'(?:\s*'
    '$_descExpr'
    r')?|'
    '$_descExpr|$_enSuffixExpr'
    r'))?)';

/// Whole paired-bracket patterns (each opener paired strictly with its twin).
final List<RegExp> _wrappedPatterns = _bracketPairs.entries.map((entry) {
  final open = RegExp.escape(entry.key);
  final close = RegExp.escape(entry.value);
  return RegExp(
    '$open\\s*(?:(?<z>$_zeroTokenExpr)|(?<u>$_unitTokenExpr)|$_coreMultiplierExpr)\\s*$close',
    caseSensitive: false,
    unicode: true,
  );
}).toList(growable: false);

/// Standalone token pattern:
/// - Underscore `_` is treated as a separator (e.g. `HK_01_0.5x`), not part of
///   an identifier.
/// - Permits CJK-led labels (`W01倍率2`), `<num>倍` after Latin (`IPLC2倍`),
///   and `<decimal>x` after Latin (`IEPL0.5x`), while blocking ambiguous
///   `<Latin><int>x` (`S1x`, `V2x`, `M3X`).
/// - Permits ASCII immediately after CJK-ended tokens (`0.5倍IEPL`).
final RegExp _standalonePattern = RegExp(
  '(?:(?<![A-Za-z0-9.])'
  '|(?=$_descExpr|$_cjkKeyExpr|$_zeroTokenExpr|$_unitTokenExpr)'
  '|(?<![0-9.])(?=$_numPattern\\s*倍)'
  '|(?<![0-9.])(?=$_decNumPattern\\s*$_mulSymExpr))'
  '(?:(?<z>$_zeroTokenExpr)|(?<u>$_unitTokenExpr)|$_coreMultiplierExpr)'
  r'(?:(?<=[\u3400-\u9fff])|(?![A-Za-z0-9.]))',
  caseSensitive: false,
  unicode: true,
);

/// Free / charity keywords (fallback to 0x when no numeric multiplier exists;
/// kept in display name to preserve node identity).
/// Guards `免流` against mobile carrier SIM zero-rating prefixes (`移动免流`).
final RegExp _freeKeywordCnRe = RegExp(
  r'(?:公益|免费|免費|不计流量|不計流量|不扣流量|不计费|不計費|不扣费|不扣費|'
  r'免扣流量|免计流量|免計流量|不耗流量|不消耗流量|白嫖|'
  r'(?<!(?:移动|移動|联通|聯通|电信|電信|广电|廣電|定向|混淆|伪装|偽裝|手机|手機|三网|三網|双网|雙網))免流)',
  unicode: true,
);

/// Guards English `free` against compound adjectives (`Ad-Free`, `Ad_Free`,
/// `Lag-Free`) and unrelated words (`FreeBSD`, `Freedom`, `Freeway`).
final RegExp _freeKeywordEnRe = RegExp(
  r'(?<!(?:^|[^A-Za-z])(?:ad|ads|risk|tax|toll|hands|duty|lag|buffer|loss|block|care|hassle|stress|trouble|error|bug|virus|spam|censor)[\s\-_])'
  r'(?<![A-Za-z0-9])'
  r'(?:free(?!\s*(?:bsd|dom|way|style|net|ware|lance|mium|zing|zer|ze|ly|d|s\b))|charity|zero[\s-]?rate|no[\s-]?traffic|unmetered)'
  r'(?![A-Za-z0-9])',
  caseSensitive: false,
);

/// Performance/speed words following bare `2x` (`2x Speed`, `10x Faster`).
final RegExp _speedTailEnRe = RegExp(
  r'^\s*(?:speed|fast(?:er)?|bandwidth|throughput|boost|accel(?:erat\w*)?)\b',
  caseSensitive: false,
);

/// Separators commonly placed around tags in airport node names.
const String _sepChars = r'|｜丨︱│┃\-–—_·•‧・/\\,，、;；:：~～';
const String _barSepChars = '|｜丨︱│┃';
final RegExp _trailingSepRe = RegExp('(?:\\s*[$_sepChars]\\s*)+\$');
final RegExp _leadingSepRe = RegExp('^(?:\\s*[$_sepChars]\\s*)+');
final RegExp _trailingOpenBracketRe = RegExp(
  '[${_bracketPairs.keys.map(RegExp.escape).join()}]\\s*\$',
);
final RegExp _leadingCloseBracketRe = RegExp(
  '^\\s*[${_bracketPairs.values.map(RegExp.escape).join()}]',
);
final RegExp _emptyBracketsRe = RegExp(
  _bracketPairs.entries
      .map((e) => '${RegExp.escape(e.key)}\\s*${RegExp.escape(e.value)}')
      .join('|'),
);
final RegExp _multiSpaceRe = RegExp(r'\s{2,}');
final RegExp _wsCharRe = RegExp(r'\s');
final RegExp _archTokenRe = RegExp(r'^[xX]\s*(?:32|64|86)$');
final RegExp _uiPanelTailRe = RegExp(r'^[-–—]ui\b', caseSensitive: false);
final RegExp _startsMulSymRe = RegExp(r'^[xX×*]');
final RegExp _endsMulSymRe = RegExp('[xX×*]\uFE0F?\$');
final RegExp _leadingWsRe = RegExp(r'^\s+');
final RegExp _leadingWsDigitRe = RegExp(r'^\s+\d');
final RegExp _trailingDigitWsRe = RegExp(r'\d\s+$');

/// Normalizes fullwidth digits/symbols and multiplication glyph variants to
/// ASCII 1:1 (preserving exact UTF-16 code-unit indices so slices on the
/// original string stay exact even with surrogate-pair emoji).
String _normalizeForMatch(String input) {
  final codes = input.codeUnits;
  StringBuffer? buf;
  for (var i = 0; i < codes.length; i++) {
    final c = codes[i];
    int mapped = c;
    if (c >= 0xFF10 && c <= 0xFF19) {
      mapped = c - 0xFF10 + 0x30; // ０-９ -> 0-9
    } else if (c == 0xFF0E) {
      mapped = 0x2E; // ． -> .
    } else if (c == 0xFF58) {
      mapped = 0x78; // ｘ -> x
    } else if (c == 0xFF38) {
      mapped = 0x58; // Ｘ -> X
    } else if (c == 0xFF0A || c == 0x2217 || c == 0x204E || c == 0x2731) {
      mapped = 0x2A; // ＊ / ∗ / ⁎ / ✱ -> *
    } else if (c == 0x2715 || c == 0x2716 || c == 0x2A2F || c == 0x2573) {
      mapped = 0x00D7; // ✕ / ✖ / ⨯ / ╳ -> ×
    } else if (c == 0xFF1A) {
      mapped = 0x3A; // ： -> :
    } else if (c == 0xFF1D) {
      mapped = 0x3D; // ＝ -> =
    } else if (c == 0x3000 || c == 0x00A0) {
      mapped = 0x20; // fullwidth space / NBSP -> ASCII space
    }
    if (mapped != c) {
      buf ??= StringBuffer(input.substring(0, i));
      buf.writeCharCode(mapped);
    } else if (buf != null) {
      buf.writeCharCode(c);
    }
  }
  return buf?.toString() ?? input;
}

bool _isDigitCode(int code) => code >= 0x30 && code <= 0x39;

bool _isFalsePositive(
  String normalized,
  RegExpMatch match, {
  required bool wrapped,
}) {
  final start = match.start;
  final end = match.end;
  final rawSlice = normalized.substring(start, end);
  final core = wrapped && rawSlice.length >= 2
      ? rawSlice.substring(1, rawSlice.length - 1).trim()
      : rawSlice.trim();

  // Guard against architecture tokens: x32, x64, x86 (even when bracketed).
  if (_archTokenRe.hasMatch(core)) {
    return true;
  }

  // Guard against uppercase "X 2" (e.g. server line "香港 X 2"), while still
  // allowing "x 2", "× 2", "X 0.5", "X 1.5", tight "X2", and bracketed "[X 2]".
  final d3 = match.namedGroup('d3');
  final pfx = match.namedGroup('pfx');
  final psp = match.namedGroup('psp');
  final v3 = match.namedGroup('v3');
  if (!wrapped &&
      d3 == null &&
      pfx == 'X' &&
      psp != null &&
      psp.isNotEmpty &&
      v3 != null &&
      !v3.contains('.')) {
    return true;
  }

  // Guard against "3X-UI" / "3x-ui" panel names.
  final tail = normalized.substring(end);
  if (!wrapped && _uiPanelTailRe.hasMatch(tail)) {
    return true;
  }

  // Guard against English speed phrases ("2x Speed", "10x Faster") when no
  // explicit billing keyword was matched.
  final s3 = match.namedGroup('s3');
  final hasExplicitBilling =
      match.namedGroup('k1') != null ||
      match.namedGroup('d2') != null ||
      d3 != null ||
      match.namedGroup('bei2') != null ||
      match.namedGroup('en2') != null ||
      (s3 != null && s3.trim().isNotEmpty);
  if (!wrapped && !hasExplicitBilling && _speedTailEnRe.hasMatch(tail)) {
    return true;
  }

  // Guard against decorative emphasis asterisks: "**2**", "**2", "2**", "*2*".
  if (!wrapped && core.startsWith('*')) {
    if (start > 0 && normalized[start - 1] == '*') return true;
    if (end < normalized.length && normalized[end] == '*') return true;
  }
  if (!wrapped && core.endsWith('*')) {
    if (end < normalized.length && normalized[end] == '*') return true;
    if (start > 0 && normalized[start - 1] == '*') return true;
  }

  // Guard against dimension/quantity expressions:
  // 1. Tight digits on opposite side of x/×/* ("1080x1920", "4x4", "24x7", "2x10G").
  if (!wrapped &&
      start > 0 &&
      _isDigitCode(normalized.codeUnitAt(start - 1)) &&
      _startsMulSymRe.hasMatch(core)) {
    return true;
  }
  if (!wrapped &&
      end < normalized.length &&
      _isDigitCode(normalized.codeUnitAt(end)) &&
      _endsMulSymRe.hasMatch(core)) {
    return true;
  }
  // 2. Symmetric spaced multiplication ("4 x 4", "2 x 10Gbps", "16 * 9").
  final sym2 = match.namedGroup('sym2');
  final s2 = match.namedGroup('s2');
  if (!wrapped &&
      sym2 != null &&
      s2 != null &&
      _leadingWsRe.hasMatch(s2) &&
      _leadingWsDigitRe.hasMatch(tail)) {
    return true;
  }
  if (!wrapped &&
      pfx != null &&
      psp != null &&
      psp.isNotEmpty &&
      _trailingDigitWsRe.hasMatch(normalized.substring(0, start))) {
    return true;
  }

  return false;
}

double? _extractRate(RegExpMatch match) {
  if (match.namedGroup('z') != null) {
    return 0.0;
  }
  if (match.namedGroup('u') != null) {
    return 1.0;
  }
  final raw =
      match.namedGroup('v1') ??
      match.namedGroup('v2') ??
      match.namedGroup('v3');
  if (raw == null) return null;
  final normalizedNum = raw.startsWith('.') ? '0$raw' : raw;
  final value = double.tryParse(normalizedNum);
  if (value == null || !value.isFinite) return null;
  if (value < 0 || value > _maxValidMultiplier) return null;
  return (value * 1000).roundToDouble() / 1000;
}

/// Confidence tier for disambiguating multiple candidates within one node name:
/// - 4: explicit billing keyword (`倍率`, `倍`, `rate`, `ratio`, `mult`, `流量`, `计费`, zero/unit word)
/// - 3: bracket-wrapped symbol rate (`[x0.8]`, `(2x)`, `【×1.5】`)
/// - 2: standalone unambiguous symbol rate (`0.5x`, `2x`, `×2`, `*0.5`, `x2`, `X1.5`)
/// - 1: bare uppercase `X` + integer prefix (`X1`, `X2`) which often denotes a
///   server cluster when another multiplier is also present.
int _confidenceOf(RegExpMatch match, {required bool wrapped}) {
  final s2 = match.namedGroup('s2');
  final sym2 = match.namedGroup('sym2');
  final s3 = match.namedGroup('s3');
  final hasKeyword =
      match.namedGroup('z') != null ||
      match.namedGroup('u') != null ||
      match.namedGroup('k1') != null ||
      match.namedGroup('d2') != null ||
      match.namedGroup('d3') != null ||
      match.namedGroup('bei2') != null ||
      match.namedGroup('en2') != null ||
      (s3 != null && s3.trim().isNotEmpty) ||
      (sym2 != null && s2 != null && s2.trim().length > sym2.length);
  if (hasKeyword) return 4;
  if (wrapped) return 3;
  final pfx = match.namedGroup('pfx');
  final v3 = match.namedGroup('v3');
  if (pfx == 'X' && v3 != null && !v3.contains('.')) {
    return 1;
  }
  return 2;
}

int _compareCandidates(_MultiplierCandidate a, _MultiplierCandidate b) {
  final byConfidence = b.confidence.compareTo(a.confidence);
  if (byConfidence != 0) return byConfidence;
  if (b.wrapped != a.wrapped) return b.wrapped ? 1 : -1;
  return b.start.compareTo(a.start);
}

int _separatorPriority(String rawSep) {
  final trimmed = rawSep.trim();
  if (trimmed.isEmpty) return 0;
  if (_barSepChars.contains(trimmed[0])) return 3;
  final hasSpace = rawSep.length > trimmed.length;
  return hasSpace ? 2 : 1;
}

/// Expands `[start, end)` outward across any directly enclosing paired brackets
/// that would otherwise become empty (e.g. `([1.5x])` or `[ (1.5x) ]`).
(int, int) _expandEmptyBrackets(String rawName, int start, int end) {
  var s = start;
  var e = end;
  while (true) {
    var ls = s;
    while (ls > 0 && _wsCharRe.hasMatch(rawName[ls - 1])) {
      ls--;
    }
    var re = e;
    while (re < rawName.length && _wsCharRe.hasMatch(rawName[re])) {
      re++;
    }
    if (ls > 0 && re < rawName.length) {
      final open = rawName[ls - 1];
      final close = rawName[re];
      if (_bracketPairs[open] == close) {
        s = ls - 1;
        e = re + 1;
        continue;
      }
    }
    break;
  }
  return (s, e);
}

String _joinWithSeparator(String left, String rawSep, String right) {
  final sample = rawSep.trim();
  final primarySep = sample.isNotEmpty ? sample[0] : '|';
  final hasSpace = rawSep.length > sample.length;
  return hasSpace ? '$left $primarySep $right' : '$left$primarySep$right';
}

String _stripSingleSpan(String rawName, int start, int end) {
  final (expStart, expEnd) = _expandEmptyBrackets(rawName, start, end);
  final before = rawName.substring(0, expStart);
  final after = rawName.substring(expEnd);

  final leftSepMatch = _trailingSepRe.firstMatch(before);
  final rightSepMatch = _leadingSepRe.firstMatch(after);
  final beforeEndsOpenBracket = _trailingOpenBracketRe.hasMatch(before);
  final afterStartsCloseBracket = _leadingCloseBracketRe.hasMatch(after);

  String joined;
  if (beforeEndsOpenBracket && afterStartsCloseBracket) {
    joined = '${before.trimRight()}${after.trimLeft()}';
  } else if (beforeEndsOpenBracket) {
    // e.g. "[1.5x | IEPL]" -> "[IEPL]"
    final cleanAfter = rightSepMatch != null
        ? after.substring(rightSepMatch.end)
        : after.trimLeft();
    joined = '${before.trimRight()}$cleanAfter';
  } else if (afterStartsCloseBracket) {
    // e.g. "[IEPL | 1.5x]" -> "[IEPL]"
    final cleanBefore = leftSepMatch != null
        ? before.substring(0, leftSepMatch.start)
        : before.trimRight();
    joined = '$cleanBefore${after.trimLeft()}';
  } else if (after.trim().isEmpty) {
    // Tail position: "香港W08 | x0.8" -> "香港W08"
    joined = leftSepMatch != null
        ? before.substring(0, leftSepMatch.start)
        : before;
  } else if (before.trim().isEmpty) {
    // Head position: "[2x] 新加坡W02" -> "新加坡W02"
    joined = rightSepMatch != null ? after.substring(rightSepMatch.end) : after;
  } else if (leftSepMatch != null && rightSepMatch != null) {
    // Middle position flanked by separators: preserve the higher-precedence
    // structural separator (e.g. "新加坡01-0.1倍 | 电信" -> "新加坡01 | 电信").
    final cleanBefore = before.substring(0, leftSepMatch.start).trimRight();
    final cleanAfter = after.substring(rightSepMatch.end).trimLeft();
    final leftRaw = leftSepMatch.group(0)!;
    final rightRaw = rightSepMatch.group(0)!;
    final chosenRaw =
        _separatorPriority(rightRaw) > _separatorPriority(leftRaw)
        ? rightRaw
        : leftRaw;
    joined = _joinWithSeparator(cleanBefore, chosenRaw, cleanAfter);
  } else if (leftSepMatch != null) {
    // Separator only on left: preserve structural bar ("香港 | 0.5x 专线" ->
    // "香港 | 专线"), otherwise collapse ("日本 - 1.5x IEPL" -> "日本 IEPL").
    final cleanBefore = before.substring(0, leftSepMatch.start).trimRight();
    final cleanAfter = after.trimLeft();
    final leftRaw = leftSepMatch.group(0)!;
    joined = _separatorPriority(leftRaw) == 3
        ? _joinWithSeparator(cleanBefore, leftRaw, cleanAfter)
        : '$cleanBefore $cleanAfter';
  } else if (rightSepMatch != null) {
    // Separator only on right: preserve structural bar ("香港 0.5x | IEPL" ->
    // "香港 | IEPL"), otherwise collapse ("日本 1.5x - IEPL" -> "日本 IEPL").
    final cleanBefore = before.trimRight();
    final cleanAfter = after.substring(rightSepMatch.end).trimLeft();
    final rightRaw = rightSepMatch.group(0)!;
    joined = _separatorPriority(rightRaw) == 3
        ? _joinWithSeparator(cleanBefore, rightRaw, cleanAfter)
        : '$cleanBefore $cleanAfter';
  } else {
    // Plain spaces or touching CJK brackets: avoid inserting an extra ASCII
    // space next to fullwidth CJK brackets ("【IEPL】【0.5x】【原生】" -> "【IEPL】【原生】").
    final needSpace =
        before.isNotEmpty &&
        after.isNotEmpty &&
        !_wsCharRe.hasMatch(before[before.length - 1]) &&
        !_wsCharRe.hasMatch(after[0]) &&
        !_cjkOpenBrackets.contains(after[0]) &&
        !_cjkCloseBrackets.contains(before[before.length - 1]);
    joined = needSpace ? '$before $after' : '$before$after';
  }

  var cleaned = joined;
  while (_emptyBracketsRe.hasMatch(cleaned)) {
    cleaned = cleaned.replaceAll(_emptyBracketsRe, ' ');
  }
  cleaned = cleaned
      .replaceAll(_trailingSepRe, '')
      .replaceAll(_leadingSepRe, '')
      .replaceAll(_multiSpaceRe, ' ')
      .trim();

  return cleaned;
}

String _stripSpans(String rawName, List<_MultiplierCandidate> spans) {
  final sorted = [...spans]..sort((a, b) => b.start.compareTo(a.start));
  var current = rawName;
  var lastStart = current.length + 1;
  for (final span in sorted) {
    if (span.start < 0 || span.end > current.length || span.end > lastStart) {
      continue;
    }
    final next = _stripSingleSpan(current, span.start, span.end);
    if (next.isNotEmpty) {
      current = next;
      lastStart = span.start;
    }
  }
  return current.isEmpty ? rawName : current;
}

/// Parses the traffic multiplier of a proxy node and returns its cleaned
/// display name.
///
/// - Proxy groups, built-in entries (`DIRECT`, `REJECT`, etc.), and airport
///   status/info rows return `rate = null` (no multiplier badge).
/// - Nodes with explicit numeric or zero/unit-multiplier tokens have the
///   matched token (and any duplicate same-rate token) cleanly stripped from
///   [ProxyMultiplierInfo.displayName].
/// - Nodes without an explicit numeric multiplier that contain free/charity
///   keywords (e.g. `免费`, `公益`, `Free`, `Unmetered`) default to `0x` while
///   preserving their descriptive name.
/// - All other real proxy nodes default to `1x`.
ProxyMultiplierInfo parseProxyMultiplier(
  String rawName, {
  bool isGroup = false,
  String? proxyType,
}) {
  final cacheKey = (rawName, isGroup, proxyType);
  final cached = _parseCache[cacheKey];
  if (cached != null) {
    return cached;
  }

  final result = _parseProxyMultiplierUncached(
    rawName,
    isGroup: isGroup,
    proxyType: proxyType,
  );
  if (_parseCache.length >= _maxCacheEntries) {
    _parseCache.clear();
  }
  _parseCache[cacheKey] = result;
  return result;
}

ProxyMultiplierInfo _parseProxyMultiplierUncached(
  String rawName, {
  required bool isGroup,
  required String? proxyType,
}) {
  final trimmed = rawName.trim();
  if (trimmed.isEmpty) {
    return ProxyMultiplierInfo(
      displayName: rawName,
      rate: null,
      isExplicit: false,
    );
  }

  final typeLower = proxyType?.toLowerCase();
  final resolvedIsGroup =
      isGroup ||
      (proxyType != null && GroupTypeExtension.getGroupType(proxyType) != null);
  if (resolvedIsGroup ||
      _nonBillableNames.contains(trimmed.toUpperCase()) ||
      (typeLower != null && _nonBillableTypes.contains(typeLower)) ||
      _infoRowRe.hasMatch(trimmed)) {
    return ProxyMultiplierInfo(
      displayName: rawName,
      rate: null,
      isExplicit: false,
    );
  }

  final normalized = _normalizeForMatch(rawName);
  final candidates = <_MultiplierCandidate>[];

  // Pass 1: Whole paired-bracket matches (e.g. "[x0.8]", "(1.5倍)", "【倍率:2】").
  for (final pattern in _wrappedPatterns) {
    for (final match in pattern.allMatches(normalized)) {
      if (_isFalsePositive(normalized, match, wrapped: true)) continue;
      final rate = _extractRate(match);
      if (rate != null) {
        candidates.add(
          _MultiplierCandidate(
            start: match.start,
            end: match.end,
            rate: rate,
            wrapped: true,
            isUnitWord: match.namedGroup('u') != null,
            confidence: _confidenceOf(match, wrapped: true),
          ),
        );
      }
    }
  }

  // Pass 2: Standalone token matches (including inside multi-item brackets).
  for (final match in _standalonePattern.allMatches(normalized)) {
    if (_isFalsePositive(normalized, match, wrapped: false)) continue;
    final start = match.start;
    final end = match.end;
    if (candidates.any((c) => c.wrapped && start >= c.start && end <= c.end)) {
      continue;
    }
    final rate = _extractRate(match);
    if (rate != null) {
      candidates.add(
        _MultiplierCandidate(
          start: start,
          end: end,
          rate: rate,
          wrapped: false,
          isUnitWord: match.namedGroup('u') != null,
          confidence: _confidenceOf(match, wrapped: false),
        ),
      );
    }
  }

  if (candidates.isNotEmpty) {
    // Disambiguate multiple candidates: highest confidence -> wrapped -> rightmost.
    candidates.sort(_compareCandidates);
    final best = candidates.first;

    // If the only explicit token is a standard-unit word ("无倍率") while a
    // free/charity keyword ("公益 无倍率") also exists, report 0x and still
    // strip the redundant unit token.
    var effectiveRate = best.rate;
    if (best.isUnitWord &&
        (_freeKeywordCnRe.hasMatch(normalized) ||
            _freeKeywordEnRe.hasMatch(normalized))) {
      effectiveRate = 0.0;
    }

    // Strip the winning token plus any duplicate high-confidence token with the
    // same rate (e.g. "[0.5x] | 0.5倍"), while preserving low-confidence line
    // codes like "X2" in "香港 X2 | 2x".
    final toStrip = candidates
        .where((c) => identical(c, best) || (c.rate == best.rate && c.confidence >= 2))
        .toList(growable: false);

    return ProxyMultiplierInfo(
      displayName: _stripSpans(rawName, toStrip),
      rate: effectiveRate,
      isExplicit: true,
    );
  }

  // Pass 3: Free / charity keywords -> 0x (keep keyword in display name).
  if (_freeKeywordCnRe.hasMatch(normalized) ||
      _freeKeywordEnRe.hasMatch(normalized)) {
    return ProxyMultiplierInfo(
      displayName: rawName,
      rate: 0.0,
      isExplicit: true,
    );
  }

  // Default for real proxy nodes without explicit multiplier: 1x.
  return ProxyMultiplierInfo(
    displayName: rawName,
    rate: 1.0,
    isExplicit: false,
  );
}
