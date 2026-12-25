part of 'main.dart';

class _PitchDeck extends StatefulWidget {
  final String id;
  const _PitchDeck({super.key, required this.id});
  @override
  State<_PitchDeck> createState() => _PitchDeckState();
}

class _PitchDeckState extends State<_PitchDeck> {
  String get path => '/startups/${Uri.encodeComponent(widget.id)}/pitch-deck';
  late Future<Json> deck = fetch();
  bool busy = false;
  String? error;
  Future<_Report>? preview;
  Future<Json> fetch() async {
    preview = null;
    return (await api.get<Json>(path)).data!;
  }

  Future<void> upload(int version) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final bytes = await pickDeck();
      if (!mounted || bytes == null) return;
      if (version > 0) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Replace pitch deck?'),
            content: const Text(
              'The new PDF will replace the current deck. The previous file will no longer be available.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Replace'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      await api.put<Json>(
        path,
        data: bytes,
        options: Options(contentType: 'application/pdf'),
        queryParameters: {'version': version},
      );
      if (mounted) setState(() => deck = fetch());
    } on FormatException catch (e) {
      error = e.message;
    } on DioException catch (e) {
      final data = e.response?.data;
      error = data is Json && data['detail'] is String
          ? data['detail']
          : 'Upload failed. Check your connection and try again.';
    } catch (_) {
      error = 'Could not read the PDF. Choose another file.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: deck,
    builder: (_, snapshot) {
      if (snapshot.hasError) {
        return _panel(
          Column(
            children: [
              const Text('Could not load the pitch deck.'),
              TextButton(
                onPressed: () => setState(() => deck = fetch()),
                child: const Text('Retry'),
              ),
            ],
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator();
      }
      final data = snapshot.requireData;
      final int version = data['version'];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (version == 0) ...[
                  const Icon(Icons.slideshow_outlined, size: 42, color: accent),
                  _gap,
                  const Text(
                    'No pitch deck yet',
                    style: _title,
                    textAlign: TextAlign.center,
                  ),
                ] else
                  Text(
                    'Uploaded ${_dateLabel(data['uploaded_at'])}',
                    style: _caption,
                  ),
                const SizedBox(height: 8),
                Text(
                  'PDF up to 10 MB · 50 pages max',
                  style: _caption,
                  textAlign: version == 0 ? TextAlign.center : TextAlign.start,
                ),
                _gap,
                FilledButton.icon(
                  onPressed: busy ? null : () => upload(version),
                  icon: const Icon(Icons.upload_file_outlined),
                  label: Text(
                    version == 0 ? 'Upload pitch deck' : 'Replace PDF',
                  ),
                ),
                if (busy) const LinearProgressIndicator(),
                if (error != null)
                  Text(error!, style: const TextStyle(color: accent)),
              ],
            ),
          ),
          if (version > 0) ...[
            _gap,
            _ReportPanel(
              key: ObjectKey(deck),
              future: preview ??= deck.then(_decodeReport),
              id: '${widget.id}-pitch-deck',
              title: 'Pitch deck',
              retry: () => setState(() => deck = fetch()),
            ),
          ],
        ],
      );
    },
  );
}
