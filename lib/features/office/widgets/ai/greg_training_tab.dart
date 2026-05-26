import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'greg_page.dart';
import 'greg_components.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class GregTrainingTab extends StatelessWidget {
  final TextEditingController instructionsController;

  const GregTrainingTab({super.key, required this.instructionsController});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        GregCard(
          title: 'Training Instructions',
          icon: HugeIcons.strokeRoundedBook02,
          iconColor: kGregCyan,
          subtitle: 'Give instructions to Greg about anything',
          children: [
            TextField(
              controller: instructionsController,
              maxLines: null,
              minLines: 10,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              style: const TextStyle(
                color: CkColors.neutral0,
                fontSize: 14,
                height: 1.6,
              ),
              decoration: InputDecoration(
                hintText:
                    'Write detailed instructions for Greg here...\n\n'
                    'For example:\n'
                    '- How to greet customers\n'
                    '- What services to offer\n'
                    '- How to handle common questions\n'
                    '- Booking procedures',
                hintStyle: TextStyle(
                  color: CkColors.neutral0.withValues(alpha: 0.25),
                  fontSize: 14,
                  height: 1.6,
                ),
                filled: true,
                fillColor: CkColors.neutral0.withValues(alpha: 0.04),
                contentPadding: const EdgeInsets.all(16),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: CkColors.neutral0.withValues(alpha: 0.1),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: CkColors.neutral0.withValues(alpha: 0.1),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: kGregCyan, width: 1.5),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
