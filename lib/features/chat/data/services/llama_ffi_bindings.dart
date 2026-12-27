// ignore_for_file: non_constant_identifier_names

import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';

// Type definitions (must be at top level)
typedef LlamaModel = Pointer<Void>;
typedef LlamaContext = Pointer<Void>;
typedef LlamaSampler = Pointer<Void>;

// Batch struct definition
final class LlamaBatch extends Struct {
  @Int32()
  external int n_tokens;

  external Pointer<Int32> token;
  external Pointer<Float> embd;
  external Pointer<Int32> pos;
  external Pointer<Int32> n_seq_id;
  external Pointer<Pointer<Int32>> seq_id;
  external Pointer<Int8> logits;
}

// Model params struct (minimal - just what we need)
final class LlamaModelParams extends Struct {
  external Pointer<Void> devices;
  external Pointer<Void> tensor_buft_overrides;

  @Int32()
  external int n_gpu_layers;

  @Int32()
  external int split_mode;

  @Int32()
  external int main_gpu;

  external Pointer<Float> tensor_split;
  external Pointer<Void> progress_callback;
  external Pointer<Void> progress_callback_user_data;
  external Pointer<Void> kv_overrides;

  @Uint8()
  external int vocab_only;

  @Uint8()
  external int use_mmap;

  @Uint8()
  external int use_mlock;

  @Uint8()
  external int check_tensors;

  @Uint8()
  external int use_extra_bufts;

  @Uint8()
  external int no_host;
}

// Context params struct matching llama_context_params layout in llama.h
final class LlamaContextParams extends Struct {
  @Uint32()
  external int n_ctx;

  @Uint32()
  external int n_batch;

  @Uint32()
  external int n_ubatch;

  @Uint32()
  external int n_seq_max;

  @Int32()
  external int n_threads;

  @Int32()
  external int n_threads_batch;

  @Int32()
  external int rope_scaling_type;

  @Int32()
  external int pooling_type;

  @Int32()
  external int attention_type;

  @Int32()
  external int flash_attn_type;

  @Float()
  external double rope_freq_base;

  @Float()
  external double rope_freq_scale;

  @Float()
  external double yarn_ext_factor;

  @Float()
  external double yarn_attn_factor;

  @Float()
  external double yarn_beta_fast;

  @Float()
  external double yarn_beta_slow;

  @Uint32()
  external int yarn_orig_ctx;

  @Float()
  external double defrag_thold;

  external Pointer<Void> cb_eval;
  external Pointer<Void> cb_eval_user_data;

  @Int32()
  external int type_k;

  @Int32()
  external int type_v;

  external Pointer<Void> abort_callback;
  external Pointer<Void> abort_callback_data;

  @Uint8()
  external int embeddings;

  @Uint8()
  external int offload_kqv;

  @Uint8()
  external int no_perf;

  @Uint8()
  external int op_offload;

  @Uint8()
  external int swa_full;

  @Uint8()
  external int kv_unified;
}

/// FFI bindings for llama.cpp on Apple platforms, Android and Windows
/// This allows direct integration with llama.cpp without external dependencies
class LlamaFFI {
  static DynamicLibrary? _library;
  static bool _isInitialized = false;
  static bool _backendInitialized = false;
  static bool _backendFreed = false;

