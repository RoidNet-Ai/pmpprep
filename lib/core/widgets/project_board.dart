import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Project-board visual language for pmpprep: a Gantt timeline with a
/// critical path and milestone diamonds, kanban columns, and task cards
/// with a coloured side bar. This is the app's own identity — a study
/// plan drawn like the project plan a PMP candidate manages at work —
/// not a recoloured generic question list.

/// One row of the Gantt chart: a bar from [start] to [end] (0..1 of the
/// timeline), filled up to [progress] (0..1 of the bar itself).
class GanttRow {
  const GanttRow({
    required this.start,
    required this.end,
    required this.progress,
    required this.color,
  });
  final double start;
  final double end;
  final double progress;
  final Color color;
}

/// Programmatic Gantt chart: week gridlines, staggered task bars, an
/// amber "today" line, dependency arrows and a milestone diamond at
/// the end of the critical path.
class GanttChart extends StatelessWidget {
  const GanttChart({
    super.key,
    required this.rows,
    required this.today,
    this.height = 132,
    this.onDark = true,
  });

  final List<GanttRow> rows;

  /// Position of the today line, 0..1.
  final double today;
  final double height;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _GanttPainter(rows: rows, today: today, onDark: onDark),
      ),
    );
  }
}

class _GanttPainter extends CustomPainter {
  _GanttPainter({
    required this.rows,
    required this.today,
    required this.onDark,
  });
  final List<GanttRow> rows;
  final double today;
  final bool onDark;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = (onDark ? Colors.white : AppColors.indigo).withValues(
        alpha: 0.14,
      )
      ..strokeWidth = 1;
    // Week gridlines.
    for (var i = 0; i <= 6; i++) {
      final x = size.width * i / 6;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    if (rows.isEmpty) return;
    final rowH = size.height / rows.length;
    final barH = math.min(20.0, rowH * 0.52);
    final centers = <Offset>[];
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final y = rowH * i + (rowH - barH) / 2;
      final x0 = size.width * r.start.clamp(0.0, 0.98);
      final x1 = size.width * r.end.clamp(r.start + 0.02, 1.0);
      centers.add(Offset(x1, y + barH / 2));
      // Track (the whole planned task).
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x0, y, x1, y + barH),
          const Radius.circular(5),
        ),
        Paint()..color = r.color.withValues(alpha: onDark ? 0.30 : 0.22),
      );
      // Done part of the task.
      final doneW = (x1 - x0) * r.progress.clamp(0.0, 1.0);
      if (doneW > 2) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(x0, y, x0 + doneW, y + barH),
            const Radius.circular(5),
          ),
          Paint()..color = r.color,
        );
      }
      // Start knob, like a task pinned to the board.
      canvas.drawCircle(
        Offset(x0 + barH / 2, y + barH / 2),
        3.2,
        Paint()..color = onDark ? Colors.white : AppColors.indigo,
      );
    }
    // Dependency arrows between consecutive tasks (finish-to-start).
    final arrow = Paint()
      ..color = AppColors.amber.withValues(alpha: 0.9)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    for (var i = 0; i + 1 < rows.length; i++) {
      final from = centers[i];
      final next = rows[i + 1];
      final toX = size.width * next.start.clamp(0.0, 0.98);
      final toY = rowH * (i + 1) + rowH / 2;
      final midX = math.max(from.dx + 8, toX - 8);
      final path = Path()
        ..moveTo(from.dx, from.dy)
        ..lineTo(midX, from.dy)
        ..lineTo(midX, toY)
        ..lineTo(toX - 2, toY);
      canvas.drawPath(path, arrow);
      canvas.drawPath(
        Path()
          ..moveTo(toX - 2, toY)
          ..lineTo(toX - 9, toY - 4)
          ..lineTo(toX - 9, toY + 4)
          ..close(),
        Paint()..color = AppColors.amber,
      );
    }
    // Today line.
    final tx = size.width * today.clamp(0.0, 1.0);
    canvas.drawLine(
      Offset(tx, 0),
      Offset(tx, size.height),
      Paint()
        ..color = AppColors.amber
        ..strokeWidth = 2,
    );
    canvas.drawCircle(Offset(tx, 4), 4, Paint()..color = AppColors.amber);
    // Milestone diamond at the end of the last (critical) task.
    final m = centers.last;
    const d = 11.0;
    canvas.drawPath(
      Path()
        ..moveTo(m.dx, m.dy - d)
        ..lineTo(m.dx + d, m.dy)
        ..lineTo(m.dx, m.dy + d)
        ..lineTo(m.dx - d, m.dy)
        ..close(),
      Paint()..color = AppColors.amber,
    );
    canvas.drawPath(
      Path()
        ..moveTo(m.dx, m.dy - d)
        ..lineTo(m.dx + d, m.dy)
        ..lineTo(m.dx, m.dy + d)
        ..lineTo(m.dx - d, m.dy)
        ..close(),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_GanttPainter old) =>
      old.today != today || old.rows != rows || old.onDark != onDark;
}

