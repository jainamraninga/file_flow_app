#include <jni.h>

#include <qpdf/QPDF.hh>
#include <qpdf/QPDFExc.hh>
#include <qpdf/QPDFPageDocumentHelper.hh>
#include <qpdf/QPDFPageObjectHelper.hh>
#include <qpdf/QPDFWriter.hh>

#include <cstdio>
#include <chrono>
#include <cerrno>
#include <cstring>
#include <filesystem>
#include <memory>
#include <sstream>
#include <string>
#include <thread>
#include <vector>
#include <fcntl.h>
#include <sys/syscall.h>
#include <unistd.h>

namespace {
std::string join_warnings(QPDF& pdf)
{
    std::ostringstream out;
    bool first = true;
    for (auto const& warning : pdf.getWarnings()) {
        if (!first) out << "\n";
        out << warning.what();
        first = false;
    }
    return out.str();
}

std::vector<std::string> page_metrics(QPDF& pdf)
{
    std::vector<std::string> result;
    for (auto page : QPDFPageDocumentHelper(pdf).getAllPages()) {
        result.push_back(
            page.getMediaBox().unparse() + "|" + page.getAttribute("/Rotate", false).unparse());
    }
    return result;
}

int annotation_count(QPDF& pdf)
{
    int count = 0;
    for (auto page : QPDFPageDocumentHelper(pdf).getAllPages()) {
        auto annots = page.getObjectHandle().getKey("/Annots");
        if (annots.isArray()) count += annots.getArrayNItems();
    }
    return count;
}

std::pair<int, bool> form_info(QPDFObjectHandle fields, int depth = 0)
{
    if (depth > 32) return {0, false};
    int count = 0;
    bool signature = false;
    if (fields.isArray()) {
        for (int i = 0; i < fields.getArrayNItems(); ++i) {
            auto child = form_info(fields.getArrayItem(i), depth + 1);
            count += child.first;
            signature = signature || child.second;
        }
    } else if (fields.isDictionary()) {
        auto field_type = fields.getKey("/FT");
        auto value = fields.getKey("/V");
        auto value_type = value.isDictionary() ? value.getKey("/Type") : QPDFObjectHandle::newNull();
        if (!field_type.isNull()) ++count;
        signature = field_type.isNameAndEquals("/Sig") || value_type.isNameAndEquals("/Sig");
        auto kids = form_info(fields.getKey("/Kids"), depth + 1);
        count += kids.first;
        signature = signature || kids.second;
    }
    return {count, signature};
}

std::pair<int, bool> form_info(QPDF& pdf)
{
    auto root = pdf.getRoot();
    auto acroform = root.getKey("/AcroForm");
    auto fields = acroform.isDictionary() ? form_info(acroform.getKey("/Fields")) : std::pair<int, bool>{0, false};
    auto permissions = root.getKey("/Perms");
    auto doc_mdp = permissions.isDictionary() ? permissions.getKey("/DocMDP") : QPDFObjectHandle::newNull();
    return {fields.first, fields.second || !doc_mdp.isNull()};
}

jobjectArray to_java(JNIEnv* env, std::vector<std::string> const& values)
{
    auto string_class = env->FindClass("java/lang/String");
    auto result = env->NewObjectArray(static_cast<jsize>(values.size()), string_class, nullptr);
    for (jsize i = 0; i < static_cast<jsize>(values.size()); ++i) {
        auto value = env->NewStringUTF(values[static_cast<size_t>(i)].c_str());
        env->SetObjectArrayElement(result, i, value);
        env->DeleteLocalRef(value);
    }
    return result;
}

int rename_without_replacement(char const* from, char const* to)
{
#if defined(SYS_renameat2)
    constexpr unsigned int rename_noreplace = 1U;
    return static_cast<int>(::syscall(
        SYS_renameat2, AT_FDCWD, from, AT_FDCWD, to, rename_noreplace));
#else
    if (::access(to, F_OK) == 0) {
        errno = EEXIST;
        return -1;
    }
    return ::rename(from, to);
#endif
}

std::string jstring_utf8(JNIEnv* env, jstring value)
{
    if (!value) return {};
    auto const* chars = env->GetStringUTFChars(value, nullptr);
    if (!chars) throw std::runtime_error("Unable to read a native bridge string.");
    std::string result(chars);
    env->ReleaseStringUTFChars(value, chars);
    return result;
}
} // namespace

