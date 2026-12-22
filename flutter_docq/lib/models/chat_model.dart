class DocumentModel {
  final int id;
  final String filename;
  final DateTime uploadDate;
  final String? filePath;
  final String? fileType; // 'pdf' or 'image'

  DocumentModel({
    required this.id,
    required this.filename,
    required this.uploadDate,
    this.filePath,
    this.fileType,
  });

  factory DocumentModel.fromJson(Map<String, dynamic> json) {
    return DocumentModel(
      id: json['id'],
      filename: json['filename'],
      uploadDate: DateTime.parse(json['upload_date']),
      filePath: json['file_path'],
      fileType: json['type'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'filename': filename,
      'upload_date': uploadDate.toIso8601String(),
      'file_path': filePath,
      'type': fileType,
    };
  }
}

class ChatModel {
  final int id;
  final String question;
  final String answer;
  final DateTime timestamp;
  final int documentId;

  ChatModel({
    required this.id,
    required this.question,
    required this.answer,
    required this.timestamp,
    required this.documentId,
  });

  factory ChatModel.fromJson(Map<String, dynamic> json) {
    return ChatModel(
      id: json['id'],
      question: json['question'],
      answer: json['answer'],
      timestamp: DateTime.parse(json['timestamp']),
      documentId: json['document_id'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'question': question,
      'answer': answer,
      'timestamp': timestamp.toIso8601String(),
      'document_id': documentId,
    };
  }
}

class AnswerResponse {
  final String answer;
  final List<Citation> citations;
  final int documentId;
  final List<String>? clarifyingQuestions;

  AnswerResponse({
    required this.answer,
    required this.citations,
    required this.documentId,
    this.clarifyingQuestions,
  });

  factory AnswerResponse.fromJson(Map<String, dynamic> json) {
    var list = json['citations'] as List?;
    List<Citation> citationList = list != null
        ? list.map((c) => Citation.fromJson(c)).toList()
        : [];

    return AnswerResponse(
      answer: json['answer'],
      citations: citationList,
      documentId: json['document_id'],
      clarifyingQuestions: json['clarifying_questions'] != null
          ? List<String>.from(json['clarifying_questions'])
          : null,
    );
  }
}

class Citation {
  final int page;
  final int paragraph;

  Citation({
    required this.page,
    required this.paragraph,
  });

  factory Citation.fromJson(Map<String, dynamic> json) {
    return Citation(
      page: json['page'],
      paragraph: json['paragraph'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'page': page,
      'paragraph': paragraph,
    };
  }
}

class DocumentContext {
  final String filename;
  final String content; // Full extracted text
  final int docId;
  final String fileType;
  final List<ChatModel> history;
  final bool isImage;

  DocumentContext({
    required this.filename,
    required this.content,
    required this.docId,
    required this.fileType,
    required this.history,
    required this.isImage,
  });

  factory DocumentContext.fromJson(Map<String, dynamic> json) {
    var list = json['history'] as List?;
    List<ChatModel> chatList = list != null
        ? list.map((c) => ChatModel.fromJson(c)).toList()
        : [];

    return DocumentContext(
      filename: json['filename'],
      content: json['content'],
      docId: json['doc_id'],
      fileType: json['file_type'] ?? 'pdf',
      history: chatList,
      isImage: json['is_image'] ?? false,
    );
  }

  factory DocumentContext.empty() {
    return DocumentContext(
      filename: '',
      content: '',
      docId: 0,
      fileType: 'pdf',
      history: [],
      isImage: false,
    );
  }
}