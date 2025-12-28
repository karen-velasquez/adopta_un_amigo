import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/mfa_service.dart';
import '../models/albergue.dart';
import '../database/db_helper.dart';
import '../services/integrity_service.dart';
import 'package:flutter/services.dart';

class MFASetupScreen extends StatefulWidget {
  final Albergue albergue;
  const MFASetupScreen({super.key, required this.albergue});
  @override
  State<MFASetupScreen> createState() => _MFASetupScreenState();
}

class _MFASetupScreenState extends State<MFASetupScreen> {
  String? _mfaSecret;
  String? _qrCodeUri;
  final _verificationController = TextEditingController();
  bool _isVerifying = false;
  List<String>? _backupCodes;
  bool _setupCompleted = false;

  @override
  void initState() {
    super.initState();
    _initializeMFA();
  }

  void _initializeMFA() {
    final secret = MFAService.generateSecret();
    final uri = MFAService.generateQRCodeURI(secret, widget.albergue.usuario);
    setState(() {
      _mfaSecret = secret;
      _qrCodeUri = uri;
    });
  }

  Future<void> _verifyAndEnableMFA() async {
    setState(() => _isVerifying = true);
    final code = _verificationController.text.trim();
    if (code.length != 6) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('6 dígitos requeridos')));
      setState(() => _isVerifying = false);
      return;
    }
    final isValid = MFAService.verifyTOTP(_mfaSecret!, code);
    if (!isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Código incorrecto'),
          backgroundColor: Colors.red,
        ),
      );
      setState(() => _isVerifying = false);
      return;
    }
    await MFAService.saveSecret(widget.albergue.id!, _mfaSecret!);
    // Marcar MFA en DB
    final updated = widget.albergue.copyWith(
      mfaEnabled: true,
      mfaEnabledAt: DateTime.now(),
    );
    await DBHelper.actualizarAlbergue(updated);

    // Generar y guardar códigos de recuperación
    final codes = MFAService.generateBackupCodes(count: 10, length: 8);
    await MFAService.saveBackupCodes(widget.albergue.id!, codes);

    // Log de auditoría
    final auditLog = IntegrityService.createAuditLog(
      userId: widget.albergue.usuario,
      action: 'MFA_ACTIVATED',
      details: 'MFA activado y códigos de recuperación generados',
    );
    await DBHelper.insertarAuditLog(auditLog.toJson());

    setState(() {
      _backupCodes = codes;
      _setupCompleted = true;
      _isVerifying = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Después de activación, mostramos códigos de recuperación para que el usuario los guarde
    if (_backupCodes != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Códigos de Recuperación'),
          backgroundColor: Colors.green,
        ),
        body: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.vpn_key, size: 80, color: Colors.green),
              const SizedBox(height: 16),
              const Text(
                'Guarda estos códigos en un lugar seguro. Cada código puede usarse una sola vez para recuperar el acceso si pierdes tu app de autenticación.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  itemCount: _backupCodes!.length,
                  itemBuilder: (context, index) {
                    final code = _backupCodes![index];
                    return Card(
                      child: ListTile(
                        title: SelectableText(
                          code,
                          style: const TextStyle(fontFamily: 'monospace'),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.copy),
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: code));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Código copiado')),
                            );
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                child: const Text('He guardado los códigos'),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Configurar MFA'),
        backgroundColor: Colors.purple,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            const Icon(Icons.security, size: 80, color: Colors.purple),
            const SizedBox(height: 16),
            const Text(
              'Google Authenticator',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 32),
            if (_qrCodeUri != null) QrImageView(data: _qrCodeUri!, size: 200),
            const SizedBox(height: 24),
            if (_mfaSecret != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SelectableText(
                    _mfaSecret!,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
              ),
            const SizedBox(height: 32),
            TextField(
              controller: _verificationController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              decoration: const InputDecoration(
                labelText: 'Código',
                border: OutlineInputBorder(),
              ),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _isVerifying ? null : _verifyAndEnableMFA,
              style: ElevatedButton.styleFrom(backgroundColor: Colors.purple),
              child:
                  _isVerifying
                      ? const CircularProgressIndicator()
                      : const Text('Verificar'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _verificationController.dispose();
    super.dispose();
  }
}
