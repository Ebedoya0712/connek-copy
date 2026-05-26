import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/core/models/portfolio_project.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/portfolio_viewer.dart';

import 'providers.dart';
import 'shared_widgets.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessPortfolioTab extends ConsumerWidget {
  final int businessId;
  const BusinessPortfolioTab({super.key, required this.businessId});

  String _resolveUrl(String path) {
    var p = path.trim();
    if (p.startsWith('http')) return p;
    if (p.startsWith('/')) p = p.substring(1);
    if (!p.contains('/') && businessId > 0) p = '$businessId/$p';
    return Supabase.instance.client.storage.from('business').getPublicUrl(p);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final businessAsync = ref.watch(publicBusinessProvider(businessId));

    return businessAsync.when(
      data: (business) {
        if (business == null) {
          return const BpEmptyState(
            icon: HugeIcons.strokeRoundedImageNotFound01,
            message: 'No portfolio images',
          );
        }

        final projects = PortfolioProject.parseList(business['images']);

        if (projects.isEmpty) {
          return const BpEmptyState(
            icon: HugeIcons.strokeRoundedImageAdd01,
            message: 'No photos yet',
          );
        }

        return LayoutBuilder(
          builder: (context, constraints) {
            const gap = 2.0;
            final w = constraints.maxWidth;
            final col3W = (w - gap * 2) / 3;
            final tallH = col3W / 0.68;
            final bigW = (w - gap) * 2 / 3;
            final smallW = (w - gap) / 3;
            final mixH = bigW * 0.95;

            Widget projectCell(
                PortfolioProject project, double width, double height, int index) {
              final thumbUrl = _resolveUrl(project.media.first);
              return GestureDetector(
                onTap: () => PortfolioViewer.show(
                  context,
                  projects: projects,
                  resolveUrl: _resolveUrl,
                  initialIndex: index,
                  businessId: businessId,
                  businessName: business['name']?.toString(),
                ),
                child: Stack(
                  children: [
                    SizedBox(
                      width: width,
                      height: height,
                      child: CachedNetworkImage(
                        imageUrl: thumbUrl,
                        fit: BoxFit.cover,
                        placeholder: (_, _) =>
                            Container(color: CkColors.neutral300),
                        errorWidget: (_, _, _) =>
                            Container(color: CkColors.neutral300),
                      ),
                    ),
                    if (project.media.length > 1)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: CkColors.black54,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(HugeIcons.strokeRoundedImage01,
                                  color: CkColors.neutral0, size: 10),
                              const SizedBox(width: 3),
                              Text(
                                '${project.media.length}',
                                style: const TextStyle(
                                    color: CkColors.neutral0, fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (project.title?.isNotEmpty ?? false)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 4),
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [CkColors.black87, Colors.transparent],
                            ),
                          ),
                          child: Text(
                            project.title!,
                            style: const TextStyle(
                              color: CkColors.neutral0,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }

            final rowWidgets = <Widget>[];
            int i = 0;
            int p = 0;

            while (i < projects.length) {
              final rem = projects.length - i;

              if (p % 4 == 1) {
                if (rem >= 2) {
                  rowWidgets.add(Row(children: [
                    projectCell(projects[i], bigW, mixH, i),
                    SizedBox(width: gap),
                    projectCell(projects[i + 1], smallW, mixH, i + 1),
                  ]));
                  i += 2;
                } else {
                  rowWidgets.add(projectCell(projects[i], w, mixH, i));
                  i++;
                }
              } else if (p % 4 == 3) {
                if (rem >= 2) {
                  rowWidgets.add(Row(children: [
                    projectCell(projects[i], smallW, mixH, i),
                    SizedBox(width: gap),
                    projectCell(projects[i + 1], bigW, mixH, i + 1),
                  ]));
                  i += 2;
                } else {
                  rowWidgets.add(projectCell(projects[i], w, mixH, i));
                  i++;
                }
              } else {
                final count = rem.clamp(0, 3);
                rowWidgets.add(Row(children: [
                  for (int j = 0; j < count; j++) ...[
                    if (j > 0) SizedBox(width: gap),
                    projectCell(projects[i + j], col3W, tallH, i + j),
                  ],
                ]));
                i += count;
              }
              p++;
            }

            return ListView.separated(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 100),
              itemCount: rowWidgets.length,
              separatorBuilder: (_, __) => SizedBox(height: gap),
              itemBuilder: (_, idx) => rowWidgets[idx],
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }
}
