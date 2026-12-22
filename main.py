import os
import base64
import shutil
import chromadb
from datetime import datetime
from fastapi import FastAPI, UploadFile, File, HTTPException, Request, Depends
from fastapi.staticfiles import StaticFiles
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import RedirectResponse, JSONResponse
from starlette.middleware.sessions import SessionMiddleware

from pydantic import BaseModel
import google.generativeai as genai
from openai import OpenAI
from dotenv import load_dotenv

# Database Imports
from sqlalchemy import create_engine, Column, Integer, String, Text, DateTime, ForeignKey
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker, relationship, Session

load_dotenv()

# --- CONFIGURATION ---
api_key = os.getenv("GEMINI_API_KEY")
nvidia_key = os.getenv("NVIDIA_API_KEY")
google_client_id = os.getenv("GOOGLE_CLIENT_ID")
google_client_secret = os.getenv("GOOGLE_CLIENT_SECRET")
secret_key = os.getenv("SECRET_KEY", "a-very-secret-key-123")

if api_key:
    genai.configure(api_key=api_key)

if nvidia_key:
    nvidia_client = OpenAI(base_url="https://integrate.api.nvidia.com/v1", api_key=nvidia_key)

# --- DATABASE SETUP ---
DATABASE_URL = "sqlite:///./database.db"
engine = create_engine(DATABASE_URL, connect_args={"check_same_thread": False})
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
Base = declarative_base()

# ChromaDB vector store for RAG
chroma_client = chromadb.EphemeralClient()
collection = chroma_client.get_or_create_collection(name="documents")

# --- DATABASE MODELS ---

class DBUser(Base):
    __tablename__ = "users"
    id = Column(Integer, primary_key=True, index=True)
    email = Column(String, unique=True, index=True)
    name = Column(String)
    picture = Column(String)
    documents = relationship("DBDocument", back_populates="owner")

class DBDocument(Base):
    __tablename__ = "documents"
    id = Column(Integer, primary_key=True, index=True)
    filename = Column(String)
    file_path = Column(String)
    content = Column(Text) # Extracted text
    upload_date = Column(DateTime, default=datetime.utcnow)
    user_id = Column(Integer, ForeignKey("users.id"))
    owner = relationship("DBUser", back_populates="documents")
    chats = relationship("DBChat", back_populates="document")

class DBChat(Base):
    __tablename__ = "chats"
    id = Column(Integer, primary_key=True, index=True)
    question = Column(Text)
    answer = Column(Text)
    timestamp = Column(DateTime, default=datetime.utcnow)
    document_id = Column(Integer, ForeignKey("documents.id"))
    user_id = Column(Integer, ForeignKey("users.id"))
    document = relationship("DBDocument", back_populates="chats")

class DBChatMemory(Base):
    __tablename__ = "chat_memory"
    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id"))
    question = Column(Text)
    answer = Column(Text)
    document_id = Column(Integer, ForeignKey("documents.id"))
    answer_hash = Column(String, index=True)
    timestamp = Column(DateTime, default=datetime.utcnow)

Base.metadata.create_all(bind=engine)

def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()

# --- FASTAPI APP SETUP ---
app = FastAPI()
app.add_middleware(SessionMiddleware, secret_key=secret_key)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# --- DATA MODELS & STORE ---
class LoginRequest(BaseModel):
    email: str

# In-memory session context for active doc (for performance)
active_contexts = {} # user_email -> {text, filename, doc_id}

DEFAULT_SYSTEM_PROMPT = """You are an AI assistant that answers questions based STRICTLY on the provided document.

RULES:
1. Answer ONLY using the information found in the DOCUMENT TEXT below.
2. If the answer is not present in the document, you MUST respond with exactly: "Not available in document"
3. Do NOT use any external knowledge or hallucinate facts.
4. If you find the answer, ALWAYS mention the page number(s) and paragraph position where the info was found (e.g., "According to page 5, paragraph 2...").
5. The text contains markers like "--- [PAGE X] ---" for page numbers and "--- [PARA Y] ---" for paragraph positions within each page.
6. Keep the answer concise and professional.
7. Format citations as: [Page X, Paragraph Y] at the end of relevant sentences."""

from typing import Optional, List
class QuestionRequest(BaseModel):
    question: str
    system_prompt: Optional[str] = None
    document_ids: Optional[List[int]] = None # To support multiple documents

