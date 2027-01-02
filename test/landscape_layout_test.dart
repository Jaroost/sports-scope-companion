import 'package:flutter_test/flutter_test.dart';
import 'package:sports_scope_companion/dashboard/ride_preset.dart';

Map<String, Object?> _cell(Map<String, Object?> block, {int row = 0, int col = 0}) =>
    {'row': row, 'col': col, 'row_span': 1, 'col_span': 1, 'block': block};

const _speed = {'kind': 'metric', 'metric': 'speed'};
const _map = {'kind': 'map'};

RidePreset _preset(Map<String, Object?> page) => RidePreset.parse({
      'key': 'p',
      'pages': [page],
    })!;

Map<String, Object?> _grid(List<Object?> cells, [Object? landscape]) => {
      'kind': 'grid',
      'rows': 2,
      'cols': 2,
      'cells': cells,
      'landscape': ?landscape,
    };

void main() {
  test('sans disposition paysage, le portrait sert dans les deux sens', () {
    final page = _preset(_grid([_cell(_speed)])).pages.single;

    expect((page.layoutFor(landscape: true)! as LapGridLayout).rows, 2);
  });

  test('la disposition paysage ne sert qu\'en paysage', () {
    final page = _preset(_grid([_cell(_speed)], {
      'rows': 1,
      'cols': 3,
      'cells': [_cell(_speed, col: 2)],
    })).pages.single;

    expect((page.layoutFor(landscape: false)! as LapGridLayout).cols, 2);
    expect((page.layoutFor(landscape: true)! as LapGridLayout).cols, 3);
  });

  test('la carte en paysage suit le portrait', () {
    final lost = _preset(_grid([_cell(_map)], {
      'rows': 1,
      'cols': 1,
      'cells': [_cell(_speed)],
    })).pages.single;
    final gained = _preset(_grid([_cell(_speed)], {
      'rows': 1,
      'cols': 2,
      'cells': [_cell(_map), _cell(_speed, col: 1)],
    })).pages.single;

    expect(lost.landscape, isNull);
    expect((gained.landscape! as LapGridLayout).cells, hasLength(1));
  });

  test('une liste paysage garde ses colonnes', () {
    final page = _preset({
      'kind': 'list',
      'blocks': [_speed],
      'landscape': {
        'cols': 2,
        'blocks': [_speed, _speed],
      },
    }).pages.single;

    expect((page.layoutFor(landscape: true)! as LapBlocksLayout).cols, 2);
  });
}
