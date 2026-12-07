import 'package:flutter_test/flutter_test.dart';

import '../../tools/codegen/gen_builtin_faces.dart' show generate;

void main() {
  test('options: per board, only used ones, known types; bool defaults become 0/1', () {
    final source = generate([
      {
        'meta': {'id': 'x.face', 'name': 'Face', 'name_vi': 'Mặt'},
        'options': [
          {'id': 1, 'type': 'toggle', 'label': 'Weather', 'default': false},
          {'id': 2, 'type': 'gradient', 'label': 'Newer type', 'default': 0},
          {
            'id': 3,
            'type': 'colour',
            'label': 'Accent',
            'label_vi': 'Nhấn',
            'default': 1,
            'choices': [
              {'label': 'Red', 'colour': '#FF0000'},
              {'label': 'Blue', 'label_vi': 'Xanh', 'colour': '#0000ff'},
            ],
          },
        ],
        'boards': {
          'paper': {
            'elements': [
              {
                'kind': 'text',
                'visible_if': [
                  {'option': 1, 'equals': 1},
                  {'source_has': 'weather'},
                ],
              },
            ],
          },
          'lcd': {
            'elements': [
              {'kind': 'rect', 'colour_option': 3},
              {
                'kind': 'text',
                'visible_if': [
                  {'option': 2, 'equals': 1},
                ],
              },
            ],
          },
        },
      },
    ]);
    final paper = source.substring(source.indexOf("'paper'"), source.indexOf("'lcd'"));
    final lcd = source.substring(source.indexOf("'lcd'"));
    expect(paper, contains("en: 'Weather'"));
    expect(paper, contains('defaultValue: 0'));
    expect(paper, isNot(contains('Accent')));
    expect(lcd, isNot(contains('Weather')));
    expect(lcd, isNot(contains('Newer type')));
    expect(lcd, contains("FaceChoice(en: 'Red', vi: 'Red', colour: 0xff0000)"));
    expect(lcd, contains("FaceChoice(en: 'Blue', vi: 'Xanh', colour: 0x0000ff)"));
  });
}
