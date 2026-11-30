import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travel_planner/core/offline/offline_edits.dart';
import 'package:travel_planner/features/notifications/data/notifications_repository.dart';
import 'package:travel_planner/features/trips/application/budget.dart';
import 'package:travel_planner/features/trips/data/trip_models.dart';

import 'fake_server.dart';
import 'fakes_notifications.dart';
import 'fakes_trips.dart';
import 'helpers.dart';

/// Budget di prova: 300 € a persona, di cui 150 per dormire e 30 per mangiare.
const sampleBudget = TripBudget(
  totalCents: 30000,
  perPerson: true,
  categories: [CategoryBudget(ExpenseCategory.lodging, 15000), CategoryBudget(ExpenseCategory.food, 3000)],
);

void main() {
  group('M24: budget previsto', () {
    test('confronto con lo speso, per il gruppo e per categoria', () async {
      final trip = await FakeTripsRepository(withBudget: true, budget: sampleBudget).get('t-roma');
      final plan = BudgetPlan.of(trip, BudgetSummary.of(trip), DateTime(2027, 3, 1))!;

      // Tre persone: 900 € per il gruppo, spesi 877,05.
      expect((plan.people, plan.plannedCents, plan.spentCents, plan.remainingCents), (3, 90000, 87705, 2295));
      expect(plan.status, BudgetStatus.warning);
      expect(plan.forecastCents, isNull);
      expect([for (final c in plan.categories) (c.category, c.plannedCents, c.spentCents, c.status)], [
        (ExpenseCategory.lodging, 45000, 54000, BudgetStatus.over),
        (ExpenseCategory.food, 9000, 8650, BudgetStatus.warning),
      ]);
    });

    test('senza totale vale la somma delle categorie; senza budget niente confronto', () async {
      final trip = await FakeTripsRepository(withBudget: true, budget: const TripBudget(categories: [CategoryBudget(ExpenseCategory.food, 12000)])).get('t-roma');
      final plan = BudgetPlan.of(trip, BudgetSummary.of(trip), DateTime(2027, 3, 1))!;
      expect((plan.plannedCents, plan.status), (12000, BudgetStatus.over));

      final none = await FakeTripsRepository(withBudget: true).get('t-roma');
      expect(BudgetPlan.of(none, BudgetSummary.of(none), DateTime(2027, 3, 1)), isNull);
    });

    test('a viaggio in corso la stima a fine viaggio segue il ritmo di spesa', () async {
      final trip = await FakeTripsRepository(withBudget: true, budget: sampleBudget).get('t-roma');
      final summary = BudgetSummary.of(trip);
      // Secondo giorno su tre: 877,05 × 3 / 2.
      expect(BudgetPlan.of(trip, summary, DateTime(2027, 4, 11, 18))!.forecastCents, 131558);
      // Primo giorno: × 3; ultimo giorno e dopo: niente stima, conta lo speso.
      expect(BudgetPlan.of(trip, summary, DateTime(2027, 4, 10))!.forecastCents, 263115);
      expect(BudgetPlan.of(trip, summary, DateTime(2027, 4, 12))!.forecastCents, isNull);
      expect(BudgetPlan.of(trip, summary, DateTime(2027, 5, 1))!.forecastCents, isNull);
    });

    test('si imposta e si toglie anche offline', () {
      final edited = applyOffline(tripJson(), 'PUT', '/api/trips/t-1/budget', {
        ...sampleBudget.toJson(),
        'baseVersion': 5,
      })!;
      expect(edited.label, 'Modifica del budget');
      final budget = Trip.fromJson(edited.trip).budget!;
      expect((budget.totalCents, budget.perPerson, budget.categoryCents(ExpenseCategory.lodging), budget.categoryCents(ExpenseCategory.food)),
          (30000, true, 15000, 3000));

      final removed = applyOffline(edited.trip, 'PUT', '/api/trips/t-1/budget', {'baseVersion': 6})!;
      expect(Trip.fromJson(removed.trip).budget, isNull);
    });
  });

  group('M24: schermate', () {
    Future<void> openBudget(WidgetTester tester) async {
      await tester.tap(find.text('Roma in primavera'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(findSection('Spese'));
      await tester.pumpAndSettle();
      await tester.tap(findSection('Spese'));
      await tester.pumpAndSettle();
    }

    testWidgets('fissare un budget a persona, vederlo confrontato con lo speso e toglierlo', (tester) async {
      final trips = FakeTripsRepository(withBudget: true);
      await pumpApp(tester, size: desktopSize, storage: FakeTokenStorage('refresh'), trips: trips);
      await openBudget(tester);

      await tester.tap(find.byKey(const Key('set-budget')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-budget')));
      await tester.pumpAndSettle();
      expect(find.text('Indica il totale o almeno una categoria.'), findsOneWidget);

      await tester.tap(find.text('A persona'));
      await tester.enterText(find.byKey(const Key('budget-plan-total')), '300');
      await tester.pumpAndSettle();
      expect(find.text('900,00 € per il gruppo (3 persone)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('budget-show-categories')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('budget-category-Lodging')), '150');
      await tester.tap(find.byKey(const Key('save-budget')));
      await tester.pumpAndSettle();

      expect((trips.budget!.totalCents, trips.budget!.perPerson, trips.budget!.categoryCents(ExpenseCategory.lodging)), (30000, true, 15000));
      expect(find.text('Speso 877,05 € di 900,00 €'), findsOneWidget);
      expect(find.text('Restano 22,95 €'), findsOneWidget);
      expect(find.text('540,00 € / 450,00 €'), findsOneWidget);

      await tester.tap(find.byKey(const Key('edit-budget')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byKey(const Key('budget-plan-total'))).controller!.text, '300,00');
      await tester.ensureVisible(find.byKey(const Key('remove-budget')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('remove-budget')));
      await tester.pumpAndSettle();
      expect(trips.budget, isNull);
      expect(find.byKey(const Key('budget-plan')), findsNothing);
      expect(find.byKey(const Key('set-budget')), findsOneWidget);
    });

    testWidgets('la notifica del budget superato apre le spese', (tester) async {
      final notifications = FakeNotificationsRepository()
        ..items.add(AppNotification(
          id: 'n-b', kind: NotificationKind.budgetExceeded, tripId: 't-roma', tripName: 'Roma in primavera', actorName: 'Marco Rossi',
          amountCents: 90000, currency: 'EUR', count: 1, createdAt: notificationsNow, read: false,
        ));
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'), notifications: notifications);
      await tester.tap(find.text('Notifiche'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Le spese hanno superato il budget (900,00 €)'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('set-budget')), findsOneWidget);
    });

    testWidgets('chi può solo vedere vede il budget ma non lo cambia', (tester) async {
      await pumpApp(tester, size: mobileSize, storage: FakeTokenStorage('refresh'),
          trips: FakeTripsRepository(withBudget: true, role: TripRole.viewer, budget: const TripBudget(totalCents: 80000)));
      await openBudget(tester);
      expect(find.text('Sforato di 77,05 €'), findsOneWidget);
      expect(find.byKey(const Key('edit-budget')), findsNothing);
    });
  });
}