  /// Load the llama.cpp library
  /// For App Store: The framework should be bundled in the app
  /// For development: Can use a local build
  static DynamicLibrary get library {
    if (_library != null) {
      _ensureBackendInitialized();
      return _library!;
    }

    if (Platform.isMacOS) {
      try {
        // Try to load from app bundle first (App Store distribution)
        // The framework should be in: Runner.app/Contents/Frameworks/llama.framework
        _library = DynamicLibrary.open('llama.framework/llama');
        _isInitialized = true;
        _ensureBackendInitialized();
        return _library!;
      } catch (e) {
        // Fallback: Try system library or local build
        try {
          // For development: Can use a local build
          // Example: DynamicLibrary.open('/usr/local/lib/libllama.dylib')
          // Or: DynamicLibrary.process() if linked statically
          throw UnsupportedError(
            'llama.cpp framework not found. '
            'Please ensure llama.framework is bundled with the app.\n'
            'For development, you can use Ollama instead.',
          );
        } catch (_) {
          rethrow;
        }
      }
    } else if (Platform.isIOS) {
      // On iOS, try to get the executable path and construct absolute path
      try {
        final executablePath = Platform.resolvedExecutable;
        debugPrint('🔍 Executable path: $executablePath');

        // Get the app bundle path (remove /Runner from the end)
        final appBundlePath = executablePath.substring(
          0,
          executablePath.lastIndexOf('/'),
        );
        debugPrint('🔍 App bundle path: $appBundlePath');

        // Try absolute paths first (flat structure for App Store, then Versions/A for development)
        final absolutePaths = [
          '$appBundlePath/Frameworks/llama.framework/llama', // Flat structure (App Store)
          '$appBundlePath/Frameworks/llama.framework/Versions/A/llama', // Versions/A (development)
        ];

        for (final absPath in absolutePaths) {
          try {
            debugPrint('🔍 Trying absolute path: $absPath');
            _library = DynamicLibrary.open(absPath);
            debugPrint('✅ Successfully loaded framework from absolute path');

            // Verify it has the functions we need
            try {
              _library!.lookupFunction<
                Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams),
                Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams)
              >('llama_model_load_from_file');
              debugPrint('✅ Framework functions verified');
              _isInitialized = true;
              _ensureBackendInitialized();
              return _library!;
            } catch (funcError) {
              debugPrint(
                '⚠️ Framework loaded but functions not found: $funcError',
              );
              _library = null;
              continue;
            }
          } catch (e) {
            debugPrint('⚠️ Failed to load from absolute path: $e');
            continue;
          }
        }
      } catch (e) {
        debugPrint('⚠️ Failed to get executable path: $e');
      }

      // Fallback to relative paths (flat structure first for App Store)
      final loadingPaths = [
        '@rpath/llama.framework/llama', // Flat structure (App Store)
        '@executable_path/Frameworks/llama.framework/llama', // Flat structure (App Store)
        'llama.framework/llama', // Flat structure (App Store)
        '@rpath/llama.framework/Versions/A/llama', // Versions/A (development)
        'llama.framework/Versions/A/llama', // Versions/A (development)
        '@executable_path/Frameworks/llama.framework/Versions/A/llama', // Versions/A (development)
      ];

