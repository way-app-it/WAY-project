import 'package:flutter/material.dart' show Icons;
import 'package:flutter_test/flutter_test.dart';
import 'package:way/data/dates.dart';
import 'package:way/models/app_data.dart';
import 'package:way/models/models.dart';
import 'package:way/widgets/day_chart.dart';

const _home = Place(
    id: 'home',
    name: 'Casa',
    glyphKey: 'home',
    description: '',
    useCore: true,
    taskIds: []);
const _office = Place(
    id: 'office',
    name: 'Ufficio',
    glyphKey: 'work',
    description: '',
    useCore: true,
    taskIds: []);

AppData _data({String? active, Map<String, String> placeLast = const {}}) =>
    AppData(
      tasks: const [],
      coreIds: const [],
      places: const [_home, _office],
      activePlaceId: active,
      log: const {},
      range: TrendRange.week,
      onboarding: OnboardingState.start,
      placeLast: placeLast,
    );

String _k(int ago) => Dates.key(Dates.addDays(Dates.today(), -ago));

void main() {
  test('withScopeRecorded registra l\'ambiente attivo di oggi', () {
    final d = _data(active: 'office').withScopeRecorded();
    expect(d.placeLast[_k(0)], 'office');
    final none = _data().withScopeRecorded();
    expect(none.placeLast[_k(0)], '');
  });

  test('placeLast sopravvive al JSON', () {
    final d = _data(placeLast: {_k(3): 'home', _k(2): ''});
    final back = AppData.fromJson(d.toJson());
    expect(back.placeLast, {_k(3): 'home', _k(2): ''});
  });

  test('buildDayPoints segna il cambio d\'ambiente fra due punti', () {
    final data = _data(active: 'office', placeLast: {
      _k(4): 'home',
      _k(3): 'home',
      // 2 giorni fa: nessun dato (taglio), l'ambiente cambia lo stesso.
      _k(2): 'office',
      _k(1): 'office',
    });
    final pts = buildDayPoints(
      first: Dates.addDays(Dates.today(), -5),
      last: Dates.today(),
      value: (d) => Dates.key(d) == _k(2) ? null : 1,
      env: (d) {
        final m = data.placeMarkOn(d);
        return m == null ? null : (
                key: m.id,
                label: m.name ?? '',
                icon: Icons.home_outlined
              );
      },
    );
    // 5 giorni fa non e' registrato: nessun segno, ne' sul successivo.
    expect(pts.map((p) => p.envChange).toList(),
        [null, null, null, 'Ufficio', null]);
    expect(pts[3].cutBefore, 1);
  });
}
