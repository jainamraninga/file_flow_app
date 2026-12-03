// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../shared/models/tool_item.dart';
import '../../shared/widgets/tool_card.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({super.key});
  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final groups = <String, List<ToolItem>>{};
    for (final tool in toolCatalogue.where((tool) =>
        '${tool.name} ${tool.description} ${tool.category}'
            .toLowerCase()
            .contains(query.toLowerCase()))) {
      groups.putIfAbsent(tool.category, () => []).add(tool);
    }
    return CustomScrollView(slivers: [
      SliverAppBar(
        pinned: true,
        title: const Text('Tools'),
        bottom: PreferredSize(
            preferredSize: const Size.fromHeight(72),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: TextField(
                    onChanged: (value) => setState(() => query = value),
                    decoration: const InputDecoration(
                        hintText: 'Search tools',
                        prefixIcon: Icon(Icons.search))))),
      ),
      for (final entry in groups.entries) ...[
        SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            sliver: SliverToBoxAdapter(
                child: Text(entry.key,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)))),
        SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid
                .count(crossAxisCount: 2, childAspectRatio: 1.05, children: [
              for (final tool in entry.value)
                ToolCard(
                    tool: tool,
                    onTap: switch (tool.name) {
                      'Image to PDF' => () =>
                          context.push('/convert/image-to-pdf'),
                      'PDF to JPG' => () => context.push('/convert/pdf-to-jpg'),
                      'PDF to PNG' => () => context.push('/convert/pdf-to-png'),
                      'Text to PDF' => () =>
                          context.push('/convert/text-to-pdf'),
                      'PNG to JPG' => () => context.push('/convert/png-to-jpg'),
                      'JPG to PNG' => () => context.push('/convert/jpg-to-png'),
                      'Merge PDF' ||
                      'Split PDF' ||
                      'Extract Pages' ||
                      'Remove Pages' ||
                      'Rotate PDF' ||
                      'Reorder Pages' ||
                      'Visual PDF Page Organizer' ||
                      'Duplicate Pages' ||
                      'Insert Pages' =>
                        () => context.push(
                            '/pdf/manage/${Uri.encodeComponent(tool.name)}'),
                      'Compress PDF' ||
                      'Optimize embedded images' ||
                      'Optimize PDF structure' ||
                      'Analyze PDF' ||
                      'Flatten PDF' ||
                      'Remove metadata' =>
                        () => context.push('/pdf/optimize'),
                      'Batch PDF compression' => () =>
                          context.push('/pdf/batch-compress'),
                      'Annotate PDF' => () => context.push('/pdf/annotate'),
                      _ => null,
                    })
            ])),
      ],
      const SliverToBoxAdapter(child: SizedBox(height: 20)),
    ]);
  }
}
