# Script para revertir a Usuario + Google Authenticator MFA

Write-Host "=== Reversión a Usuario + MFA Local ===" -ForegroundColor Cyan

# Ya completado:
# - pubspec.yaml (paquetes restaurados)
# - flutter pub get (ejecutado)
# - mfa_service.dart (recreado con otp)
# - Archivos Supabase eliminados

Write-Host "`n1. Actualizando registro_albergue_screen.dart..." -ForegroundColor Yellow

# Reemplazos para registro_albergue_screen.dart
$registroPath = "lib\screens\registro_albergue_screen.dart"
$registroContent = Get-Content $registroPath -Raw

# Cambiar todas las referencias
$registroContent = $registroContent -replace 'emailController', 'usuarioController'
$registroContent = $registroContent -replace "Correo Electrónico", "Usuario"
$registroContent = $registroContent -replace 'keyboardType: TextInputType\.emailAddress,?\s*', ''

# Eliminar validación de email
$registroContent = $registroContent -replace '(?s)// Validar formato de email.*?return;\s*}', ''

# Eliminar imports de Supabase
$registroContent = $registroContent -replace "import '../services/supabase_service.dart';?\s*", ''

# Eliminar bloques de Supabase signup/signin
$registroContent = $registroContent -replace '(?s)// Crear cuenta en Supabase Auth.*?catch \(e\) \{.*?}', ''
$registroContent = $registroContent -replace '(?s)// Solo ofrecer MFA si email ya confirmado.*?}', ''

Set-Content $registroPath $registroContent -NoNewline

Write-Host "✓ registro_albergue_screen.dart actualizado" -ForegroundColor Green

Write-Host "`n2. Actualizando mfa_verification_screen.dart..." -ForegroundColor Yellow

# mfa_verification_screen.dart
$verificationPath = "lib\screens\mfa_verification_screen.dart"
if (Test-Path $verificationPath) {
    $verificationContent = Get-Content $verificationPath -Raw
    
    # Remover imports de Supabase
    $verificationContent = $verificationContent -replace "import 'package:supabase_flutter.*';\s*", ''
    $verificationContent = $verificationContent -replace "import '../services/supabase_service.dart';\s*", ''
    
    Set-Content $verificationPath $verificationContent -NoNewline
    Write-Host "✓ mfa_verification_screen.dart actualizado" -ForegroundColor Green
}

Write-Host "`n3. Actualizando dashboard_screen.dart..." -ForegroundColor Yellow

$dashboardPath = "lib\screens\dashboard_screen.dart"
$dashboardContent = Get-Content $dashboardPath -Raw

# Eliminar import de Supabase
$dashboardContent = $dashboardContent -replace "import '../services/supabase_service.dart';\s*", ''

# Eliminar variable _popupShown
$dashboardContent = $dashboardContent -replace '\s*bool _popupShown = false;\s*', ''

# Eliminar método _showUnverifiedEmailPopupIfNeeded completo
$dashboardContent = $dashboardContent -replace '(?s)void _showUnverifiedEmailPopupIfNeeded\(\).*?}\s*}', ''

# Simplificar initState
$dashboardContent = $dashboardContent -replace '(?s)@override\s*void initState\(\).*?}\s*}', '@override
  void initState() {
    super.initState();
    cargarMascotas();
  }'

# Eliminar validaciones de Supabase en botón de seguridad
$dashboardContent = $dashboardContent -replace '(?s)final supaUser = SupabaseService\.currentUser;.*?return;\s*}\s*', ''

Set-Content $dashboardPath $dashboardContent -NoNewline
Write-Host "✓ dashboard_screen.dart actualizado" -ForegroundColor Green

Write-Host "`n4. Actualizando albergue_provider.dart..." -ForegroundColor Yellow

$providerPath = "lib\providers\albergue_provider.dart"
$providerContent = Get-Content $providerPath -Raw

# Eliminar import
$providerContent = $providerContent -replace "import '../services/supabase_service.dart';\s*", ''

# Eliminar llamada a Supabase en login
$providerContent = $providerContent -replace '(?s)// Iniciar sesión en Supabase.*?catch \(_\) \{\}', ''

Set-Content $providerPath $providerContent -NoNewline
Write-Host "✓ albergue_provider.dart actualizado" -ForegroundColor Green

Write-Host "`n5. Actualizando main.dart..." -ForegroundColor Yellow

$mainPath = "lib\main.dart"
$mainContent = Get-Content $mainPath -Raw

# Eliminar import
$mainContent = $mainContent -replace "import 'package:adopta_un_amigo/services/supabase_service.dart';\s*", ''

# Eliminar bloque de inicialización Supabase
$mainContent = $mainContent -replace '(?s)// Inicializar Supabase.*?}\s*}', ''

# Eliminar seed de test albergues
$mainContent = $mainContent -replace '\s*// Insertar cuentas de prueba.*?\s*await DBHelper\.insertTestAlbergues\(\);\s*', ''

Set-Content $mainPath $mainContent -NoNewline
Write-Host "✓ main.dart actualizado" -ForegroundColor Green

Write-Host "`n6. Actualizando db_helper.dart..." -ForegroundColor Yellow

$dbPath = "lib\database\db_helper.dart"
$dbContent = Get-Content $dbPath -Raw

# Eliminar método insertTestAlbergues completo
$dbContent = $dbContent -replace '(?s)/// Inserta cuentas de prueba.*?}\s*}', ''

Set-Content $dbPath $dbContent -NoNewline
Write-Host "✓ db_helper.dart actualizado" -ForegroundColor Green

Write-Host "`n=== ¡Reversión Completada! ===" -ForegroundColor Green
Write-Host "`nSiguientes pasos:" -ForegroundColor Cyan
Write-Host "1. Ejecutar: flutter clean"
Write-Host "2. Ejecutar: flutter pub get"
Write-Host "3. Ejecutar: flutter run"
Write-Host "`nSistema restaurado a Usuario + Google Authenticator MFA" -ForegroundColor Yellow
