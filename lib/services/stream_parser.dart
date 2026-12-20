import '../models/models.dart';

class StreamParser {
  static final RegExp allowedVideoExtRe =
      RegExp(r'\.(mp4|mkv|avi|mov|m4v)$', caseSensitive: false);
  static final RegExp subtitleExtRe =
      RegExp(r'\.(srt|vtt)$', caseSensitive: false);
  static final RegExp videoSubExtRe =
      RegExp(r'\.(?:mp4|mkv|avi|mov|m4v|srt|vtt)$', caseSensitive: false);
  static final RegExp anyExtRe =
      RegExp(r'\.[a-z0-9]{2,5}$', caseSensitive: false);
  static final RegExp leadingBracketsRe =
      RegExp(r'^(?:\s*[\[(][^\]\)]*[\])]\s*[-–—:._]*)+');
  static final RegExp bracketsRe = RegExp(r'\([^)]*\)|\[[^\]]*\]');
  static final RegExp sceneSepRe = RegExp(r'[._\-]+');
  static final RegExp dotUnderscoreRe = RegExp(r'[._]+');
  static final RegExp multiSpaceRe = RegExp(r'\s+');
  static final RegExp queryPunctRe =
      RegExp(r'[.\-_:–—?!,;\"' "'" r'„“‚‘`´/\\|~*+&]+');
  static final RegExp subtitleSplitRe =
      RegExp(r'^(.{2,}?)(?:\s*:\s*|\s+[–—-]\s+)(.+)$');
  static final RegExp yearFourDigitsRe = RegExp(r'^\d{4}$');
  static final RegExp nonAlnumRe = RegExp(r'[^a-z0-9]+');
  static final RegExp validYearTokenRe =
      RegExp(r'^(19[5-9]\d|20[0-2]\d|2030)$');
  static final RegExp singleDigitRe = RegExp(r'^\d$');
  static final RegExp harmlessEpResRe =
      RegExp(r'^(?:s\d{1,2}e\d{1,2}|\d{1,2}x\d{1,2}|\d+p|\d+bit)$');
  static final RegExp explicitSeasonSRe = RegExp(
    r'(?:^|[^a-z0-9])s(\d{1,2})(?=[\s._-]*(?:e\d|$|[^a-z0-9]))',
    caseSensitive: false,
  );
  static final RegExp explicitSeasonXRe = RegExp(
    r'(?:^|[^a-z0-9])(\d{1,2})x\d{1,2}(?:$|[^a-z0-9])',
    caseSensitive: false,
  );

  static final RegExp res4kRe = RegExp(
    r'(^|[\s._\-\[\]()])(2160p|4k|uhd)([\s._\-.\[\]()]|$)',
    caseSensitive: false,
  );
  static final RegExp res1080Re = RegExp(
    r'(^|[\s._\-\[\]()])(1080p|1080i|fullhd|fhd)([\s._\-.\[\]()]|$)',
    caseSensitive: false,
  );
  static final RegExp res720Re = RegExp(
    r'(^|[\s._\-\[\]()])(720p|hd)([\s._\-.\[\]()]|$)',
    caseSensitive: false,
  );

  static final RegExp bareDabingRe =
      RegExp(r'(?:^|[\s._\-\[\]()+,/])dabing(?=$|[\s._\-\[\]()+,/])');
  static final RegExp czSubPhraseRe =
      RegExp(r'(?:titulky|cz[\s._+\-]*tit|cz[\s._+\-]*sub|sub[\s._+\-]*cz)');
  static final RegExp skSubPhraseRe = RegExp(
      r'(?:titulkysk|sk[\s._+\-]*tit|sk[\s._+\-]*sub|sub[\s._+\-]*sk|slovenske[\s._-]*tit\w*)');
  static final RegExp codecHevcRe = RegExp(r'\b(hevc|x265|h\.?265)\b');
  static final RegExp codecAvcRe = RegExp(r'\b(avc|x264|h\.?264)\b');
  static final RegExp codecXvidRe = RegExp(r'\b(xvid|divx)\b');
  static final RegExp hdrDoviRe =
      RegExp(r'\b(dovi|dolby[\s._-]*vision|dv)\b');
  static final RegExp hdr10Re = RegExp(r'\bhdr10\+?\b');
  static final RegExp hdrAnyRe = RegExp(r'\bhdr10\+?\b|\bhdr\b');
  static final RegExp hdrPlainRe = RegExp(r'\bhdr\b');
  static final RegExp sourceWebRe =
      RegExp(r'\b(web[\s._-]*dl|web[\s._-]*rip|webrip|nf|amzn|dsnp|atvp|hmax)\b');
  static final RegExp sourceBlurayRe =
      RegExp(r'\b(blu[\s._-]*ray|bluray|bdrip|brrip|remux)\b');
  static final RegExp sourceHdtvRe = RegExp(r'\b(hdtv|tvrip)\b');
  static final RegExp sourceDvdRe = RegExp(r'\bdvdrip\b');
  static final RegExp audioDolbyRe =
      RegExp(r'\b(dd\+|ddp|eac3|ac3|dolby|atmos|truehd|dts)\b');

