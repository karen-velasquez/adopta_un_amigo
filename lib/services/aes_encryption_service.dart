import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:encrypt/encrypt.dart' as encrypt;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class AESEncryptionService {
  /// Cifra bytes y devuelve bytes cifrados
  static Future<List<int>> encryptBytes(List<int> plainBytes) async {
    final key = await getKey();
    final iv = encrypt.IV.fromLength(16);
    final encrypter = encrypt.Encrypter(encrypt.AES(key));
    final bytes =
        plainBytes is Uint8List ? plainBytes : Uint8List.fromList(plainBytes);
    final encrypted = encrypter.encryptBytes(bytes, iv: iv);
    return encrypted.bytes;
  }

  /// Descifra bytes cifrados y devuelve bytes planos
  static Future<List<int>> decryptBytes(List<int> encryptedBytes) async {
    final key = await getKey();
    final iv = encrypt.IV.fromLength(16);
    final encrypter = encrypt.Encrypter(encrypt.AES(key));
    final bytes =
        encryptedBytes is Uint8List
            ? encryptedBytes
            : Uint8List.fromList(encryptedBytes);
    final decrypted = encrypter.decryptBytes(encrypt.Encrypted(bytes), iv: iv);
    return decrypted;
  }

  static const _keyStorageKey = 'aes_encryption_key';
  static final _storage = const FlutterSecureStorage();
  static encrypt.Key? _cachedKey;

  /// Obtiene o genera la clave AES y la almacena de forma segura
  static Future<encrypt.Key> getKey() async {
    if (_cachedKey != null) return _cachedKey!;
    String? base64Key = await _storage.read(key: _keyStorageKey);
    if (base64Key == null) {
      final key = List<int>.generate(32, (_) => Random.secure().nextInt(256));
      base64Key = base64Encode(key);
      await _storage.write(key: _keyStorageKey, value: base64Key);
    }
    _cachedKey = encrypt.Key(base64Decode(base64Key));
    return _cachedKey!;
  }

  /// Cifra un texto plano y devuelve el texto cifrado en base64
  static Future<String> encryptText(String plainText) async {
    final key = await getKey();
    final iv = encrypt.IV.fromLength(16);
    final encrypter = encrypt.Encrypter(encrypt.AES(key));
    final encrypted = encrypter.encrypt(plainText, iv: iv);
    return encrypted.base64;
  }

  /// Descifra un texto cifrado en base64 y devuelve el texto plano
  static Future<String> decryptText(String encryptedText) async {
    final key = await getKey();
    final iv = encrypt.IV.fromLength(16);
    final encrypter = encrypt.Encrypter(encrypt.AES(key));
    final decrypted = encrypter.decrypt64(encryptedText, iv: iv);
    return decrypted;
  }
}
