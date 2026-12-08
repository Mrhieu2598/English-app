import 'package:material_ui/material_ui.dart';

/// Bảng màu và các widget dùng chung cho toàn app.
class AppColors {
  static const violet = Color(0xFF6C5CE7);
  static const pink = Color(0xFFFF6B9D);
  static const orange = Color(0xFFFF9F43);
  static const green = Color(0xFF1DD1A1);
  static const blue = Color(0xFF3E9BFF);
  static const teal = Color(0xFF00B8C4);
  static const yellow = Color(0xFFFFC93C);
  static const red = Color(0xFFFF5E57);
  static const ink = Color(0xFF2D2A4A);
  static const background = Color(0xFFF6F4FF);

  static const heroGradient = LinearGradient(
    colors: [violet, pink],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

/// Màu và biểu tượng riêng cho từng chủ đề từ vựng.
class TopicStyle {
  final Color color;
  final Color color2;
  final String emoji;
  const TopicStyle(this.color, this.color2, this.emoji);

  LinearGradient get gradient => LinearGradient(
        colors: [color, color2],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  static const _styles = {
    'Văn phòng': TopicStyle(Color(0xFF6C5CE7), Color(0xFFA29BFE), '🏢'),
    'Họp hành': TopicStyle(Color(0xFF3E9BFF), Color(0xFF74C0FC), '🗓️'),
    'Du lịch': TopicStyle(Color(0xFF00B8C4), Color(0xFF63E6BE), '✈️'),
    'Khách sạn': TopicStyle(Color(0xFFFF9F43), Color(0xFFFFC93C), '🏨'),
    'Nhà hàng': TopicStyle(Color(0xFFFF5E57), Color(0xFFFF9F43), '🍽️'),
    'Mua sắm': TopicStyle(Color(0xFFFF6B9D), Color(0xFFFFA8C5), '🛍️'),
    'Công việc': TopicStyle(Color(0xFF5F3DC4), Color(0xFF9775FA), '💼'),
    'Giao thông': TopicStyle(Color(0xFF1098AD), Color(0xFF3BC9DB), '🚌'),
    'Sức khỏe': TopicStyle(Color(0xFF12B886), Color(0xFF69DB7C), '🩺'),
    'Hằng ngày': TopicStyle(Color(0xFFF76707), Color(0xFFFFA94D), '☀️'),
  };

  static TopicStyle of(String topic) =>
      _styles[topic] ?? const TopicStyle(AppColors.violet, AppColors.pink, '📘');
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.violet,
    primary: AppColors.violet,
    secondary: AppColors.pink,
    tertiary: AppColors.orange,
    surface: Colors.white,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, fontFamily: 'Roboto');
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    textTheme: base.textTheme
        .apply(
          bodyColor: AppColors.ink,
          displayColor: AppColors.ink,
          fontFamilyFallback: const ['NotoColorEmoji'],
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
        fontFamily: 'Roboto',
        fontFamilyFallback: ['NotoColorEmoji'],
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, fontFamily: 'Roboto'),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: const BorderSide(color: AppColors.violet, width: 1.5),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, fontFamily: 'Roboto'),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.violet, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: AppColors.violet.withValues(alpha: 0.15),
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'Roboto'),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.violet,
      linearTrackColor: Color(0xFFE5E0FF),
    ),
  );
}

/// Ô vuông màu có biểu tượng, dùng cho danh sách.
class IconBubble extends StatelessWidget {
  final IconData? icon;
  final String? emoji;
  final Color color;
  final double size;
  const IconBubble({super.key, this.icon, this.emoji, required this.color, this.size = 48});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(size * 0.32),
        ),
        alignment: Alignment.center,
        child: emoji != null
            ? Text(emoji!, style: TextStyle(fontSize: size * 0.5))
            : Icon(icon, color: color, size: size * 0.52),
      );
}

/// Thẻ nền gradient.
class GradientCard extends StatelessWidget {
  final Gradient gradient;
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  const GradientCard({
    super.key,
    required this.gradient,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = (gradient as LinearGradient).colors.first;
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.25),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Dải kết quả đúng/sai.
class ResultBanner extends StatelessWidget {
  final bool ok;
  final String text;
  const ResultBanner({super.key, required this.ok, required this.text});

  @override
  Widget build(BuildContext context) {
    final c = ok ? AppColors.green : AppColors.red;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ok ? Icons.check_circle : Icons.cancel, color: c),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
        ],
      ),
    );
  }
}

/// Thanh tiến độ bo tròn.
class RoundProgress extends StatelessWidget {
  final double value;
  final Color color;
  const RoundProgress({super.key, required this.value, this.color = AppColors.violet});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.clamp(0, 1)),
          duration: const Duration(milliseconds: 400),
          builder: (context, v, child) => LinearProgressIndicator(
            value: v,
            minHeight: 8,
            color: color,
            backgroundColor: color.withValues(alpha: 0.15),
          ),
        ),
      );
}

/// Hộp thoại kết quả cuối bài.
Future<void> showResultDialog(BuildContext context,
    {required String emoji, required String title, required String message}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      icon: Text(emoji, style: const TextStyle(fontSize: 56)),
      title: Text(title, textAlign: TextAlign.center),
      content: Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Tuyệt'),
        ),
      ],
      actionsAlignment: MainAxisAlignment.center,
    ),
  );
}