  static final RegExp junkFileRe = RegExp(
    r"(?:^|[^a-z0-9])(teaser|ukazka|gameplay|walkthrough|playthrough|"
    r"ps4|ps5|xbox|let'?s[\s._-]*play|twitch|arcadebulls)(?:$|[^a-z0-9])",
    caseSensitive: false,
  );
  static final RegExp sampleTrailerRe = RegExp(
    r'(?:^|[.\s_\-\[\]\(\)])(?:sample|trailer)(?=$|[.\s_\-\[\]\(\)])',
    caseSensitive: false,
  );
  static final RegExp kinoripRe = RegExp(
    r'(?:^|[.\s_\-\[\]\(\)])'
    r'(?:cam|camrip|hdcam|hqcam|ts|tsrip|telesync|hdts|pdvd|tc|telecine|hdtc|'
    r'scr|screener|dvdscr|bdscr|r5|r6|wp|workprint|'
    r'kinorip|kino[\s._-]+rip|kinoverze|kino[\s._-]+verze|z[\s._-]+kina|kamerovka)'
    r'(?=$|[.\s_\-\[\]\(\)])',
    caseSensitive: false,
  );
  static final RegExp gamingDateRe = RegExp(
    r'(?:^|[^0-9])(?:19\d{2}|20[0-3]\d)(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])(?:$|[^0-9])',
  );

  static final RegExp sceneCutRe = RegExp(
    r'\b(?:'
    r'19[5-9]\d|20[0-2]\d|2030|'
    r's\d{1,2}(?:\s*e\d{1,2})?|\d{1,2}x\d{1,2}|'
    r'2160p|1080p|1080i|720p|480p|4k|uhd|fhd|'
    r'web\s*dl|web\s*rip|webrip|bluray|blu\s*ray|bdrip|brrip|hdrip|dvdrip|hdtv|remux|'
    r'x264|h264|x265|h265|hevc|xvid|avc|hdr10\+?|\bhdr\b|dovi|'
    r'cz|sk|en|eng|cze|slk|dub|dab|dabing|tit|titulky|sub|subs'
    r')\b',
    caseSensitive: false,
  );

  static final RegExp foreignDubRe = RegExp(
    r'(?:^|[\s._\-\[\]()+,/])'
    r'(?:te|en|eng|de|ger|fr|fra|es|spa|pl|pol|ru|rus|hu|hun|it|ita|jp|jpn|'
    r'ko|kor|hi|hin|ta|tam|zh|chi|pt|por|nl|dut|sv|swe|no|nor|da|dan|fi|fin|'
    r'tr|tur|ar|ara|th|tha|vi|vie|id|ind)'
    r'[\s._-]*dab(?:ing)?(?=$|[\s._\-\[\]()+,/])',
    caseSensitive: false,
  );

  static final RegExp explicitCzDubRe = RegExp(
    r'(?:^|[\s._\-\[\]()+,/])'
    r'(?:cz[\s._+\-]*dab(?:ing)?|dab(?:ing)?[\s._+\-]*cz|cz[\s._+\-]*dub|dub[\s._+\-]*cz|'
    r'czech[\s._+\-]*dub(?:bing)?|cesky[\s._+\-]*dab(?:ing)?|dabing[\s._+\-]*cesky|'
    r'cestina[\s._+\-]*dab(?:ing)?|dabing[\s._+\-]*cestina|'
    r'czdab(?:ing)?|czen|encz|czsk|skcz)'
    r'(?=$|[\s._\-\[\]()+,/])',
    caseSensitive: false,
  );

  static final RegExp explicitSkDubRe = RegExp(
    r'(?:^|[\s._\-\[\]()+,/])'
    r'(?:sk[\s._+\-]*dab(?:ing)?|dab(?:ing)?[\s._+\-]*sk|sk[\s._+\-]*dub|dub[\s._+\-]*sk|'
    r'slovensky[\s._+\-]*dab(?:ing)?|skdab(?:ing)?|czsk|skcz|sken|ensk)'
    r'(?=$|[\s._\-\[\]()+,/])',
    caseSensitive: false,
  );

  static final RegExp subtitleWordRe = RegExp(
    r'(?:^|[\s._\-\[\]()+,/])'
    r'(?:titulky|titulkycz|titulkysk|tit|subs?|cz[\s._+\-]*tit(?:ulky)?|cz[\s._+\-]*subs?|'
    r'sub[\s._+\-]*cz|tit[\s._+\-]*cz|sk[\s._+\-]*tit(?:ulky)?|sk[\s._+\-]*subs?|'
    r'sub[\s._+\-]*sk|ceske[\s._-]*tit\w*|slovenske[\s._-]*tit\w*)'
    r'(?=$|[\s._\-\[\]()+,/])',
    caseSensitive: false,
  );

  static final RegExp czTokenRe = RegExp(
    r'(?:^|[\s._\-\[\]()+,/])'
    r'(?:cz|cze|czech|cesky|cestina|czdab|czen|encz|czsk|skcz)'
    r'(?=$|[\s._\-\[\]()+,/])',
    caseSensitive: false,
  );

  static final RegExp skTokenRe = RegExp(
    r'(?:^|[\s._\-\[\]()+,/])'
    r'(?:sk|svk|slo|slovak|slovensky|skdab|czsk|skcz|sken|ensk)'
    r'(?=$|[\s._\-\[\]()+,/])',
    caseSensitive: false,
  );

  static final RegExp enTokenRe = RegExp(
    r'(?:^|[\s._\-\[\]()+,/])'
    r'(?:en|eng|english|czen|encz|sken|ensk)'
    r'(?=$|[\s._\-\[\]()+,/])',
    caseSensitive: false,
  );

  static final RegExp subLangCzRe =
      RegExp(r'(^|[\s._\-\[\]])(cz|cze|ces|czech|ceske)([\s._\-.\]]|$)');
  static final RegExp subLangSkRe =
      RegExp(r'(^|[\s._\-\[\]])(sk|svk|slo|slovak|slovenske)([\s._\-.\]]|$)');
  static final RegExp subLangEnRe =
      RegExp(r'(^|[\s._\-\[\]])(en|eng|english)([\s._\-.\]]|$)');

