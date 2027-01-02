import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/profile_photo.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

/// Lightweight profile editor — currently exposes display name and avatar
/// URL. Avatar upload from gallery requires `image_picker` +
/// `firebase_storage`, both intentionally not pulled in P2 to avoid heavy
/// pubspec changes; tracked for P5.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _photoUrlController;
  bool _saving = false;
  late final String? _ownerId;
  late final String _initialPhotoUrl;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    _ownerId = user?.id;
    _nameController = TextEditingController(text: user?.displayName ?? '');
    _initialPhotoUrl = (user?.photoUrl ?? '').trim();
    _photoUrlController = TextEditingController(text: _initialPhotoUrl);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _photoUrlController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final owner = _ownerId;
    if (_saving ||
        owner == null ||
        ref.read(authProvider).user?.id != owner ||
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() => _saving = true);
    final requestedPhoto = _photoUrlController.text.trim();
    final ok = await ref.read(authProvider.notifier).updateProfile(
          expectedUid: owner,
          displayName: _nameController.text.trim(),
          photoUrl: requestedPhoto == _initialPhotoUrl ? null : requestedPhoto,
        );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ref.read(authProvider).user?.id != owner) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil mis à jour'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      context.pop();
    }
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ref.read(authProvider).error ?? 'Profil non confirmé. Réessayez.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final safePhoto = safeProfilePhotoUrl(user?.photoUrl);
    if (_ownerId == null || user?.id != _ownerId) {
      return Scaffold(
        backgroundColor: context.palette.background,
        appBar: AppBar(title: const Text('Modifier le profil')),
        body: const SafeArea(
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Le compte a changé. Rouvrez le profil.'),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        title: Text(
          'Modifier le profil',
          style: TextStyle(color: context.palette.textPrimary),
        ),
        iconTheme: IconThemeData(color: context.palette.textPrimary),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 48,
                    backgroundColor:
                        context.palette.primary.withValues(alpha: 0.2),
                    backgroundImage:
                        safePhoto == null ? null : NetworkImage(safePhoto),
                    child: safePhoto == null
                        ? Text(
                            (user?.displayName?.isNotEmpty ?? false)
                                ? user!.displayName![0].toUpperCase()
                                : '?',
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              color: context.palette.textPrimary,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _nameController,
                  style: TextStyle(color: context.palette.textPrimary),
                  decoration: const InputDecoration(
                    labelText: "Nom d'affichage",
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    if (t.isEmpty) return 'Nom requis';
                    if (t.length < 2) return 'Minimum 2 caractères';
                    if (t.length > 32) return 'Maximum 32 caractères';
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _photoUrlController,
                  style: TextStyle(color: context.palette.textPrimary),
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'URL de la photo (optionnel)',
                    prefixIcon: Icon(Icons.image_outlined),
                    helperText:
                        'Laissez vide pour retirer la photo enregistrée.',
                    helperMaxLines: 3,
                  ),
                  validator: (v) {
                    final t = v?.trim() ?? '';
                    if (t.isEmpty) return null;
                    if (safeProfilePhotoUrl(t) == null) {
                      return 'URL invalide';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 32),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: const Text('Enregistrer'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
