import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';
import 'pos_action_button.dart';

/// Reusable quick customer registration dialog usable from both
/// `PosCashierPage` (Kasir POS) and `CustomerAccountsPage`.
///
/// Returns the newly created [AppUser] on success, or `null` if cancelled.
Future<AppUser?> showQuickCreateCustomerDialog({
  required BuildContext context,
  required List<AppUser> existingUsers,
  AuthService? authService,
  Future<AppUser> Function({
    required String nama,
    required String whatsapp,
    required String email,
  })? onCreateCustomer,
  String initialName = '',
  String title = 'Buat Akun Customer Cepat',
}) async {
  final nameCtrl = TextEditingController(text: initialName.trim());
  final waCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  String? err;
  bool saving = false;

  try {
    return await showDialog<AppUser>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(22, 18, 16, 8),
          title: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: PosColors.caramel.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.person_add_alt_1_rounded,
                  size: 18,
                  color: PosColors.caramel,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: PosColors.espresso,
                  ),
                ),
              ),
              PosIconActionButton.close(
                onPressed: saving ? null : () => Navigator.pop(ctx),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Daftarkan pelanggan baru langsung dari kasir agar riwayat belanja & transaksi langsung tercatat.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: PosColors.mutedText,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      key: const ValueKey('quick_create_customer_name'),
                      controller: nameCtrl,
                      autofocus: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      inputFormatters:
                          InputValidators.personName(maxLength: 50),
                      onChanged: (_) {
                        if (err != null) setDialogState(() => err = null);
                      },
                      decoration: const InputDecoration(
                        labelText: 'Username / Nama Pelanggan',
                        hintText: 'Contoh: Budi Santoso',
                        prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('quick_create_customer_whatsapp'),
                      controller: waCtrl,
                      keyboardType: TextInputType.phone,
                      inputFormatters: InputValidators.phone(),
                      onChanged: (_) {
                        if (err != null) setDialogState(() => err = null);
                      },
                      decoration: const InputDecoration(
                        labelText: 'No. WhatsApp (opsional)',
                        hintText: '0812-xxxx-xxxx',
                        prefixIcon: Icon(Icons.phone_outlined, size: 19),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const ValueKey('quick_create_customer_email'),
                      controller: emailCtrl,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.emailAddress,
                      inputFormatters: InputValidators.maxLength(50),
                      onChanged: (_) {
                        if (err != null) setDialogState(() => err = null);
                      },
                      decoration: const InputDecoration(
                        labelText: 'Email (opsional)',
                        hintText: 'nama@email.com',
                        prefixIcon: Icon(Icons.email_outlined, size: 19),
                      ),
                    ),
                    if (err != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: PosColors.danger.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: PosColors.danger.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          err!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: PosColors.danger,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton.icon(
              key: const ValueKey('quick_create_customer_submit'),
              onPressed: saving
                  ? null
                  : () async {
                      final nameErr = InputValidators.validateText(
                        nameCtrl.text,
                        label: 'Nama pelanggan',
                        minLength: 2,
                        maxLength: 80,
                      );
                      if (nameErr != null) {
                        setDialogState(() => err = nameErr);
                        return;
                      }
                      final waErr = InputValidators.validatePhone(
                        waCtrl.text,
                        required: false,
                        label: 'No. WhatsApp',
                      );
                      if (waErr != null) {
                        setDialogState(() => err = waErr);
                        return;
                      }
                      final emailErr = InputValidators.validateEmail(
                        emailCtrl.text,
                        required: false,
                        label: 'Email',
                      );
                      if (emailErr != null) {
                        setDialogState(() => err = emailErr);
                        return;
                      }
                      final contactErr =
                          AuthService.validateCustomerContactUniqueness(
                        existingUsers: existingUsers,
                        whatsapp: waCtrl.text,
                        email: emailCtrl.text,
                      );
                      if (contactErr != null) {
                        setDialogState(() => err = contactErr);
                        return;
                      }
                      if (onCreateCustomer == null && authService == null) {
                        Navigator.pop(ctx);
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        err = null;
                      });
                      try {
                        final created = onCreateCustomer != null
                            ? await onCreateCustomer(
                                nama: nameCtrl.text.trim(),
                                whatsapp: waCtrl.text.trim(),
                                email: emailCtrl.text.trim(),
                              )
                            : await authService!.createManualCustomerProfile(
                                nama: nameCtrl.text.trim(),
                                whatsapp: waCtrl.text.trim(),
                                email: emailCtrl.text.trim(),
                                customerSegment: 'Individu',
                              );
                        if (ctx.mounted) Navigator.pop(ctx, created);
                      } on FormatException catch (e) {
                        if (!ctx.mounted) return;
                        setDialogState(() {
                          saving = false;
                          err = e.message;
                        });
                      } catch (e) {
                        if (!ctx.mounted) return;
                        setDialogState(() {
                          saving = false;
                          err = 'Gagal membuat akun customer: $e';
                        });
                      }
                    },
              icon: saving
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.check_rounded, size: 17),
              label: Text(saving ? 'Menyimpan...' : 'Buat Akun'),
            ),
          ],
        ),
      ),
    );
  } finally {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      nameCtrl.dispose();
      waCtrl.dispose();
      emailCtrl.dispose();
    });
  }
}
