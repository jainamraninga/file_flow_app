// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../shared/models/tool_item.dart';
import '../../shared/providers/files_provider.dart';
import '../../shared/widgets/empty_state.dart';
import '../../shared/widgets/tool_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files = ref.watch(pickedFilesProvider);
    final quick = toolCatalogue.take(4).toList();
    return CustomScrollView(slivers: [
      SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          sliver: SliverToBoxAdapter(
              child: Row(children: [
            Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(15)),
                child: const Icon(Icons.description_outlined,
                    color: Colors.white)),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('FileFlow',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              Text('by Jaranis', style: Theme.of(context).textTheme.bodySmall)
            ]),
            const Spacer(),
            IconButton(
                onPressed: () => context.go('/settings'),
                icon: const Icon(Icons.tune)),
          ]))),
      SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
          sliver: SliverToBoxAdapter(
              child: TextField(
                  readOnly: true,
                  onTap: () => context.go('/tools'),
                  decoration: const InputDecoration(
                      hintText: 'Find a tool',
                      prefixIcon: Icon(Icons.search),
                      suffixIcon: Icon(Icons.arrow_forward))))),
      SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          sliver: SliverToBoxAdapter(
              child: _sectionHeader(context, 'Quick actions', 'See all',
                  () => context.go('/tools')))),
      SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid
              .count(crossAxisCount: 2, childAspectRatio: 1.05, children: [
            for (final tool in quick)
              ToolCard(
                  tool: tool,
                  onTap: switch (tool.name) {
                    'Image to PDF' => () =>
                        context.push('/convert/image-to-pdf'),
                    'PDF to JPG' => () => context.push('/convert/pdf-to-jpg'),
                    'PDF to PNG' => () => context.push('/convert/pdf-to-png'),
                    'Text to PDF' => () => context.push('/convert/text-to-pdf'),
                    'PNG to JPG' => () => context.push('/convert/png-to-jpg'),
                    'JPG to PNG' => () => context.push('/convert/jpg-to-png'),
                    _ => null,
                  })
          ])),
      SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          sliver: SliverToBoxAdapter(
              child: _sectionHeader(context, 'PDF optimization', 'See all',
                  () => context.go('/tools')))),
      SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid
              .count(crossAxisCount: 2, childAspectRatio: 1.35, children: [
            for (final tool in toolCatalogue.where(
                (tool) => {'Compress PDF', 'Analyze PDF'}.contains(tool.name)))
              ToolCard(tool: tool, onTap: () => context.push('/pdf/optimize')),
          ])),
      SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          sliver: SliverToBoxAdapter(
              child: _sectionHeader(context, 'Recent documents', 'Open files',
                  () => context.go('/files')))),
      if (files.isEmpty)
        const SliverToBoxAdapter(
            child: SizedBox(
                height: 210,
                child: EmptyState(
                    icon: Icons.description_outlined,
                    title: 'Your documents will appear here',
                    message:
                        'Choose a document to get started. Your files stay on this device.')))
      else
        SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverList.builder(
                itemCount: files.take(3).length,
                itemBuilder: (context, index) => ListTile(
                    leading: const Icon(Icons.picture_as_pdf_outlined),
                    title: Text(files[index].name),
                    subtitle: Text(_size(files[index].lengthSync()))))),
      const SliverToBoxAdapter(child: SizedBox(height: 16)),
    ]);
  }

  Widget _sectionHeader(BuildContext context, String title, String action,
          VoidCallback onTap) =>
      Row(children: [
        Text(title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)),
        const Spacer(),
        TextButton(onPressed: onTap, child: Text(action))
      ]);
  String _size(int? bytes) {
    if (bytes == null) return 'Size unavailable';
    return bytes < 1024 * 1024
        ? '${(bytes / 1024).toStringAsFixed(0)} KB'
        : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
