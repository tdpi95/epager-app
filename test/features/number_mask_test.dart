import 'package:epager_app/features/forwarding/number_mask.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Same cases as the board's rule in protocol.md §5.
  test('numbers of 4+ digits become ****, shorter ones stay', () {
    expect(maskNumbers('123'), '123');
    expect(maskNumbers('1234'), '****');
    expect(maskNumbers('12345'), '****');
    expect(maskNumbers('Your code is 483921.'), 'Your code is ****.');
  });

  test('a single . or , between digits joins one number', () {
    expect(maskNumbers('1.234'), '****');
    expect(maskNumbers('1,234,567'), '****');
    expect(maskNumbers('Balance 12,500.75 VND'), 'Balance **** VND');
    expect(maskNumbers('1.2.3'), '1.2.3');
    expect(maskNumbers('12..34'), '12..34');
    expect(maskNumbers('Total: 12, 34'), 'Total: 12, 34');
  });

  test('each number is judged on its own and other text is untouched', () {
    expect(maskNumbers('12 3456 78'), '12 **** 78');
    expect(maskNumbers('Đơn #99 gồm 2024 món'), 'Đơn #99 gồm **** món');
    expect(maskNumbers(''), '');
    expect(maskNumbers('no digits'), 'no digits');
  });
}
