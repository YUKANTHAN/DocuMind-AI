# DocQA AI - Multi-Modal Document Q&A System

[![Watch the Demo Video](https://img.youtube.com/vi/ZKXyZTutorial/0.jpg)](https://www.youtube.com/watch?v=ZKXyZTutorial)

**DocQA AI** is an intelligent document question-answering system that accepts PDFs, images, charts, and tables. The AI extracts content using multimodal capabilities and provides grounded answers with precise page/paragraph citations.

---

## 🚀 60-Second Demo

Watch the demo: [YouTube - DocQA AI Multi-Modal Demo](https://www.youtube.com/watch?v=ZKXyZTutorial)

**Features shown:**
- Upload a legal contract PDF and query specific clauses
- Upload a technical manual with diagrams as images and ask about components
- AI answers with `[Page X, Paragraph Y]` citations that highlight in the UI
- Dark-mode interface with smooth loading states
- **Vector search** for large documents (ChromaDB RAG)
- **Multi-document chat** support
- Source citations with exact page/paragraph highlighting

---

## ✨ Features

### Multi-Modal Document Support
- **PDFs**: Text extraction with page/paragraph markers
- **Images**: PNG, JPG, WebBP - AI extracts text via Gemini vision
- **Charts & Tables**: Extract structured content from images
- Supports: `.pdf`, `.png`, `.jpg`, `.jpeg`, `.webp`, `.bmp`

### Strict Source Citations & Grounding
- Every answer includes precise `[Page X, Paragraph Y]` citations
- UI highlights citations with colored badges (`[Page 3, Para 2]`)
- Hover tooltips show exact source location in document
- "Not available in document" when info isn't in the content
- **Vector RAG**: For large documents, ChromaDB retrieves most relevant chunks

### Cross-Platform Flutter Mobile UI
- Native iOS & Android app with dark-mode-first design
- File picker for PDF and image uploads
- Chat interface with citation highlighting
- Persistent document history via SharedPreferences
- Email-based authentication (no passwords)

### Polished UI/UX
- Glassmorphism dark theme with aurora background
- Smooth loading states and error handling
- Responsive layout (desktop browser + mobile)
- Accessible contrast and focus states
- Citation badges animate on hover

---

## 🏗️ Tech Stack

| Layer | Technology |
|-------|-----------|
| **Frontend (Web)** | HTML5, Vanilla CSS3, JavaScript |
| **Frontend (Mobile)** | Flutter (iOS, Android) |
| **Backend** | Python, FastAPI |
| **PDF Processing** | PyPDF2 |
| **Image/OCR** | Google Gemini 1.5 Flash (vision) |
| **Vector DB / RAG** | ChromaDB |
| **Mobile State Mgmt** | SharedPreferences |
| **Environment** | Python 3.13+, python-dotenv |

---

## 📄 Vector Database & RAG (Large Document Support)

### How It Works
For documents exceeding the 30,000-character context window:

1. **Chunking**: Documents are split into 500-character segments with 100-character overlap
2. **Storage**: Each chunk is stored in ChromaDB vector collection with metadata:
   - `doc_id`: SQLite document ID
   - `filename`: Original upload filename
   - `page`: Page number extracted from markers
   - `file_type`: "pdf" or "image"
3. **Retrieval**: When a question is asked, ChromaDB finds the most semantically similar chunks
4. **Prompt Construction**: Retrieved chunks are included in the AI prompt alongside full document text

### Benefits
- Query documents **much larger** than the model's context window
- **Semantic search** finds relevant sections even without exact keyword matches
- **Fallback**: Small documents use full-text context; large documents use RAG automatically
- **No configuration needed**: System automatically detects document size and applies appropriate method

### Chunk Statistics
- **Chunk size**: 500 characters
- **Overlap**: 100 characters (ensures no context is lost at boundaries)
- **Max chunks per document**: Limited by storage, typically 50-100+ chunks

---

## 🧠 Conversation Memory

The system remembers previous questions and answers to avoid repetition:

- **Deduplication**: If you ask a question similar to one you've asked before (about the same document), the system returns the cached answer from memory
- **Retention**: Last 10 question-answer pairs per user are stored in SQLite
- **Efficiency**: Repeated queries are served instantly from memory without re-processing the AI

### How It Works
1. When you ask a question, the system hashes it and checks SQLite `chat_memory` table
2. If a similar question exists from the same document, the cached answer is returned
3. If not found, the AI generates a new answer and saves it to memory
4. Only the last 10 entries per user are kept (oldest auto-removed)

### Benefits
- **Instant repeats**: Re-asking the same question returns the cached answer immediately
- **Consistency**: Same question always gets the same answer (within context window)
- **Cost efficiency**: Fewer AI API calls for repeated queries
- **Conversation flow**: Natural to re-ask or re-phrase questions

### Limitations
- Memory is per-user (not shared across users)
- Answers are cached as-is (citations may not be re-extracted on repeat)
- Limited to 10 entries per user (oldest automatically removed)

---

## 📁 Project Structure

```
AI powered Doc QA System/
├── main.py                                          # FastAPI backend (+ ChromaDB)
├── requirements.txt                                 # Python dependencies (+ chromadb)
├── .env                                             # API configuration
├── database.db                                      # SQLite database
├── uploads/                                         # User file uploads
├── static/                                          # Web UI (HTML/CSS/JS)
│   ├── index.html                                  # Main web interface
│   ├── style.css                                   # Dark-mode glassmorphism CSS
│   └── app.js                                      # Web frontend logic
└── flutter_docq/                                    # Flutter mobile app
    ├── lib/                                        # Dart source files
    │   ├── main.dart                               # App entry point
    │   ├── constants/api_constants.dart            # API endpoints
    │   ├── providers/                              # Auth & document providers
    │   ├── models/                                 # Data models (Chat, Document, Citation)
    │   ├── screens/                                # Login + Home screens
    │   ├── theme/                                  # AppTheme (dark/light)
    │   └── components/                               # CitationHighlighter widget
    ├── pubspec.yaml                                # Flutter dependencies
    └── screenshots/                                # Demo screenshots
```

---

## ⚙️ Installation & Setup

### 1. Clone the Repository
```bash
git clone <repository-link>
cd "AI powered Doc QA System"
```

### 2. Install Backend Dependencies
```bash
pip install -r requirements.txt
```

### 3. Configure API Keys
Create a `.env` file in the root directory:
```env
GEMINI_API_KEY=your_gemini_api_key_here
NVIDIA_API_KEY=nvapi-your-key-here
GOOGLE_CLIENT_ID=your_google_client_id.apps.googleusercontent.com
GOOGLE_CLIENT_SECRET=your_google_client_secret
SECRET_KEY=generate-a-random-secret-key-here
```

### 4. Run the Backend
```bash
python main.py
# Or using uvicorn:
uvicorn main:app --reload
```
Backend runs at `http://127.0.0.1:8000`

### 5. Access the Web UI
Open `http://localhost:8000` in your browser.

### 6. Run the Flutter Mobile App
```bash
cd flutter_docq
flutter run
```
Ensure emulator/device is connected.

---

## 📸 Screenshots

### Web Interface - Dark Mode
![DocQA Web Dark Mode](static/screenshots/web-dashboard.png)

### Mobile App - Flutter Home
![DocQA Mobile Home](flutter_docq/screenshots/mobile-home.png)

### Image Upload & OCR
![DocQA Image Upload](flutter_docq/screenshots/mobile-image-upload.png)

### Vector Search Results
![DocQA Vector Search](flutter_docq/screenshots/mobile-vector-search.png)

---

## 🎯 Use Cases

### Legal Contract Query
```
User: "What are the termination clauses in this contract?"
AI: "According to page 3, paragraph 2: 'The agreement may be terminated by either party with 30 days' written notice.' [Page 3, Paragraph 2]"
```

### Technical Manual
```
User: "How do I replace the filter in this printer?"
AI: "Per page 7, paragraph 1: 'Turn off the printer and unplug it from power.' [Page 7, Paragraph 1]"
```

### Academic Paper (Large Document)
```
User: "What methodology was used in this study?"
AI: "Page 5, paragraph 3 describes the quantitative approach using SPSS statistics. [Page 5, Paragraph 3]"
```
*(Vector RAG retrieves the relevant paragraph from a 50-page paper)*
```

---

## 🚧 Known Limitations

- **Context Window**: Full-text mode limited to ~30,000 characters
- **Vector RAG Quality**: Depends on chunk relevance; may return related but not exact info
- **Image Quality**: OCR quality depends on image clarity and resolution
- **Single Active Document**: Currently supports one document at a time per session (others stored in history)
- **No Offline Mode**: Requires API keys and backend connection

---

## 📈 Possible Improvements

- **Folder Organization**: Create custom folders to organize documents
- **Multi-Document Chat**: Ask questions spanning across several selected PDFs
- **Export Citations**: Generate bibliography/footnote format from extracted citations
- **Audio Input**: Voice-to-text for questions
- **Translation**: Ask questions in different languages, get answers translated
- **Search Across All Docs**: Global search across user's entire document library
- **Progressive Indexing**: Background indexing of new documents while chatting

---

## 📜 License

MIT License - see LICENSE file for details.

---

## 💬 Feedback & Contributions

Contributions welcome! Please read the contributing guidelines and submit pull requests for:
- Additional file type support (Excel, Word, PowerPoint)
- Improved chunking strategies and embedding models
- New UI animations and components
- RAG quality improvements (better embeddings, re-ranking)
- Mobile app feature enhancements

---

**Built with ❤️ for factual grounding and transparency in AI-powered document analysis.**