  static const Set<String> stopWords = {
    'the', 'a', 'an', 'of', 'and', 'or', 'in', 'on', 'at', 'to', 'for', 'by',
    'with', 'from', 'as', 'is', 'na', 'v', 've', 'z', 'ze', 's', 'se', 'k',
    'ke', 'u', 'o', 'od', 'do', 'pro', 'pri', 'nad', 'pod', 'i',
  };

  static const Set<String> harmlessPrefixTokens = {
    'cz', 'sk', 'en', 'eng', 'cze', 'slk', 'dab', 'dabing', 'dub', 'tit',
    'titulky', 'sub', 'subs', 'hd', 'fhd', 'fullhd', 'uhd', '4k', '2160p',
    '1080p', '1080i', '720p', '480p', 'sd', 'hdr', 'hdr10', 'dv', 'dovi',
    'hevc', 'h265', 'x265', 'h264', 'x264', 'avc', 'xvid', 'web', 'webdl',
    'webrip', 'bluray', 'bdrip', 'brrip', 'dvdrip', 'hdtv', 'remux', 'new',
    'novy', 'film', 'serial', 'topserialy', 'topserial', 'bombuj', 'kukaj',
    'prehrajto', 'webshare', 'slechta', 'czsk', 'skcz', 'czen', 'encz',
    'dolby', 'atmos',
  };

  static const Map<String, String> sequelArabicToRoman = {
    '2': 'ii',
    '3': 'iii',
    '4': 'iv',
    '5': 'v',
    '6': 'vi',
  };

  static const Map<String, String> sequelRomanToArabic = {
    'ii': '2',
    'iii': '3',
    'iv': '4',
    'v': '5',
    'vi': '6',
  };

  static const Map<String, String> sequelWordsToArabic = {
    'druha': '2',
    'druhe': '2',
    'druhy': '2',
    'two': '2',
    'treti': '3',
    'three': '3',
    'ctvrta': '4',
    'four': '4',
    'pata': '5',
    'five': '5',
  };

  static const Set<String> allSequelTokens = {
    '2', '3', '4', '5', '6', 'ii', 'iii', 'iv', 'v', 'vi',
  };

  static const List<String> catalogTagOrder = ['CZ', 'CZ+Tit', 'SK', 'SK+Tit'];

  static const String _withDia =
      'áàâäãåčćďéěèêëíìîïĺľłńňóôöõøőŕřśšťúůùûüűýÿžźż'
      'ÁÀÂÄÃÅČĆĎÉĚÈÊËÍÌÎÏĹĽŁŃŇÓÔÖÕØŐŔŘŚŠŤÚŮÙÛÜŰÝŸŽŹŻ';
  static const String _withoutDia =
      'aaaaaaccdeeeeeiiiilllnnoooooorrsstuuuuuuyyzzz'
      'AAAAAACCDEEEEEIIIILLLNNOOOOOORRSSTUUUUUUYYZZZ';

