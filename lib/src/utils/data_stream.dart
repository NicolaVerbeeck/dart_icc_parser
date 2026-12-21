import 'dart:typed_data';

import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/color_profile_primitives.dart';

/// Data provider class that automatically increments its reading position
/// upon reading data.
///
/// Every read is checked against the length of the stream: reading past its
/// end throws an [IccFormatException], so a truncated or malformed profile
/// fails with that exception instead of a [RangeError].
class DataStream {
  final ByteData _data;
  final int _length;
  final int _offset;
  int _position = 0;

  /// The current reading position in side the data stream. Use [seek] to
  /// directly manipulate this value.
  int get position => _position;

  /// The number of bytes in the stream.
  int get length => _length;

  /// The number of bytes from [position] to the end of the stream.
  int get remaining => _length - _position;

  /// Creates a new data stream over [_length] bytes of [_data], starting
  /// [_offset] bytes into it. Throws an [ArgumentError] if that range does
  /// not lie inside [_data].
  DataStream({
    required this._data,
    required this._length,
    required this._offset,
  }) {
    if (_offset < 0 || _length < 0 || _offset + _length > _data.lengthInBytes) {
      throw ArgumentError(
        'Offset $_offset and length $_length do not fit in '
        '${_data.lengthInBytes} bytes of data',
      );
    }
  }

  /// A stream over the first [end] bytes of this one, at [position]: reading
  /// past [end] throws an [IccFormatException]. Positions are the same in
  /// both streams. Throws an [ArgumentError] if [end] is past the end of
  /// this stream or before [position].
  DataStream limit(int end) {
    if (end < _position || end > _length) {
      throw ArgumentError.value(
        end,
        'end',
        'Must be from $_position to $_length',
      );
    }
    return DataStream(data: _data, length: end, offset: _offset)
      .._position = _position;
  }

  /// Seeks to the requested [position] in the data stream: from 0 to the
  /// length of the stream, which is the position after the last byte.
  /// Note: the seek is absolute, not relative to the current position.
  void seek(int position) {
    if (position < 0 || position > _length) {
      throw IccFormatException(
        'Position $position is outside the $_length bytes of data',
        offset: _position,
      );
    }
    _position = position;
  }

  /// Throws an [IccFormatException] unless [count] more bytes can be read.
  ///
  /// Parsers call this before allocating for a count read from the data, so
  /// that a corrupt count fails fast instead of allocating huge buffers.
  void ensureAvailable(int count) {
    if (count < 0 || count > remaining) {
      throw IccFormatException(
        'Needs $count bytes but only $remaining are left',
        offset: _position,
      );
    }
  }

  /// Returns the offset in [_data] of the next [count] bytes and moves past
  /// them.
  int _take(int count) {
    ensureAvailable(count);
    final start = _offset + _position;
    _position += count;
    return start;
  }

  /// Reads a [DateTimeNumber]
  DateTimeNumber readDateTime() =>
      DateTimeNumber.fromBytes(_data, offset: _take(12));

  /// Reads [length] bytes into a [Uint8List]
  ///
  /// The returned list is a view on the underlying data, not a copy.
  Uint8List readBytes(int length) {
    final start = _take(length);
    // Go through the view itself rather than its buffer: [_data] does not
    // necessarily start at the beginning of its buffer.
    return Uint8List.sublistView(_data, start, start + length);
  }

  /// Reads an [Unsigned64Number]
  Unsigned64Number readUnsigned64Number() =>
      Unsigned64Number.fromBytes(_data, offset: _take(8));

  /// Reads an [Unsigned32Number]
  Unsigned32Number readUnsigned32Number() =>
      Unsigned32Number.fromBytes(_data, offset: _take(4));

  /// Reads an [Unsigned16Number]
  Unsigned16Number readUnsigned16Number() =>
      Unsigned16Number.fromBytes(_data, offset: _take(2));

  /// Reads an [Unsigned8Number]
  Unsigned8Number readUnsigned8Number() =>
      Unsigned8Number.fromBytes(_data, offset: _take(1));

  /// Reads a [Signed15Fixed16Number]
  Signed15Fixed16Number readSigned15Fixed16Number() =>
      Signed15Fixed16Number.fromBytes(_data, offset: _take(4));

  /// Reads an [XYZNumber]
  XYZNumber readXYZNumber() => XYZNumber.fromBytes(_data, offset: _take(12));

  /// Skip [numberOfBytes] bytes.
  /// Equivalent to calling [seek] with the current [position]+[numberOfBytes].
  void skip(int numberOfBytes) {
    seek(position + numberOfBytes);
  }

  /// Moves the read position up to a multiple of 4, counted from [offset]:
  /// only `offset & 3` matters.
  void sync32(int offset) {
    final updatedOffset = offset & 0x3;
    final pos = ((position - updatedOffset + 3) >> 2) << 2;
    seek(pos + updatedOffset);
  }
}
