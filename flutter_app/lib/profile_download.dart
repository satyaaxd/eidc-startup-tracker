part of 'main.dart';

class _Report {
  final Uint8List pdf;
  final List<String> pages;
  const _Report(this.pdf, this.pages);
}

Future<_Report> _loadReport(String id) async {
  final response = await api.get<Json>(
    '/startups/${Uri.encodeComponent(id)}/profile-preview',
  );
  return _decodeReport(response.data!);
}

_Report _decodeReport(Json payload) {
  return _Report(
    base64Decode(payload['pdf']),
    (payload['pages'] as List).cast<String>(),
  );
}

class _ReportPanel extends StatefulWidget {
  final String id;
  final String title;
  final Future<_Report> future;
  final VoidCallback retry;
  const _ReportPanel({
    super.key,
    this.title = 'Startup report',
    required this.future,
    required this.id,
    required this.retry,
  });
  @override
  State<_ReportPanel> createState() => _ReportPanelState();
}

class _ReportPanelState extends State<_ReportPanel> {
  int index = 0;
  late final images = <int, MemoryImage>{};
  MemoryImage image(_Report r, int page) =>
      images.putIfAbsent(page, () => MemoryImage(base64Decode(r.pages[page])));
  @override
  void dispose() {
    for (final img in images.values) {
      img.evict();
    }
    super.dispose();
  }

  Widget controls(int pos, int total, ValueChanged<int> change) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      IconButton(
        tooltip: 'Previous page',
        onPressed: pos > 0 ? () => change(pos - 1) : null,
        icon: const Icon(Icons.chevron_left),
      ),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('Page ${pos + 1} of $total'),
        ),
      ),
      IconButton(
        tooltip: 'Next page',
        onPressed: pos + 1 < total ? () => change(pos + 1) : null,
        icon: const Icon(Icons.chevron_right),
      ),
    ],
  );
  Widget download(_Report? r) => FilledButton.icon(
    onPressed: r == null ? null : () => downloadPdf(r.pdf, '${widget.id}.pdf'),
    icon: const Icon(Icons.file_download_outlined, size: 19),
    label: const Text('Download PDF'),
  );
  Future<void> expand(_Report r) async {
    var current = index;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => StatefulBuilder(
          builder: (ctx, update) => Scaffold(
            appBar: AppBar(
              title: const Text('PDF preview'),
              actions: [
                IconButton(
                  tooltip: 'Download PDF',
                  onPressed: () => downloadPdf(r.pdf, '${widget.id}.pdf'),
                  icon: const Icon(Icons.download),
                ),
              ],
            ),
            body: SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: InteractiveViewer(
                      key: ValueKey(current),
                      maxScale: 5,
                      child: Center(
                        child: Image(
                          image: image(r, current),
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                  controls(
                    current,
                    r.pages.length,
                    (v) => update(() => current = v),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) setState(() => index = current);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Report>(
    future: widget.future,
    builder: (_, state) {
      final r = state.data;
      return _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              children: [
                Text(widget.title, style: _title),
                download(r),
              ],
            ),
            const SizedBox(height: 12),
            if (state.hasError) ...[
              const Text(
                'Could not load the report. Check your connection or sign in again.',
              ),
              TextButton(
                onPressed: widget.retry,
                child: const Text('Retry preview'),
              ),
            ] else if (r == null)
              const LinearProgressIndicator()
            else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: controls(
                      index,
                      r.pages.length,
                      (v) => setState(() => index = v),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Full screen',
                    onPressed: () => expand(r),
                    icon: const Icon(Icons.fullscreen),
                  ),
                ],
              ),
              InkWell(
                onTap: () => expand(r),
                child: Image(
                  image: image(r, index),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  semanticLabel:
                      'Startup PDF page ${index + 1}. Open full screen.',
                ),
              ),
            ],
          ],
        ),
        inset: 14,
      );
    },
  );
}