      for (final path in loadingPaths) {
        try {
          debugPrint('🔍 Trying to load framework from: $path');
          _library = DynamicLibrary.open(path);
          debugPrint('✅ Successfully loaded framework from: $path');

          // Verify it has the functions we need
          try {
            _library!.lookupFunction<
              Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams),
              Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams)
            >('llama_model_load_from_file');
            debugPrint('✅ Framework functions verified');
            _isInitialized = true;
            _ensureBackendInitialized();
            return _library!;
          } catch (funcError) {
            debugPrint(
              '⚠️ Framework loaded but functions not found: $funcError',
            );
            _library = null;
            continue;
          }
        } catch (e) {
          debugPrint('⚠️ Failed to load from $path: $e');
          continue;
        }
      }

      // Try process library as last resort
      try {
        debugPrint('🔍 Trying process library...');
        _library = DynamicLibrary.process();
        _library!.lookupFunction<
          Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams),
          Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams)
        >('llama_model_load_from_file');
        debugPrint('✅ Loaded from process library');
        _isInitialized = true;
        _ensureBackendInitialized();
        return _library!;
      } catch (e) {
        debugPrint('⚠️ Process library failed: $e');
      }

      // All paths failed
      debugPrint('❌ All framework loading paths failed');
      throw UnsupportedError(
        'llama.cpp framework not found on iOS.\n\n'
        'On the iOS simulator this is expected, because the bundled llama framework is only embedded for physical devices.\n'
        'Use a real iPhone/iPad for native local inference, or use a remote model while testing in the simulator.\n\n'
        'If this happens on a physical device, the framework exists in the app bundle but cannot be loaded.\n'
        'Check debug console for detailed error messages.\n\n'
        'The framework may need to be statically linked instead of dynamically loaded.',
      );
    } else if (Platform.isAndroid) {
      final loadingPaths = [
        'libllama.so',
        '/data/data/com.writecream.offlineai/lib/libllama.so',
      ];

      for (final path in loadingPaths) {
        try {
          debugPrint('🔍 Trying to load Android library from: $path');
          _library = DynamicLibrary.open(path);
          _library!.lookupFunction<
            Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams),
            Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams)
          >('llama_model_load_from_file');
          debugPrint('✅ Successfully loaded Android llama library: $path');
          _isInitialized = true;
          _ensureBackendInitialized();
          return _library!;
        } catch (e) {
          debugPrint('⚠️ Failed to load Android library from $path: $e');
          _library = null;
        }
      }

      throw UnsupportedError(
        'Android llama native library not found.\n\n'
        'Expected libllama.so to be packaged with the app.\n'
        'Ensure Android native build is configured and rebuild the app.',
      );
    } else if (Platform.isWindows) {
      // llama.dll and the ggml DLLs it needs are installed next to the exe
      // by windows/CMakeLists.txt.
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      _library = DynamicLibrary.open('$exeDir\\llama.dll');
      _isInitialized = true;
      _ensureBackendInitialized();
      return _library!;
    } else {
      throw UnsupportedError(
        'LlamaFFI is only available on macOS, iOS, Android and Windows',
      );
    }
  }

  static void _ensureBackendInitialized() {
    if (_backendInitialized || _backendFreed || _library == null) return;
    try {
      final initFunc = _library!
          .lookupFunction<Void Function(), void Function()>(
            'llama_backend_init',
          );
      initFunc();
      _backendInitialized = true;
      debugPrint('✅ llama backend initialized');
    } catch (e) {
      debugPrint('⚠️ Failed to initialize llama backend: $e');
    }
  }

  static void shutdownBackendSafely() {
    if (!_backendInitialized || _backendFreed || _library == null) return;
    try {
      final freeFunc = _library!
          .lookupFunction<Void Function(), void Function()>(
            'llama_backend_free',
          );
      freeFunc();
      _backendFreed = true;
      _backendInitialized = false;
      debugPrint('✅ llama backend freed');
    } catch (e) {
      debugPrint('⚠️ Failed to free llama backend: $e');
    }
  }

  /// Check if llama.cpp is available
  static bool get isAvailable {
    try {
      // Try to load the library without throwing
      if (_library == null) {
        try {
          library; // This will set _library and _isInitialized
        } catch (e) {
          debugPrint('❌ Failed to load library in isAvailable: $e');
          return false;
        }
      }

      if (!_isInitialized || _library == null) {
        debugPrint('❌ Library not initialized');
        return false;
      }

      // Test if key functions exist
      try {
        _library!.lookupFunction<
          Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams),
          Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams)
        >('llama_model_load_from_file');
        _library!.lookupFunction<
          Pointer<Void> Function(Pointer<Void>),
          Pointer<Void> Function(Pointer<Void>)
        >('llama_model_get_vocab');
        _library!.lookupFunction<
          Int32 Function(
            Pointer<Void>,
            Pointer<Utf8>,
            Int32,
            Pointer<Int32>,
            Int32,
            Bool,
            Bool,
          ),
          int Function(
            Pointer<Void>,
            Pointer<Utf8>,
            int,
            Pointer<Int32>,
            int,
            bool,
            bool,
          )
        >('llama_tokenize');
        debugPrint('✅ LlamaFFI.isAvailable: true - all functions found');
        return true;
      } catch (e) {
        debugPrint('❌ Library loaded but functions not found: $e');
        return false;
      }
    } catch (e) {
      debugPrint('❌ Library not available: $e');
      return false;
    }
  }

  // Get default model params - returns struct by value
  static Pointer<LlamaModelParams> getDefaultModelParams() {
    try {
      final lib = library;
      // Allocate memory for the struct
      final paramsPtr = malloc<LlamaModelParams>();

      final defaultParamsFunc = lib.lookupFunction<
        LlamaModelParams Function(),
        LlamaModelParams Function()
      >('llama_model_default_params');

      // Call function - it returns struct by value, copy into our allocated memory
      paramsPtr.ref = defaultParamsFunc();
      return paramsPtr;
    } catch (e, stackTrace) {
      debugPrint('Error getting default model params: $e');
      debugPrint('Stack trace: $stackTrace');
      throw Exception('Failed to get default model params: $e');
    }
  }

  // Get default context params - returns struct by value
  static Pointer<LlamaContextParams> getDefaultContextParams() {
    try {
      final lib = library;
      // Allocate memory for the struct
      final paramsPtr = malloc<LlamaContextParams>();

      final defaultParamsFunc = lib.lookupFunction<
        LlamaContextParams Function(),
        LlamaContextParams Function()
      >('llama_context_default_params');

      // Call function - it returns struct by value, copy into our allocated memory
      paramsPtr.ref = defaultParamsFunc();
      return paramsPtr;
    } catch (e, stackTrace) {
      debugPrint('Error getting default context params: $e');
      debugPrint('Stack trace: $stackTrace');
      throw Exception('Failed to get default context params: $e');
    }
  }

  // Model loading functions
  static LlamaModel? loadModelFromFile(String modelPath) {
    Pointer<LlamaModelParams>? paramsPtr;
    try {
      final lib = library;
      final loadFunc = lib.lookupFunction<
        Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams),
        Pointer<Void> Function(Pointer<Utf8>, LlamaModelParams)
      >('llama_model_load_from_file');

      final pathPtr = modelPath.toNativeUtf8();
      paramsPtr = getDefaultModelParams();
      if (Platform.isMacOS) {
        // Stability-first for App Store review: disable Metal offload on macOS.
        paramsPtr.ref.n_gpu_layers = 0;
      }
      final model = loadFunc(pathPtr, paramsPtr.ref);
      malloc.free(pathPtr);
      malloc.free(paramsPtr);

      if (model == nullptr || model.address == 0) {
        return null;
      }
      return model;
    } catch (e, stackTrace) {
      debugPrint('Error loading model: $e');
      debugPrint('Stack trace: $stackTrace');
      if (paramsPtr != null) {
        malloc.free(paramsPtr);
      }
      throw Exception('Failed to load model: $e');
    }
  }

  // Get vocab from model
  static Pointer<Void> getVocabFromModel(LlamaModel model) {
    try {
      debugPrint('getVocabFromModel: Looking up function...');
      final lib = library;
      final getVocabFunc = lib.lookupFunction<
        Pointer<Void> Function(Pointer<Void>),
        Pointer<Void> Function(Pointer<Void>)
      >('llama_model_get_vocab');
      debugPrint(
        'getVocabFromModel: Calling function with model: ${model.address}',
      );
      final vocab = getVocabFunc(model);
      debugPrint('getVocabFromModel: Function returned: ${vocab.address}');
      if (vocab == nullptr || vocab.address == 0) {
        throw Exception('llama_model_get_vocab returned null');
      }
      return vocab;
    } catch (e, stackTrace) {
      debugPrint('getVocabFromModel error: $e');
      debugPrint('getVocabFromModel stack trace: $stackTrace');
      throw Exception('Failed to get vocab from model: $e');
    }
  }

  // Context creation
  static LlamaContext? newContextWithModel(
    LlamaModel model,
    Pointer<LlamaContextParams>? params,
  ) {
    Pointer<LlamaContextParams>? paramsPtr;
    try {
      final lib = library;
      final contextFunc = lib.lookupFunction<
        Pointer<Void> Function(Pointer<Void>, LlamaContextParams),
        Pointer<Void> Function(Pointer<Void>, LlamaContextParams)
      >('llama_init_from_model');

      paramsPtr = params ?? getDefaultContextParams();
      final context = contextFunc(model, paramsPtr.ref);
      if (params == null) {
        malloc.free(paramsPtr);
      }
      if (context == nullptr || context.address == 0) {
        return null;
      }
      return context;
    } catch (e, stackTrace) {
      debugPrint('Error creating context: $e');
      debugPrint('Stack trace: $stackTrace');
      if (params == null && paramsPtr != null) {
        malloc.free(paramsPtr);
      }
      throw Exception('Failed to create context: $e');
    }
  }

  // Tokenization - requires vocab, not context
  static List<int> tokenize(
    LlamaModel model, // We need model to get vocab
    String text,
    bool addBos,
    bool special,
  ) {
    Pointer<Utf8>? textPtr;
    Pointer<Int32>? tokensPtr;
    try {
      debugPrint('Tokenize: Getting vocab from model...');
      final lib = library;
      final tokenizeFunc = lib.lookupFunction<
        Int32 Function(
          Pointer<Void>,
          Pointer<Utf8>,
          Int32,
          Pointer<Int32>,
          Int32,
          Bool,
          Bool,
        ),
        int Function(
          Pointer<Void>,
          Pointer<Utf8>,
          int,
          Pointer<Int32>,
          int,
          bool,
          bool,
        )
      >('llama_tokenize');

      debugPrint('Tokenize: Calling getVocabFromModel...');
      final vocab = getVocabFromModel(model);
      if (vocab == nullptr || vocab.address == 0) {
        throw Exception('Failed to get vocab from model - returned null');
      }
      debugPrint('Tokenize: Vocab retrieved: ${vocab.address}');

      debugPrint('Tokenize: Converting text to native UTF8...');
      textPtr = text.toNativeUtf8();
      const nTokens = 1024; // Max tokens
      tokensPtr = malloc<Int32>(nTokens);

      debugPrint(
        'Tokenize: Calling llama_tokenize with text length: ${text.length}',
      );
      final count = tokenizeFunc(
        vocab,
        textPtr,
        text.length,
        tokensPtr,
        nTokens,
        addBos,
        special,
      );
      debugPrint('Tokenize: llama_tokenize returned count: $count');

      final tokens = <int>[];
      if (count > 0) {
        for (var i = 0; i < count; i++) {
          tokens.add(tokensPtr[i]);
        }
      }

      malloc.free(textPtr);
      malloc.free(tokensPtr);

      return tokens;
    } catch (e, stackTrace) {
      debugPrint('Tokenize error: $e');
      debugPrint('Tokenize stack trace: $stackTrace');
      if (textPtr != null) {
        try {
          malloc.free(textPtr);
        } catch (_) {}
      }
      if (tokensPtr != null) {
        try {
          malloc.free(tokensPtr);
        } catch (_) {}
      }
      throw Exception('Failed to tokenize: $e');
    }
  }

  // Batch initialization - returns struct by value, need to allocate pointer
  static Pointer<LlamaBatch> batchInit(int nTokens, int embd, int nSeqMax) {
    try {
      final lib = library;
      final batchInitFunc = lib.lookupFunction<
        LlamaBatch Function(Int32, Int32, Int32),
        LlamaBatch Function(int, int, int)
      >('llama_batch_init');

      // Allocate memory for the struct
      final batchPtr = malloc<LlamaBatch>();
      batchPtr.ref = batchInitFunc(nTokens, embd, nSeqMax);
      return batchPtr;
    } catch (e) {
      throw Exception('Failed to init batch: $e');
    }
  }

  // Helper function to create a batch for one or more tokens
  // This is the recommended way to create batches according to llama.cpp examples
  // Note: The tokensPtr must remain valid until batchFree is called
  // batchFree will free the tokensPtr via llama_batch_free
  static Pointer<LlamaBatch> batchGetOne(List<int> tokens) {
    try {
      final lib = library;
      final batchGetOneFunc = lib.lookupFunction<
        LlamaBatch Function(Pointer<Int32>, Int32),
        LlamaBatch Function(Pointer<Int32>, int)
      >('llama_batch_get_one');

      // Allocate array for tokens (will be freed by llama_batch_free)
      final tokensPtr = malloc<Int32>(tokens.length);
      for (var i = 0; i < tokens.length; i++) {
        tokensPtr[i] = tokens[i];
      }

      // Create batch (batch_get_one just stores the pointer, doesn't copy)
      final batchPtr = malloc<LlamaBatch>();
      batchPtr.ref = batchGetOneFunc(tokensPtr, tokens.length);

      // Note: llama_batch_free will free tokensPtr when called
      return batchPtr;
    } catch (e) {
      throw Exception('Failed to create batch: $e');
    }
  }

  // Batch free - takes struct by value
  // Note: For batches created with batch_get_one, llama_batch_free will try to free
  // the token pointer, so we need to ensure it's valid
  static void batchFree(Pointer<LlamaBatch> batchPtr) {
    try {
      final lib = library;
      final batchFreeFunc = lib
          .lookupFunction<Void Function(LlamaBatch), void Function(LlamaBatch)>(
            'llama_batch_free',
          );
      // llama_batch_free will free batch.token if it's not null
      // For batch_get_one batches, this is the pointer we allocated, so it's safe
      batchFreeFunc(batchPtr.ref);
      malloc.free(batchPtr);
    } catch (e) {
      // Ignore errors during cleanup
    }
  }

  // Simple decode function using batchGetOne (recommended approach)
  static int decodeBatch(LlamaContext context, List<int> tokens) {
    Pointer<LlamaBatch>? batchPtr;
    Pointer<Int32>? tokensPtr;
    try {
      final lib = library;
      final decodeFunc = lib.lookupFunction<
        Int32 Function(Pointer<Void>, LlamaBatch),
        int Function(Pointer<Void>, LlamaBatch)
      >('llama_decode');
      final batchGetOneFunc = lib.lookupFunction<
        LlamaBatch Function(Pointer<Int32>, Int32),
        LlamaBatch Function(Pointer<Int32>, int)
      >('llama_batch_get_one');

      // Allocate array for tokens (must stay valid until batch is freed)
      tokensPtr = malloc<Int32>(tokens.length);
      for (var i = 0; i < tokens.length; i++) {
        tokensPtr[i] = tokens[i];
      }

      // Create batch using batchGetOne (it uses the pointer directly, doesn't copy)
      batchPtr = malloc<LlamaBatch>();
      batchPtr.ref = batchGetOneFunc(tokensPtr, tokens.length);

      // Decode the batch
      final result = decodeFunc(context, batchPtr.ref);
      return result;
    } catch (e, stackTrace) {
      debugPrint('Decode batch error: $e');
      debugPrint('Stack trace: $stackTrace');
      throw Exception('Failed to decode batch: $e');
    } finally {
      if (batchPtr != null) {
        // batchFree will free the tokensPtr, so we don't free it here
        batchFree(batchPtr);
      } else if (tokensPtr != null) {
        // If batch creation failed, free tokensPtr ourselves
        malloc.free(tokensPtr);
      }
    }
  }

  // Decoding using batch API - properly initialized batch (for single token)
  static int decode(LlamaContext context, List<int> tokens, int nPast) {
    Pointer<LlamaBatch>? batchPtr;
    Pointer<Int32>? allocatedSeqIdArray;

    try {
      final lib = library;
      final decodeFunc = lib.lookupFunction<
        Int32 Function(Pointer<Void>, LlamaBatch),
        int Function(Pointer<Void>, LlamaBatch)
      >('llama_decode');

      // Get the token to decode (last token in the sequence)
      final tokenToDecode = tokens.isNotEmpty ? tokens.last : 0;

      debugPrint('Decoding token: $tokenToDecode at position: $nPast');

      // Create a batch for one token
      batchPtr = batchInit(1, 0, 1);
      final batch = batchPtr.ref;

      debugPrint('Batch initialized, n_tokens will be set to 1');

      // Set n_tokens first
      batch.n_tokens = 1;

      // Set token
      final tokenPtr = batch.token;
      if (tokenPtr == nullptr || tokenPtr.address == 0) {
        throw Exception('Batch token pointer is null');
      }
      tokenPtr[0] = tokenToDecode;
      debugPrint('Token set: ${tokenPtr[0]}');

      // Set position
      final posPtr = batch.pos;
      if (posPtr == nullptr || posPtr.address == 0) {
        throw Exception('Batch pos pointer is null');
      }
      posPtr[0] = nPast;
      debugPrint('Position set: ${posPtr[0]}');

      // Set n_seq_id (number of sequence IDs for this token)
      final nSeqIdPtr = batch.n_seq_id;
      if (nSeqIdPtr == nullptr || nSeqIdPtr.address == 0) {
        throw Exception('Batch n_seq_id pointer is null');
      }
      nSeqIdPtr[0] = 1; // One sequence ID
      debugPrint('n_seq_id set: ${nSeqIdPtr[0]}');

      // Set seq_id (array of sequence IDs for this token)
      // seq_id is Pointer<Pointer<Int32>>, an array of pointers
      // Each element points to an array of sequence IDs for that token
      final seqIdPtr = batch.seq_id;
      if (seqIdPtr == nullptr || seqIdPtr.address == 0) {
        throw Exception('Batch seq_id pointer is null');
      }

      // Check if seq_id[0] is already allocated
      if (seqIdPtr[0] == nullptr || seqIdPtr[0].address == 0) {
        // Allocate the array for sequence IDs
        allocatedSeqIdArray = malloc<Int32>(1);
        allocatedSeqIdArray[0] = 0; // Sequence ID 0
        seqIdPtr[0] = allocatedSeqIdArray;
        debugPrint('Allocated seq_id array');
      } else {
        // Use the pre-allocated array
        seqIdPtr[0][0] = 0; // Sequence ID 0
        debugPrint('Using pre-allocated seq_id array');
      }

      // Set logits - we want logits for the last token (which is this one)
      final logitsPtr = batch.logits;
      if (logitsPtr == nullptr || logitsPtr.address == 0) {
        throw Exception('Batch logits pointer is null');
      }
      logitsPtr[0] = 1; // We want logits
      debugPrint('Logits set: ${logitsPtr[0]}');

      debugPrint('Calling llama_decode...');
      final result = decodeFunc(context, batch);
      debugPrint('llama_decode returned: $result');

      return result;
    } catch (e, stackTrace) {
      debugPrint('Decode error: $e');
      debugPrint('Stack trace: $stackTrace');
      throw Exception('Failed to decode: $e');
    } finally {
      // Clean up allocated seq_id array if we allocated it
      if (allocatedSeqIdArray != null) {
        final seqIdPtr = batchPtr?.ref.seq_id;
        if (seqIdPtr != null &&
            seqIdPtr.address != 0 &&
            seqIdPtr[0] == allocatedSeqIdArray) {
          // Only free if we allocated it
          malloc.free(allocatedSeqIdArray);
        }
      }
      if (batchPtr != null) {
        batchFree(batchPtr);
      }
    }
  }

  // Create a sampler chain for sampling
  static LlamaSampler createSampler(double temperature, int topK, double topP) {
    try {
      final lib = library;

      // Get default sampler chain params
      final chainParamsFunc = lib
          .lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
            'llama_sampler_chain_default_params',
          );
      final chainParams = chainParamsFunc();

      // Create sampler chain
      final chainInitFunc = lib.lookupFunction<
        Pointer<Void> Function(Pointer<Void>),
        Pointer<Void> Function(Pointer<Void>)
      >('llama_sampler_chain_init');
      final chain = chainInitFunc(chainParams);

      if (chain == nullptr || chain.address == 0) {
        throw Exception('Failed to create sampler chain');
      }

      // Add top-k sampler
      if (topK > 0) {
        final topKFunc = lib.lookupFunction<
          Pointer<Void> Function(Int32),
          Pointer<Void> Function(int)
        >('llama_sampler_init_top_k');
        final topKSampler = topKFunc(topK);
        final chainAddFunc = lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Void>),
          void Function(Pointer<Void>, Pointer<Void>)
        >('llama_sampler_chain_add');
        chainAddFunc(chain, topKSampler);
      }

      // Add top-p sampler
      if (topP > 0) {
        final topPFunc = lib.lookupFunction<
          Pointer<Void> Function(Float, Size),
          Pointer<Void> Function(double, int)
        >('llama_sampler_init_top_p');
        final topPSampler = topPFunc(topP, 1);
        final chainAddFunc = lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Void>),
          void Function(Pointer<Void>, Pointer<Void>)
        >('llama_sampler_chain_add');
        chainAddFunc(chain, topPSampler);
      }

      // Add temperature sampler
      if (temperature > 0) {
        final tempFunc = lib.lookupFunction<
          Pointer<Void> Function(Float),
          Pointer<Void> Function(double)
        >('llama_sampler_init_temp');
        final tempSampler = tempFunc(temperature);
        final chainAddFunc = lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Void>),
          void Function(Pointer<Void>, Pointer<Void>)
        >('llama_sampler_chain_add');
        chainAddFunc(chain, tempSampler);
      }

      // Add greedy sampler at the end (required)
      final greedyFunc = lib
          .lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
            'llama_sampler_init_greedy',
          );
      final greedySampler = greedyFunc();
      final chainAddFunc = lib.lookupFunction<
        Void Function(Pointer<Void>, Pointer<Void>),
        void Function(Pointer<Void>, Pointer<Void>)
      >('llama_sampler_chain_add');
      chainAddFunc(chain, greedySampler);

      return chain;
    } catch (e, stackTrace) {
      debugPrint('Failed to create sampler: $e');
      debugPrint('Stack trace: $stackTrace');
      throw Exception('Failed to create sampler: $e');
    }
  }

  // Sample using sampler
  static int sample(LlamaContext context, LlamaSampler sampler) {
    try {
      final lib = library;
      final sampleFunc = lib.lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Void>, Int32),
        int Function(Pointer<Void>, Pointer<Void>, int)
      >('llama_sampler_sample');

      // idx = -1 means use the last logits
      return sampleFunc(sampler, context, -1);
    } catch (e, stackTrace) {
      debugPrint('Sample error: $e');
      debugPrint('Stack trace: $stackTrace');
      throw Exception('Failed to sample: $e');
    }
  }

  // Free sampler
  static void freeSampler(LlamaSampler sampler) {
    try {
      final lib = library;
      final freeFunc = lib.lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('llama_sampler_free');
      freeFunc(sampler);
    } catch (e) {
      // Ignore errors during cleanup
    }
  }

  // Token to string - requires vocab, not context
  static String tokenToStr(LlamaModel model, int token) {
    try {
      final lib = library;
      final tokenToPieceFunc = lib.lookupFunction<
        Int32 Function(
          Pointer<Void>,
          Int32,
          Pointer<Uint8>,
          Int32,
          Int32,
          Bool,
        ),
        int Function(Pointer<Void>, int, Pointer<Uint8>, int, int, bool)
      >('llama_token_to_piece');

      final vocab = getVocabFromModel(model);
      const bufSize = 256;
      final buf = malloc<Uint8>(bufSize);

      final length = tokenToPieceFunc(vocab, token, buf, bufSize, 0, false);

      String result = '';
      if (length > 0 && length < bufSize) {
        // Convert Uint8 buffer to string
        final bytes = buf.asTypedList(length);
        result = String.fromCharCodes(bytes);
      }

      malloc.free(buf);
      return result;
    } catch (e) {
      return '';
    }
  }

  // Get EOS token - requires vocab, not context
  static int getEosToken(LlamaModel model) {
    try {
      final lib = library;
      final eosFunc = lib.lookupFunction<
        Int32 Function(Pointer<Void>),
        int Function(Pointer<Void>)
      >('llama_vocab_eos');

      final vocab = getVocabFromModel(model);
      return eosFunc(vocab);
    } catch (e) {
      return 2; // Default EOS token
    }
  }

  // Free model
  static void freeModel(LlamaModel model) {
    try {
      final lib = library;
      final freeFunc = lib.lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('llama_model_free');

      freeFunc(model);
    } catch (e) {
      // Ignore errors during cleanup
    }
  }

  // Free context
  static void freeContext(LlamaContext context) {
    try {
      final lib = library;
      final freeFunc = lib.lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('llama_free');

      freeFunc(context);
    } catch (e) {
      // Ignore errors during cleanup
    }
  }
}