/// A kanban column: header chip with a count, then stacked mini task
/// cards. Used on Home for To do / Doing / Done.
class KanbanColumn extends StatelessWidget {
  const KanbanColumn({
    super.key,
    required this.title,
    required this.count,
    required this.color,
    required this.lines,
  });
  final String title;
  final int count;
  final Color color;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 168,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.55,
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '$count',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final line in lines) ...[
            Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Stack(
                children: [
                  PositionedDirectional(
                    start: 0,
                    top: 0,
                    bottom: 0,
                    width: 4,
                    child: Container(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: const BorderRadiusDirectional.only(
                          topStart: Radius.circular(8),
                          bottomStart: Radius.circular(8),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                    child: Text(line, style: theme.textTheme.bodyMedium),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

/// Task card: medium corners, a thick coloured side bar like a kanban
/// card's priority stripe, and an optional mini Gantt bar showing how
/// much of the task is done.
class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.accent,
    required this.child,
    this.onTap,
    this.progress,
  });
  final Color accent;
  final Widget child;
  final VoidCallback? onTap;

  /// 0..1 done; draws the mini timeline bar under the content.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          child,
          if (progress != null) ...[
            const SizedBox(height: 10),
            _MiniGantt(progress: progress!, color: accent),
          ],
        ],
      ),
    );
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Stack(
            children: [
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: 6,
                child: Container(
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: const BorderRadiusDirectional.only(
                      topStart: Radius.circular(10),
                      bottomStart: Radius.circular(10),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 6),
                child: content,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small timeline bar with week ticks and a milestone diamond at the
/// end — the per-task version of the board's Gantt chart.
class _MiniGantt extends StatelessWidget {
  const _MiniGantt({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 18,
      width: double.infinity,
      child: CustomPaint(
        painter: _MiniGanttPainter(progress: progress, color: color),
      ),
    );
  }
}

class _MiniGanttPainter extends CustomPainter {
  _MiniGanttPainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width - 16;
    const y = 4.0;
    const h = 10.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(0, y, w, y + h),
        const Radius.circular(4),
      ),
      Paint()..color = color.withValues(alpha: 0.20),
    );
    final done = w * progress.clamp(0.0, 1.0);
    if (done > 2) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(0, y, done, y + h),
          const Radius.circular(4),
        ),
        Paint()..color = color,
      );
    }
    // Week ticks.
    final tick = Paint()
      ..color = Colors.white.withValues(alpha: 0.65)
      ..strokeWidth = 1.4;
    for (var i = 1; i < 6; i++) {
      final x = w * i / 6;
      canvas.drawLine(Offset(x, y + 1), Offset(x, y + h - 1), tick);
    }
    // Milestone diamond at the end.
    final cx = w + 9;
    const cy = y + h / 2;
    const d = 7.0;
    canvas.drawPath(
      Path()
        ..moveTo(cx, cy - d)
        ..lineTo(cx + d, cy)
        ..lineTo(cx, cy + d)
        ..lineTo(cx - d, cy)
        ..close(),
      Paint()
        ..color = progress >= 1
            ? AppColors.amber
            : color.withValues(alpha: 0.45),
    );
  }

  @override
  bool shouldRepaint(_MiniGanttPainter old) =>
      old.progress != progress || old.color != color;
}

/// Status chip used on task cards (Open / Locked / counts).
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });
  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

/// Milestone steps for onboarding: diamonds on a line, the current one
/// amber and filled, finished ones checked — a project timeline, not a
/// generic progress bar.
class MilestoneSteps extends StatelessWidget {
  const MilestoneSteps({super.key, required this.step, required this.total});
  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      width: double.infinity,
      child: CustomPaint(
        painter: _MilestonePainter(step: step, total: total),
      ),
    );
  }
}

class _MilestonePainter extends CustomPainter {
  _MilestonePainter({required this.step, required this.total});
  final int step;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final xs = [
      for (var i = 0; i < total; i++)
        18 + (size.width - 36) * (total == 1 ? 0 : i / (total - 1)),
    ];
    canvas.drawLine(
      Offset(xs.first, y),
      Offset(xs.last, y),
      Paint()
        ..color = AppColors.indigo.withValues(alpha: 0.25)
        ..strokeWidth = 3,
    );
    if (step > 0) {
      canvas.drawLine(
        Offset(xs.first, y),
        Offset(xs[step], y),
        Paint()
          ..color = AppColors.amber
          ..strokeWidth = 3,
      );
    }
    for (var i = 0; i < total; i++) {
      final done = i < step;
      final current = i == step;
      final d = current ? 13.0 : 10.0;
      final path = Path()
        ..moveTo(xs[i], y - d)
        ..lineTo(xs[i] + d, y)
        ..lineTo(xs[i], y + d)
        ..lineTo(xs[i] - d, y)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..color = done || current
              ? AppColors.amber
              : AppColors.indigo.withValues(alpha: 0.18),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.indigo
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      if (done) {
        final check = Paint()
          ..color = AppColors.indigoDeep
          ..strokeWidth = 2.4
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        canvas.drawPath(
          Path()
            ..moveTo(xs[i] - 4.5, y)
            ..lineTo(xs[i] - 1, y + 3.5)
            ..lineTo(xs[i] + 5, y - 3.5),
          check,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MilestonePainter old) =>
      old.step != step || old.total != total;
}
