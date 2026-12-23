import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/step_frame.dart';

const String kPrivacyPolicyAsset = 'docs/privacy-policy.md';

/// One piece of the policy: a heading or a paragraph.
typedef PolicyBlock = ({bool heading, String text});

/// Reads the small part of Markdown the policy uses: `#` headings, paragraphs
/// and `[text](address)` links, shown as "text (address)". A section that
/// still has a [blank] to fill in is left out.
List<PolicyBlock> parsePolicy(String markdown) {
  final link = RegExp(r'\[([^\]]+)\]\(([^)]+)\)');
  final blank = RegExp(r'\[[^\]]+\]');
  final sections = <List<PolicyBlock>>[];
  for (final part in markdown.replaceAll('\r\n', '\n').split(RegExp(r'\n\s*\n'))) {
    final text = part.trim().replaceAll('\n', ' ').replaceAllMapped(link, (m) => '${m[1]} (${m[2]})');
    if (text.isEmpty) continue;
    final heading = text.startsWith('#');
    if (heading || sections.isEmpty) sections.add(<PolicyBlock>[]);
    sections.last.add((heading: heading, text: text.replaceFirst(RegExp(r'^#+\s*'), '')));
  }
  return <PolicyBlock>[
    for (final s in sections)
      if (!s.any((b) => blank.hasMatch(b.text))) ...s,
  ];
}

/// The privacy policy, from the same file that is put on the web for Play.
/// Opened from the first screen and from Settings; needs no internet.
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  late final Future<List<PolicyBlock>> _policy = rootBundle.loadString(kPrivacyPolicyAsset).then(parsePolicy);

  @override
  Widget build(BuildContext context) {
    final c = context.ld;
    return StepFrame(
      onBack: () => context.pop(),
      child: FutureBuilder<List<PolicyBlock>>(
        future: _policy,
        builder: (context, snap) {
          final blocks = snap.data ?? const <PolicyBlock>[];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const StepHeading(title: 'Privacy policy'),
              for (final b in blocks.skip(1))
                Padding(
                  padding: EdgeInsets.only(top: b.heading ? Ld.space6 : Ld.space2),
                  child: b.heading
                      ? Semantics(
                          header: true,
                          child: Text(b.text, style: LdType.headline.copyWith(color: c.text)),
                        )
                      : Text(b.text, style: LdType.body.copyWith(color: c.textSecondary)),
                ),
              const SizedBox(height: Ld.space10),
            ],
          );
        },
      ),
    );
  }
}

/// Adds the licence of the PDF font to Flutter's own list of licences.
void registerFontLicence() => LicenseRegistry.addLicense(() async* {
  final text = await rootBundle.loadString('assets/fonts/pdf/LICENSE.txt');
  yield LicenseEntryWithLineBreaks(const <String>['Roboto'], text);
});
