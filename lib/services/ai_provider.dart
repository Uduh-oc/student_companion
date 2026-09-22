import 'dart:typed_data';
/// This class is tasked wiwth the provision of AI API to be used during developement for testing and swtiching.
/// No concerete AI API has been chosen due to rte limitatations and app functional requirements.

/// Abstract contract for AI backends (e.g. Mock, Gemini, OpenAI, etc.)
abstract class AIProvider {
  /// Processes text prompt and returns AI text response
  Future<String> sendText(String prompt);

  /// Analyzes an image with an accompanying prompt and returns analysis text
  Future<String> analyzeImage({
    required Uint8List imageBytes,
    required String prompt,
  });
}

/// Temporary mock implementation for testing and initial UI development
class MockAIProvider implements AIProvider {
  @override
  Future<String> sendText(String prompt) async {
    // Simulate network delay
    await Future.delayed(const Duration(milliseconds: 300));
    return 'AI integration pending. Mock response generated.';
  }

  @override
  Future<String> analyzeImage({
    required Uint8List imageBytes,
    required String prompt,
  }) async {
    // Simulate network delay
    await Future.delayed(const Duration(milliseconds: 600));
    return 'AI image analysis pending. Mock response generated for prompt: "$prompt".';
  }
}