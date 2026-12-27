// Reglas de caja: importes en céntimos. Escribir únicamente dentro de Shop.commit.
import 'package:pos_pro/data/store.dart';

bool isCashMethod(Shop shop, String method) =>
    method == 'Efectivo' || shop.find('payments', method)?['kind'] == 'Efectivo';

bool isCardMethod(Shop shop, String method) =>
    method.toLowerCase() == 'tarjeta' ||
    shop.find('payments', method)?['kind'] == 'Tarjeta';

int methodAmount(Data row, String field, String method) =>
    number((row[field] as Map?)?[method]).round();

int sumAmounts(Data row, String key) => ((row[key] as Map?) ?? {})
    .values.fold<int>(0, (sum, value) => sum + number(value).round());

/// No confunde un campo vacío con cero; acepta coma o punto decimal.
int? cashInput(String text) {
  final value = text.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,9}(\.\d{0,2})?$').hasMatch(value)) return null;
  final parts = value.split('.');
  return int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
}

String? cashSessionId(Data session) =>
    (session['shiftId'] ?? session['_id'])?.toString();

class CashRepository {
  final Shop shop;
  const CashRepository(this.shop);

  List<String> get boxes => shop.names('boxes').toSet().toList();

  /// Solo recupera una instalación sin cajas activas. No borra ni renombra
  /// registros ni habilita otras cajas antiguas.
  void ensureDefaultBox() {
    if (boxes.isNotEmpty) return;
    final row = shop.find('boxes', 'Caja principal');
    if (row == null) {
      shop.rows('boxes').add({'name': 'Caja principal', 'status': 'Activo'});
    } else {
      row['status'] = 'Activo';
    }
  }

  List<String> methods([Data? session]) => <String>{
    'Efectivo',
    ...shop.names('payments'),
    if (session != null)
      for (final key in [
        'openingMethods', 'paymentTotals', 'collections', 'methodMoves',
        'expectedMethods', 'countMethods', 'methodKinds',
      ])
        ...((session[key] as Map?) ?? {}).keys.map((e) => e.toString()),
  }.where((m) => m.isNotEmpty).toList();

  bool physical(String name, [Data? session]) =>
      ((session?['methodKinds'] as Map?)?[name] == 'Efectivo') ||
      isCashMethod(shop, name);

  bool card(String name, [Data? session]) =>
      ((session?['methodKinds'] as Map?)?[name] == 'Tarjeta') ||
      isCardMethod(shop, name);

  List<String> digitalMethods([Data? session]) => methods(session)
      .where((m) => !physical(m, session) && !card(m, session)).toList();

  List<String> get movementMethods => <String>{
    'Efectivo',
    ...shop.names('payments').where((m) => !isCardMethod(shop, m) &&
        !isCashMethod(shop, m)),
  }.toList();

  List<Data> history({String? box}) => shop.rows('sessions')
      .where((v) => v['end'] != null && v['cancelledAt'] == null && (box == null || v['box'] == box))
      .toList()
    ..sort((a, b) => b['end'].toString().compareTo(a['end'].toString()));

  /// Tope del fondo inicial. El saldo que ya quedó del turno anterior siempre
  /// se puede usar, aunque lo supere.
  int openingLimit(String box) {
    final left = suggestedOpening(box);
    return left > maxMoney ? left : maxMoney;
  }

  int suggestedOpening(String box) =>
      number(history(box: box).firstOrNull?['remainingCash']).round();

  bool sameSession(Data? a, Data? b) {
    if (a == null || b == null) return a == b;
    final id = cashSessionId(a);
    return identical(a, b) || (id != null && id == cashSessionId(b));
  }

  /// Los registros nuevos llevan ID de turno; para antiguos, usa fecha y caja.
  bool _belongs(Data row, Data session) {
    if (row['box'] != session['box']) return false;
    final rowId = row['sessionId']?.toString();
    if (rowId != null) return rowId == cashSessionId(session);
    if (row['sessionStart'] != null && row['sessionStart'] != session['start']) return false;
    final at = DateTime.tryParse(row['at'].toString());
    if (at == null) return false;
    final candidate = shop.rows('sessions').where((s) {
      if (s['box'] != row['box']) return false;
      final start = DateTime.tryParse(s['start'].toString());
      final end = DateTime.tryParse(s['end'].toString());
      return start != null && !at.isBefore(start) &&
          (end == null || !at.isAfter(end));
    }).firstOrNull;
    return sameSession(candidate, session);
  }

  List<Data> moves(Data session) => shop.rows('registerMoves')
      .where((row) => _belongs(row, session)).toList();

  List<Data> sales(Data session) => shop.rows('sales')
      .where((row) => row['voided'] != true && _belongs(row, session)).toList();

