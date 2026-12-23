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

/// One line of a friend's statement.
class StatementLine {
  const StatementLine(this.entry, this.balance);

  final EntryItem entry;

  /// After this entry: + the friend owes you, − you owe them.
  final Money balance;
}

/// The PDF report (TRD "PDF export"): A4, LenDen, your name, the date and
/// the currency on top; a table of every friend's balance with the totals;
/// then a statement for each friend like a bank's: oldest first, what you gave
/// and took in their own columns, and the balance after every entry, so it is
/// clear how the final amount came about. For all friends or just one.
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

  static final RegExp _emoji = RegExp(
    // The lint does not know these Unicode classes; the test does.
    // ignore: valid_regexps
    r'[\p{Extended_Pictographic}\p{Emoji_Modifier}\u{1F1E6}-\u{1F1FF}\u200D\uFE0F]',
    unicode: true,
  );

  /// [s] without emoji, which the PDF's font would draw as empty boxes.
  static String plain(String s) => s.replaceAll(_emoji, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// [newestFirst] turned round, with the balance after each entry.
  static List<StatementLine> statement(List<EntryItem> newestFirst) {
    var balance = Money.zero;
    return <StatementLine>[
      for (final e in newestFirst.reversed)
        StatementLine(e, balance = e.type == EntryType.gave ? balance + e.amount : balance - e.amount),
    ];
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

    pw.Widget header() => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.RichText(
          text: pw.TextSpan(
            style: pw.TextStyle(font: bold, fontSize: 24),
            children: <pw.InlineSpan>[
              const pw.TextSpan(text: 'Len'),
              const pw.TextSpan(
                text: 'D',
                style: pw.TextStyle(color: _green),
              ),
              const pw.TextSpan(text: 'en'),
            ],
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          single ? 'Statement for ${plain(userName)}' : 'Report for ${plain(userName)}',
          style: const pw.TextStyle(fontSize: 12),
        ),
        pw.Text(
          'Made on ${DateFormat('d MMM y, h:mm a').format(now)} · Currency ${fmt.symbol} ${fmt.currencyCode}',
          style: const pw.TextStyle(fontSize: 9, color: _muted),
        ),
        pw.SizedBox(height: 16),
      ],
    );

    String name(Friend f) {
      final n = plain(f.name);
      return n.isEmpty ? 'Friend' : n;
    }

    String word(Money b) => b.isPositive ? "You'll get" : (b.isNegative ? 'You owe' : 'Settled');
    PdfColor color(Money b) => b.isPositive ? _get : (b.isNegative ? _amber : _muted);

    pw.Widget summary() => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.Text('Summary', style: pw.TextStyle(font: bold, fontSize: 14)),
        pw.SizedBox(height: 6),
        pw.TableHelper.fromTextArray(
          headers: <String>['Friend', 'Status', 'Amount'],
          data: <List<String>>[
            for (final f in friends) <String>[name(f.friend), word(f.friend.balance), money(f.friend.balance)],
          ],
          headerStyle: pw.TextStyle(font: bold, fontSize: 10),
          headerDecoration: const pw.BoxDecoration(color: _tint),
          cellStyle: const pw.TextStyle(fontSize: 10),
          headerAlignment: pw.Alignment.centerLeft,
          headerAlignments: <int, pw.Alignment>{2: pw.Alignment.centerRight},
          cellAlignments: <int, pw.Alignment>{2: pw.Alignment.centerRight},
          border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.end,
          children: <pw.Widget>[
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: <pw.Widget>[
                pw.Text(
                  "You'll get ${money(get)} from $getFrom ${getFrom == 1 ? 'friend' : 'friends'}",
                  style: const pw.TextStyle(fontSize: 10, color: _get),
                ),
                pw.Text(
                  'You owe ${money(owe)} to $oweTo ${oweTo == 1 ? 'friend' : 'friends'}',
                  style: const pw.TextStyle(fontSize: 10, color: _amber),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  overall.isZero ? 'Overall: all settled' : 'Overall: ${word(overall).toLowerCase()} ${money(overall)}',
                  style: pw.TextStyle(font: bold, fontSize: 11, color: color(overall)),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 18),
      ],
    );

    String details(EntryItem e) {
      final own = <String>[?e.row.title ?? e.billNote, ?e.row.note].map(plain).where((t) => t.isNotEmpty).join(' · ');
      if (e.row.isSettlement) {
        final paid = e.type == EntryType.took ? 'Paid you back' : 'You paid back';
        return own.isEmpty ? paid : '$paid · $own';
      }
      if (own.isEmpty) return e.type == EntryType.gave ? 'You gave' : 'You took';
      return e.row.billId != null ? '$own (bill)' : own;
    }

    String signed(Money b) => '${b.isNegative ? '−' : ''}${money(b)}';

    pw.Widget cell(String text, {pw.TextStyle? style, bool right = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        text,
        style: const pw.TextStyle(fontSize: 9).merge(style),
        textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
      ),
    );

    pw.Widget statementTable(List<StatementLine> lines) {
      var gave = Money.zero, took = Money.zero;
      for (final l in lines) {
        if (l.entry.type == EntryType.gave) {
          gave += l.entry.amount;
        } else {
          took += l.entry.amount;
        }
      }
      final head = pw.TextStyle(font: bold);
      pw.TextStyle strong(PdfColor c) => pw.TextStyle(font: bold, color: c);
      return pw.Table(
        columnWidths: const <int, pw.TableColumnWidth>{
          0: pw.FixedColumnWidth(66),
          1: pw.FlexColumnWidth(),
          2: pw.FixedColumnWidth(78),
          3: pw.FixedColumnWidth(78),
          4: pw.FixedColumnWidth(84),
        },
        border: const pw.TableBorder(
          horizontalInside: pw.BorderSide(color: _line, width: 0.5),
          bottom: pw.BorderSide(color: _line, width: 0.5),
        ),
        children: <pw.TableRow>[
          // On top of every page the table runs on to.
          pw.TableRow(
            repeat: true,
            decoration: const pw.BoxDecoration(color: _tint),
            children: <pw.Widget>[
              cell('Date', style: head),
              cell('Details', style: head),
              cell('You gave', style: head, right: true),
              cell('You took', style: head, right: true),
              cell('Balance', style: head, right: true),
            ],
          ),
          for (final l in lines)
            pw.TableRow(
              children: <pw.Widget>[
                cell(DateFormat('d MMM y').format(l.entry.date)),
                cell(details(l.entry)),
                cell(
                  l.entry.type == EntryType.gave ? money(l.entry.amount) : '',
                  style: const pw.TextStyle(color: _get),
                  right: true,
                ),
                cell(
                  l.entry.type == EntryType.took ? money(l.entry.amount) : '',
                  style: const pw.TextStyle(color: _amber),
                  right: true,
                ),
                cell(signed(l.balance), right: true),
              ],
            ),
          pw.TableRow(
            decoration: const pw.BoxDecoration(
              border: pw.Border(top: pw.BorderSide(color: _muted, width: 0.8)),
            ),
            children: <pw.Widget>[
              cell(''),
              cell('Total', style: head),
              cell(money(gave), style: strong(_get), right: true),
              cell(money(took), style: strong(_amber), right: true),
              cell(signed(gave - took), style: head, right: true),
            ],
          ),
        ],
      );
    }

    List<pw.Widget> friendPart(ReportFriend f) {
      final b = f.friend.balance;
      final lines = statement(f.entries);
      String day(EntryItem e) => DateFormat('d MMM y').format(e.date);
      final from = lines.isEmpty ? '' : day(lines.first.entry);
      final to = lines.isEmpty ? '' : day(lines.last.entry);
      const small = pw.TextStyle(fontSize: 9, color: _muted);
      return <pw.Widget>[
        // Keeps a name from being left alone at the bottom of a page.
        pw.NewPage(freeSpace: 110),
        pw.SizedBox(height: 10),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: <pw.Widget>[
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: <pw.Widget>[
                  pw.Text(name(f.friend), style: pw.TextStyle(font: bold, fontSize: 14)),
                  if (f.friend.phone != null) pw.Text(f.friend.phone!, style: small),
                  if (lines.isNotEmpty) pw.Text(from == to ? from : '$from to $to', style: small),
                ],
              ),
            ),
            pw.SizedBox(width: 12),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: <pw.Widget>[
                pw.Text(b.isZero ? 'All settled' : word(b), style: small),
                pw.Text(
                  money(b),
                  style: pw.TextStyle(font: bold, fontSize: 16, color: color(b)),
                ),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 8),
        if (lines.isEmpty) pw.Text('No entries.', style: const pw.TextStyle(fontSize: 10, color: _muted)),
        if (lines.isNotEmpty) statementTable(lines),
        pw.SizedBox(height: 14),
      ];
    }

    doc.addPage(
      pw.MultiPage(
        theme: theme,
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        footer: (context) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 12),
          child: pw.Row(
            children: <pw.Widget>[
              pw.Text('Made with LenDen', style: const pw.TextStyle(fontSize: 8, color: _muted)),
              pw.Spacer(),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _muted),
              ),
            ],
          ),
        ),
        build: (context) => <pw.Widget>[
          header(),
          if (!single) summary(),
          if (friends.isEmpty) pw.Text('No friends yet.', style: const pw.TextStyle(color: _muted)),
          for (final f in friends) ...friendPart(f),
        ],
      ),
    );
    return doc.save();
  }
}
