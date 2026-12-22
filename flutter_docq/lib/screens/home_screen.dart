import 'package:flutter/material.dart';
import 'package:docq_flutter/constants/api_constants.dart';
import 'package:docq_flutter/providers/auth_provider.dart';
import 'package:docq_flutter/providers/document_provider.dart';
import 'package:docq_flutter/models/chat_model.dart';
import 'package:docq_flutter/models/document_model.dart';
import 'package:docq_flutter/models/answer_response.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'components/citation_highlighter.dart';
import 'theme/app_theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  final AuthProvider _auth = AuthProvider();
  final DocumentProvider _docProvider = DocumentProvider();
  late final TextEditingController _questionController;
  int _currentDocId = 0;
  List<int> _selectedDocIds = [];
  String _searchQuery = '';
  bool _isLoading = false;
  String? _error;
  DocumentContext? _currentContext;
  List<ChatModel> _chatHistory = [];
  late TabController _tabController;
  int _selectedDocIndex = -1;

  @override
  void initState() {
    super.initState();
    _questionController = TextEditingController();
    _tabController = TabController(length: 2, vsync: this);
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    // Load documents and set active one if available
    final docs = await _docProvider.getDocuments();
    if (docs.isNotEmpty && !mounted) return;

    setState(() {
      _chatHistory = docs.first.history;
      _selectedDocIndex = 0;
      _loadDocumentContext(docs.first.id);
    });
  }

  Future<void> _loadDocumentContext(int docId) async {
    final context = await _docProvider.getDocumentContext(docId: docId);
    setState(() {
      _currentContext = context;
      _chatHistory = context.history;
      _currentDocId = docId;
    });
  }

  Future<void> _uploadPdf() async {
    // In a full app, would use file picker
    // For now, show a dialog with options
    _showFileTypeDialog('pdf');
  }

  Future<void> _uploadImage() async {
    _showFileTypeDialog('image');
  }

  Future<void> _showFileTypeDialog(String type) {
    return showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF16161a),
        title: Text(
          type == 'pdf'
              ? 'Upload PDF'
              : 'Upload Image',
          style: const TextStyle(color: Colors.white),
        ),
        content: const Text(
          'Please select a file from your device:',
          style: TextStyle(color: Color(0xFF8888A0)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF8888A0))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7B68EE),
              foregroundColor: Colors.white,
            ),
            child: const Text('Select from Gallery'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendQuestion() async {
    if (_searchQuery.isNotEmpty) {
      // If we were searching, just clear search and go back to normal input
      setState(() {
        _searchQuery = '';
        _questionController.clear();
      });
      return;
    }

    final question = _questionController.text.trim();
    if (question.isEmpty || _currentContext == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await _docProvider.askQuestion(
        docId: _currentContext!.docId,
        question: question,
        systemPrompt: _currentContext!.filename,
      );

      // Handle agentic clarifying questions
      if (response.clarifying_questions != null && response.clarifying_questions.isNotEmpty) {
        // Show clarifying questions as chat messages
        setState(() {
          _chatHistory.add(ChatModel(
            id: _chatHistory.length + 1,
            question: question,
            answer: 'Your question is ambiguous. ' + response.clarifying_questions[0],
            timestamp: DateTime.now(),
            documentId: _currentContext!.docId,
          ));
          _chatHistory.add(ChatModel(
            id: _chatHistory.length + 2,
            question: '',
            answer: response.clarifying_questions[1],
            timestamp: DateTime.now(),
            documentId: _currentContext!.docId,
          ));
        });
        _questionController.clear();
      } else {
        // Normal answer flow
        setState(() {
          _chatHistory.add(ChatModel(
            id: _chatHistory.length + 1,
            question: question,
            answer: response.answer,
            timestamp: DateTime.now(),
            documentId: _currentContext!.docId,
          ));
          _questionController.clear();
        });
      }
    } catch (e) {
      setState(() => _error = 'Error: ${e.toString()}');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _resetChat() async {
    // Reset active document context
    if (_currentContext != null) {
      final token = await _auth.getToken();
      if (token != null) {
        final response = await http.delete(
          Uri.parse('${ApiConstants.context}/${_currentContext!.docId}'),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        );
        // Note: FastAPI doesn't have delete, would need a reset endpoint
      }
    }
    setState(() {
      _chatHistory = [];
      _currentContext = DocumentContext.empty();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: _buildAppBar(isDark),
      body: _buildBody(isDark),
      bottomNavigationBar: _buildBottomBar(isDark),
    );
  }

  AppBar _buildAppBar(bool isDark) {
    return AppBar(
      title: const Text(
        'DocQA AI',
        style: TextStyle(fontWeight: FontWeight.w600),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.tune),
          tooltip: 'System Prompt',
          onPressed: () => _showPromptSettings(),
        ),
      ],
    );
  }

  Widget _buildBody(bool isDark) {
    if (_currentContext == null) {
      return _buildWelcomeState(isDark);
    }

    return Column(
      children: [
        _buildHeader(isDark),
        Expanded(
          child: _buildChatArea(isDark),
        ),
        _buildInputArea(isDark),
      ],
    );
  }

  Widget _buildWelcomeState(bool isDark) {
    return Center(
      child: Card(
        color: const Color(0xFF16161a),
        child: Padding(
          padding: const EdgeInsets.all(48.0),
          child: Column(
            mainAxisSize: MainAxisMin,
            children: [
              const Icon(
                Icons.folder_outlined,
                size: 64,
                color: Color(0xFF7B68EE),
              ),
              const SizedBox(height: 16),
              const Text(
                'Welcome to DocQA AI',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Upload a PDF or Image to get started',
                style: TextStyle(color: Color(0xFF8888A0), fontSize: 14),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _uploadPdf,
                icon: const Icon(Icons.upload_file),
                label: const Text('Upload PDF'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7B68EE),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _uploadImage,
                icon: const Icon(Icons.image),
                label: const Text('Upload Image'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF7B68EE),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark) {
    final fileTypeIcon = _currentContext!.isImage
        ? Icons.image
        : Icons.picture_as_pdf;

    final docStats = _currentContext!.isImage
        ? 'Image • ${_currentContext!.content.length} chars extracted'
        : '${_currentContext!.content.length} chars • ${_currentContext!.chunksIndexed} chunks (ChromaDB)';

    return Container(
      color: isDark ? const Color(0xFF111114) : const Color(0xFF0C0C0E),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Icon(fileTypeIcon, color: const Color(0xFF7B68EE), size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _currentContext!.filename,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    docStats,
                    style: TextStyle(
                      fontSize: 11,
                      color: const Color(0xFF8888A0),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Color(0xFFA5484D)),
              tooltip: 'Reset Document',
              onPressed: _resetChat,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatArea(bool isDark) {
    if (_chatHistory.isEmpty) {
      return _buildEmptyState(isDark);
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      reverse: true,
      itemCount: _chatHistory.length,
      itemBuilder: (context, index) {
        final chat = _chatHistory[index];
        final isUser = index % 2 == 0; // Simplified: alternate
        final lastMessage = chat.answer;

        return _buildMessageBubble(
          lastMessage,
          isUser: _isUserMessage(index),
          citations: _extractCitations(lastMessage),
        );
      },
    );
  }

  bool _isUserMessage(int index) {
    // In a real app, track sender explicitly
    return index.isOdd;
  }

  List<Widget> _buildDocSelector(bool isDark) {
    // Return checkboxes for document selection in comparison mode
    final docs = _docProvider.getDocuments();
    return docs.map((doc) => CheckboxListTile(
      value: _selectedDocIds.contains(doc.id),
      onChanged: (bool? value) {
        setState(() {
          if (value!) {
            _selectedDocIds.add(doc.id);
          } else {
            _selectedDocIds.remove(doc.id);
          }
        });
      },
      title: Text(
        doc.filename,
        style: TextStyle(
          color: isDark ? Colors.white : Colors.black87,
          fontSize: 12,
        ),
      ),
      secondary: Icon(
        _selectedDocIds.contains(doc.id)
            ? Icons.check_circle
            : Icons.radio_button_unchecked,
        color: _selectedDocIds.contains(doc.id) ? Color(0xFF7B68EE) : Color(0xFF8888A0),
      ),
    )).toList();
  }

  List<Citation> _extractCitations(String text) {
    final citations = <Citation>[];
    final regExp = RegExp(r'\[Page (\d+), Paragraph (\d+)\]');
    for (final match in regExp.allMatches(text)) {
      citations.add(Citation(
        page: int.parse(match.group(1)!),
        paragraph: int.parse(match.group(2)!),
      ));
    }
    return citations;
  }

  Widget _buildMessageBubble(
    String text, {
    required bool isUser,
    required List<Citation> citations,
  }) {
    final Color bgColor = isUser
        ? const Color(0xFF7B68EE)
        : const Color(0xFF16161a);

    final Color textColor = isUser ? Colors.white : const Color(0xFFE2E2E8);

    // Replace citation markers with highlighted spans
    String displayText = text;
    for (var i = citations.length - 1; i >= 0; i--) {
      final cite = citations[i];
      final marker = '[Page ${cite.page}, Paragraph ${cite.paragraph}]';
      displayText = displayText.replaceAll(
        marker,
        '<span class="citation" data-page="${cite.page}" data-paragraph="${cite.paragraph}">[Page ${cite.page}, Para ${cite.paragraph}]</span>',
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      child: Align(
        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          constraints: const BoxConstraints(maxWidth: 75),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            boxShadow: isUser
                ? [
                    BoxShadow(
                      color: Color(0x337B68EE),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : [],
          ),
          child: displayText.contains('<span')
              ? HtmlRichText(
                  data: displayText,
                  style: TextStyle(color: textColor, fontSize: 13),
                )
              : Text(
                  displayText,
                  style: TextStyle(color: textColor, fontSize: 13),
                  softWrap: true,
                ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Card(
        color: const Color(0xFF16161a),
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisMin,
            children: [
              const Icon(
                Icons.chat_bubble_outline,
                size: 48,
                color: Color(0xFF44445A),
              ),
              const SizedBox(height: 16),
              const Text(
                'No conversations yet',
                style: TextStyle(
                  fontSize: 18,
                  color: Color(0xFF8888A0),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Ask a question after uploading a document',
                style: TextStyle(color: Color(0xFF66667A), fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

Widget _buildInputArea(bool isDark) {
    // If multiple documents are selected, show comparison mode
    if (_selectedDocIds.length >= 2) {
      return _buildComparisonInput(isDark);
    }
    return Container(
      color: isDark ? const Color(0xFF111114) : Colors.white,
      padding: const EdgeInsets.all(12),
      child: _searchQuery.isNotEmpty
          ? _buildSearchResults(isDark)
          : _buildNormalInput(isDark),
    );
  }

  Widget _buildComparisonInput(bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF111114) : Colors.white,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Compare Documents',
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black87,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Selecting $_selectedDocIds documents',
            style: TextStyle(
              color: Color(0xFF8888A0),
              fontSize: 12,
            ),
          ),
          const Divider(color: Color(0xFF2A2A35)),
          const SizedBox(height: 8),
          // Show selected document filenames
          ..._buildDocSelector(isDark),
          const SizedBox(height: 8),
          // Input field for the comparison question
          Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0C0C0E) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isDark ? Color(0x22FFFFFF) : Color(0xBBCCCCCC)),
                  ),
                  child: TextField(
                    controller: _questionController,
                    decoration: const InputDecoration(
                      hintText: 'Ask a question comparing the documents...',
                      border: InputBorder.none,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                    style: TextStyle(
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    maxLines: 3,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              MaterialButton(
                onPressed: _sendQuestion,
                disabledColor: Colors.grey,
                color: const Color(0xFF7B68EE),
                textColor: Colors.white,
                child: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Compare', style: TextStyle(fontWeight: FontWeight.w500)),
                minWidth: 80,
                height: 44,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildNormalInput(bool isDark) {
    return Row(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0C0C0E) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isDark ? Color(0x22FFFFFF) : Color(0xBBCCCCCC)),
            ),
            child: TextField(
              controller: _questionController,
              decoration: const InputDecoration(
                hintText: 'Ask a question about the document...',
                border: InputBorder.none,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
              ),
              maxLines: 3,
            ),
          ),
          const SizedBox(width: 8),
        ],
        MaterialButton(
          onPressed: _sendQuestion,
          disabledColor: Colors.grey,
          color: const Color(0xFF7B68EE),
          textColor: Colors.white,
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                : const Text('Send', style: TextStyle(fontWeight: FontWeight.w500)),
          minWidth: 80,
          height: 44,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchResults(bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF111114) : Colors.white,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? Color(0xFF0C0C0E) : Color(0xFFE0E0E0),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, color: Color(0xFF8888A0), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        onSubmitted: (_) => _performSearch(),
                        decoration: const InputDecoration(
                          hintText: 'Search documents...',
                          border: InputBorder.none,
                        ),
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Color(0xFFA5484D)),
                      onPressed: () {
                        setState(() {
                          _searchQuery = '';
                          _questionController.clear();
                        });
                      },
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.clear, color: Color(0xFFA5484D)),
                onPressed: () {
                  setState(() {
                    _searchQuery = '';
                    _questionController.clear();
                  });
                },
              ),
            ],
          ),
          const Divider(color: Color(0xFF2A2A35)),
          Expanded(
            child: _buildSearchResultsList(isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResultsList(bool isDark) {
    // If we have an active document, search within its content
    if (_currentContext != null && _currentContext!.content.isNotEmpty) {
      return _buildContentSearchResults(isDark);
    }

    // No active document - show matching documents from the library
    return _buildDocumentSearchResults(isDark);
  }

  Widget _buildContentSearchResults(bool isDark) {
    final searchTerm = _searchQuery.toLowerCase();
    final results = <String>[];

    if (_currentContext!.content.isNotEmpty) {
      final contentLower = _currentContext!.content.toLowerCase();
      final positions = <int>[];

      // Find all occurrences
      for (int i = 0; i <= contentLower.length - _searchQuery.length; i++) {
        if (contentLower.substring(i, i + _searchQuery.length) == searchTerm) {
          positions.add(i);
        }
      }

      // Show context around each match
      for (int pos in positions.take(5)) {
        final start = max(0, pos - 100);
        final end = min(_currentContext!.content.length, pos + _searchQuery.length + 100);
        final context = _currentContext!.content.substring(start, end);
        results.add('Found at position: ...$context...');
      }
    }

    if (results.isEmpty) {
      return Center(
        child: Text(
          'No matches found in "${_currentContext!.filename}".',
          style: TextStyle(color: Color(0xFF8888A0), fontSize: 14),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: results.length,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Container(
          color: isDark ? Color(0xFF16161a) : Color(0xFFF5F5F5),
          padding: const EdgeInsets.all(12),
          child: Text(
            results[index],
            style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 13),
          ),
        ),
      ),
    );
  }

  Widget _buildDocumentSearchResults(bool isDark) {
    // Show documents that match the search query
    final matchingDocs = _docProvider.searchDocuments(query: _searchQuery);

    return FutureBuilder<
        List<DocumentModel>>(
      future: matchingDocs,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data ?? [];

        if (docs.isEmpty) {
          return Center(
            child: Text(
              'No documents match "$_searchQuery".',
              style: TextStyle(color: Color(0xFF8888A0), fontSize: 14),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(8),
          itemCount: docs.length,
          itemBuilder: (context, index) => InkWell(
            onTap: () async {
              final doc = docs[index];
              // Load this document's context
              final context = await _docProvider.getDocumentContext(docId: doc.id);
              setState(() {
                _currentContext = context;
                _currentDocId = doc.id;
                _searchQuery = '';
                _questionController.clear();
              });
            },
            child: Container(
              color: isDark ? Color(0xFF16161a) : Color(0xFFF5F5F5),
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    Icons.description,
                    color: _currentContext?.docId == doc.id
                        ? Color(0xFF7B68EE)
                        : Color(0xFF8888A0),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          doc.filename,
                          style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          'Uploaded: ${doc.uploadDate.toString().substring(0, 16)}',
                          style: TextStyle(
                            color: Color(0xFF8888A0),
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _currentContext?.docId == doc.id
                      ? Icon(
                          Icons.check_circle,
                          color: Color(0xFF30A46C),
                          size: 20,
                        )
                      : const SizedBox.shrink(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomBar(bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF111114) : Colors.white,
      child: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        backgroundColor: isDark ? const Color(0xFF111114) : Colors.white,
        selectedItemColor: const Color(0xFF7B68EE),
        unselectedItemColor: const Color(0xFF8888A0),
        currentIndex: _selectedDocIndex,
        onTap: (index) {
          setState(() {
            _selectedDocIndex = index;
            // Handle tab tap - load document
          });
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.folder_open),
            label: 'Documents',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat),
            label: 'Chats',
          ),
        ],
      ),
    );
  }

  void _performSearch() {
    setState(() {
      _searchQuery = _questionController.text.trim();
      _questionController.clear();
    });
    // Search within current document
    setState(() {});
  }

  void _showPromptSettings() {
    // Show system prompt modal
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF16161a),
      isScrollControlled: true,
      builder: (_) => const Padding(
        padding: EdgeInsets.all(20),
        child: Text(
          'System Prompt Settings',
          style: TextStyle(color: Colors.white, fontSize: 20),
        ),
      ),
    );
  }
}