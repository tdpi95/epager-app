import 'dart:io';

import 'package:epager_app/features/clock_faces/face_options.dart';
import 'package:epager_app/features/clock_faces/face_previews.g.dart';
import 'package:epager_app/protocol/protocol.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('decode: id/value pairs; a trailing odd byte is ignored', () {
    expect(decodeFaceOptions(''), isEmpty);
    expect(decodeFaceOptions('0100030a'), {1: 0, 3: 10});
    expect(decodeFaceOptions('010002'), {1: 0});
  });

  test('set: replaces the pair, keeps the others (unknown ids too) in order, appends', () {
    expect(setFaceOption('', 2, 0), '0200');
    expect(setFaceOption('0100090102010301', 1, 1), '0901020103010101');
    expect(setFaceOption('0100', 3, 255), '010003ff');
  });

  test('set: stays within the 16 pairs of the key', () {
    final full = [for (var i = 1; i <= 16; i++) '${i.toRadixString(16).padLeft(2, '0')}00'].join();
    final out = setFaceOption(full, 20, 1);
    expect(out.length, 64);
    expect(out.endsWith('1401'), isTrue);
  });

  test('value in effect: stored, else the default; out of range counts as the default', () {
    const toggle = FaceOption(
      id: 1,
      type: FaceOptionType.toggle,
      en: 'Date',
      vi: 'Ngày',
      defaultValue: 1,
    );
    expect(toggle.valueIn({}), 1);
    expect(toggle.valueIn({1: 0}), 0);
    expect(toggle.valueIn({1: 2}), 1);
    const colour = FaceOption(
      id: 3,
      type: FaceOptionType.colour,
      en: 'Digits',
      vi: 'Màu số',
      defaultValue: 0,
      choices: [
        FaceChoice(en: 'Cyan', vi: 'Xanh lơ', colour: 0x22d3ee),
        FaceChoice(en: 'Amber', vi: 'Hổ phách', colour: 0xf59e0b),
      ],
    );
    expect(colour.max, 1);
    expect(colour.valueIn({3: 1}), 1);
    expect(colour.valueIn({3: 5}), 0);
  });

  test("built-in options per board: only those the board's elements use", () {
    List<int> ids(String face, String board) => [for (final o in faceOptionsFor(face, board)) o.id];
    expect(ids('epager.big', 'lcd'), [1, 2, 3]);
    expect(ids('epager.big', 'paper'), [1, 2], reason: 'Paper draws the digits in black');
    expect(ids('epager.night', 'paper'), isEmpty, reason: 'no Paper version');
    expect(faceOptionsFor('', 'paper'), isEmpty, reason: 'Classic has no options');
    expect(faceOptionsFor('gallery.retro', 'lcd'), isEmpty, reason: 'no source in the app');
    final digits = faceOptionsFor('epager.big', 'lcd').last;
    expect(digits.type, FaceOptionType.colour);
    expect(digits.choices.map((c) => c.colour), [0x22d3ee, 0xf59e0b, 0x4ade80, 0xffffff]);
  });

  test('preview: the one drawn with the values in effect', () {
    const dir = 'assets/clock_faces';
    expect(facePreviewAsset('paper', '', {}), '$dir/paper/classic.png');
    expect(facePreviewAsset('paper', 'epager.big', {}), '$dir/paper/epager.big.png');
    expect(facePreviewAsset('paper', 'epager.big', {1: 1, 2: 1}), '$dir/paper/epager.big.png');
    expect(facePreviewAsset('paper', 'epager.big', {2: 0}), '$dir/paper/epager.big_1-1_2-0.png');
    // Out of range counts as the default (as on the board); an id the board does not use is ignored.
    expect(facePreviewAsset('paper', 'epager.big', {2: 7, 3: 2}), '$dir/paper/epager.big.png');
    expect(facePreviewAsset('lcd', 'epager.big', {3: 1}), '$dir/lcd/epager.big_1-1_2-1_3-1.png');
    expect(facePreviewAsset('lcd', 'epager.minimal', {}), isNull, reason: 'Paper only');
    expect(facePreviewAsset('paper', 'acme.unknown', {}), isNull);
  });

  test('preview: a combination that was not rendered falls back to the default options', () {
    const previews = {
      'paper': {
        'epager.big': {'1-1_2-1': 'default.png'},
      },
    };
    expect(facePreviewAsset('paper', 'epager.big', {2: 0}, previews: previews), 'default.png');
  });

  test('previews: every combination of every built-in face option, and each file exists', () {
    for (final MapEntry(key: board, value: faces) in clockFacePreviews.entries) {
      for (final MapEntry(key: id, value: byKey) in faces.entries) {
        final options = faceOptionsFor(id, board);
        final combinations = options.fold(1, (n, o) => n * (o.max + 1));
        expect(byKey, hasLength(combinations), reason: '$board $id');
        expect(byKey.values.first, facePreviewAsset(board, id, {}), reason: 'default first');
        for (final path in byKey.values) {
          expect(File(path).existsSync(), isTrue, reason: path);
        }
      }
    }
  });
}