  /// La UI, los cierres y el PDF usan el mismo cálculo.
  Data summary(Data session) {
    if (session['end'] != null && session['cashSummary'] is Map) {
      return {...session, ...Map<String, dynamic>.from(session['cashSummary'] as Map)};
    }
    final periodSales = sales(session);
    final periodMoves = moves(session);
    final receipts = shop.rows('receipts').where((r) => _belongs(r, session));
    final payments = Map<String, dynamic>.from(session['paymentTotals'] as Map? ?? {});
    if (session['paymentTotals'] is! Map) {
      for (final sale in periodSales) {
        for (final e in (sale['payments'] as Map? ?? {}).entries) {
          final m = e.key.toString();
          payments[m] = number(payments[m]).round() + number(e.value).round();
        }
      }
    }
    final collections = Map<String, dynamic>.from(session['collections'] as Map? ?? {});
    if (session['collections'] is! Map) {
      for (final r in receipts) {
        final m = (r['method'] ?? 'Efectivo').toString();
        collections[m] = number(collections[m]).round() + number(r['amount']).round();
      }
    }
    final movementTotals = Map<String, dynamic>.from(session['methodMoves'] as Map? ?? {});
    if (session['methodMoves'] is! Map) {
      for (final row in periodMoves) {
        final m = (row['method'] ?? 'Efectivo').toString();
        movementTotals[m] = number(movementTotals[m]).round() + number(row['amount']).round();
      }
    }
    final enriched = <String,dynamic>{
      ...session, 'paymentTotals': payments, 'collections':collections,
      'methodMoves':movementTotals,
    };
    final labels = methods(enriched);
    int totalFor(String type) => periodMoves
        .where((m) => (m['type'] ?? (number(m['amount']) < 0 ? 'Egreso' : 'Ingreso')) == type)
        .fold<int>(0, (sum, m) => sum + number(m['amount']).round().abs());
    int physicalTotal(String key) => labels.where((m) => physical(m, session))
      .fold<int>(0, (sum, m) => sum + methodAmount(enriched, key, m));
    final physicalIncome = periodMoves.where((m) =>
        physical((m['method'] ?? 'Efectivo').toString(), session) && number(m['amount']) > 0)
      .fold<int>(0, (sum, m) => sum + number(m['amount']).round());
    final physicalOut = periodMoves.where((m) =>
        physical((m['method'] ?? 'Efectivo').toString(), session) && number(m['amount']) < 0)
      .fold<int>(0, (sum, m) => sum - number(m['amount']).round());
    final salesTotal = number(session['total']).round();
    final salesCost = periodSales.fold<int>(0, (sum, sale) => sum +
      (sale['lines'] as List? ?? []).fold<int>(0, (a, line) => a + number(line['cost']).round()));
    final costKnown = periodSales.fold<int>(0, (a, v) => a + number(v['total']).round()) == salesTotal &&
      periodSales.every((v) => (v['lines'] as List? ?? []).isNotEmpty &&
        (v['lines'] as List).every((l) => l['cost'] != null));
    final credit = salesTotal - sumAmounts(enriched, 'paymentTotals');
    return {
      ...enriched,
      'salesCount': periodSales.length,
      'income': sumAmounts(enriched, 'paymentTotals') + sumAmounts(enriched, 'collections'),
      'cashSales': physicalTotal('paymentTotals'),
      'cashCollections': physicalTotal('collections'),
      'cashExtraIn': physicalIncome,
      'cashExtraOut': physicalOut,
      'digitalIncome': sumAmounts(enriched, 'paymentTotals') + sumAmounts(enriched, 'collections')
          - physicalTotal('paymentTotals') - physicalTotal('collections'),
      'credit': credit < 0 ? 0 : credit,
      'expenses': totalFor('Egreso'),
      'withdrawals': totalFor('Retiro'),
      'extraIncome': totalFor('Ingreso'),
      'grossProfit': costKnown ? salesTotal - salesCost : null,
      'netProfit': costKnown ? salesTotal - salesCost - totalFor('Egreso') : null,
      'moves': periodMoves.map((m) => Map<String, dynamic>.from(m)).toList(),
      'methodKinds': {for (final m in labels) m:
        physical(m, session) ? 'Efectivo' : card(m, session) ? 'Tarjeta' : 'Digital'},
      'expectedMethods': {
        for (final m in digitalMethods(enriched))
          m: session['end'] != null && (session['expectedMethods'] as Map?)?.containsKey(m) == true
              ? methodAmount(session, 'expectedMethods', m)
              : ['openingMethods', 'paymentTotals', 'collections', 'methodMoves']
                  .fold<int>(0, (a, k) => a + methodAmount(enriched, k, m)),
      },
    };
  }

  void open(String box, int cash, Map<String,int> digital, String note) {
    if (!boxes.contains(box) || shop.session(box) != null) {
      throw StateError('La caja ya tiene un turno abierto o no existe');
    }
    if (cash < 0 || cash > openingLimit(box) || digital.entries.any((e) =>
        e.value < 0 || e.value > maxMoney || !digitalMethods().contains(e.key))) {
      throw StateError('Revisa los saldos iniciales');
    }
    shop.rows('sessions').insert(0, {
      'shiftId': uid(),
      'box': box, 'start': stamp(), 'opening': cash, 'cash': cash,
      'total': 0, 'note': note.trim(),
      'openingMethods': {'Efectivo': cash, ...digital},
      'paymentTotals': <String,int>{}, 'collections': <String,int>{},
      'methodMoves': <String,int>{},
      'methodKinds': {for(final m in methods()) m: physical(m) ? 'Efectivo' : card(m) ? 'Tarjeta' : 'Digital'},
      'companyLogo': shop.data['company']['image'],
      'companyName': shop.data['company']['name'].toString(),
    });
  }

