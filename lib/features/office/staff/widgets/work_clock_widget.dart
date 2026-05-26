import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:provider/provider.dart';
import '../providers/work_attendance_provider.dart';
import '../../services/employee_location_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Compact clock-in / clock-out chip that lives in the OPS header.
class WorkClockWidget extends StatefulWidget {
  final int employeeId;
  final int businessId;

  const WorkClockWidget({
    super.key,
    required this.employeeId,
    required this.businessId,
  });

  @override
  State<WorkClockWidget> createState() => _WorkClockWidgetState();
}

class _WorkClockWidgetState extends State<WorkClockWidget> {
  EmployeeLocationService? _locationSvc;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<WorkAttendanceProvider>();
      provider.fetchMySession(widget.employeeId).then((_) {
        // If a shift is already active (resumed session), restart tracking
        if (provider.mySession?.isActive == true && mounted) {
          _startTracking();
        }
      });
    });
  }

  @override
  void dispose() {
    _locationSvc?.stop();
    super.dispose();
  }

  void _startTracking() {
    _locationSvc ??= EmployeeLocationService(
      employeeId: widget.employeeId,
      businessId: widget.businessId,
    );
    _locationSvc!.start();
  }

  Future<void> _stopTracking() async {
    await _locationSvc?.stop();
    _locationSvc = null;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<WorkAttendanceProvider>(
      builder: (ctx, provider, _) {
        final session = provider.mySession;
        final active = session?.isActive == true;

        return GestureDetector(
          onTap: provider.loading
              ? null
              : () => active
                  ? _confirmClockOut(ctx, provider)
                  : _clockIn(ctx, provider),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: active
                  ? CkColors.success500.withValues(alpha: 0.12)
                  : Theme.of(context)
                      .colorScheme
                      .surfaceContainerHighest,
              borderRadius: BorderRadius.circular(50),
              border: Border.all(
                color: active
                    ? CkColors.success500.withValues(alpha: 0.4)
                    : Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: provider.loading
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: active
                              ? CkColors.success500
                              : Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant
                                  .withValues(alpha: 0.4),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        active
                            ? session!.formattedElapsed
                            : '☀️ Entrar',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: active
                              ? CkColors.success500
                              : Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                        ),
                      ),
                      if (active) ...[
                        const SizedBox(width: 4),
                        Icon(
                          HugeIcons.strokeRoundedStopCircle,
                          size: 13,
                          color: CkColors.success500
                              .withValues(alpha: 0.8),
                        ),
                      ],
                    ],
                  ),
          ),
        );
      },
    );
  }

  Future<void> _clockIn(
      BuildContext ctx, WorkAttendanceProvider provider) async {
    await provider.clockIn(widget.businessId, widget.employeeId);
    _startTracking();
  }

  Future<void> _confirmClockOut(
      BuildContext ctx, WorkAttendanceProvider provider) async {
    final session = provider.mySession;
    if (session == null) return;

    final ok = await showDialog<bool>(
      context: ctx,
      builder: (dCtx) => AlertDialog(
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20)),
        title: const Text('¿Terminar jornada?'),
        content: Text(
          'Llevas ${session.formattedElapsed} de trabajo.\n¿Deseas registrar tu salida?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dCtx, true),
            style: FilledButton.styleFrom(
                backgroundColor: CkColors.success500),
            child: const Text('Salir'),
          ),
        ],
      ),
    );
    if (ok == true && ctx.mounted) {
      await provider.clockOut();
      await _stopTracking();
    }
  }
}
