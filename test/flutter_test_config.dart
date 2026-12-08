import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Nạp font thật (Roboto, Material Icons, emoji nếu có) để test bố cục
/// giống trên điện thoại, thay cho font ô vuông mặc định của flutter test.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final dir = '$root/bin/cache/artifacts/material_fonts';
    Future<void> load(String family, List<String> files) async {
      final loader = FontLoader(family);
      var any = false;
      for (final f in files) {
        final file = File(f);
        if (file.existsSync()) {
          loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
          any = true;
        }
      }
      if (any) await loader.load();
    }

    await load('Roboto', [
      for (final w in ['Regular', 'Medium', 'Bold', 'Black', 'Light']) '$dir/Roboto-$w.ttf'
    ]);
    await load('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
    await load('NotoColorEmoji', ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']);
  }
  await testMain();
}