  static String stripDiacritics(String? text) {
    if (text == null || text.isEmpty) return '';
    final buf = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      final ch = text[i];
      final idx = _withDia.indexOf(ch);
      buf.write(idx >= 0 ? _withoutDia[idx] : ch);
    }
    return buf.toString();
  }

  static String extractCleanTitle(String? filename) {
    final raw = (filename ?? '').trim();
    final noExt = raw.replaceAll(videoSubExtRe, '');
    final noLeading = noExt.replaceFirst(leadingBracketsRe, '').trim();
    final spaced = noLeading
        .replaceAll(sceneSepRe, ' ')
        .replaceAll(multiSpaceRe, ' ')
        .trim();
    if (spaced.isEmpty) return '';
    for (final m in sceneCutRe.allMatches(spaced)) {
      if (m.start == 0) continue;
      return spaced.substring(0, m.start).trim();
    }
    return spaced;
  }

  static String normalizeCompareTitle(String? title) {
    final toks = _tokenizeAlnum(title);
    if (toks.isEmpty) return '';
    var norm = toks.map(_normalizeSequelToken).toList();
    if (norm.length > 1 && norm[0] == 'the') {
      norm = norm.sublist(1);
    }
    return norm.join(' ');
  }

  static String cleanWebshareQuery(String? text) {
    final cleaned = (text ?? '')
        .replaceAll(bracketsRe, ' ')
        .replaceAll(queryPunctRe, ' ');
    return cleaned.replaceAll(multiSpaceRe, ' ').trim();
  }

  static String sanitizeAsciiQuery(String? text) =>
      cleanWebshareQuery(stripDiacritics(text));

  static (String, String) splitTitleAndSubtitle(String? title) {
    final withoutBrackets = (title ?? '').replaceAll(bracketsRe, ' ').trim();
    final m = subtitleSplitRe.firstMatch(withoutBrackets);
    if (m != null) {
      return (m.group(1)!.trim(), m.group(2)!.trim());
    }
    return (withoutBrackets, '');
  }

  static String extractMainTitleBeforeColon(String? title) {
    final (main, sub) = splitTitleAndSubtitle(title);
    return sub.isNotEmpty ? main : '';
  }

  static List<String> buildWebshareSearchQueries({
    String titleCs = '',
    String titleOriginal = '',
    String year = '',
    String mediaType = 'movie',
    int? season,
    int? episode,
    List<String> altTitles = const [],
  }) {
    final queries = <String>[];
    final seen = <String>{};

    void addQuery(String q) {
      final cleaned = cleanWebshareQuery(q);
      final key = cleaned.toLowerCase();
      if (cleaned.length >= 2 && seen.add(key)) {
        queries.add(cleaned);
      }
    }

    final cleanYear =
        yearFourDigitsRe.hasMatch(year.trim()) ? year.trim() : '';

    List<String> titleForms(String raw) {
      if (raw.isEmpty) return const [];
      final forms = <String>[];
      final seenF = <String>{};
      void addForm(String v) {
        if (v.isNotEmpty && seenF.add(v)) forms.add(v);
      }

      addForm(cleanWebshareQuery(raw));
      addForm(sanitizeAsciiQuery(raw));
      final main = extractMainTitleBeforeColon(raw);
      if (main.isNotEmpty) {
        addForm(cleanWebshareQuery(main));
        addForm(sanitizeAsciiQuery(main));
      }
      return forms;
    }

    final csForms = titleForms(titleCs);
    final origForms = titleForms(titleOriginal);
    final altForms = <String>[];
    for (final at in altTitles.take(3)) {
      final tf = titleForms(at);
      if (tf.isNotEmpty) altForms.add(tf.first);
    }

    final allTitles = <String>[];
    final seenT = <String>{};
    for (final t in [...csForms, ...origForms, ...altForms]) {
      if (seenT.add(t)) allTitles.add(t);
    }

    if (mediaType == 'tv' && season != null && episode != null) {
      final seCode =
          'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';
      final xCode = '${season}x${episode.toString().padLeft(2, '0')}';
      final xPad =
          '${season.toString().padLeft(2, '0')}x${episode.toString().padLeft(2, '0')}';
      for (final base in allTitles.take(4)) {
        addQuery('$base $seCode');
        addQuery('$base $xCode');
        if (xPad != xCode) addQuery('$base $xPad');
      }
      return queries.take(10).toList();
    }

    if (cleanYear.isNotEmpty) {
      for (final t in allTitles) {
        addQuery('$t $cleanYear');
      }
      for (final t in [...csForms.take(2), ...origForms.take(2)]) {
        addQuery(t);
      }
    } else {
      for (final t in allTitles) {
        addQuery(t);
      }
    }

    return queries.take(10).toList();
  }

  static List<String> _tokenizeAlnum(String? text) {
    final clean = stripDiacritics(text ?? '')
        .toLowerCase()
        .replaceAll(nonAlnumRe, ' ')
        .trim();
    return clean.isEmpty ? [] : clean.split(RegExp(r'\s+'));
  }

  static String? _extractTitleSequelNumber(String? title) {
    final tokens = _tokenizeAlnum(title);
    if (tokens.isEmpty) return null;
    for (int idx = 1; idx < tokens.length; idx++) {
      final tok = tokens[idx];
      if (const {'2', '3', '4', '5', '6'}.contains(tok)) return tok;
      if (sequelRomanToArabic.containsKey(tok)) {
        return sequelRomanToArabic[tok];
      }
      if (sequelWordsToArabic.containsKey(tok)) {
        return sequelWordsToArabic[tok];
      }
    }
    return null;
  }

  static List<int> _extractFilenameYears(String? filename) {
    final withoutExt = (filename ?? '').replaceAll(anyExtRe, '');
    final tokens = _tokenizeAlnum(withoutExt);
    return tokens
        .where((t) => validYearTokenRe.hasMatch(t))
        .map(int.parse)
        .toList();
  }

  static String _normalizeSequelToken(String tok) =>
      sequelRomanToArabic[tok] ?? sequelWordsToArabic[tok] ?? tok;

  static List<String> _extractKeywords(String? title) {
    final tokens = _tokenizeAlnum(title).map(_normalizeSequelToken).toList();
    final meaningful = tokens
        .where((t) =>
            (t.length >= 2 || singleDigitRe.hasMatch(t)) &&
            !stopWords.contains(t))
        .toList();
    final src = meaningful.isNotEmpty ? meaningful : tokens;
    final out = <String>[];
    final seen = <String>{};
    for (final s in src) {
      if (seen.add(s)) out.add(s);
    }
    return out;
  }

  static List<String> _titleBaseTokensWithoutSequel(String? title) {
    final tokens = _tokenizeAlnum(title);
    if (tokens.length > 1 &&
        (allSequelTokens.contains(tokens.last) ||
            sequelWordsToArabic.containsKey(tokens.last))) {
      return tokens.sublist(0, tokens.length - 1);
    }
    return tokens;
  }

  static String? _hasImmediateSequelAfterBase(
    List<String> fileTokens,
    List<String> baseTokens,
  ) {
    if (baseTokens.isEmpty || fileTokens.length <= baseTokens.length) {
      return null;
    }
    final n = baseTokens.length;
    for (int idx = 0; idx <= fileTokens.length - n - 1; idx++) {
      bool eq = true;
      for (int k = 0; k < n; k++) {
        if (fileTokens[idx + k] != baseTokens[k]) {
          eq = false;
          break;
        }
      }
      if (eq) {
        final nextTok = fileTokens[idx + n];
        if (allSequelTokens.contains(nextTok)) return nextTok;
        if (const {'part', 'cast', 'vol'}.contains(nextTok) &&
            idx + n + 1 < fileTokens.length) {
          final afterPart = fileTokens[idx + n + 1];
          if (allSequelTokens.contains(afterPart)) return afterPart;
        }
      }
    }
    return null;
  }

  static bool _isHarmlessPrefixToken(String tok) {
    if (harmlessPrefixTokens.contains(tok) || int.tryParse(tok) != null) {
      return true;
    }
    return harmlessEpResRe.hasMatch(tok);
  }

  static bool _hasForeignTitlePrefix(
    String rawFilename,
    String candidateTitle,
  ) {
    final withoutExt = rawFilename.replaceAll(anyExtRe, '');
    final strippedLeading =
        withoutExt.replaceFirst(leadingBracketsRe, '').trim();
    final bareTokens = _tokenizeAlnum(strippedLeading);
    if (bareTokens.isEmpty) return false;

    final baseKws = _extractKeywords(candidateTitle);
    if (baseKws.isEmpty) return false;

    final firstKw = baseKws[0];
    int? matchIdx;
    for (int idx = 0; idx < bareTokens.length; idx++) {
      if (_normalizeSequelToken(bareTokens[idx]) == firstKw) {
        matchIdx = idx;
        break;
      }
    }
    if (matchIdx == null || matchIdx == 0) return false;

    for (final pt in bareTokens.sublist(0, matchIdx)) {
      if (stopWords.contains(pt) || _isHarmlessPrefixToken(pt)) continue;
      return true;
    }
    return false;
  }

  static bool isJunkOrGamingFile(String? filename) {
    final f = filename ?? '';
    return junkFileRe.hasMatch(f) || gamingDateRe.hasMatch(f);
  }

  static bool isSampleOrTrailerFile(String? filename) {
    final stem = (filename ?? '').trim().replaceAll(anyExtRe, '');
    return sampleTrailerRe.hasMatch(stem);
  }

  static bool matchesStrictMovieOrShowTitle(
    String filename, {
    String titleCs = '',
    String titleOriginal = '',
    String targetYear = '',
    String mediaType = 'movie',
    List<String> altTitles = const [],
  }) {
    if (isJunkOrGamingFile(filename)) return false;

    final cleanScene = extractCleanTitle(filename);
    final sceneNorm = normalizeCompareTitle(cleanScene);
    final withoutExt = filename.replaceAll(anyExtRe, '');
    final fileTokens =
        _tokenizeAlnum(cleanScene.isNotEmpty ? cleanScene : withoutExt);
    if (fileTokens.isEmpty) return false;

    final fileTokenSet = fileTokens.toSet();
    final normFileTokens = fileTokens.map(_normalizeSequelToken).toSet();
    final compactFile = fileTokens.join('');

    final fileYears = _extractFilenameYears(filename);
    final tYear = yearFourDigitsRe.hasMatch(targetYear.trim())
        ? int.parse(targetYear.trim())
        : null;
    final yearMatches =
        tYear != null && fileYears.any((fy) => (fy - tYear).abs() <= 1);
    if (tYear != null && fileYears.isNotEmpty && !yearMatches) return false;

    final candidatePool = <String>[];
    final seenCand = <String>{};
    for (final t in [titleCs, titleOriginal, ...altTitles]) {
      final tClean = t.trim();
      if (tClean.isNotEmpty && seenCand.add(tClean.toLowerCase())) {
        candidatePool.add(tClean);
      }
    }

    String? matchedTitle;
    bool matchedViaSubtitleMain = false;

    double tokensHitRatio(List<String> kws) {
      if (kws.isEmpty) return 0.0;
      int hits = 0;
      for (final kw in kws) {
        if (normFileTokens.contains(kw) ||
            (kw.length >= 5 && compactFile.contains(kw))) {
          hits++;
        }
      }
      return hits / kws.length;
    }

    for (final candTitle in candidatePool) {
      final candNorm = normalizeCompareTitle(candTitle);
      if (candNorm.isNotEmpty && sceneNorm == candNorm) {
        matchedTitle = candTitle;
        break;
      }

      final fullKws = _extractKeywords(candTitle);
      if (fullKws.isNotEmpty && tokensHitRatio(fullKws) >= 0.65) {
        if (!_hasForeignTitlePrefix(filename, candTitle)) {
          matchedTitle = candTitle;
          break;
        }
      }

      final (mainPart, subPart) = splitTitleAndSubtitle(candTitle);
      if (subPart.isNotEmpty) {
        final mainKws = _extractKeywords(mainPart);
        final subKws = _extractKeywords(subPart);
        final mainOk = mainKws.isNotEmpty &&
            mainKws.every((kw) =>
                normFileTokens.contains(kw) ||
                (kw.length >= 5 && compactFile.contains(kw)));
        if (mainOk && !_hasForeignTitlePrefix(filename, mainPart)) {
          final subOk = subKws.isNotEmpty && tokensHitRatio(subKws) >= 0.5;
          final hasSeriesNum =
              fileTokens.any((tok) => allSequelTokens.contains(tok));
          if (subOk ||
              yearMatches ||
              (hasSeriesNum && (fileYears.isEmpty || yearMatches))) {
            matchedTitle = candTitle;
            matchedViaSubtitleMain = true;
            break;
          }
        }
      }
    }

    if (matchedTitle == null) return false;

    if (mediaType == 'movie') {
      final seqCs = _extractTitleSequelNumber(titleCs);
      final seqOrig = _extractTitleSequelNumber(titleOriginal);
      final targetSeq = seqCs ?? seqOrig;

      if (targetSeq == null && !matchedViaSubtitleMain) {
        for (final t in [titleCs, titleOriginal]) {
          if (t.isEmpty) continue;
          final baseToks = _titleBaseTokensWithoutSequel(t);
          final foundSeq = _hasImmediateSequelAfterBase(fileTokens, baseToks);
          if (foundSeq != null) return false;
        }
      } else if (targetSeq != null) {
        final roman = sequelArabicToRoman[targetSeq] ?? '';
        if (!normFileTokens.contains(targetSeq) &&
            !fileTokenSet.contains(targetSeq) &&
            (roman.isEmpty || !fileTokenSet.contains(roman))) {
          return false;
        }
        for (final t in [titleCs, titleOriginal]) {
          if (t.isEmpty) continue;
          final baseToks = _titleBaseTokensWithoutSequel(t);
          final foundSeq = _hasImmediateSequelAfterBase(fileTokens, baseToks);
          if (foundSeq != null &&
              _normalizeSequelToken(foundSeq) != targetSeq) {
            return false;
          }
        }
      }
    }

    return true;
  }

  static bool matchesStrictEpisode(String filename, int season, int episode) {
    final clean = stripDiacritics(filename).toLowerCase();
    final sPad = season.toString().padLeft(2, '0');
    final ePad = episode.toString().padLeft(2, '0');
    final seasonPart =
        season.toString() == sPad ? sPad : '(?:0?$season)';
    final episodePart =
        episode.toString() == ePad ? ePad : '(?:0?$episode)';

    final exactPat = RegExp(
      '(?:^|[^a-z0-9])(?:s$seasonPart[\\s._-]*e$episodePart|${seasonPart}x$episodePart)(?:\$|[^a-z0-9])',
      caseSensitive: false,
    );
    if (exactPat.hasMatch(clean)) return true;

    final explicitSeasons = <int>{};
    for (final m in explicitSeasonSRe.allMatches(clean)) {
      explicitSeasons.add(int.parse(m.group(1)!));
    }
    for (final m in explicitSeasonXRe.allMatches(clean)) {
      explicitSeasons.add(int.parse(m.group(1)!));
    }
    if (explicitSeasons.isNotEmpty && !explicitSeasons.contains(season)) {
      return false;
    }

    if (season == 1) {
      final miniPat = RegExp(
        '(?:^|[^a-z0-9])(?:(?:e|ep\\.?\\s*|epizoda\\s*)$episodePart|$episodePart\\.?\\s*dil|dil\\.?\\s*$episodePart)(?:\$|[^a-z0-9])',
        caseSensitive: false,
      );
      if (miniPat.hasMatch(clean)) return true;
    }
    return false;
  }

  static String formatFileSize(int sizeBytes) {
    if (sizeBytes <= 0) return '0 MB';
    final gb = sizeBytes / (1024 * 1024 * 1024);
    if (gb >= 1) return '${gb.toStringAsFixed(2)} GB';
    final mb = (sizeBytes / (1024 * 1024)).round().clamp(1, 1024);
    return '$mb MB';
  }

  static bool detectKinorip(String name) {
    final baseName = name.trim().replaceAll(anyExtRe, '');
    final norm = stripDiacritics(baseName).toLowerCase();
    return kinoripRe.hasMatch(norm);
  }

  static String detectResolution(String name) {
    final lower = name.toLowerCase();
    if (res4kRe.hasMatch(lower)) return '4K';
    if (res1080Re.hasMatch(lower)) return '1080p';
    if (res720Re.hasMatch(lower)) return '720p';
    return 'SD';
  }

  static (bool, bool, bool, bool) detectLanguageFlags(String name) {
    final lower = stripDiacritics(name).toLowerCase();
    final masked = lower.replaceAll(foreignDubRe, ' ');

    final hasSubWord = subtitleWordRe.hasMatch(masked);
    final hasExplicitCzDub = explicitCzDubRe.hasMatch(masked);
    final hasExplicitSkDub = explicitSkDubRe.hasMatch(masked);
    final hasCzToken = czTokenRe.hasMatch(masked);
    final hasSkToken = skTokenRe.hasMatch(masked);
    final hasEnToken = enTokenRe.hasMatch(masked);
    final hasBareDabing = bareDabingRe.hasMatch(masked);

    late bool hasCzDub;
    late bool hasSk;
    late bool hasCzSubs;

    if (hasSubWord) {
      hasCzDub = hasExplicitCzDub;
      hasSk = hasExplicitSkDub;
      hasCzSubs =
          hasCzToken || hasSkToken || czSubPhraseRe.hasMatch(masked);
    } else {
      hasCzDub = hasExplicitCzDub ||
          hasCzToken ||
          (hasBareDabing && !hasEnToken && !hasSkToken);
      hasSk = hasExplicitSkDub || hasSkToken;
      hasCzSubs = false;
    }

    final hasEn = hasEnToken || (hasSubWord && !hasCzDub && !hasSk);
    return (hasCzDub, hasCzSubs, hasSk, hasEn);
  }

  static String detectLanguage(String name) {
    final (hasCzDub, hasCzSubs, hasSk, hasEn) = detectLanguageFlags(name);
    if (hasCzDub && hasCzSubs) return 'CZ+Tit';
    if (hasCzDub) return 'CZ dabing';
    if (hasSk) return 'SK';
    if (hasCzSubs) return 'EN+Tit';
    if (hasEn) return 'EN';
    return 'EN';
  }

  static List<String> extractCatalogTagsFromFilename(String name) {
    final (hasCzDub, hasCzSubs, hasSk, _) = detectLanguageFlags(name);
    final tags = <String>[];
    if (hasCzDub && hasCzSubs) {
      tags.add('CZ+Tit');
    } else if (hasCzDub) {
      tags.add('CZ');
    } else if (hasCzSubs) {
      final lower = stripDiacritics(name).toLowerCase();
      final hasSkTok =
          skTokenRe.hasMatch(lower) || skSubPhraseRe.hasMatch(lower);
      final hasCzTok = czTokenRe.hasMatch(lower);
      tags.add((hasSkTok && !hasCzTok) ? 'SK+Tit' : 'CZ+Tit');
    }

    if (hasSk) {
      if (hasCzSubs && !hasCzDub) {
        if (!tags.contains('SK+Tit')) tags.add('SK+Tit');
      } else if (!tags.contains('SK')) {
        tags.add('SK');
      }
    }
    return tags;
  }

  static List<String> sortCatalogLanguageTags(Iterable<String> tagSet) {
    final normalized = tagSet.toSet();
    if (normalized.contains('CZ') && normalized.contains('CZ+Tit')) {
      normalized.remove('CZ+Tit');
    }
    if (normalized.contains('SK') && normalized.contains('SK+Tit')) {
      normalized.remove('SK+Tit');
    }
    return catalogTagOrder.where(normalized.contains).toList();
  }

  static Map<String, dynamic> detectTechDetails(String name) {
    final lower = name.toLowerCase();
    final codecShort = codecHevcRe.hasMatch(lower)
        ? 'HEVC'
        : codecAvcRe.hasMatch(lower)
            ? 'H.264'
            : codecXvidRe.hasMatch(lower)
                ? 'XviD'
                : 'H.264';

    final isDovi = hdrDoviRe.hasMatch(lower);
    final isHdr = hdrAnyRe.hasMatch(lower);
    final hdrTags = <String>[];
    if (isDovi) hdrTags.add('DoVi');
    if (hdr10Re.hasMatch(lower)) {
      hdrTags.add('HDR10');
    } else if (hdrPlainRe.hasMatch(lower)) {
      hdrTags.add('HDR');
    }

    final sourceShort = sourceWebRe.hasMatch(lower)
        ? 'WEB'
        : sourceBlurayRe.hasMatch(lower)
            ? 'BluRay'
            : sourceHdtvRe.hasMatch(lower)
                ? 'HDTV'
                : sourceDvdRe.hasMatch(lower)
                    ? 'DVD'
                    : 'WEB';

    final isDolby = audioDolbyRe.hasMatch(lower);
    final noExt = name.trim().replaceAll(anyExtRe, '');
    final safeBrackets = noExt.replaceAll('[', '(').replaceAll(']', ')');
    final cleanName = safeBrackets
        .replaceAll(dotUnderscoreRe, ' ')
        .replaceAll(multiSpaceRe, ' ')
        .trim();

    return {
      'codec_short': codecShort,
      'hdr_label': hdrTags.join(' '),
      'is_dovi': isDovi,
      'is_hdr': isHdr,
      'source_short': sourceShort,
      'is_dolby': isDolby,
      'clean_name': cleanName,
    };
  }

  static double calculateBitrateMbps(
    int sizeBytes, {
    int durationSec = 0,
    String mediaType = 'movie',
  }) {
    if (sizeBytes <= 0) return 0.0;
    final effDur =
        durationSec > 0 ? durationSec : (mediaType == 'tv' ? 45 * 60 : 110 * 60);
    return (sizeBytes * 8.0) / (effDur * 1000000.0);
  }

  static int _computeLanguageRank(String language, int prefLangMode) {
    if (prefLangMode == 1) {
      return const {
            'SK': 4,
            'CZ dabing': 3,
            'CZ+Tit': 3,
            'EN+Tit': 2,
            'EN': 1,
          }[language] ??
          1;
    }
    if (prefLangMode == 2) {
      return const {
            'EN+Tit': 4,
            'EN': 3,
            'CZ+Tit': 2,
            'CZ dabing': 1,
            'SK': 1,
          }[language] ??
          1;
    }
    return const {
          'CZ dabing': 4,
          'CZ+Tit': 4,
          'SK': 3,
          'EN+Tit': 2,
          'EN': 1,
        }[language] ??
        1;
  }

  static StreamItem parseAndScoreStream(
    RawFileEntry raw, {
    String targetYear = '',
    String prefQuality = 'Auto',
    int durationSec = 0,
    String mediaType = 'movie',
    int prefLangMode = 0,
    String vodDate = '',
  }) {
    final name = raw.name;
    final isKinorip = detectKinorip(name);
    final resolution = detectResolution(name);
    final language = detectLanguage(name);
    final tech = detectTechDetails(name);
    final sizeBytes = raw.size;
    final sizeFormatted = formatFileSize(sizeBytes);
    final bitrateMbps = calculateBitrateMbps(
      sizeBytes,
      durationSec: durationSec,
      mediaType: mediaType,
    );
    final fileYears = _extractFilenameYears(name);

    final langRank = _computeLanguageRank(language, prefLangMode);
    final resRank =
        const {'4K': 4, '1080p': 3, '720p': 2, 'SD': 1}[resolution] ?? 1;
    final prefQualityMatch =
        (prefQuality != 'Auto' && resolution == prefQuality) ? 1 : 0;

    bool isPreVodSuspect = false;
    bool isPostVodVerified = false;
    final vodDt =
        vodDate.trim().isNotEmpty ? DateTime.tryParse(vodDate.trim()) : null;
    if (mediaType == 'movie' && vodDt != null && raw.uploadedAt != null) {
      final upDay = DateTime(
        raw.uploadedAt!.year,
        raw.uploadedAt!.month,
        raw.uploadedAt!.day,
      );
      final vodDay = DateTime(vodDt.year, vodDt.month, vodDt.day);
      if (upDay.isBefore(vodDay.subtract(const Duration(days: 3)))) {
        isPreVodSuspect = true;
      } else if (!upDay.isBefore(vodDay)) {
        isPostVodVerified = true;
      }
    }

    int score = langRank * 1000 +
        prefQualityMatch * 200 +
        resRank * 50 +
        bitrateMbps.clamp(0.0, 99.0).round();
    if (yearFourDigitsRe.hasMatch(targetYear.trim())) {
      if (fileYears.contains(int.parse(targetYear.trim()))) {
        score += 5000;
      }
    }
    if (isPostVodVerified) score += 20000;
    if (isPreVodSuspect) score -= 50000;
    if (isKinorip) score -= 100000;

    final audioShort = (language == 'CZ dabing' || language == 'CZ+Tit')
        ? 'CZ'
        : language == 'SK'
            ? 'SK'
            : 'EN';

    return StreamItem(
      ident: raw.ident,
      name: name,
      cleanName: tech['clean_name'] as String,
      sizeBytes: sizeBytes,
      sizeFormatted: sizeFormatted,
      bitrateMbps: double.parse(bitrateMbps.toStringAsFixed(2)),
      resolution: resolution,
      language: language,
      audioShort: audioShort,
      codecShort: tech['codec_short'] as String,
      hdrLabel: tech['hdr_label'] as String,
      isDovi: tech['is_dovi'] as bool,
      isHdr: tech['is_hdr'] as bool,
      isKinorip: isKinorip,
      sourceShort: raw.source == 'prehrajto'
          ? 'Přehraj.to'
          : (tech['source_short'] as String),
      isDolby: tech['is_dolby'] as bool,
      langRank: langRank,
      resRank: resRank,
      prefQualityMatch: prefQualityMatch,
      score: score,
      source: raw.source,
      ptPath: raw.ptPath,
      uploadedAt: raw.uploadedAt,
      isPreVodSuspect: isPreVodSuspect,
      isPostVodVerified: isPostVodVerified,
    );
  }

  static List<StreamItem> filterAndSortStreams(
    List<RawFileEntry> rawFiles, {
    String titleCs = '',
    String titleOriginal = '',
    String year = '',
    String mediaType = 'movie',
    int? season,
    int? episode,
    String prefQuality = 'Auto',
    int prefLangMode = 0,
    bool checkEpisode = true,
    List<String> altTitles = const [],
    int durationSec = 0,
    bool bypassSizeFilter = false,
    bool bypassTitleFilter = false,
    bool hideDovi = true,
    bool hideHdr = false,
    bool bypassVideoFilters = false,
    String vodDate = '',
    bool prioritizePostVod = true,
  }) {
    final seenIdents = <String>{};
    final int minSize =
        mediaType == 'tv' ? 40 * 1024 * 1024 : 150 * 1024 * 1024;
    final int? maxSize =
        mediaType == 'tv' ? 15 * 1024 * 1024 * 1024 : null;

    final filterDovi = bypassVideoFilters ? false : hideDovi;
    final filterHdr = bypassVideoFilters ? false : hideHdr;

    final parsed = <StreamItem>[];
    final fallbackParsed = <StreamItem>[];

    for (final f in rawFiles) {
      if (f.ident.isEmpty || f.name.isEmpty || !seenIdents.add(f.ident)) {
        continue;
      }
      if (f.password == '1') continue;
      if (!allowedVideoExtRe.hasMatch(f.name.trim())) continue;
      if (isJunkOrGamingFile(f.name)) continue;
      if (!bypassSizeFilter && maxSize != null && f.size > maxSize) continue;

      if (!bypassTitleFilter) {
        final yearForMatch = mediaType == 'movie' ? year : '';
        if (!matchesStrictMovieOrShowTitle(
          f.name,
          titleCs: titleCs,
          titleOriginal: titleOriginal,
          targetYear: yearForMatch,
          mediaType: mediaType,
          altTitles: altTitles,
        )) {
          continue;
        }
        if (checkEpisode &&
            mediaType == 'tv' &&
            season != null &&
            episode != null) {
          if (!matchesStrictEpisode(f.name, season, episode)) continue;
        }
      }

      final stream = parseAndScoreStream(
        f,
        targetYear: year,
        prefQuality: prefQuality,
        durationSec: durationSec,
        mediaType: mediaType,
        prefLangMode: prefLangMode,
        vodDate: vodDate,
      );

      if (filterDovi && stream.isDovi) continue;
      if (filterHdr && stream.isHdr) continue;

      if (!bypassSizeFilter &&
          (isSampleOrTrailerFile(f.name) ||
              (f.size > 0 && f.size < minSize))) {
        fallbackParsed.add(stream.copyWith(isSampleFallback: true));
        continue;
      }
      parsed.add(stream);
    }

    final finalList = parsed.isNotEmpty ? parsed : fallbackParsed;
    sortStreams(finalList, prioritizePostVod: prioritizePostVod);
    return finalList;
  }

  static void sortStreams(
    List<StreamItem> list, {
    bool prioritizePostVod = true,
  }) {
    list.sort((a, b) => compareStreamsDescending(
          a,
          b,
          prioritizePostVod: prioritizePostVod,
        ));
  }

  static int compareStreamsDescending(
    StreamItem a,
    StreamItem b, {
    bool prioritizePostVod = true,
  }) {
    final kA = a.isKinorip ? 0 : 1;
    final kB = b.isKinorip ? 0 : 1;
    if (kA != kB) return kB.compareTo(kA);

    if (prioritizePostVod) {
      final preA = a.isPreVodSuspect ? 0 : 1;
      final preB = b.isPreVodSuspect ? 0 : 1;
      if (preA != preB) return preB.compareTo(preA);
    }

    if (a.langRank != b.langRank) return b.langRank.compareTo(a.langRank);

    if (prioritizePostVod) {
      final postA = a.isPostVodVerified ? 1 : 0;
      final postB = b.isPostVodVerified ? 1 : 0;
      if (postA != postB) return postB.compareTo(postA);
    }

    if (a.prefQualityMatch != b.prefQualityMatch) {
      return b.prefQualityMatch.compareTo(a.prefQualityMatch);
    }
    if (a.resRank != b.resRank) return b.resRank.compareTo(a.resRank);

    final brA = (a.bitrateMbps * 1000).round();
    final brB = (b.bitrateMbps * 1000).round();
    if (brA != brB) return brB.compareTo(brA);
    return b.sizeBytes.compareTo(a.sizeBytes);
  }

  static String detectSubtitleLanguage(String filename) {
    final lower = stripDiacritics(filename).toLowerCase();
    if (subLangCzRe.hasMatch(lower)) return 'CZ';
    if (subLangSkRe.hasMatch(lower)) return 'SK';
    if (subLangEnRe.hasMatch(lower)) return 'EN';
    return 'Jiné';
  }
}