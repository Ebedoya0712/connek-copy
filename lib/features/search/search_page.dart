import 'package:flutter/material.dart';
import 'widgets/search_result_google_widget.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class SearchPage extends StatelessWidget {
  final String? prompt;
  final bool autofocus;

  const SearchPage({super.key, this.prompt, this.autofocus = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: Scaffold(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surface
            : CkColors.neutral0,
        body: SafeArea(
          child: SizedBox(
          width: double.infinity,
          height: double.infinity,
          child: Padding(
            padding:
                EdgeInsets.zero, // Top padding handled by internal widget now
            child: SearchResultGoogleWidget(
              autofocus: autofocus,
              initialPrompt: prompt,
            ),
          ),
        ),
        ),
      ),
    );
  }
}
