import 'package:material_ui/material_ui.dart';

/// Büyük yazıda da taşmayan onay penceresi.
///
/// Başlık, içerik ve butonlar tek bir kaydırılabilir listededir; butonlar
/// tam genişlikte ve alt alta durur. Böylece yazı 3 katına çıksa bile
/// "Gönder" gibi butonlar ekran dışında kalmaz ve büyük dokunma alanı olur.
class AccessibleDialog extends StatelessWidget {
  final String title;
  final List<Widget> content;

  /// Önce olumsuz (Vazgeç), sonra olumlu buton verilir; alt alta dizilir.
  final List<Widget> actions;

  const AccessibleDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: title,
        // Kısa içerik: hepsi baştan çizilir (tembel liste değil), böylece
        // ekran okuyucu ve testler tüm metne ulaşır.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 12),
              DefaultTextStyle.merge(
                style: theme.textTheme.bodyLarge,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: content,
                ),
              ),
              const SizedBox(height: 12),
              for (final action in actions)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: action,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
