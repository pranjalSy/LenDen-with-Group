import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/dates.dart';
import '../../../core/money/money.dart';
import '../../../core/money/money_format.dart';
import '../../lenden/data/lenden_repository.dart';

/// One friend's part of the report.
class ReportFriend {
  const ReportFriend({required this.friend, required this.entries});

  final Friend friend;

  /// Newest first.
  final List<EntryItem> entries;
}

/// The PDF report (TRD "PDF export"): A4, LenDen, your name, the date and
/// the currency on top; a table of every friend's balance with the totals;
/// then each friend's entries, newest first. For all friends or just one.
class PdfReport {
  PdfReport({required this.regular, required this.bold});

  /// Roboto, bundled for PDFs: the PDF default fonts have no ₹.
  final pw.Font regular;
  final pw.Font bold;

  /// Brand green, for the D in LenDen.
  static const PdfColor _green = PdfColor.fromInt(0xFF0F5C45);

  /// "You'll get" amounts: the light theme's get green, as deep as [_amber]
  /// (5.7:1 and 5.2:1 on white) so neither looks louder.
  static const PdfColor _get = PdfColor.fromInt(0xFF0D7550);
  static const PdfColor _amber = PdfColor.fromInt(0xFFA15C07);
  static const PdfColor _muted = PdfColor.fromInt(0xFF5E6762);
  static const PdfColor _line = PdfColor.fromInt(0xFFE2E6E3);
  static const PdfColor _tint = PdfColor.fromInt(0xFFEAF4EF);

  /// "lenden-report-2026-12-16.pdf" or "lenden-rahul-sharma-2026-12-16.pdf".
  static String fileName(DateTime day, {String? friend}) {
    final d = LdDates.toDb(day);
    if (friend == null) return 'lenden-report-$d.pdf';
    final slug = friend.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    return 'lenden-${slug.isEmpty ? 'friend' : slug}-$d.pdf';
  }

  Future<Uint8List> build({
    required String userName,
    required DateTime now,
    required MoneyFormatter fmt,
    required List<ReportFriend> friends,
    bool single = false,
  }) {
    final doc = pw.Document(
      title: single && friends.isNotEmpty ? 'LenDen · ${friends.single.friend.name}' : 'LenDen report',
      author: userName,
      creator: 'LenDen',
    );
    final theme = pw.ThemeData.withFont(base: regular, bold: bold);
    String money(Money m) => fmt.format(m.abs());

    var get = Money.zero, owe = Money.zero, getFrom = 0, oweTo = 0;
    for (final f in friends) {
      final b = f.friend.balance;
      if (b.isPositive) {
        get += b;
        getFrom++;
      } else if (b.isNegative) {
        owe += -b;
        oweTo++;
      }
    }
    final overall = get - owe;

    pw.Widget header() => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: <pw.Widget>[
          pw.RichText(
            text: pw.TextSpan(style: pw.TextStyle(font: bold, fontSize: 24), children: <pw.InlineSpan>[
              const pw.TextSpan(text: 'Len'),
              const pw.TextSpan(text: 'D', style: pw.TextStyle(color: _green)),
              const pw.TextSpan(text: 'en'),
            ]),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            single && friends.isNotEmpty ? '${friends.single.friend.name} · report for $userName' : 'Report for $userName',
            style: const pw.TextStyle(fontSize: 12),
          ),
          pw.Text(
            'Made on ${DateFormat('d MMM y, h:mm a').format(now)} · Currency ${fmt.symbol} ${fmt.currencyCode}',
            style: const pw.TextStyle(fontSize: 9, color: _muted),
          ),
          pw.SizedBox(height: 16),
        ]);

    String word(Money b) => b.isPositive ? "You'll get" : (b.isNegative ? 'You owe' : 'Settled');
    PdfColor color(Money b) => b.isPositive ? _get : (b.isNegative ? _amber : _muted);