# --- AUTH ENDPOINTS ---
@app.post("/auth/login")
async def login(request_data: LoginRequest, request: Request, db: Session = Depends(get_db)):
    email = request_data.email.lower().strip()
    if not email:
        raise HTTPException(status_code=400, detail="Email is required")
    
    # Check if user exists in DB
    db_user = db.query(DBUser).filter(DBUser.email == email).first()
    if not db_user:
        # Create a new user with a generic name/picture
        db_user = DBUser(
            email=email, 
            name=email.split('@')[0], 
            picture=f"https://ui-avatars.com/api/?name={email}&background=random"
        )
        db.add(db_user)
        db.commit()
        db.refresh(db_user)

    request.session["user"] = {
        "id": db_user.id,
        "email": db_user.email,
        "name": db_user.name,
        "picture": db_user.picture
    }
    return {"message": "Logged in successfully"}

@app.get("/auth/logout")
async def logout(request: Request):
    request.session.pop("user", None)
    return RedirectResponse(url="/")

@app.get("/auth/me")
async def get_me(request: Request):
    user = request.session.get("user")
    if not user:
        return JSONResponse(content={"authenticated": False}, status_code=200)
    return {"authenticated": True, "user": user}

# --- DOCUMENT & QA ENDPOINTS ---
ALLOWED_IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".bmp"}

def chunk_text(text: str, chunk_size: int = 500) -> list:
    """Split text into overlapping chunks for vector storage."""
    chunks = []
    start = 0
    while start < len(text):
        end = min(start + chunk_size, len(text))
        chunks.append(text[start:end])
        start += chunk_size - 100  # 100 char overlap
    return chunks

def detect_question_ambiguity(question: str, context_text: str) -> dict:
    """Analyze if a question is ambiguous and needs clarification."""
    ambiguity_keywords = [
        "that clause", "that part", "this thing", "this stuff",
        "it", "they", "we", "the agreement", "the document",
        "more info", "details", "further information"
    ]
    
    question_lower = question.lower().strip()
    
    # Check for ambiguous pronouns/refers
    is_ambiguous = any(kw in question_lower for kw in ambiguity_keywords)
    
    # Check if answer would be in document
    has_sufficient_context = len(context_text) > 100
    
    return {
        "is_ambiguous": is_ambiguous and not has_sufficient_context,
        "needs_clarification": is_ambiguous,
        "confidence": 0.8 if is_ambiguous else 0.95
    }

def compute_answer_hash(answer: str) -> str:
    """Compute a simple hash for answer deduplication."""
    import hashlib
    return hashlib.sha256(answer.lower().encode()).hexdigest()[:16]

def get_doc_ids_by_user(user_email: str) -> list:
    """Get all document IDs for a user from ChromaDB."""
    try:
        results = collection.get(
            where={"filename": {"$regex": user_email}}
        )
        return results.get("ids", [])
    except Exception:
        return []

def extract_text_from_image(image_path: str, model) -> str:
    """Extract text from an image using Gemini vision model."""
    with open(image_path, "rb") as f:
        image_data = base64.b64encode(f.read()).decode("utf-8")
    
    prompt = """Extract all text from this image. Preserve the content accurately.
    If there are tables, lists, or structured content, try to preserve the structure.
    Output the extracted text directly - no analysis or commentary."""
    
    try:
        response = model.generate_content([
            {"mime_type": "image/jpeg", "data": image_data},
            prompt
        ])
        return response.text.strip()
    except Exception as e:
        return f"[OCR FAILED: {str(e)}]"

@app.post("/upload")
async def upload_pdf(request: Request, file: UploadFile = File(...), db: Session = Depends(get_db)):
    user = request.session.get("user")
    if not user:
        raise HTTPException(status_code=401, detail="Please log in first")
    
    ext = get_file_extension(file.filename)
    
    # Setup user directory
    user_dir = os.path.join("uploads", user["email"])
    os.makedirs(user_dir, exist_ok=True)
    file_path = os.path.join(user_dir, file.filename)
    
    # Save file
    with open(file_path, "wb") as buffer:
        shutil.copyfileobj(file.file, buffer)
    
    try:
        full_text = ""
        
        if ext == ".pdf":
            # Extract text from PDF with page and paragraph markers
            pdf_reader = PyPDF2.PdfReader(file_path)
            for i, page in enumerate(pdf_reader.pages):
                text = page.extract_text() or ""
                paragraphs = [p.strip() for p in text.split("\n\n") if p.strip()]
                for j, para in enumerate(paragraphs):
                    full_text += f"\n--- [PAGE {i+1}] ---\n--- [PARA {j+1}] ---\n{para}\n"
        
