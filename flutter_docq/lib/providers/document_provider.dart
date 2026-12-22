import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'constants/api_constants.dart';
import 'models/chat_model.dart';

class DocumentProvider {
  final AuthProvider _auth = AuthProvider();

  Future<Map<String, dynamic>?> uploadFile({
    required String filePath,
    required String fileName,
    required String email,
  }) async {
    final uri = Uri.parse(ApiConstants.upload);
    
    final fileBytes = await FileFileReader.readAsBytes(filePath);

    final request = http.MultipartRequest('POST', uri)
      ..fields['email'] = email
      ..files.add('file', http.MultipartFile.fromBytes(
        'file',
        fileBytes,
        filename: fileName,
      ));

    final response = await http.Response.fromStream(response);

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    }
    return null;
  }

  Future<List<DocumentModel>> searchDocuments({
    required String query,
  }) async {
    final token = await _auth.getToken();
    if (token == null) return [];

    final response = await http.get(
      Uri.parse('${ApiConstants.documents}?search=$query'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      final List<dynamic> data = jsonDecode(response.body);
      return data.map((json) => DocumentModel.fromJson(json)).toList();
    }
    return [];
  }

  Future<DocumentContext> getDocumentContext({required int docId}) async {
    final token = await _auth.getToken();
    if (token == null) return DocumentContext.empty();

    final response = await http.get(
      Uri.parse('${ApiConstants.context}/$docId'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      return DocumentContext.fromJson(jsonDecode(response.body));
    }
    return DocumentContext.empty();
  }

  Future<AnswerResponse> askQuestion({
    required int docId,
    required String question,
    required String systemPrompt,
  }) async {
    final token = await _auth.getToken();
    if (token == null) throw Exception('Not authenticated');

    final response = await http.post(
      Uri.parse(ApiConstants.ask),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'question': question,
        'system_prompt': systemPrompt,
        'document_id': docId,
      }),
    );

    if (response.statusCode == 200) {
      return AnswerResponse.fromJson(jsonDecode(response.body));
    }
    throw Exception('Failed to get answer: ${response.body}');
  }

  Future<DefaultPromptResponse> getDefaultPrompt() async {
    final token = await _auth.getToken();
    if (token == null) throw Exception('Not authenticated');

    final response = await http.get(
      Uri.parse(ApiConstants.defaultPrompt),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      return DefaultPromptResponse.fromJson(jsonDecode(response.body));
    }
    throw Exception('Failed to get prompt');
  }
}

// Helper to read file bytes
class FileFileReader {
  static Future<Uint8List> readAsBytes(String path) async {
    final file = File(path);
    return file.readAsBytesSync();
  }
}