import 'package:go_router/go_router.dart';
import '../../features/processing/models/processing_models.dart';
import '../../features/shell/app_shell.dart';
import '../../features/home/home_screen.dart';
import '../../features/tools/tools_screen.dart';
import '../../features/files/files_screen.dart';
import '../../features/history/history_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/processing/ui/image_to_pdf_screen.dart';
import '../../features/processing/ui/pdf_to_image_screen.dart';
import '../../features/processing/models/pdf_to_image_config.dart';
import '../../features/processing/models/image_format_config.dart';
import '../../features/processing/ui/image_format_screen.dart';
import '../../features/processing/ui/text_to_pdf_screen.dart';
import '../../features/processing/ui/pdf_engine_poc_screen.dart';
import '../../features/processing/ui/pdf_management_screen.dart';
import '../../features/processing/ui/pdf_result_screen.dart';
import '../../features/processing/ui/pdf_optimization_screen.dart';
import '../../features/processing/ui/batch_pdf_compression_screen.dart';
import '../../features/processing/ui/pdf_annotation_editor_screen.dart';

final appRouter = GoRouter(
  initialLocation: '/home',
  routes: [
    ShellRoute(
      builder: (context, state, child) =>
          AppShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
        GoRoute(
            path: '/tools', builder: (context, state) => const ToolsScreen()),
        GoRoute(
            path: '/files', builder: (context, state) => const FilesScreen()),
        GoRoute(
            path: '/history',
            builder: (context, state) => const HistoryScreen()),
        GoRoute(
            path: '/settings',
            builder: (context, state) => const SettingsScreen()),
        GoRoute(
            path: '/convert/image-to-pdf',
            builder: (context, state) => const ImageToPdfScreen()),
        GoRoute(
            path: '/convert/pdf-to-jpg',
            builder: (context, state) =>
                const PdfToImageScreen(format: PdfImageFormat.jpg)),
        GoRoute(
            path: '/convert/pdf-to-png',
            builder: (context, state) =>
                const PdfToImageScreen(format: PdfImageFormat.png)),
        GoRoute(
            path: '/convert/text-to-pdf',
            builder: (context, state) => const TextToPdfScreen()),
        GoRoute(
            path: '/convert/png-to-jpg',
            builder: (context, state) =>
                const ImageFormatScreen(format: ImageTargetFormat.jpg)),
        GoRoute(
            path: '/convert/jpg-to-png',
            builder: (context, state) =>
                const ImageFormatScreen(format: ImageTargetFormat.png)),
        GoRoute(
            path: '/debug/pdf-engine-poc',
            builder: (context, state) => const PdfEnginePocScreen()),
        GoRoute(
            path: '/pdf/manage/:tool',
            builder: (context, state) =>
                PdfManagementScreen(tool: state.pathParameters['tool']!)),
        GoRoute(
            path: '/pdf-result',
            builder: (context, state) =>
                PdfResultScreen(result: state.extra! as ProcessingResult)),
        GoRoute(
            path: '/pdf/optimize',
            builder: (context, state) => const PdfOptimizationScreen()),
        GoRoute(
            path: '/pdf/batch-compress',
            builder: (context, state) => const BatchPdfCompressionScreen()),
        GoRoute(
            path: '/pdf/annotate',
            builder: (context, state) => const PdfAnnotationEditorScreen()),
      ],
    ),
  ],
);