elif ext.lower() in ALLOWED_IMAGE_EXTENSIONS:
            # Extract text from image using Gemini vision
            genai_key = os.getenv("GEMINI_API_KEY")
            if not genai_key:
                raise HTTPException(status_code=500, detail="No Gemini API key configured for image processing")
            
            genai.configure(api_key=genai_key)
            model = genai.GenerativeModel('gemini-1.5-flash')
            
            extracted = extract_text_from_image(file_path, model)
            # Add paragraph marker treating entire text as paragraph 1
            full_text = f"\n--- [IMAGE] ---\n--- [PARA 1] ---\n{extracted}\n"
        
        else:
            raise HTTPException(status_code=400, detail=f"Unsupported file type: {ext}. Allowed: PDF, PNG, JPG, JPEG, WebP, BMP")
        
        # Save to DB
        db_doc = DBDocument(
            filename=file.filename,
            file_path=file_path,
            content=full_text,
            user_id=user["id"]
        )
        db.add(db_doc)
        db.commit()
        db.refresh(db_doc)
        
        # --- Add to ChromaDB vector store ---
        # Chunk the text for embedding (keep within model context limits)
        chunks = chunk_text(full_text, 500)  # 500 char chunks with overlap
        chunk_ids = []
        for i, chunk in enumerate(chunks):
            chunk_id = f"{db_doc.id}_{i}"
            collection.add(
                documents=[chunk],
                metadatas=[{
                    "doc_id": db_doc.id,
                    "filename": db_doc.filename,
                    "page": extract_page_from_text(chunk),
                    "file_type": "image" if ext.lower() in ALLOWED_IMAGE_EXTENSIONS else "pdf"
                }],
                ids=[chunk_id]
            )
            chunk_ids.append(chunk_id)
        # --------------------------------
        
        # Set as active context
        active_contexts[user["email"]] = {
            "text": full_text,
            "filename": file.filename,
            "doc_id": db_doc.id
        }
        
        return {
            "message": "File uploaded and processed", 
            "id": db_doc.id,
            "filename": file.filename,
            "type": "image" if ext.lower() in ALLOWED_IMAGE_EXTENSIONS else "pdf",
            "chunks_indexed": len(chunk_ids),
            "vector_store": "chromadb"
        }
    except HTTPException:
        raise
    except Exception as e:
        print(f"Upload error: {e}")
        raise HTTPException(status_code=500, detail=f"Failed to process file: {str(e)}")

@app.get("/documents")
async def get_documents(request: Request, db: Session = Depends(get_db), q: str = None):
    user = request.session.get("user")
    if not user:
        return []
    
    query = db.query(DBDocument).filter(DBDocument.user_id == user["id"])
    
    if q:
        query = query.filter(DBDocument.filename.ilike(f"%{q}%"))
    
    docs = query.order_by(DBDocument.upload_date.desc()).all()
    return [{"id": d.id, "filename": d.filename, "date": d.upload_date.isoformat()} for d in docs]

@app.get("/documents/{doc_id}/context")
async def set_active_document(doc_id: int, request: Request, db: Session = Depends(get_db)):
    user = request.session.get("user")
    if not user:
        raise HTTPException(status_code=401)
    
    doc = db.query(DBDocument).filter(DBDocument.id == doc_id, DBDocument.user_id == user["id"]).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")
    
    active_contexts[user["email"]] = {
        "text": doc.content,
        "filename": doc.filename,
        "doc_id": doc.id
    }
    
    # Return previous chat history for this doc
    chats = db.query(DBChat).filter(DBChat.document_id == doc_id).order_by(DBChat.timestamp.asc()).all()
    return {
        "filename": doc.filename,
        "history": [{"question": c.question, "answer": c.answer} for c in chats]
    }