extern "C" JNIEXPORT jobjectArray JNICALL
Java_com_jaranis_qpdf_1flutter_1poc_QpdfFlutterPocPlugin_nativeInspectAndRecover(
    JNIEnv* env, jobject, jstring input_path, jstring output_path, jstring password,
    jint test_delay_ms)
{
    std::string input;
    std::string output;
    std::string pass;
    std::string status = "error";
    std::string diagnostic;
    std::string pages = "0";
    std::string output_valid = "false";
    std::string metrics;
    std::string annotations_preserved = "false";
    std::string forms_preserved = "false";
    std::string signature_present = "false";
    std::string stage = "opening input";
    std::filesystem::path temporary;

    try {
        input = jstring_utf8(env, input_path);
        output = jstring_utf8(env, output_path);
        pass = jstring_utf8(env, password);
        if (input.empty() || output.empty()) {
            throw std::runtime_error("Input and output paths are required.");
        }
        std::error_code path_error;
        if (!std::filesystem::is_regular_file(input, path_error) || path_error) {
            throw std::runtime_error("The selected input is not an available regular file.");
        }
        auto input_path = std::filesystem::canonical(input, path_error);
        if (path_error) throw std::runtime_error("Unable to resolve the selected input file.");
        auto output_path = std::filesystem::weakly_canonical(output, path_error);
        if (path_error || input_path == output_path) {
            throw std::runtime_error("Input and output must be distinct local files.");
        }
        if (std::filesystem::exists(output)) {
            throw std::runtime_error("Choose a new output filename; existing files are never overwritten.");
        }
        QPDF pdf;
        pdf.setSuppressWarnings(true);
        stage = "parsing input";
        pdf.processFile(input.c_str(), pass.empty() ? nullptr : pass.c_str());
        stage = "collecting input diagnostics";
        auto input_warnings = join_warnings(pdf);
        stage = "counting input pages";
        auto input_pages = QPDFPageDocumentHelper(pdf).getAllPages();
        pages = std::to_string(input_pages.size());
        stage = "comparing input page dimensions and rotation";
        auto input_metrics = page_metrics(pdf);
        stage = "counting annotations and form fields";
        auto input_annotations = annotation_count(pdf);
        auto input_forms = form_info(pdf);
        signature_present = input_forms.second ? "true" : "false";

        stage = "writing recovery copy";
        std::string temp_pattern = output + ".qpdf-part-XXXXXX";
        std::vector<char> temp_name(temp_pattern.begin(), temp_pattern.end());
        temp_name.push_back('\0');
        int temp_fd = ::mkstemp(temp_name.data());
        if (temp_fd < 0) {
            throw std::runtime_error("Unable to create a private temporary output: " +
                                     std::string(std::strerror(errno)));
        }
        ::close(temp_fd);
        temporary = temp_name.data();
        QPDFWriter writer(pdf);
        writer.setOutputFilename(temporary.c_str());
        writer.write();
        // Isolated POC cancellation test hook. Production calls always pass zero.
        if (test_delay_ms > 0) {
            stage = "holding native resources for cancellation test";
            std::this_thread::sleep_for(std::chrono::milliseconds(test_delay_ms));
        }

        stage = "revalidating recovery copy";
        QPDF check;
        check.setSuppressWarnings(true);
        check.processFile(temporary.c_str(), pass.empty() ? nullptr : pass.c_str());
        auto output_pages = QPDFPageDocumentHelper(check).getAllPages();
        auto output_metrics = page_metrics(check);
        auto output_forms = form_info(check);
        annotations_preserved = annotation_count(check) == input_annotations ? "true" : "false";
        forms_preserved = output_forms.first == input_forms.first ? "true" : "false";
        if (output_pages.size() != input_pages.size() || output_metrics != input_metrics) {
            throw std::runtime_error(
                "Recovered output changed page count, order, dimensions, or rotation.");
        }
        auto output_warnings = join_warnings(check);
        if (!output_warnings.empty()) {
            throw std::runtime_error(
                "Recovery output failed qpdf structural revalidation:\n" + output_warnings);
        }
        if (rename_without_replacement(temporary.c_str(), output.c_str()) != 0) {
            throw std::runtime_error(
                "Unable to publish the recovered copy without replacing an existing file: " +
                std::string(std::strerror(errno)));
        }
        temporary.clear();
        output_valid = "true";
        for (auto const& metric : output_metrics) {
            if (!metrics.empty()) metrics += ";";
            metrics += metric;
        }
        status = input_warnings.empty() ? "valid" : "recovered_with_warnings";
        diagnostic = input_warnings;
        if (input_forms.second) {
            if (!diagnostic.empty()) diagnostic += "\n";
            diagnostic += "WARNING: This PDF has a digital signature. Rewriting the document invalidates its existing cryptographic signature.";
            status = "signature_invalidated_by_rewrite";
        }
        if (annotations_preserved != "true" || forms_preserved != "true") {
            if (!diagnostic.empty()) diagnostic += "\n";
            diagnostic += "WARNING: Annotation or form field counts changed during the rewrite.";
        }
    } catch (QPDFExc const& error) {
        diagnostic = error.what();
        if (stage == "parsing input" && error.getErrorCode() == qpdf_e_password) {
            status = pass.empty() ? "password_required" : "incorrect_password";
        } else {
            status = stage == "parsing input" ? "unreadable" : "recovery_failed";
        }
    } catch (std::exception const& error) {
        diagnostic = error.what();
        status = "recovery_failed";
    } catch (...) {
        diagnostic = "Unknown native failure while " + stage + ".";
        status = "recovery_failed";
    }

    if (output_valid != "true" && !temporary.empty()) {
        std::error_code ignored;
        std::filesystem::remove(temporary, ignored);
    }
    return to_java(env, {status, diagnostic, pages, output_valid, metrics,
                         annotations_preserved, forms_preserved, signature_present});
}
