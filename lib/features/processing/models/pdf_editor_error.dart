import 'dart:io';

import 'package:pdf_manipulator/pdf_manipulator.dart';

enum PdfEditorErrorKind { password, malformed, missing, access, unsupported }

class PdfEditorError {
  const PdfEditorError(this.kind, this.message, {this.canRetry = false});

  final PdfEditorErrorKind kind;
  final String message;
  final bool canRetry;

  static PdfEditorError from(Object error) {
    if (error is PdfEditorError) return error;
    if (error is PdfPasswordRequired ||
        error is PdfWrongPassword ||
        error is PdfCryptoFailed) {
      return const PdfEditorError(
        PdfEditorErrorKind.password,
        'Password-protected PDFs are not supported for editing. Choose an unencrypted PDF.',
      );
    }
    if (error is PdfCorrupted) {
      return const PdfEditorError(
        PdfEditorErrorKind.malformed,
        'This PDF is damaged or malformed and cannot be opened.',
      );
    }
    if (error is PdfIoFailed || error is FileSystemException) {
      return const PdfEditorError(
        PdfEditorErrorKind.access,
        'FileFlow could not access this file. Check that it is available, then choose it again.',
        canRetry: true,
      );
    }
    if (error is PdfUnsupported) {
      return const PdfEditorError(
        PdfEditorErrorKind.unsupported,
        'This PDF uses an unsupported feature and cannot be edited.',
      );
    }

    // Some PDFium builds surface encrypted input as a generic platform error.
    // Inspect only the exception category/message; never show its stack trace.
    final safeCategory = error.runtimeType.toString().toLowerCase();
    final safeMessage = error.toString().toLowerCase();
    if (safeCategory.contains('password') ||
        safeCategory.contains('encrypt') ||
        safeMessage.contains('password') ||
        safeMessage.contains('encrypt') ||
        safeMessage.contains('passwordprovider')) {
      return const PdfEditorError(
        PdfEditorErrorKind.password,
        'Password-protected PDFs are not supported for editing. Choose an unencrypted PDF.',
      );
    }
    if (safeCategory.contains('corrupt') ||
        safeMessage.contains('malformed') ||
        safeMessage.contains('invalid pdf') ||
        safeMessage.contains('xref')) {
      return const PdfEditorError(
        PdfEditorErrorKind.malformed,
        'This PDF is damaged or malformed and cannot be opened.',
      );
    }
    return const PdfEditorError(
      PdfEditorErrorKind.unsupported,
      'FileFlow could not open this PDF. It may be damaged or use an unsupported feature.',
      canRetry: true,
    );
  }
}