@app.post("/ask")
async def ask_question(request_data: QuestionRequest, request: Request, db: Session = Depends(get_db)):
    user = request.session.get("user")
    if not user:
        raise HTTPException(status_code=401, detail="Please log in")

    context = active_contexts.get(user["email"])
    if not context:
        raise HTTPException(status_code=400, detail="No active document. Please select or upload one.")

    if not api_key and not nvidia_key:
        raise HTTPException(status_code=500, detail="No AI API keys configured.")

    sys_prompt = request_data.system_prompt if request_data.system_prompt else DEFAULT_SYSTEM_PROMPT
    
    # --- Agentic: Detect question ambiguity ---
    ambiguity_analysis = detect_question_ambiguity(request_data.question, context["text"][:30000])
    
    if ambiguity_analysis["needs_clarification"]:
        # Return clarifying questions instead of answering
        clarifying_questions = [
            "Could you specify which part of the document you're referring to?",
            "Are you asking about a specific page or paragraph?",
            "Could you rephrase your question with more detail?"
        ]
        # Select 2-3 relevant questions based on the ambiguity
        selected_questions = clarifying_questions[:2]
        
        return {
            "clarifying_questions": selected_questions,
            "ambiguity_detected": True,
            "message": "Your question is ambiguous. Please provide more detail so I can answer accurately."
        }
    # -----------------------------------------
    
    # Check conversation memory for similar previous questions
    answer_hash = compute_answer_hash(request_data.question)
    memory_entry = db.query(DBChatMemory).filter(
        DBChatMemory.user_id == user["id"],
        DBChatMemory.answer_hash == answer_hash,
        DBChatMemory.document_id == context["doc_id"]
    ).order_by(DBChatMemory.timestamp.desc()).first()
    
    if memory_entry:
        # Return cached answer from memory
        cached_citations = []
        import re
        citation_pattern = r'\[Page (\d+), Paragraph (\d+)\]'
        for match in re.finditer(citation_pattern, memory_entry.answer):
            cached_citations.append({"page": int(match.group(1)), "paragraph": int(match.group(2))})
        
        return {
            "answer": memory_entry.answer,
            "citations": cached_citations,
            "ambiguity_detected": False,
            "from_memory": True
        }
    # -----------------------------------------
    
    # Determine which documents to use
    target_doc_ids = request_data.document_ids or [context["doc_id"]]
    
    # Use ChromaDB retrieval for better context across selected docs
    retrieval_context_parts = []
    for doc_id in target_doc_ids:
        try:
            results = collection.get(
                where={"doc_id": doc_id},
                limit=3
            )
            if results["documents"]:
                for i, doc in enumerate(results["documents"]):
                    retrieval_context_parts.append(f"\n[Doc {doc_id}, Chunk {i+1}] {doc}")
        except Exception:
            pass  # Fall back if ChromaDB fails
    
    # Combine text from all selected documents
    combined_text = ""
    for doc_id in target_doc_ids:
        doc = db.query(DBDocument).filter(DBDocument.id == doc_id, DBDocument.user_id == user["id"]).first()
        if doc:
            combined_text += doc.content[:5000]  # Limit per doc to avoid context overflow
    
    full_prompt = f"{sys_prompt}\n\nDOCUMENT TEXTS:\n{combined_text}\n\n--- RETRIEVED CONTEXT ---\n" + "\n".join(retrieval_context_parts) + f"\n\nUSER QUESTION: {request_data.question}\n\nANSWER:"

    answer = "AI processing failed."
    # Try NVIDIA
    if nvidia_key:
        try:
            completion = nvidia_client.chat.completions.create(
                model="meta/llama-3.1-70b-instruct",
                messages=[{"role": "user", "content": full_prompt}],
                temperature=0.2, max_tokens=1024,
            )
            answer = completion.choices[0].message.content.strip()
        except Exception: pass

    # Gemini Fallback
    if answer == "AI processing failed." and api_key:
        for model_name in ['gemini-1.5-flash', 'gemini-2.0-flash']:
            try:
                curr_model = genai.GenerativeModel(model_name)
                response = curr_model.generate_content(full_prompt)
                answer = response.text.strip()
                break
            except Exception: continue
    
    # Save Chat to History
    db_chat = DBChat(
        question=request_data.question,
        answer=answer,
        document_id=context["doc_id"],
        user_id=user["id"],
        answer_hash=compute_answer_hash(answer)
    )
    db.add(db_chat)
    db.commit()
    
    # Save to conversation memory (limited to last 10 per user)
    memory_entry = DBChatMemory(
        user_id=user["id"],
        question=request_data.question,
        answer=answer,
        document_id=context["doc_id"],
        answer_hash=compute_answer_hash(answer)
    )
    db.add(memory_entry)
    
    # Keep only last 10 memory entries per user
    count = db.query(DBChatMemory).filter(DBChatMemory.user_id == user["id"]).count()
    if count > 10:
        old_entries = db.query(DBChatMemory).filter(
            DBChatMemory.user_id == user["id"]
        ).order_by(DBChatMemory.timestamp.asc()).limit(count - 10).all()
        for entry in old_entries:
            db.delete(entry)
        db.commit()

    # Parse citations from answer for UI source highlighting
    citations = []
    import re
    citation_pattern = r'\[Page (\d+), Paragraph (\d+)\]'
    for match in re.finditer(citation_pattern, answer):
        citations.append({"page": int(match.group(1)), "paragraph": int(match.group(2))})
    
    return {"answer": answer, "citations": citations}

@app.get("/prompt/default")
async def get_default_prompt():
    return {"prompt": DEFAULT_SYSTEM_PROMPT}

app.mount("/", StaticFiles(directory="static", html=True), name="static")

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="127.0.0.1", port=8000)