  /// Una corrección cambia únicamente el fondo inicial, no las ventas ni los
  /// movimientos. Conserva el importe anterior para auditoría.
  void correctOpening(String box, Data session, int cash,
      Map<String, int> digital, String reason) {
    final current = shop.session(box);
    if (current == null || !sameSession(session, current)) {
      throw StateError('El turno cambió');
    }
    if (cash < 0 || cash > openingLimit(box) || reason.trim().isEmpty ||
        digital.entries.any((e) => e.value < 0 || e.value > maxMoney || !digitalMethods(current).contains(e.key))) {
      throw StateError('Revisa los saldos y el motivo');
    }
    final old = number(current['opening']).round();
    final oldDigital = Map<String, dynamic>.from(current['openingMethods'] as Map? ?? {});
    final nextCash = number(current['cash']).round() + cash - old;
    if (nextCash < 0) throw StateError('El fondo dejaría efectivo negativo');
    final metrics = summary(current);
    for (final m in digitalMethods(current)) {
      final next = methodAmount(metrics, 'expectedMethods', m) -
          methodAmount(current, 'openingMethods', m) + (digital[m] ?? 0);
      if (next < 0) throw StateError('El saldo de $m quedaría negativo');
    }
    current['openingCorrections'] = [
      ...(current['openingCorrections'] as List? ?? []),
      {'at': stamp(), 'reason': reason.trim(), 'previousCash': old,
        'previousMethods': oldDigital, 'newCash': cash, 'newMethods': digital},
    ];
    current.addAll({'opening': cash, 'cash': nextCash,
      'openingMethods': {'Efectivo': cash, ...digital}});
  }

  /// Se permite anular únicamente un turno sin operaciones. No borra el
  /// registro: conserva una marca de auditoría, excluida de cierres normales.
  bool canCancel(Data session) =>
      session['end'] == null && number(session['total']) == 0 &&
      number(session['cash']) == number(session['opening']) &&
      sumAmounts(session, 'paymentTotals') == 0 &&
      sumAmounts(session, 'collections') == 0 &&
      sumAmounts(session, 'methodMoves') == 0 &&
      sales(session).isEmpty && moves(session).isEmpty &&
      !shop.rows('receipts').any((r) => _belongs(r, session));

  void cancelOpening(String box, Data session, String reason) {
    final current = shop.session(box);
    if (current == null || !sameSession(session, current) ||
        !canCancel(current) || reason.trim().isEmpty) {
      throw StateError('Solo puedes anular una apertura sin operaciones');
    }
    final at = stamp();
    current.addAll({'end': at, 'cancelledAt': at, 'cancelReason': reason.trim()});
  }

  void move(String box, Data session, String type, String method, int amount, String note) {
    final current = shop.session(box);
    if (!sameSession(session, current) || current == null) {
      throw StateError('El turno cambió');
    }
    if (!['Ingreso', 'Egreso', 'Retiro'].contains(type) ||
        !movementMethods.contains(method) || (type == 'Retiro' && !physical(method, current)) || amount <= 0 || note.trim().isEmpty) {
      throw StateError('Revisa la operación');
    }
    shop.cashMove(box, type == 'Ingreso' ? amount : -amount, note.trim(),
        method: method, type: type);
  }

  void close(String box, Data session, int counted, Map<String,int> digital,
      int remaining, String note) {
    final current = shop.session(box);
    if (!sameSession(session, current) || current == null) throw StateError('El turno cambió');
    if (counted < 0 || remaining < 0 || remaining > counted ||
        digital.entries.any((e) => e.value < 0 || !digitalMethods(current).contains(e.key))) {
      throw StateError('Revisa el conteo y el sencillo que queda en caja');
    }
    final metrics = summary(current);
    final expected = Map<String,dynamic>.from(metrics['expectedMethods'] as Map);
    final cash = number(current['cash']).round();
    current.addAll({
      'end': stamp(), 'count': counted, 'difference': counted - cash,
      'closingNote': note.trim(),
      'countMethods': {'Efectivo': counted, ...digital},
      'differenceMethods': {'Efectivo': counted - cash, for(final e in digital.entries)
        e.key: e.value - number(expected[e.key]).round()},
      'remainingCash': remaining, 'closingWithdrawal': counted - remaining,
      'expectedMethods': {'Efectivo': cash, ...expected},
      'cashSummary': {for(final k in [
        'salesCount','income','cashSales','cashCollections','cashExtraIn',
        'cashExtraOut','digitalIncome','credit','expenses','withdrawals',
        'extraIncome','grossProfit','netProfit','moves','methodKinds',
        'paymentTotals','collections','methodMoves',
      ]) k: metrics[k]},
    });
  }
}
