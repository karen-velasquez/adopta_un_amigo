import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/backup_service.dart';
import '../providers/albergue_provider.dart';

/// Pantalla de Gestión de Copias de Seguridad
///
/// DISPONIBILIDAD (Tríada CIA):
/// - Crear backups manuales
/// - Restaurar desde backups
/// - Ver historial de backups
/// - Verificar integridad
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  List<BackupMetadata> _backups = [];
  bool _isLoading = false;
  int _totalBackupSize = 0;
  DateTime? _lastAutomaticBackup;
  int? _hoursUntilNext;

  @override
  void initState() {
    super.initState();
    _loadBackups();
    _loadBackupInfo();
  }

  Future<void> _loadBackupInfo() async {
    final lastBackup = await BackupService.getLastAutomaticBackupDate();
    final hoursUntil = await BackupService.getHoursUntilNextBackup();
    setState(() {
      _lastAutomaticBackup = lastBackup;
      _hoursUntilNext = hoursUntil;
    });
  }

  Future<void> _loadBackups() async {
    setState(() => _isLoading = true);
    try {
      final backups = await BackupService.listBackups();
      final totalSize = await BackupService.getTotalBackupSize();
      setState(() {
        _backups = backups;
        _totalBackupSize = totalSize;
      });
      await _loadBackupInfo();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar backups: $e')),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }


  Future<void> _restoreBackup(BackupMetadata backup) async {
    final albergue = ref.read(albergueProvider);
    if (albergue == null) return;

    // Confirmar restauración
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('⚠️ Confirmar Restauración'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Esta acción reemplazará TODOS los datos actuales con los del backup.',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Text('Backup: ${backup.description}'),
            Text('Fecha: ${backup.formattedDate}'),
            Text('Tamaño: ${backup.formattedSize}'),
            const SizedBox(height: 16),
            const Text(
              'Se creará un backup automático de tus datos actuales antes de restaurar.',
              style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isLoading = true);

    try {
      final result = await BackupService.restoreBackup(
        backupId: backup.backupId,
        userId: albergue.id.toString(),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            backgroundColor: result.success ? Colors.green : Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }

      if (result.success) {
        // Recargar datos de la aplicación
        await _loadBackups();

        // Mostrar diálogo de éxito
        if (mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('✅ Restauración Completada'),
              content: const Text(
                'Los datos han sido restaurados. Se recomienda reiniciar la aplicación.',
              ),
              actions: [
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.pop(context); // Volver a pantalla anterior
                  },
                  child: const Text('Aceptar'),
                ),
              ],
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteBackup(BackupMetadata backup) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar Backup'),
        content: Text('¿Eliminar backup "${backup.description}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final success = await BackupService.deleteBackup(backup.backupId);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? 'Backup eliminado' : 'Error al eliminar'),
          backgroundColor: success ? Colors.green : Colors.red,
        ),
      );
    }

    if (success) {
      await _loadBackups();
    }
  }

  Future<void> _verifyBackup(BackupMetadata backup) async {
    setState(() => _isLoading = true);

    try {
      final isValid = await BackupService.verifyBackupIntegrity(backup.backupId);

      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(isValid ? '✅ Backup Válido' : '❌ Backup Corrupto'),
            content: Text(
              isValid
                  ? 'La integridad del backup ha sido verificada exitosamente.\n\nSHA-256 y HMAC coinciden.'
                  : 'El backup está corrupto o ha sido modificado.\n\nNo se recomienda restaurar este backup.',
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cerrar'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(2)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Copias de Seguridad'),
        backgroundColor: Colors.teal,
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () => _showInfoDialog(),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Estadísticas
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  color: Colors.teal.shade50,
                  child: Column(
                    children: [
                      // Información de backup automático
                      Container(
                        padding: const EdgeInsets.all(12),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.teal.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.schedule, color: Colors.teal.shade700, size: 24),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Backups Automáticos Diarios',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: Colors.teal.shade700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _hoursUntilNext != null
                                        ? (_hoursUntilNext! > 0
                                            ? 'Próximo backup en ${_hoursUntilNext}h'
                                            : 'Creando backup ahora...')
                                        : 'Cargando...',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Estadísticas
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _StatCard(
                            icon: Icons.backup,
                            label: 'Backups',
                            value: '${_backups.length}/10',
                          ),
                          _StatCard(
                            icon: Icons.storage,
                            label: 'Espacio usado',
                            value: _formatBytes(_totalBackupSize),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Lista de backups
                Expanded(
                  child: _backups.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.backup_outlined,
                                  size: 80, color: Colors.grey.shade400),
                              const SizedBox(height: 16),
                              Text(
                                'No hay backups',
                                style: TextStyle(
                                  fontSize: 18,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Los backups se crean automáticamente\ncada 24 horas al abrir la app',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: Colors.grey),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(8),
                          itemCount: _backups.length,
                          itemBuilder: (context, index) {
                            final backup = _backups[index];
                            return _BackupCard(
                              backup: backup,
                              onRestore: () => _restoreBackup(backup),
                              onDelete: () => _deleteBackup(backup),
                              onVerify: () => _verifyBackup(backup),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  void _showInfoDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('🔐 Copias de Seguridad'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'DISPONIBILIDAD - Tríada CIA',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              SizedBox(height: 12),
              Text('✓ Backups automáticos diarios (cada 24 horas)'),
              Text('✓ Verificación de integridad con SHA-256 + HMAC'),
              Text('✓ Backup automático antes de restaurar'),
              Text('✓ Rotación automática (máximo 10 backups)'),
              Text('✓ Los backups más antiguos se eliminan automáticamente'),
              SizedBox(height: 16),
              Text(
                'Funcionamiento:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text('• Se crea un backup automático cada 24 horas al abrir la app'),
              Text('• Los backups más antiguos se eliminan cuando hay más de 10'),
              Text('• Puedes restaurar cualquier backup en cualquier momento'),
              SizedBox(height: 16),
              Text(
                'Acciones Disponibles:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text('• Verificar: Comprueba la integridad sin restaurar'),
              Text('• Restaurar: Recupera datos de un backup'),
              Text('• Eliminar: Libera espacio de backups antiguos'),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 32, color: Colors.teal),
        const SizedBox(height: 8),
        Text(
          value,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
      ],
    );
  }
}

class _BackupCard extends StatelessWidget {
  final BackupMetadata backup;
  final VoidCallback onRestore;
  final VoidCallback onDelete;
  final VoidCallback onVerify;

  const _BackupCard({
    required this.backup,
    required this.onRestore,
    required this.onDelete,
    required this.onVerify,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: Colors.teal.shade100,
          child: const Icon(Icons.backup, color: Colors.teal),
        ),
        title: Text(
          backup.description,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(backup.formattedDate),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _InfoRow(icon: Icons.access_time, label: 'Fecha', value: backup.formattedDate),
                _InfoRow(icon: Icons.storage, label: 'Tamaño', value: backup.formattedSize),
                _InfoRow(icon: Icons.dns, label: 'Versión BD', value: 'v${backup.databaseVersion}'),
                _InfoRow(
                  icon: Icons.pets,
                  label: 'Registros',
                  value: '${backup.recordCounts['albergues'] ?? 0} albergues, '
                      '${backup.recordCounts['mascotas'] ?? 0} mascotas',
                ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _ActionButton(
                      icon: Icons.verified,
                      label: 'Verificar',
                      color: Colors.blue,
                      onPressed: onVerify,
                    ),
                    _ActionButton(
                      icon: Icons.restore,
                      label: 'Restaurar',
                      color: Colors.orange,
                      onPressed: onRestore,
                    ),
                    _ActionButton(
                      icon: Icons.delete,
                      label: 'Eliminar',
                      color: Colors.red,
                      onPressed: onDelete,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 13,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        IconButton(
          icon: Icon(icon),
          color: color,
          onPressed: onPressed,
        ),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: color),
        ),
      ],
    );
  }
}