    pw.Widget summary() => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: <pw.Widget>[
          pw.Text('Summary', style: pw.TextStyle(font: bold, fontSize: 14)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: <String>['Friend', 'Status', 'Amount'],
            data: <List<String>>[
              for (final f in friends) <String>[f.friend.name, word(f.friend.balance), money(f.friend.balance)],
            ],
            headerStyle: pw.TextStyle(font: bold, fontSize: 10),
            headerDecoration: const pw.BoxDecoration(color: _tint),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignments: <int, pw.Alignment>{2: pw.Alignment.centerRight},
            border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          ),
          pw.SizedBox(height: 8),
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: <pw.Widget>[
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: <pw.Widget>[
              pw.Text("You'll get ${money(get)} from $getFrom ${getFrom == 1 ? 'friend' : 'friends'}",
                  style: const pw.TextStyle(fontSize: 10, color: _get)),
              pw.Text('You owe ${money(owe)} to $oweTo ${oweTo == 1 ? 'friend' : 'friends'}',
                  style: const pw.TextStyle(fontSize: 10, color: _amber)),
              pw.SizedBox(height: 2),
              pw.Text(
                overall.isZero ? 'Overall: all settled' : 'Overall: ${word(overall).toLowerCase()} ${money(overall)}',
                style: pw.TextStyle(font: bold, fontSize: 11, color: color(overall)),
              ),
            ]),
          ]),
          pw.SizedBox(height: 18),
        ]);

    String what(EntryItem e) {
      if (e.row.isSettlement) return e.type == EntryType.took ? 'Paid you back' : 'You paid back';
      final base = e.type == EntryType.gave ? 'You gave' : 'You took';
      return e.row.billId != null ? '$base (bill)' : base;
    }

    List<pw.Widget> friendPart(ReportFriend f) {
      final b = f.friend.balance;
      final first = f.friend.firstName;
      final line = b.isPositive
          ? '$first owes you ${money(b)}'
          : (b.isNegative ? 'You owe $first ${money(b)}' : 'All settled with $first');
      return <pw.Widget>[
        pw.SizedBox(height: 10),
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: <pw.Widget>[
          pw.Expanded(child: pw.Text(f.friend.name, style: pw.TextStyle(font: bold, fontSize: 13))),
          pw.Text(line, style: pw.TextStyle(font: bold, fontSize: 10, color: color(b))),
        ]),
        if (f.friend.phone != null) pw.Text(f.friend.phone!, style: const pw.TextStyle(fontSize: 9, color: _muted)),
        pw.SizedBox(height: 6),
        if (f.entries.isEmpty)
          pw.Text('No entries.', style: const pw.TextStyle(fontSize: 10, color: _muted))
        else
          pw.TableHelper.fromTextArray(
            headers: <String>['Date', 'Entry', 'Note', 'Amount'],
            data: <List<String>>[
              for (final e in f.entries)
                <String>[
                  DateFormat('d MMM y').format(e.date),
                  what(e),
                  <String>[?e.row.title ?? e.billNote, ?e.row.note].join(' · '),
                  e.row.isSettlement
                      ? money(e.amount)
                      : '${e.type == EntryType.gave ? '+' : '−'}${money(e.amount)}',
                ],
            ],
            headerStyle: pw.TextStyle(font: bold, fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: _tint),
            cellStyle: const pw.TextStyle(fontSize: 9),
            columnWidths: <int, pw.TableColumnWidth>{
              0: const pw.FixedColumnWidth(70),
              1: const pw.FixedColumnWidth(90),
              2: const pw.FlexColumnWidth(),
              3: const pw.FixedColumnWidth(80),
            },
            cellAlignments: <int, pw.Alignment>{3: pw.Alignment.centerRight},
            border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
          ),
        pw.SizedBox(height: 8),
      ];
    }

    doc.addPage(pw.MultiPage(
      theme: theme,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      footer: (context) => pw.Row(children: <pw.Widget>[
        pw.Text('Made with LenDen', style: const pw.TextStyle(fontSize: 8, color: _muted)),
        pw.Spacer(),
        pw.Text('Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: _muted)),
      ]),
      build: (context) => <pw.Widget>[
        header(),
        if (!single) summary(),
        if (friends.isEmpty) pw.Text('No friends yet.', style: const pw.TextStyle(color: _muted)),
        for (final f in friends) ...friendPart(f),
      ],
    ));
    return doc.save();
  }
}
