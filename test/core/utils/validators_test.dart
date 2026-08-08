import 'package:flutter_test/flutter_test.dart';
import 'package:intent_app/core/utils/validators.dart';

void main() {
  group('validatePort', () {
    test('returns true for valid port range boundaries', () {
      expect(validatePort(1), isTrue);
      expect(validatePort(65535), isTrue);
      expect(validatePort(9100), isTrue);
    });

    test('returns false for out-of-range values', () {
      expect(validatePort(0), isFalse);
      expect(validatePort(-1), isFalse);
      expect(validatePort(65536), isFalse);
    });
  });

  group('validateTimeout', () {
    test('returns true for valid timeout range boundaries', () {
      expect(validateTimeout(3), isTrue);
      expect(validateTimeout(30), isTrue);
      expect(validateTimeout(5), isTrue);
    });

    test('returns false for out-of-range values', () {
      expect(validateTimeout(2), isFalse);
      expect(validateTimeout(31), isFalse);
      expect(validateTimeout(0), isFalse);
      expect(validateTimeout(-1), isFalse);
    });
  });

  group('validateIpAddress', () {
    test('returns true for valid IPv4 addresses', () {
      expect(validateIpAddress('192.168.1.100'), isTrue);
      expect(validateIpAddress('0.0.0.0'), isTrue);
      expect(validateIpAddress('255.255.255.255'), isTrue);
      expect(validateIpAddress('10.0.0.1'), isTrue);
    });

    test('returns false for malformed IPv4 addresses', () {
      expect(validateIpAddress('256.0.0.1'), isFalse);
      expect(validateIpAddress('192.168.1'), isFalse);
      expect(validateIpAddress('192.168.1.1.1'), isFalse);
      expect(validateIpAddress('999.999.999.999'), isFalse);
    });

    test('returns true for valid hostnames', () {
      expect(validateIpAddress('printer.local'), isTrue);
      expect(validateIpAddress('my-printer'), isTrue);
    });

    test('returns false for empty or whitespace-only strings', () {
      expect(validateIpAddress(''), isFalse);
      expect(validateIpAddress('   '), isFalse);
    });
  });

  group('validateMacAddress', () {
    test('returns true for valid MAC address formats', () {
      expect(validateMacAddress('AA:BB:CC:DD:EE:FF'), isTrue);
      expect(validateMacAddress('aa:bb:cc:dd:ee:ff'), isTrue);
      expect(validateMacAddress('00:1A:2B:3C:4D:5E'), isTrue);
    });

    test('returns false for invalid MAC address formats', () {
      expect(validateMacAddress('AA:BB:CC:DD:EE'), isFalse);
      expect(validateMacAddress('AABBCCDDEEFF'), isFalse);
      expect(validateMacAddress('GG:BB:CC:DD:EE:FF'), isFalse);
      expect(validateMacAddress(''), isFalse);
      expect(validateMacAddress('AA-BB-CC-DD-EE-FF'), isFalse);
    });
  });
}
