import 'dart:typed_data';

import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:test/test.dart';

void main() {
  const _dateTimeData = [
    0x07,
    0xCE,
    0x00,
    0x02,
    0x00,
    0x09,
    0x00,
    0x06,
    0x00,
    0x31,
    0x00,
    0x00,
  ];

  group('DataStream tests', () {
    test('Test seek', () {
      final stream = DataStream(data: ByteData(10), length: 10, offset: 0);
      expect(stream.position, 0);
      stream.seek(5);
      expect(stream.position, 5);
    });
    test('Test seek to the end and outside the data', () {
      final stream = DataStream(data: ByteData(10), length: 10, offset: 0);
      stream.seek(10);
      expect(stream.position, 10);
      expect(stream.remaining, 0);
      expect(() => stream.seek(11), throwsA(isA<IccFormatException>()));
      expect(() => stream.seek(-1), throwsA(isA<IccFormatException>()));
      expect(stream.position, 10);
    });
    test('Test limit', () {
      final data = ByteData(10)..setUint8(5, 42);
      final stream = DataStream(data: data, length: 10, offset: 0)..seek(4);
      final limited = stream.limit(6);
      expect(limited.position, 4);
      expect(limited.length, 6);
      expect(limited.remaining, 2);
      limited.skip(1);
      expect(limited.readUnsigned8Number().value, 42);
      expect(limited.readUnsigned8Number, throwsA(isA<IccFormatException>()));
      // The stream it came from is not moved.
      expect(stream.position, 4);
      expect(() => stream.limit(3), throwsArgumentError);
      expect(() => stream.limit(11), throwsArgumentError);
    });
    test('Test a range outside the data', () {
      expect(
        () => DataStream(data: ByteData(10), length: 11, offset: 0),
        throwsArgumentError,
      );
      expect(
        () => DataStream(data: ByteData(10), length: 6, offset: 5),
        throwsArgumentError,
      );
      expect(
        () => DataStream(data: ByteData(10), length: 1, offset: -1),
        throwsArgumentError,
      );
      expect(
        () => DataStream(data: ByteData(10), length: -1, offset: 0),
        throwsArgumentError,
      );
    });
    test('Test readDataTime', () {
      final stream = dataStreamOf(_dateTimeData);
      final value = stream.readDateTime();
      expect(value.year, 1998);
      expect(value.month, 2);
      expect(value.day, 9);
      expect(value.hour, 6);
      expect(value.minute, 49);
      expect(value.second, 0);
      expect(stream.position, 12);
    });
    test('Test read bytes', () {
      final stream = dataStreamOf([0x01, 0x02, 0x03, 0x04, 0x05]);
      stream.seek(1);
      final value = stream.readBytes(3);
      expect(value, [0x02, 0x03, 0x04]);
      expect(stream.position, 4);
    });
    test('Test read bytes from a view that does not start at 0', () {
      final stream = dataStreamOfView([0x01, 0x02, 0x03, 0x04, 0x05]);
      stream.seek(1);
      final value = stream.readBytes(3);
      expect(value, [0x02, 0x03, 0x04]);
      expect(stream.position, 4);
    });
    test('Test read bytes from a view with a stream offset', () {
      final stream = DataStream(
        data: ByteData.sublistView(
          Uint8List.fromList([0xFF, 0xFF, 0x01, 0x02, 0x03, 0x04, 0x05]),
          2,
        ),
        length: 3,
        offset: 2,
      );
      final value = stream.readBytes(2);
      expect(value, [0x03, 0x04]);
      expect(stream.position, 2);
    });
    test('Test read uint64', () {
      final stream = dataStreamOf(_dateTimeData);
      final value = stream.readUnsigned64Number();
      // ignore: avoid_js_rounded_ints
      expect(value.value.toInt(), 562387012058415110);
      expect(stream.position, 8);
    });
    test('Test read uint64 from a view that does not start at 0', () {
      final stream = dataStreamOfView(_dateTimeData);
      final value = stream.readUnsigned64Number();
      // ignore: avoid_js_rounded_ints
      expect(value.value.toInt(), 562387012058415110);
      expect(stream.position, 8);
    });
    test('Test read uint32', () {
      final stream = dataStreamOf(_dateTimeData);
      stream.seek(1);
      final value = stream.readUnsigned32Number();
      expect(value.value, 3456107008);
      expect(stream.position, 5);
    });
    test('Test read uint16', () {
      final stream = dataStreamOf(_dateTimeData);
      stream.seek(1);
      final value = stream.readUnsigned16Number();
      expect(value.value, 52736);
      expect(stream.position, 3);
    });
    test('Test read uint8', () {
      final stream = dataStreamOf(_dateTimeData);
      stream.seek(1);
      final value = stream.readUnsigned8Number();
      expect(value.value, 206);
      expect(stream.position, 2);
    });
    test('Test read signed 15 fixed 16', () {
      final stream = dataStreamOf([0x00, 0x01, 0xF6, 0xD6]);
      final value = stream.readSigned15Fixed16Number();
      expect(value.value, 1 + (63190 / 65536));
      expect(stream.position, 4);
    });
    test('Test read xyz number', () {
      final stream = dataStreamOf([
        0x00,
        0x00,
        0x00,
        0x00,
        0x00,
        0x00,
        0xF6,
        0xD6,
        0x00,
        0x01,
        0x00,
        0x00,
      ]);
      final value = stream.readXYZNumber();
      expect(value.x.value, 0);
      expect(value.y.value, 63190 / 65536);
      expect(value.z.value, 1);
      expect(stream.position, 12);
    });
    test('Test skip', () {
      final stream = DataStream(data: ByteData(10), length: 10, offset: 0);
      expect(stream.position, 0);
      stream.seek(5);
      expect(stream.position, 5);
      stream.skip(3);
      expect(stream.position, 8);
    });
    test('Test sync32', () {
      final stream = DataStream(data: ByteData(10), length: 10, offset: 0);
      stream.seek(3);
      stream.sync32(5);
      // No idea what this is supposed to do
      expect(stream.position, 5);
    });
  });
}

DataStream dataStreamOf(List<int> bytes) {
  final buffer = Uint8List.fromList(bytes).buffer;
  final data = ByteData.view(buffer);
  return DataStream(data: data, length: bytes.length, offset: 0);
}

/// Creates a stream over [bytes] through a view that starts a few bytes into
/// a larger buffer, the way a profile embedded in another file would be.
DataStream dataStreamOfView(List<int> bytes) {
  const padding = 7;
  final buffer = Uint8List(padding + bytes.length + padding)
    ..fillRange(0, padding + bytes.length + padding, 0xEE)
    ..setAll(padding, bytes);
  final data = ByteData.sublistView(buffer, padding, padding + bytes.length);
  return DataStream(data: data, length: bytes.length, offset: 0);
}
