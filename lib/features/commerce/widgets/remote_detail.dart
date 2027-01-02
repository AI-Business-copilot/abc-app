import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:material_ui/material_ui.dart';

class RemoteDetail extends StatefulWidget {
  const RemoteDetail({
    super.key,
    required this.title,
    required this.load,
    required this.builder,
  });
  final String title;
  final Future<Json> Function() load;
  final Widget Function(Json data, VoidCallback reload) builder;
  @override
  State<RemoteDetail> createState() => _RemoteDetailState();
}

class _RemoteDetailState extends State<RemoteDetail> {
  late Future<Json> _future;
  @override
  void initState() {
    super.initState();
    _future = widget.load();
  }

  void reload() => setState(() {
    _future = widget.load();
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title),
      actions: [
        IconButton(
          onPressed: reload,
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<Json>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ErrorNotice(errorLabel(snapshot.error!)),
                TextButton(onPressed: reload, child: const Text('Thử lại')),
              ],
            ),
          );
        }
        return widget.builder(snapshot.data!, reload);
      },
    ),
  );
}
