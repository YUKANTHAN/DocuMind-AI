class ApiConstants {
  static const baseUrl = 'http://10.0.2.2:8000'; // Flutter emulator localhost
  // static const baseUrl = 'http://127.0.0.1:8000'; // For direct connection
  static const apiBase = '$baseUrl/api';
  
  // Auth endpoints
  static const login = '$apiBase/auth/login';
  static const me = '$apiBase/auth/me';
  static const logout = '$apiBase/auth/logout';
  
  // Document endpoints
  static const upload = '$apiBase/upload';
  static const documents = '$apiBase/documents';
  static const context = '$apiBase/documents';
  static const ask = '$apiBase/ask';
  static const defaultPrompt = '$apiBase/prompt/default';
}