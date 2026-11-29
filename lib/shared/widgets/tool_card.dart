// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import '../models/tool_item.dart';

class ToolCard extends StatelessWidget {
  const ToolCard({required this.tool, this.onTap, super.key});
  final ToolItem tool;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(13)),
                  child: Icon(tool.icon,
                      color: Theme.of(context).colorScheme.primary)),
              const Spacer(),
              Text(tool.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(tool.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 9),
              Text(tool.available ? 'READY' : 'COMING SOON',
                  style: TextStyle(
                      fontSize: 9,
                      letterSpacing: .8,
                      fontWeight: FontWeight.w800,
                      color: tool.available
                          ? Colors.green
                          : Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
        ),
      );
}
