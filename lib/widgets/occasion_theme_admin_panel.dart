import 'package:aqar_user/core/icons/app_glyph.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/theme/occasion_themes.dart';

/// قوالب الإدارة: اسم عربي وإنجليزي، لون، وضع، وصورة ثم نشر للجميع.
class OccasionThemeAdminPanel extends StatefulWidget {
  const OccasionThemeAdminPanel({super.key, required this.isAr});

  final bool isAr;

  @override
  State<OccasionThemeAdminPanel> createState() =>
      _OccasionThemeAdminPanelState();
}

class _OccasionThemeAdminPanelState extends State<OccasionThemeAdminPanel> {
  late OccasionTemplate _template = OccasionThemeCatalog.templates.first;
  String? _draftId;
  late final TextEditingController _nameAr =
      TextEditingController(text: _template.nameAr);
  late final TextEditingController _nameEn =
      TextEditingController(text: _template.nameEn);
  late final TextEditingController _detailAr =
      TextEditingController(text: _template.detailAr);
  late final TextEditingController _detailEn =
      TextEditingController(text: _template.detailEn);
  late final TextEditingController _image = TextEditingController();
  late Color _seed = _template.seed;
  ThemeMode _mode = ThemeMode.light;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _nameAr.dispose();
    _nameEn.dispose();
    _detailAr.dispose();
    _detailEn.dispose();
    _image.dispose();
    super.dispose();
  }

  void _applyTemplate(OccasionTemplate template) {
    setState(() {
      _template = template;
      _nameAr.text = template.nameAr;
      _nameEn.text = template.nameEn;
      _detailAr.text = template.detailAr;
      _detailEn.text = template.detailEn;
      _seed = template.seed;
      _mode = template.mode;
      if (template.id == 'blank') {
        _draftId ??= 'custom_${DateTime.now().millisecondsSinceEpoch}';
      } else {
        _draftId = null;
      }
    });
  }

  Future<void> _pickImage() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    final file = picked?.files.single;
    final bytes = file?.bytes;
    if (bytes == null || bytes.isEmpty) return;
    setState(() => _busy = true);
    try {
      final id = _template.id == 'blank'
          ? (_draftId ??= 'custom_${DateTime.now().millisecondsSinceEpoch}')
          : _template.id;
      final path = 'occasion-themes/$id.jpg';
      await Supabase.instance.client.storage.from('property-images').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true),
          );
      final url =
          Supabase.instance.client.storage.from('property-images').getPublicUrl(path);
      if (!mounted) return;
      setState(() => _image.text = url);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = widget.isAr
            ? 'تعذر رفع الصورة. الصق رابطاً عاماً بدلاً من ذلك.'
            : 'Could not upload the image. Paste a public link instead.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publish() async {
    final nameAr = _nameAr.text.trim();
    final nameEn = _nameEn.text.trim();
    if (nameAr.isEmpty || nameEn.isEmpty) {
      setState(() {
        _error = widget.isAr
            ? 'اكتب الاسم بالعربية والإنجليزية.'
            : 'Enter the name in Arabic and English.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = _template.id == 'blank'
          ? (_draftId ??= 'custom_${DateTime.now().millisecondsSinceEpoch}')
          : _template.id;
      await OccasionThemeCatalog.publish(
        id: id,
        nameAr: nameAr,
        nameEn: nameEn,
        detailAr: _detailAr.text.trim(),
        detailEn: _detailEn.text.trim(),
        seed: _seed,
        mode: _mode,
        imageUrl: _image.text.trim(),
        published: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = widget.isAr
            ? 'تعذر النشر. تأكد من صلاحية الإدارة ومن تنفيذ تحديث الجدول.'
            : 'Could not publish. Confirm staff access and the table update.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.isAr;
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          isAr ? 'قالب المظهر' : 'Appearance template',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final template in OccasionThemeCatalog.templates)
              ChoiceChip(
                label: Text(isAr ? template.nameAr : template.nameEn),
                selected: _template.id == template.id,
                onSelected: (_) => _applyTemplate(template),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _nameAr,
          decoration: InputDecoration(
            labelText: isAr ? 'الاسم بالعربية' : 'Arabic name',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _nameEn,
          decoration: InputDecoration(
            labelText: isAr ? 'الاسم بالإنجليزية' : 'English name',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _detailAr,
          decoration: InputDecoration(
            labelText: isAr ? 'وصف عربي' : 'Arabic detail',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _detailEn,
          decoration: InputDecoration(
            labelText: isAr ? 'وصف إنجليزي' : 'English detail',
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _image,
          decoration: InputDecoration(
            labelText: isAr ? 'رابط الصورة' : 'Image link',
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final color in OccasionThemeCatalog.personalPalette)
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => setState(() => _seed = color),
                child: Ink(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(
                      width: _seed.toARGB32() == color.toARGB32() ? 3 : 1,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 8),
            DropdownButton<ThemeMode>(
              value: _mode,
              items: [
                DropdownMenuItem(
                  value: ThemeMode.light,
                  child: Text(isAr ? 'فاتح' : 'Light'),
                ),
                DropdownMenuItem(
                  value: ThemeMode.dark,
                  child: Text(isAr ? 'داكن' : 'Dark'),
                ),
                DropdownMenuItem(
                  value: ThemeMode.system,
                  child: Text(isAr ? 'حسب النظام' : 'System'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _mode = v);
              },
            ),
            TextButton.icon(
              onPressed: _busy ? null : _pickImage,
              icon: const Icon(Icons.image_outlined),
              label: Text(isAr ? 'إرفاق صورة' : 'Attach image'),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: cs.error, fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _publish,
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(appGlyph(Icons.publish_rounded)),
          label: Text(isAr ? 'نشر للجميع' : 'Publish for everyone'),
        ),
        const SizedBox(height: 16),
        ValueListenableBuilder<List<OccasionTheme>>(
          valueListenable: OccasionThemeCatalog.remote,
          builder: (context, themes, _) {
            if (themes.isEmpty) {
              return Text(
                isAr
                    ? 'لا يوجد مظهر منشور. اليوم الوطني ويوم التأسيس يظهران بعد النشر فقط.'
                    : 'Nothing is published. National Day and Founding Day appear only after you publish them.',
              );
            }
            return Column(
              children: [
                for (final theme in themes)
                  ListTile(
                    leading: Icon(theme.icon, color: theme.seed),
                    title: Text(theme.name(isAr: isAr)),
                    subtitle: Text(theme.detail(isAr: isAr)),
                    trailing: IconButton(
                      tooltip: isAr ? 'حذف' : 'Delete',
                      onPressed: () => OccasionThemeCatalog.remove(theme.id),
                      icon: Icon(Icons.delete_outline, color: cs.error),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
