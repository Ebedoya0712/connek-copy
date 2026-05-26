import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/agenda_service.dart';

/// Combined day view: bookings + blocks + note for a given (businessId, day).
final dayOverviewProvider = FutureProvider.family
    .autoDispose<Map<String, dynamic>?, ({int businessId, DateTime day})>((ref, args) {
  return ref.watch(agendaServiceProvider).getDayOverview(
        businessId: args.businessId,
        day: args.day,
      );
});

/// Blocks in a date range — used by week/list views.
final blocksRangeProvider = FutureProvider.family
    .autoDispose<List<Map<String, dynamic>>, ({int businessId, DateTime start, DateTime end})>(
  (ref, args) => ref.watch(agendaServiceProvider).listBlocks(
        businessId: args.businessId,
        start: args.start,
        end: args.end,
      ),
);

/// Day notes in a range — used to show rating dots across the month.
final dayNotesRangeProvider = FutureProvider.family
    .autoDispose<List<Map<String, dynamic>>, ({int businessId, DateTime start, DateTime end})>(
  (ref, args) => ref.watch(agendaServiceProvider).listDayNotes(
        businessId: args.businessId,
        start: args.start,
        end: args.end,
      ),
);
