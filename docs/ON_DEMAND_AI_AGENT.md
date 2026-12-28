# Tamwinatak On-Demand AI Business Assistant

## 1. Architecture Overview
The AI Assistant is modular, lazy-loaded, and operates **without** bundling any GGUF model inside the APK:

- **Runtime Abstraction (`lib/features/ai_agent/data/ai_runtime_engine*.dart`)**:
  - Android: `llama_flutter_android` (`llama.cpp` native runtime with background streaming & cancellation).
  - Web / Test Stub: Graceful no-op fallback so Flutter Web and unit tests compile and run cleanly.
- **On-Demand Model Manager (`lib/features/ai_agent/data/ai_model_manager.dart`)**:
  - 10 states: `notDownloaded`, `downloadAvailable`, `downloading`, `paused`, `downloadFailed`, `downloadCompleted`, `loading`, `ready`, `insufficientMemory`, `modelCorrupted`.
  - Resumable HTTP downloads (`Range: bytes=...`) saved to `<ApplicationSupportDirectory>/ai_models/`.
  - Verifies `"GGUF"` magic header (`0x47 0x47 0x55 0x46`) and checks `/proc/meminfo` RAM before loading.
- **Tool Registry & Security Gate (`lib/features/ai_agent/data/ai_tool_registry.dart`)**:
  - Enforces `authProvider.hasPermission(...)` RBAC checks, required parameter validation, duplicate customer/product prevention, confirmation prompts for destructive/irreversible actions, and writes `AI_TOOL_*` entries to `audit_logs`.
- **Hybrid Agent Engine (`lib/features/ai_agent/data/local_ai_agent_service.dart`)**:
  - Instant offline handling for ERP CRUD, analytics, greetings, math, and Tamwinatak How-To questions.
  - On-device GGUF inference when downloaded & loaded (`ready`).
  - Optional Cloud LLM (`ai-assistant` Supabase Edge Function) when online and an API key is configured.

## 2. Model Comparison & Benchmarks
| Model | Quantization | Download Size | Min Available RAM | Arabic & Tool-Calling Assessment |
|---|---|---|---|---|
| **Qwen 2.5 0.5B Instruct** *(Default)* | `Q4_K_M` | ~491 MB | ~650 MB (2 GB+ device) | Fast & lightweight; handles basic Arabic/English and simple JSON tool calls, though 0.5B can occasionally misformat complex multi-argument Arabic tool calls (covered by deterministic fallback). |
| **Qwen 2.5 1.5B Instruct** *(Recommended Upgrade)* | `Q4_K_M` | ~986 MB | ~1,200 MB (4 GB+ device) | Significantly stronger Arabic comprehension and reliable structured tool calling. |
| **Llama 3.2 1B Instruct** | `Q4_K_M` | ~808 MB | ~950 MB (3 GB+ device) | Strong English and tool calling; weaker Arabic than Qwen 2.5. |

## 3. APK Size Comparison
- **Before `llama_flutter_android` integration**: `94.8 MB` (`99,431,238` bytes)
- **After `llama_flutter_android` integration**: `100.8 MB` (`105,721,920` bytes) — **+6.0 MB** (`+6.3%`) for the `llama.cpp` native runtime. Zero GGUF weights bundled in the APK.

## 4. Usage
1. Open **الوكيل الذكي (AI Agent)** from the top bar or sidebar (`minSdk` 26+ on Android).
2. All Tamwinatak store operations, customer totals, sales/inventory/profit analytics, and How-To answers work immediately offline with zero downloads.
3. Tap **النموذج المحلي (Offline Model)** to download `Qwen 2.5 0.5B` or `Qwen 2.5 1.5B` on demand, pause/resume/cancel, check device RAM, load/unload from memory, delete the model, or disable local AI completely.
